import { expect, test, vi } from "vitest";
import { BLOCKS, player } from "@/config";
import { obstruction, station, travel } from "./footing";
import { BlockType as B } from "@/types/game";
import { design } from "./architecture";
import { NativeTVCore } from "./core";
import type { TVFrame, TVVector } from "./protocol";
import "./entry";

type Shot = Pick<TVFrame, "position" | "yaw" | "pitch"> & {
  blocksPlaced: number; touring?: boolean; overview: TVVector; site: { index: number };
};
const api = (globalThis as unknown as {WebslingTV: Record<string,(...args:string[])=>string>}).WebslingTV;
function call(method: string, ...args: (string | number)[]): Shot {
  const response = JSON.parse(api[method]!(...args.map(String)));
  if (!response.ok) throw Error(response.error);
  return response.value;
}

// Read the actual world under the feet. A valid eye alone can still leave the
// player floating, standing in a wall or looking down from outside arm's reach.
function checkContact(world: NativeTVCore["world"], feet: TVVector, edits: TVVector[], time: number) {
  const [x,y,z] = feet;
  const floor = Math.round(y);
  const at = (level: number) => world.getBlock(Math.floor(x), level, Math.floor(z));
  const support = at(floor-1);
  if (Math.abs(y-floor) > 0.03 || !BLOCKS[support].solid)
    throw Error(`Unsupported placement at ${time}s, feet ${feet}`);
  if (BLOCKS[at(floor)].solid || BLOCKS[at(floor+1)].solid)
    throw Error(`Obstructed player at ${time}s, feet ${feet}`);
  // One swing can install a whole panel. At least one newly installed cell
  // must be within five blocks of the eye, measured to the cell centre.
  const reach = Math.min(...edits.map(([i,j,k]) => Math.hypot(i+.5-x, j+.5-(y+1.6), k+.5-z)));
  if (!(reach <= 5.01)) throw Error(`Reach ${reach} at ${time}s, feet ${feet}, edits ${edits}`);
  return support;
}

const runs = [
  { label: "timed cabin", seed: 22, activity: "cabin", duration: 300, windows: [[0,300]] },
  { label: "compact tower", seed: 13, activity: "tower", duration: 120, windows: [[0,120]] },
  { label: "untimed cabin", seed: 22, activity: "cabin", duration: 0, windows: [[0,80]] },
  // Sample the foundation, middle and upper levels without rendering a full twenty minutes.
  { label: "harbour panels", seed: 1, activity: "tower", duration: 1200, windows: [[0,20],[580,600],[1050,1070]] },
] as const;

test.each(runs)("$label places from solid footing within reach", ({seed, activity, duration, windows}) => {
  let world!: NativeTVCore["world"];
  const hook = vi.spyOn(NativeTVCore.prototype, "frame").mockImplementation(function(this: NativeTVCore) {
    world = this.world;
    return {version:1, chunks:[], events:[], removedChunks:[]} as unknown as TVFrame;
  });
  let unsubscribe: (()=>void) | undefined;
  try {
    const initial = call("start", seed, "meadow", activity, "builder", ...(duration ? ["", duration] : []));
    // The overview anchor sits one block above the blueprint origin. Only
    // count authored cells so a nearby support cannot satisfy the reach check.
    const [x,y,z] = initial.overview;
    const plan = new Map<string,number>();
    for (const {p:[i,j,k],t} of design(initial.site.index, seed).edits)
      plan.set([x+i,y-1+j,z+k].join(","), t);
    let edits: TVVector[] = [];
    unsubscribe = world.onChange((i,j,k,t) => {
      if (plan.get([i,j,k].join(",")) === t) edits.push([i,j,k]);
    });

    type Contact = { shot: Shot; time: number; edits: TVVector[]; support: number };
    let low: Contact | undefined, high: Contact | undefined;
    let contacts = 0, widest = 0;
    for (const [begin,end] of windows) {
      edits = [];
      let previous = begin ? call("step", 0, duration-begin) : initial;
      // Sample inside the contact dwell. Between contacts the player can jump.
      for (let tick=begin*50+1; tick<=end*50; tick++) {
        const time = tick/50;
        edits = [];
        const shot = duration ? call("step", .02, duration-time) : call("step", .02);
        if (shot.touring) {
          expect(duration).toBeGreaterThan(0);
          expect(time).toBeGreaterThanOrEqual(duration-8);
          break;
        }
        if (shot.blocksPlaced > previous.blocksPlaced) {
          const support = checkContact(world, shot.position, edits, time);
          const contact = {shot, time, edits, support};
          if (!low || shot.position[1] < low.shot.position[1]) low = contact;
          if (!high || shot.position[1] > high.shot.position[1]) high = contact;
          widest = Math.max(widest, edits.length);
          contacts++;
        }
        previous = shot;
      }
    }
    expect(contacts).toBeGreaterThan(20);
    if (windows.length > 1) expect(widest).toBeGreaterThan(1);
    if (duration && activity === "tower") {
      if (!high || !low) throw Error("No tower contacts");
      expect(high.shot.position[1] - low.shot.position[1]).toBeGreaterThan(2);
      // A paused rewind must restore the physical support as well as the pose.
      unsubscribe();
      unsubscribe = undefined;
      for (const contact of [high, low, high]) {
        const shot = call("step", 0, duration-contact.time);
        expect(shot.blocksPlaced).toBe(contact.shot.blocksPlaced);
        expect(shot.position).toEqual(contact.shot.position);
        expect([shot.yaw, shot.pitch]).toEqual([contact.shot.yaw, contact.shot.pitch]);
        expect(checkContact(world, shot.position, contact.edits, contact.time)).toBe(contact.support);
      }
    }
  } finally {
    unsubscribe?.();
    hook.mockRestore();
  }
}, 30000);

test("a step clears the ledge, peaks at jump height and reverses on descent", () => {
  const floor: TVVector = [.5,0,.5], step: TVVector = [1.5,1,.5];
  let apex = 0;
  for (let tick=0;tick<=100;tick++) {
    const time = tick/100;
    const [x,y] = travel(floor,step,time);
    const [backX,backY] = travel(step,floor,1-time);
    expect(backX).toBeCloseTo(x,10);
    expect(backY).toBeCloseTo(y,10);
    if (x+player.capsule.radius >= 1) expect(y).toBeGreaterThanOrEqual(1);
    apex = Math.max(apex,y);
  }
  expect(apex).toBeCloseTo(1.25,3);
  expect(travel(floor,step,1)).toEqual(step);
  expect(travel(floor,[3.5,0,.5],.5)).toEqual([2,0,.5]);
});

test("snow, tree crowns and cacti over terrain cuts leave a playable route", () => {
  const hook = vi.spyOn(NativeTVCore.prototype, "frame").mockImplementation(() =>
    ({version:1, chunks:[], events:[], removedChunks:[]} as unknown as TVFrame));
  try {
    for (const [seed,biome,activity,duration] of [
      [9530251,"snowfield","cabin",420], [42886084,"snowfield","tower",300],
      [95302393,"snowfield","explore",300], [33355846,"snowfield","barter",1800],
      [82595409,"desert","explore",900], [211253622,"desert","barter",180],
    ] as const) {
      const first = call("start", seed, biome, activity, "builder", "", duration);
      const progress = call("step", 0, duration-20);
      expect(progress.blocksPlaced).toBeGreaterThan(0);
      expect(call("step", 0, duration).position).toEqual(first.position);
    }
  } finally { hook.mockRestore(); }
}, 30000);

test("high work needs a supported post and a clear sight line", () => {
  const ground = (_x:number,y:number,_z:number) => y<=0 ? B.Stone : B.Air;
  const target:TVVector = [.5,12.5,.5];
  const edits: {p:TVVector}[] = [{p:[0,12,0]}];
  const high = station(ground,edits,target);
  const [x,y,z] = high.feet;
  expect(high.platform?.length).toBe(y-1);
  expect(high.platform?.[0]).toEqual([Math.floor(x),y-1,Math.floor(z)]);
  expect(high.platform?.at(-1)?.[1]).toBe(1);
  const wall = (i:number,j:number,k:number) => k===1 && j<15 ? B.Stone : ground(i,j,k);
  expect(obstruction([x,y+1.6,z],target,wall)).toBeDefined();
  const alternate = station(wall,edits,target,high);
  const [a,b,c] = alternate.feet;
  expect(alternate.linked).toBe(false);
  expect(obstruction([a,b+1.6,c],target,wall)).toBeUndefined();
});
