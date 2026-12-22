import { test, expect, vi } from "vitest";
import { NativeTVCore } from "./core";
import { BlockType as B } from "@/types/game";
import { design } from "./architecture";
import "./entry";

const api = (globalThis as unknown as {WebslingTV: Record<string,(...args:string[])=>string>}).WebslingTV;
function call(method:string,...args:string[]) {
  const result=JSON.parse(api[method]!(...args));
  if (!result.ok) throw Error(result.error);
  return result.value;
}

test("duration plans finish just before zero and hold the final site",()=>{
  for(const activity of ["cabin","tower"]) {
    let previous=0;
    for(const duration of [30,60,120,180,240,300,420,600,900,1800]) {
      const seed=22;
      const start=call("start",String(seed),"desert",activity,"builder","",String(duration));
      const index=start.site.index;
      const plan=design(index,seed);
      const span=duration===1800 ? 900 : duration;
      if (duration<=240) expect(plan.edits.length).toBeGreaterThan(previous);
      previous=plan.edits.length;
      // Exercise real edits, selection, collision, swaps and meals. Skip
      // rebuilding render meshes for hundreds of thousands of clock ticks.
      const frame=vi.spyOn(NativeTVCore.prototype,"frame").mockReturnValue({...start,chunks:[],events:[]});
      const step=vi.spyOn(NativeTVCore.prototype,"step").mockImplementation(()=>undefined);
      try {
        let finishedAt=0, last=start;
        for(let i=1;i<=span*20;i++) {
          const now=i/20;
          last=call("step","0.05",String(duration-now));
          if (last.touring && !finishedAt) finishedAt=now;
          if (now<span && last.nextDesign!==undefined) throw Error("early rollover");
        }
        console.log(activity, duration, plan.name, last.blocksPlaced, finishedAt);
        // The harbour bed and unbroken water are already present at start.
        const edits=plan.edits.filter(({p,t})=>index!==29 || (p[1]>=0 && !(p[1]===0 && t===B.Water)));
        expect(last.blocksPlaced).toBe(edits.length);
        expect(finishedAt).toBeCloseTo(span-Math.min(8,span*.08),0);
        expect(last.nextDesign!==undefined).toBe(duration>span);
      } finally { frame.mockRestore(); step.mockRestore(); }
    }
  }
},180000);

test("pausing and changing the deadline keep the original lot and finish on the revised clock",()=>{
  const start=call("start","17","meadow","cabin","builder","","120");
  const frame=vi.spyOn(NativeTVCore.prototype,"frame").mockReturnValue({...start,chunks:[],events:[]});
  const step=vi.spyOn(NativeTVCore.prototype,"step").mockImplementation(()=>undefined);
  try {
    let previous=start, finish=0;
    for (let tick=1;tick<=1200;tick++) {
      // Shorten by one minute at 15 seconds, with a mix of slow and normal frames.
      const time=tick/20;
      if (tick===300) {
        const paused=call("step","0",String(120-time));
        expect(paused.blocksPlaced).toBe(previous.blocksPlaced);
      }
      if (tick%7===1) continue;
      const current=call("step","0.05",String((tick<300 ? 120 : 60)-time));
      if(current.site.index!==start.site.index || current.blocksPlaced<previous.blocksPlaced)
        throw Error("Lost work on time adjustment");
      if(current.touring && !finish) finish=time;
      previous=current;
    }
    expect(previous.blocksPlaced).toBe(design(start.site.index,17).edits.length);
    expect(finish).toBeCloseTo(52,0);
  } finally { frame.mockRestore(); step.mockRestore(); }
});

// The native controller carries the offered design to a fresh world and
// increments the seed by 31. Keep its real selection, pacing and voxel edits.
function playLot(seed:number, activity:string, seconds:number, requested:string, clock:(t:number)=>number) {
  const start=call("start",String(seed),"meadow",activity,"builder",requested,String(seconds));
  const frame=vi.spyOn(NativeTVCore.prototype,"frame").mockReturnValue({...start,chunks:[],events:[]});
  const step=vi.spyOn(NativeTVCore.prototype,"step").mockImplementation(()=>undefined);
  try {
    let last=start, finishedAt=-1;
    for(let tick=1;tick<=(seconds+60)*5;tick++) {
      const time=tick/5, remaining=Math.max(0,clock(time));
      last=call("step","0.05",String(remaining));
      if(last.touring && finishedAt<0) finishedAt=time;
      if(last.nextDesign!==undefined || !remaining) {
        expect(last.touring).toBe(true);
        expect(time-finishedAt).toBeGreaterThan(0);
        return {index:last.site.index as number,next:last.nextDesign as number|undefined,remaining};
      }
    }
    throw Error("No completed site");
  } finally { frame.mockRestore(); step.mockRestore(); }
}

test("a full itinerary uses distinct finished projects and returns to the first design on restart",()=>{
  for(const activity of ["cabin","tower"]) {
    const startSeed=activity==="cabin" ? 22 : 9;
    let seed=startSeed, seconds=3600, requested="";
    const sites=new Set<number>();
    for(let lot=0;lot<3;lot++) {
      const result=playLot(seed,activity,seconds,requested,t=>seconds-t);
      if(requested) expect(result.index).toBe(Number(requested));
      expect(sites.has(result.index)).toBe(false);
      sites.add(result.index);
      expect(result.remaining).toBe(seconds-1200);
      if(lot<2) {
        expect(result.next).toBeDefined();
        requested=String(result.next);
      } else expect(result.next).toBeUndefined();
      seed+=31;
      seconds=result.remaining;
    }
    const restart=call("start",String(startSeed),"meadow",activity,"builder","","3600");
    expect(restart.site.index).toBe([...sites][0]);
  }
},120000);

test("a cut during a finished tour cannot start a second project in the last seconds",()=>{
  const result=playLot(18,"cabin",1260,"",t=>1260-t-(t>=626 ? 620 : 0));
  expect(result.remaining).toBe(0);
  expect(result.next).toBeUndefined();
},30000);

test("a shorter clock finishes the active project before considering spare time",()=>{
  const result=playLot(22,"cabin",1800,"",t=>1800-t-(t>=30 ? 1500 : 0));
  expect(result.remaining).toBe(0);
  expect(result.next).toBeUndefined();
},30000);

test("an added minute pays for a different complete companion project",()=>{
  const first=playLot(11,"cabin",30,"",t=>30-t+(t>=16 ? 60 : 0));
  expect(first.remaining).toBeCloseTo(60,0);
  expect(first.next).toBeDefined();
  const second=playLot(42,"cabin",first.remaining,String(first.next),t=>first.remaining-t);
  expect(second.index).toBe(first.next);
  expect(second.index).not.toBe(first.index);
  expect(second.remaining).toBe(0);
  expect(second.next).toBeUndefined();
},30000);
