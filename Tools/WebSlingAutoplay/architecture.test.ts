import { expect, test } from "vitest";
import { BlockType as B } from "@/types/game";
import { BLOCKS } from "@/config/blocks";
import { design, monuments, residences } from "./architecture";

test("the thirty reproducible plans fit the streamed world and use real block materials", () => {
  expect(residences).toHaveLength(21);
  expect(monuments).toHaveLength(9);
  const signatures = new Set<string>();
  for (let i=0; i<30; i++) {
    const {edits} = design(i);
    const signature = JSON.stringify(edits);
    expect(JSON.stringify(design(i).edits)).toBe(signature);
    signatures.add(signature);
    expect(new Set(edits.map(e=>e.p.join(","))).size).toBe(edits.length);
    const size=[0,1,2].map(axis=>{
      const values=edits.map(e=>e.p[axis]!);
      return Math.max(...values)-Math.min(...values)+1;
    });
    if (i===29) expect(size).toEqual([75,45,51]);
    expect(edits.every(({p:[x,y,z],t})=>[x,y,z].every(Number.isInteger) &&
      Math.abs(x)<=(i===29 ? 37 : 14) && Math.abs(z)<=(i===29 ? 25 : 14) &&
      y>=-1 && y<=(i===29 ? 43 : 24) && t!==B.Air && !!BLOCKS[t])).toBe(true);
    expect(edits.every((e,j)=>j===0 || edits[j-1]!.p[1]<=e.p[1])).toBe(true);
  }
  expect(signatures.size).toBe(30);
});

test("every residence retains the amenities from earlier tiers", () => {
  for (let i=0;i<residences.length;i++) {
    const {name, edits} = design(i);
    const at = (x:number,y:number,z:number) => edits.find(e=>e.p[0]===x && e.p[1]===y && e.p[2]===z)?.t;
    const count = (t:B)=>edits.filter(e=>e.t===t).length;
    const w=i>=10 ? 7 : 5+i%2, d=i>=10 ? 5 : 4;
    expect(at(0,0,0),name).toBe(B.Planks);
    for (const y of [1,2]) {
      expect(at(0,y,d),name).toBe(B.Door);
      expect(at(-2,y,-1),name).toBe(B.Door);
      if (i>=10) expect(at(2,y,-1),name).toBe(B.Door);
    }
    expect(count(B.Glass),name).toBeGreaterThan(6);
    expect(count(B.Bed),name).toBe(i>=10 ? 4 : 2);
    expect(at(2-w,1,1),name).toBe(B.StrippedLog);
    expect(at(2-w,1,0),name).toBe(B.Slab);
    if (i>=5) {
      for (const t of [B.Smoker,B.Furnace,B.Cauldron,B.CraftingTable]) expect(count(t),name).toBe(1);
      expect(at(0,4,0),name).toBeDefined();
      expect(edits.some(e=>e.p[1]>7 && e.p[0]===0),name).toBe(true);
    }
    if (i>=15) expect(count(B.Water),name).toBeGreaterThanOrEqual(12);
    if (i>=18) {
      expect(count(B.Leaves),name).toBeGreaterThan(60);
      expect(count(B.Flower),name).toBeGreaterThan(15);
      expect(at(0,2,13),name).toBeUndefined();
      for (const x of [-11,11]) expect(at(x,3,0),name).toBeDefined();
    }
  }
});
