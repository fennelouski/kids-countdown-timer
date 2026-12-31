// Verify the shipped JS, not a source mock. JavaScriptCore is tested separately in tvOS.
import fs from "node:fs";
import vm from "node:vm";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
const c = vm.createContext({ TextEncoder, TextDecoder, crypto: webcrypto, btoa, atob,
  setTimeout, clearTimeout, performance, console });
vm.runInContext(fs.readFileSync(new URL("../../Resources/native-tv/websling-tv.js", import.meta.url), "utf8"), c);
assert.deepEqual(Object.keys(c.WebslingTV).sort(), ["dismantle", "reveal", "start", "step"]);
function call(operation, ...args) {
  const result = JSON.parse(c.WebslingTV[operation](...args.map(String)));
  assert.equal(result.ok, true, result.error);
  return result.value;
}
for (const [seed, biome, activity] of [[172, "meadow", "explore"], [15, "snowfield", "cabin"], [22, "desert", "tower"], [172, "meadow", "barter"]]) {
  const start = call("start", seed, biome, activity);
  const pose = call("reveal");
  assert([...pose.end, pose.pitch, pose.yaw].every(Number.isFinite));
  if (activity === "explore") {
    assert(Math.abs(pose.end[2]-start.overview[2]-19*.42)<1e-5);
    assert.equal(pose.pitch,-.71);
  }
  assert.equal(start.biome, biome);
  assert(start.wildlife.some(route => route[5] === 2));
  for (const route of start.wildlife) {
    assert.equal(route.length,6);
    assert(route.every(Number.isFinite) && [0,1,2].includes(route[5]));
    assert(Math.hypot(route[0]-route[3],route[2]-route[4])>=3);
  }
  assert.equal(start.activity, activity);
  assert(start.chunks.some(chunk => chunk.opaque.positions.length > 100));
  let frame = start;
  for (let i = 0; i < 128; i++) {
    const next = call("step", 0.075);
    assert.deepEqual(next.overview, start.overview);
    assert(next.blocksPlaced >= frame.blocksPlaced);
    assert(Math.abs(next.yaw - frame.yaw) < 0.1);
    if (i === 12) assert(next.blocksPlaced > 0, "no visible progress in first second");
    frame = next;
  }
  assert(frame.completed >= 2, activity + ": multiple sites should be complete");
  assert(frame.position.every(Number.isFinite));
  if (activity === "explore") assert(Math.hypot(frame.position[0] - start.position[0], frame.position[2] - start.position[2]) > 0.5);
  else assert(frame.blocksPlaced >= 5, JSON.stringify({ biome, activity, blocks: frame.blocksPlaced }));
  assert.equal(frame.remotes.length, 0);
  console.log(biome, activity, "native chunks", start.chunks.length, "pose", frame.position, "voxels placed", frame.blocksPlaced);
}
const first = call("start", 278, "surprise", "surprise");
const second = call("start", 278, "surprise", "surprise");
assert.deepEqual([first.biome, first.activity, first.position], [second.biome, second.activity, second.position]);
assert.equal(JSON.parse(c.WebslingTV.step("1")).ok, false);
console.log("Deterministic surprise choices, local voxel edits, and bounded engine steps verified.");

for (const activity of ["cabin", "tower", "barter", "explore"]) {
  let frame = call("start", 172, "meadow", activity, "builder");
  let last = 0, mined = 0, walked = false;
  for (let tick = 1; tick <= 200; tick++) {
    const next = call("step", 0.05);
    assert(next.position.every(Number.isFinite) && Number.isFinite(next.pitch));
    const {slots, selected, health, food, swing, stride} = next.kit;
    assert(stride >= -1 && stride <= 1);
    if (Math.abs(stride) > .05) walked = true;
    assert(slots.length <= 9 && selected >= 0 && selected < slots.length);
    assert.equal(slots[0], null);
    assert(health === 10 && food > 0 && food <= 10 && swing >= 0 && swing <= 1);
    if (next.blocksPlaced !== frame.blocksPlaced) {
      assert(slots[selected] && swing > 0.75);
      assert.equal(frame.kit.slots[frame.kit.selected].id, slots[selected].id);
      assert.equal(next.blocksPlaced, frame.blocksPlaced + 1);
    }
    const broke = next.events.some(event => event.kind === "break");
    if (broke) {
      assert.equal(selected, 0);
      assert.equal(frame.kit.selected, 0);
      assert.equal(next.blocksPlaced, frame.blocksPlaced);
      assert(swing > 0.75);
      mined++;
    }
    if (broke || next.blocksPlaced !== frame.blocksPlaced) {
      // A 1.7x builder alternates eight and nine 50 ms ticks per edit.
      // Barter and exploration can also remove blocks without incrementing the count.
      assert(tick - last >= 8);
      // A late obstruction can add up to four wind-up ticks for the tool.
      if (activity === "cabin" || activity === "tower") assert(tick - last <= (broke ? 13 : 9));
      last = tick;
    }
    frame = next;
  }
  assert(walked, "Walking should move the held item");
  assert(frame.blocksPlaced > 0 && frame.blocksPlaced <= 24);
  if (activity === "cabin" || activity === "tower") assert.equal(frame.blocksPlaced + mined, 24);
  console.log("Builder", activity, frame.blocksPlaced, "placements in ten seconds");
}

// A two-block cactus between the builder and the cabin foundation.
// Mine it top-down, then resume the interrupted row with the same floor beams.
let desert = call("start", 22, "desert", "cabin", "builder");
assert(desert.chunks.some(chunk => chunk.opaque.layers.includes(154)));
const cleared = [];
for (let tick = 1; tick <= 126; tick++) {
  const next = call("step", 0.05);
  for (const event of next.events) {
    if (event.kind !== "break") continue;
    assert.equal(desert.kit.selected, 0);
    assert.equal(desert.kit.tool,"shears");
    assert.equal(next.kit.tool,"shears");
    assert.equal(next.kit.selected, 0);
    assert.equal(next.blocksPlaced, 12);
    assert(next.chunks.length > 0);
    assert.equal(next.fragments.filter(f=>f.age===0).length,13);
    assert(next.fragments.every(f=>f.tile>=0 && f.life>0 && f.size[2]<f.size[0]));
    cleared.push(event.point);
  }
  if (desert.fragments.length && !next.events.some(e=>e.kind==="break")) {
    assert(next.fragments.every(f=>f.age>0 && f.age<f.life));
  }
  desert = next;
}
assert.deepEqual(cleared, [[-44,50,96], [-44,49,96]]);
assert.equal(desert.blocksPlaced, 13);
assert.equal(desert.kit.slots[desert.kit.selected].side, 128);
console.log("Desert cabin: cactus mined top-down with shears, floor beams resumed.");

const finish = call("dismantle");
const cells = finish.pieces.flatMap(p=>p.positions);
assert.equal(finish.retained,desert.blocksPlaced);
assert(finish.intact && cells.length);
assert(finish.pieces.every(p=>![1,2,3,4].includes(p.id)));
assert.equal(new Set(cells.map(cell=>cell.join(","))).size,cells.length);
assert(finish.chunks.length > 0);
assert(finish.pieces.every(p=>p.opaque.indices.length || p.transparent.indices.length));
assert.equal(call("dismantle").pieces.length,0);
console.log("Finished cabin keeps the build and ground, detaching only decorations.");

let view = call("start",20,"meadow","cabin","builder",20);
let meals=0, swaps=0, expectedReserve;
for (let i=0; i<4500 && !(meals && swaps>=2); i++) {
  const next=call("step",.075);
  const kit=next.kit, prior=view.kit;
  assert.equal(typeof next.cut,"boolean");
  assert(next.fragments.length<=72);
  const stacks = [...kit.slots,...kit.reserve].filter(Boolean);
  assert(stacks.every(b=>Number.isInteger(b.count) && b.count>=0 && b.count<=64));
  assert.equal(new Set(stacks.map(b=>b.id)).size,stacks.length);
  if (kit.incoming || kit.snack) {
    if (expectedReserve) assert.deepEqual(kit.reserve.map(b=>b.id),expectedReserve);
    assert.equal(next.blocksPlaced, view.blocksPlaced);
    assert.equal(kit.swing,0);
    if (kit.incoming) {
      assert(kit.reserve.some(b=>b.id===kit.incoming.id));
      assert(!kit.slots.some(b=>b?.id===kit.incoming.id));
      assert(kit.selected>0);
    } else {
      assert.equal(new Set(kit.pantry).size,42);
      assert(kit.pantry.includes(kit.snack));
      assert(kit.food<10);
    }
  }
  if (prior.snack && !kit.snack) { assert.equal(kit.food,10); meals++; }
  if (prior.incoming && !kit.incoming) {
    assert.equal(kit.slots[prior.selected].id,prior.incoming.id);
    assert.equal(kit.slots.length,9);
    expectedReserve=prior.reserve.map(b=>b.id===prior.incoming.id ? prior.slots[prior.selected].id : b.id);
    swaps++;
  }
  view=next;
}
console.log({meals,swaps,placed:view.blocksPlaced});
assert(meals && swaps>=2);

// Exercise the actual wire format, including the meshes sent to a paused
// renderer. A seek should never need a second tick to update the building.
const poseAt = ({site,blocksPlaced,position,yaw,pitch,kit,completed,touring}) =>
  ({site,blocksPlaced,position,yaw,pitch,kit,completed,touring});
const run = [22,"meadow","cabin","builder","",300];
const midway = call("start",...run,180);
const ahead = call("step",.05,120);
assert(ahead.blocksPlaced>midway.blocksPlaced && ahead.cut);
assert(ahead.chunks.length>0);
const back = call("step",0,180);
assert.deepEqual(poseAt(back),poseAt(midway));
assert(back.cut && back.fragments.length===0);
assert.deepEqual(back.chunks.map(c=>c.id).sort(),ahead.chunks.map(c=>c.id).sort());
const drop=call("dismantle");
const placed = drop.pieces.flatMap(p=>p.positions);
assert.equal(drop.retained,midway.blocksPlaced);
assert(drop.intact);
const reopened=call("start",...run,180);
const again=call("dismantle");
assert(again.intact && again.retained===drop.retained);
// Extra streamed chunks can appear between stepping forward and rewinding.
// Precisely compare the props in the original visible volume.
const firstChunks=new Set(reopened.chunks.map(chunk=>chunk.id));
assert(again.chunks.every(chunk=>firstChunks.has(chunk.id)));
const fixed = again.pieces.flatMap(p=>p.positions);
const keys=new Set(placed.map(p=>p.join(",")));
assert(fixed.length>0 && fixed.every(p=>keys.has(p.join(","))));
call("start",...run,180);
assert.deepEqual(again.pieces,call("dismantle").pieces);

const opening = call("start",22,"meadow","cabin","builder","",3600);
const lots = [opening,call("step",.05,2400),call("step",.05,1200)];
assert.equal(new Set(lots.map(lot=>lot.site.index)).size,3);
assert(lots.every(lot=>lot.cut && lot.wildlife && lot.chunks.length && lot.blocksPlaced===0));
assert.deepEqual(poseAt(call("step",0,3600)),poseAt(opening));
console.log("Minute jumps, reversible voxel meshes, paused playback and distinct lots verified.");

for (const seconds of [30,60,300]) {
  const builder=call("start",2,"meadow","cabin","builder","",seconds,0);
  const scenery=call("dismantle"), pose=call("reveal");
  assert(scenery.intact && scenery.retained===builder.blocksPlaced && scenery.pieces.length);
  if (seconds<300) {
    assert(pose.tour && [...pose.tour.room,...pose.tour.porch,pose.tour.heading].every(Number.isFinite));
    assert(Math.hypot(...pose.tour.room.map((x,i)=>x-pose.tour.porch[i]))>2);
  } else {
    assert(!pose.tour, "Enclosed house stays exterior");
  }
}
console.log("Covered interior visits and enclosed exterior fallback verified.");
