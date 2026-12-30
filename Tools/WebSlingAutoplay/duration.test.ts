import { test, expect, vi } from "vitest";
import { NativeTVCore } from "./core";
import { BlockType as B } from "@/types/game";
import { design } from "./architecture";
import { lotAt } from "./itinerary";
import "./entry";

const api = (globalThis as unknown as {WebslingTV: Record<string,(...args:string[])=>string>}).WebslingTV;
function call(method:string,...args:(string|number)[]) {
  const result=JSON.parse(api[method]!(...args.map(String)));
  if (!result.ok) throw Error(result.error);
  return result.value;
}

// Exercise the real world, planner, camera and kit. Skip meshing thousands
// of intermediate frames. verify.mjs checks real bundled seek meshes.
function withoutMeshes(test:()=>void) {
  const frame=vi.spyOn(NativeTVCore.prototype,"frame").mockImplementation(()=>({
    version:1,chunks:[],events:[],removedChunks:[]
  } as unknown as ReturnType<NativeTVCore["frame"]>));
  try { test(); } finally { frame.mockRestore(); }
}

function state({blocksPlaced,site,position,yaw,pitch,completed,touring,kit}:any) {
  return {blocksPlaced,site,position,yaw,pitch,completed,touring,kit};
}

test("all duration tiers finish just before zero and tour until the boundary",()=>withoutMeshes(()=>{
  for(const activity of ["cabin","tower"]) {
    let previous=0;
    for(const duration of [30,60,120,180,240,300,420,600,900,1200,1800]) {
      const seed=duration===1200 ? 1 : 22;
      const start=call("start",seed,"desert",activity,"builder","",duration);
      const index=start.site.index;
      const plan=design(index,seed);
      const span=duration===1800 ? 900 : duration;
      if (duration<=240) expect(plan.edits.length).toBeGreaterThan(previous);
      previous=plan.edits.length;
      let finishedAt=0, last=start;
      for(let i=1;i<=span*20;i++) {
        const now=i/20;
        const frame=call("step",.05,duration-now);
        if (now===span && duration>span) {
          expect(frame.site.index).not.toBe(index);
          expect(frame.blocksPlaced).toBe(0);
          break;
        }
        if (frame.touring && !finishedAt) finishedAt=now;
        if (frame.site.index!==index || frame.blocksPlaced<last.blocksPlaced || frame.nextDesign!==undefined)
          throw Error("Unexpected site change");
        const kit=frame.kit;
        if (!(kit.swing>=0 && kit.swing<=1 && kit.actionProgress>=0 && kit.actionProgress<=1 &&
          kit.selected>=0 && kit.selected<kit.slots.length)) throw Error("Invalid native kit at "+now);
        last=frame;
      }
      const edits=plan.edits.filter(({p,t})=>index!==29 || (p[1]>=0 && !(p[1]===0 && t===B.Water)));
      expect(last.blocksPlaced,plan.name).toBe(edits.length);
      expect(finishedAt).toBeCloseTo(span-Math.min(8,span*.08),1);
    }
  }
}),180000);

test("minute seeks match continuous playback including the camera, hand and reserve",()=>withoutMeshes(()=>{
  for (const [seed,activity,duration] of [[22,"cabin",300],[1,"tower",1200],[23,"barter",180],[172,"explore",100]] as const) {
    const start=call("start",seed,"meadow",activity,"builder","",duration);
    const first=duration>200 ? duration/2 : 20;
    let before=start, after=start, trade, meal;
    // Simulate irregular frame delivery, including dropped frames.
    for (let tick=1;tick<=(first+60)*20;tick++) {
      if(tick%9===1) continue;
      after=call("step",.05,duration-tick/20);
      if (tick===first*20) before=after;
      if (after.kit.incoming && !trade) trade=[duration-tick/20,after];
      if (after.kit.snack && !meal) meal=[duration-tick/20,after];
    }
    expect(after.blocksPlaced).toBeGreaterThan(before.blocksPlaced);
    expect(state(call("step",0,duration-first))).toEqual(state(before));
    expect(state(call("step",.05,duration-first-60))).toEqual(state(after));
    expect(state(call("step",0,duration-first-60))).toEqual(state(after));
    if (activity==="cabin") expect(trade && meal).toBeDefined();
    for (const beat of [trade,meal]) if (beat) expect(state(call("step",0,beat[0]))).toEqual(state(beat[1]));
    expect(state(call("step",0,duration))).toEqual(state(start));
    expect(state(call("start",seed,"meadow",activity,"builder","",duration,duration-first))).toEqual(state(before));
  }
}),90000);

test("the same seed visits every eligible full-size design before cycling",()=>{
  for (const activity of ["tower","cabin"] as const) {
    const count=activity==="tower" ? 9 : 21;
    for (let seed=0; seed<64; seed++) {
      const duration=(count+1)*1200;
      const sites=Array.from({length:count+1},(_,i)=>lotAt(seed,activity,duration,duration-i*1200));
      expect(new Set(sites.slice(0,count).map(s=>s.index)).size).toBe(count);
      expect(sites[count]!.index).not.toBe(sites[count-1]!.index);
      expect(sites[count]!.seed).not.toBe(sites[0]!.seed);
      expect(lotAt(seed,activity,duration,0)).toEqual(sites[count]);
    }
    for(const duration of [300,420,600,900,1200]) {
      const first=new Set(Array.from({length:64},(_,id)=>lotAt(id,activity,duration,duration).index));
      expect(first.size).toBeGreaterThanOrEqual(duration>=900 ? 5 : 2);
    }
  }
});

test("skipping over lots, rewinding a tour and overshooting the start stay reversible",()=>withoutMeshes(()=>{
  for (const activity of ["cabin","tower"]) {
    const seed=0xfffffff0;
    const start=call("start",seed,"surprise",activity,"builder","",3600);
    const tour=call("step",.05,2405);
    expect(tour.touring).toBe(true);
    const second=call("step",.05,2345);
    const last=call("step",.05,0);
    expect(new Set([start,second,last].map(frame=>frame.site.index)).size).toBe(3);
    expect(second.blocksPlaced).toBeGreaterThan(0);
    expect(second.lotSeed).toBe(15);
    expect(last.touring).toBe(true);
    expect(last.biome).toBe(start.biome);
    expect(state(call("step",0,2405))).toEqual(state(tour));
    expect(call("step",0,2465).touring).toBeUndefined();
    const extra=call("step",0,3645);
    expect(extra.site.index).not.toBe(start.site.index);
    expect(extra.blocksPlaced).toBeGreaterThan(0);
    expect(state(call("step",0,3600))).toEqual(state(start));
    expect(state(call("start",seed,"surprise",activity,"builder","",3600,2345))).toEqual(state(second));
  }
}),30000);

test("the last route still has work to do after the first nine stops",()=>withoutMeshes(()=>{
  for(const activity of ["explore","barter"]) {
    call("start",172,"meadow",activity,"builder","",300);
    const next=call("step",.05,50);
    expect(next.lotSeed).not.toBe(172);
    expect(next.completed).toBeLessThan(9);
    expect(call("step",.05,15).blocksPlaced).toBeGreaterThan(next.blocksPlaced);
    expect(call("step",.05,0).completed).toBe(9);
  }
}),30000);

test("date-based routes take a short tour and request a new landscape",()=>withoutMeshes(()=>{
  for (const activity of ["barter","explore"]) {
    let frame=call("start",172,"meadow",activity,"builder");
    let touring=0;
    for(let tick=0;tick<6000 && frame.nextDesign===undefined;tick++) {
      frame=call("step",.075);
      // The initial cut includes recovery from the last swing. Count
      // the moving part of the orbit from its first change of heading.
      if (frame.touring && frame.yaw>.42) touring++;
    }
    expect(frame.completed).toBe(9);
    expect(frame.nextDesign).toBeDefined();
    expect(Math.abs(touring*.075-18)).toBeLessThan(.15);
    const next=call("start",203,frame.biome,frame.activity,"builder",frame.nextDesign);
    expect(next.completed).toBe(0);
    expect(next.lotSeed).toBe(203);
  }
}),30000);
