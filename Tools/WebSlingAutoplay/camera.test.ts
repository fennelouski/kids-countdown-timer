import { BLOCKS } from "@/config/blocks";
import { test, expect, vi } from "vitest";
import { NativeTVCore } from "./core";
import { BlockType } from "@/types/game";
import type { TVVector } from "./protocol";
import "./entry";

const api = (globalThis as unknown as {WebslingTV: Record<string,(...args:string[])=>string>}).WebslingTV;
function call(method:string,...args:string[]) {
  const result=JSON.parse(api[method]!(...args));
  expect(result.ok,result.error).toBe(true);
  return result.value;
}
function eye({position:[x,y,z]}:{position:TVVector}): TVVector { return [x,y+1.6,z]; }

test("all designs start and pull back in open air, even when the default view is blocked",()=>{
  let core:NativeTVCore;
  const original=NativeTVCore.prototype.frame;
  const hook=vi.spyOn(NativeTVCore.prototype,"frame").mockImplementation(function(this:NativeTVCore){
    core=this;
    return original.call(this);
  });
  function obstruct([x,y,z]:TVVector) {
    expect(core.world.setBlock(Math.floor(x),Math.floor(y),Math.floor(z),BlockType.Stone)).toBe(true);
  }
  // Sample independently of the driver's collision code, including the cut destination.
  function check(a:TVVector,b:TVVector) {
    for(let i=0;i<=1000;i++) {
      const [x,y,z]=a.map((v,j)=>Math.floor(v+(b[j]!-v)*i/1000)) as TVVector;
      if(core.world.getBlock(x,y,z)!==BlockType.Air) throw Error("Solid at "+[x,y,z]);
    }
  }
  try {
    for(let i=0;i<30;i++) {
      const frame=call("start",String(i<21?i:i-21),"meadow",i<21?"cabin":"tower","builder",String(i));
      const initial=eye(frame);
      const pose=call("reveal");
      check(pose.start??initial,pose.end);
      if([20,28,29].includes(i)) expect(pose.end[2]-initial[2]).toBeGreaterThan(12);
      if(i!==0) continue;
      obstruct(initial);
      const step=call("step","0.05");
      expect(step.cut).toBe(true);
      const lifted=eye(step);
      expect(lifted[1]).toBeGreaterThan(initial[1]);
      const direct=call("reveal");
      obstruct(lifted.map((v,k)=>v+(direct.end[k]-v)*.45) as TVVector);
      const detour=call("reveal");
      check(detour.start??lifted,detour.end);
      obstruct(detour.end);
      const alternate=call("reveal");
      expect(alternate.end).not.toEqual(detour.end);
      check(alternate.start??lifted,alternate.end);
    }
  } finally { hook.mockRestore(); }
},180000);

type Fragment = {
  id:number; p:TVVector; v:TVVector; age:number; life:number;
  size:TVVector; tile:number; angle:number; spin:number;
};

test("use the live block for wind-up, contact, textured fragments, gravity and expiry",()=>{
  let world!:NativeTVCore["world"];
  const original=NativeTVCore.prototype.frame;
  const hook=vi.spyOn(NativeTVCore.prototype,"frame").mockImplementation(function(this:NativeTVCore) {
    world=this.world;
    return original.call(this);
  });
  try {
    for(const [id,tool,count] of [
      [BlockType.Log,"axe",9], [BlockType.Sand,"shovel",18], [BlockType.Stone,"pickaxe",10],
      [BlockType.HayBale,"hoe",15], [BlockType.Wool,"shears",10], [BlockType.Glass,"pickaxe",12]
    ] as const) {
      // This seed queues removal of a two-cell cactus. Replace both
      // cells after planning so stale tool or texture selection will fail.
      let prior=call("start","22","desert","cabin","builder");
      world.setBlock(-44,50,96,id);
      world.setBlock(-44,49,96,id);
      const seen=new Set<number>();
      let active=new Map<number,Fragment>();
      let found=false, falling=false, overlapping=false, compacted=false, settled=false;
      // Give both waves a fixed floor even when lateral chips leave the lot.
      for(let x=-48;x<=-40;x++) for(let z=92;z<=100;z++) world.setBlock(x,48,z,BlockType.Stone);
      for(let tick=0;tick<160;tick++) {
        const next=call("step","0.05");
        if (!found && next.events.some((e:{kind:string})=>e.kind==="break")) {
          expect(prior.kit.tool,BLOCKS[id].name).toBe(tool);
          expect(next.kit.tool).toBe(tool);
          expect(prior.kit.selected).toBe(0);
          expect(next.fragments).toHaveLength(count);
          const {top,side}=BLOCKS[id].textures;
          expect(next.fragments[0].tile).toBe(top);
          expect(next.fragments[1].tile).toBe(side);
          found=true;
        }
        const chips:Fragment[]=next.fragments;
        const survivors=new Map(chips.map(f=>[f.id,f]));
        expect(survivors.size).toBe(chips.length);
        if(chips.length>count) overlapping=true;
        if(chips.length && chips.length<active.size) compacted=true;
        if(chips.some(f=>f.age===0)) {
          const still=call("step","0");
          expect(still.fragments).toEqual(chips);
        }
        for (const f of chips) {
          const old=active.get(f.id);
          if (!old) {
            expect(seen.has(f.id)).toBe(false);
            expect(f.age).toBe(0);
            seen.add(f.id);
            continue;
          }
          // Each chip keeps its identity, material and trajectory even when
          // its neighbours expire, or when a second burst overlaps the first.
          expect(f.age-old.age).toBeCloseTo(.05,8);
          expect(f.tile).toBe(old.tile);
          expect(f.size).toEqual(old.size);
          expect(f.life).toBe(old.life);
          expect(Math.abs(f.angle-old.angle)).toBeLessThanOrEqual(Math.abs(old.spin)*.05+1e-7);
          expect(f.p[1]-f.size[1]/2).toBeGreaterThanOrEqual(49);
          if(f.p[1]<old.p[1]) falling=true;
          if(f.v[1]===0 && old.v[1]===0 && f.p[1]<50) {
            expect(f.p[1]).toBeCloseTo(old.p[1],7);
            expect(f.p[1]-f.size[1]/2).toBeCloseTo(49,4);
            settled=true;
          }
        }
        active=survivors;
        prior=next;
      }
      expect(found && falling && overlapping && compacted).toBe(true);
      if(id===BlockType.Log) expect(settled).toBe(true);
      expect(seen.size).toBe(count*2);
      expect(prior.fragments).toHaveLength(0);
    }
  } finally { hook.mockRestore(); }
},90000);
