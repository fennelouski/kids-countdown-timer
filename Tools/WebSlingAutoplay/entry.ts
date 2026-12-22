// Local cinematic driver for the original native WebSling voxel core.
// Bundled as a separate entry; ordinary WebSling UI, services and saves are not used.
import { design, residences, monuments } from "./architecture";
import { BLOCKS, terrain } from "@/config";
import hut from "@/data/blueprints/hut.json";
import tower from "@/data/blueprints/tower.json";
import { createGenContext } from "@/engine/gen/context";
import { heightAt } from "@/engine/gen/height";
import { dryGroundAt } from "@/engine/gen/desert";
import { snowyAt } from "@/engine/gen/snowy";
import { swampAt } from "@/engine/gen/swamp";
import { BlockType } from "@/types/game";
import { sceneryMesh as mesh, type MeshData } from "@/engine/mesh";
import { CHUNK_VOLUME } from "@/engine/chunk";
import { NativeTVCore } from "./core";
import { idleInput, type TVFrame, type TVVector } from "./protocol";

type Biome = "meadow" | "snowfield" | "desert";
type Activity = "explore" | "cabin" | "tower" | "barter";
type Placement = { p: number[]; t: number; panel?: number };
type Sample = TVFrame & { wildlife?: number[][]; cut?: boolean; fragments?: Fragment[]; site?: Site; touring?: boolean; nextDesign?: number; kit?: ReturnType<typeof builderKit>; biome: Biome; activity: Activity; blocksPlaced: number; completed: number; overview: TVVector };
const worldOptions: Biome[] = ["meadow", "snowfield", "desert"];
const activityOptions: Activity[] = ["explore", "cabin", "tower", "barter"];
const builderSpeed = 1.7;
const placementInterval = 0.70 / builderSpeed;
// Preserve how far the gaze settles toward each block in the shorter lead-in.
const gazeBlend = 1 - Math.pow(1 - 0.28, builderSpeed);
type Run = {
  pace?: Schedule;
  eye?: TVVector; eyeSite?: number; fragments: Fragment[]; nextFragmentID: number; seed: number;
  tool: Tool; hunger: number; meals: number; mealAt: number; action?: Action; inventory: number[]; stock:number[];
  site?: Site; built: Set<string>; mining?: TVVector;
  slots: number[]; lastEdit?: number; work: number;
  firstPerson: boolean; aim: TVVector;
  core: NativeTVCore; biome: Biome; activity: Activity;
  x: number; y: number; z: number; elapsed: number; nextBlock: number; blocksPlaced: number;
  projects: { focus: TVVector; queue: Placement[] }[]; completed: number;
  coldStart: TVFrame["chunks"]; focus: TVVector;
};
let game: Run | undefined;
const shell = (op: () => Sample | ReturnType<typeof reveal> | ReturnType<typeof dismantle> | true): string => {
  try { return JSON.stringify({ ok: true, value: op() }); }
  catch (e) { return JSON.stringify({ ok: false, error: e instanceof Error ? e.message : "Autoplay unavailable" }); }
};

function land(seed: number, biome: Biome): TVVector {
  const ctx = createGenContext(seed, terrain);
  function matching(x: number, z: number): boolean {
    const y = heightAt(x, z, ctx);
    if (y < terrain.seaLevel + 2 || swampAt(x, z, ctx)) return false;
    if (biome === "snowfield") return snowyAt(x, z, ctx);
    const ground = dryGroundAt(x, z, ctx)?.top;
    return biome === "desert" ? ground === BlockType.Sand : !ground && !snowyAt(x, z, ctx);
  }
  // Search for a patch, not a single matching pixel. These are the game's own biome
  // and height functions, so selecting a named landscape moves to that real region.
  for (let radius = 0; radius <= 1152; radius += 24) {
    for (let segment = 0; segment < 24; segment++) {
      const angle = segment * Math.PI / 12;
      const x = Math.round(Math.cos(angle) * radius) + 1;
      const z = Math.round(Math.sin(angle) * radius) + 48;
      const y = heightAt(x, z, ctx);
      if (!([[0, 0], [-5, 0], [5, 0], [0, -7], [0, 5]] as const).every(([a, b]) =>
        matching(x + a, z + b) && Math.abs(heightAt(x + a, z + b, ctx) - y) <= 2)) continue;
      return [x, y, z];
    }
  }
  throw new Error("No matching local landscape");
}

// Walk the finite segment from the native camera's eye to the next work cell.
// Never look through a finished wall and start digging on its far side.
function obstruction(run: Run, edit: Placement): TVVector | undefined {
  const eye = run.eye ?? [run.focus[0], run.focus[1] + 1.6, run.focus[2]];
  const cell = eye.map(Math.floor) as TVVector;
  const delta = edit.p.map((v, i) => v + 0.5 - eye[i]!);
  const step = delta.map(Math.sign);
  const stride = delta.map(v => v === 0 ? Infinity : 1 / Math.abs(v));
  const edge = delta.map((v, i) => v === 0 ? Infinity :
    (cell[i]! + (v > 0 ? 1 : 0) - eye[i]!) / v);
  const distance = edit.p.reduce((sum, v, i) => sum + Math.abs(v - cell[i]!), 0);
  for (let n = 0; n <= distance; n++) {
    const target = cell.every((v, i) => v === edit.p[i]);
    if (run.site && cell[1] <= run.y) return; // Graded ground, including the pool bed.
    const id = run.core.world.getBlock(...cell);
    const def = BLOCKS[id];
    if (id !== BlockType.Air && def && !def.invisibleInMesh && !def.blend && def.shape !== "flat") {
      if (!def.breakable || run.built.has(cell.join(","))) return;
      // A planned replacement of terrain (e.g. a path) isn't an obstruction.
      const stalk = id === BlockType.Cactus || id === BlockType.SugarCane || id === BlockType.Bamboo;
      if (target && (!stalk || edit.t === BlockType.Air)) return;
      // Work down a stalk so its top never floats after the lower block breaks.
      if (stalk) {
        while (run.core.world.getBlock(cell[0], cell[1] + 1, cell[2]) === id) cell[1]++;
        if (run.built.has(cell.join(","))) return;
      }
      return cell;
    }
    if (target) return;
    const next = Math.min(...edge);
    for (let i = 0; i < 3; i++) {
      if (edge[i]! <= next + 1e-9) {
        cell[i] = cell[i]! + step[i]!;
        edge[i] = edge[i]! + stride[i]!;
      }
    }
  }
}

// All collision queries use eye coordinates. Feet are a protocol convention only.
// Padding covers the near plane and half a sweep sample, including diagonal grazes.
function openEye(run: Run, [x,y,z]: TVVector) {
  const r = 0.28;
  for (let i=Math.floor(x-r); i<=x+r; i++)
    for (let j=Math.floor(y-r); j<=y+r; j++)
      for (let k=Math.floor(z-r); k<=z+r; k++) {
        const id = run.core.world.getBlock(i,j,k);
        if (id !== BlockType.Air && !BLOCKS[id]?.invisibleInMesh) return false;
      }
  return true;
}

function between(a: TVVector, b: TVVector, f: number): TVVector {
  return [a[0]+(b[0]-a[0])*f, a[1]+(b[1]-a[1])*f, a[2]+(b[2]-a[2])*f];
}

function clearSweep(run: Run, a: TVVector, b: TVVector) {
  const count=Math.max(1,Math.ceil(Math.hypot(b[0]-a[0],b[1]-a[1],b[2]-a[2])/0.16));
  for (let i=0;i<=count;i++) if (!openEye(run,between(a,b,i/count))) return false;
  return true;
}

function present(run: Run): Sample {
  const frame=sample(run);
  const [x,y,z]=frame.position;
  const eye: TVVector=[x,y+1.6,z];
  const previous=run.eye;
  // Settle back toward the requested height gradually after cresting a wall.
  if (previous && run.completed===run.eyeSite) eye[1]=Math.max(eye[1],previous[1]-0.22);
  while (!openEye(run,eye)) eye[1]=Math.floor(eye[1]+0.28)+1.31;
  if (eye[1]!==y+1.6) {
    const aim=frame.touring ? run.site!.center : run.firstPerson ? run.aim : run.focus;
    frame.pitch=Math.atan2(aim[1]-eye[1],Math.hypot(x-aim[0],z-aim[2]));
  }
  frame.position=[x,eye[1]-1.6,z];
  frame.cut=!previous || run.completed!==run.eyeSite || !clearSweep(run,previous,eye);
  run.eye=eye;
  run.eyeSite=run.completed;
  frame.fragments=run.fragments;
  return frame;
}

// Compute the reveal before dismantling. Test several sight lines against the
// actual terrain. If trapped indoors, cut to a clear exterior dolly segment.
function reveal() {
  const run=game;
  if (!run?.eye) throw new Error("No active viewpoint");
  const site=run.site, harbour=site?.index===29;
  const center: TVVector=site?.center ?? [run.x,run.y+2,run.z];
  const scale=run.completed ? 1 : 0.42;
  const distance=site ? (harbour ? site.radius*1.52 : Math.max(site.radius*1.85,site.height*1.3)) : Math.hypot(9,19)*scale;
  const rise=site ? (harbour ? site.radius*0.48 : Math.max(site.radius*0.92,site.height*0.30)) : 18*scale;
  const base=site ? 0.42 : Math.atan2(9,19);

  for (const lift of [0,0.32,0.75,1.4]) for (const offset of [0,-0.84,0.92,-1.9,2.4,Math.PI]) {
    const yaw=base+offset, h=rise+distance*lift;
    const end: TVVector=[center[0]+distance*Math.sin(yaw),center[1]+h,center[2]+distance*Math.cos(yaw)];
    const start=between(center,end,0.72);
    // Reject foreground walls and trees even if the camera itself fits.
    if (!clearSweep(run,between(center,end,site ? .55 : .38),end)) continue;
    const pitch=!site && !lift ? -0.71 : -Math.atan2(h,distance);
    const pose={end,yaw,pitch};
    if (clearSweep(run,run.eye,end)) return pose;
    return {...pose,start};
  }

  const end: TVVector=[center[0],center[1]+distance,center[2]];
  while (!openEye(run,end)) end[1]++;
  return {start:end,end,yaw:0,pitch:-Math.PI/2};
}

type Tool = "shovel" | "pickaxe" | "axe" | "hoe" | "shears";

// Choose from the live cell, including temporary obstructions. Sound groups
// alone can't distinguish a grass block from leaves or clay from stone.
function toolFor(id: BlockType): Tool {
  const B=BlockType, def=BLOCKS[id];
  switch (id) {
    case B.Leaves: case B.Vine: case B.LilyPad: case B.DeadBush:
    case B.Cactus: case B.SugarCane: case B.Wool: case B.Carpet: return "shears";
    case B.HayBale: case B.Target: case B.MossBlock: case B.Sponge: case B.WetSponge:
    case B.SculkBlock: case B.NetherWartBlock: case B.Shroomlight: case B.DriedKelpBlock: return "hoe";
    case B.Bamboo: case B.BambooBlock: case B.MushroomStem: case B.Pumpkin: case B.CarvedPumpkin:
    case B.JackOLantern: case B.Melon: case B.Bookshelf: case B.Ladder: return "axe";
    case B.Clay: case B.Grass: case B.Dirt: case B.Mud: case B.VillagePath:
    case B.SoulSand: case B.SoulSoil: case B.CoarseDirt: case B.RootedDirt:
    case B.Podzol: case B.Mycelium: return "shovel";
  }
  if (def.shape==="cross" || def.footstep==="wool") return "shears";
  if (def.footstep==="wood") return "axe";
  if (["sand","gravel","snow"].includes(def.footstep ?? "")) return "shovel";
  return "pickaxe";
}

// Harbour swings place small panels. Split before a ninth distinct material,
// then load every material needed for the panel before beginning the swing.
function batchSize(queue:Placement[], offset=0) {
  const panel=queue[offset]?.panel;
  if (panel===undefined) return 1;
  const materials=new Set<number>();
  let count=0;
  for (let i=offset;i<queue.length;i++) {
    const edit=queue[i]!;
    if (edit.panel!==panel) break;
    if (edit.t!==BlockType.Air) materials.add(edit.t);
    if (materials.size>8) break;
    count++;
  }
  return count;
}

type Fragment = {
  id: number; p: TVVector; v: TVVector; tile: number; size: TVVector;
  angle: number; spin: number; age: number; life: number;
};
function fracture(run: Run, p: number[], id: BlockType) {
  const def=BLOCKS[id];
  if (!def || def.invisibleInMesh || id===BlockType.Water || id===BlockType.Lava) return;
  const tool=toolFor(id);
  const family=tool==="hoe" ? "fiber" : tool==="axe" ? "wood" :
    tool==="shears" && def.footstep!=="wool" ? "plant" : def.footstep ?? "stone";
  // Piece count, spread, upward speed, width, height, depth and lifetime.
  const profiles: Record<string,number[]> = {
    fiber:[15,1.7,2.4,.055,.075,.23,.92], sand:[18,1.9,1.3,.082,.08,.08,.73], gravel:[14,2,1.6,.13,.10,.11,.76],
    glass:[12,3.5,2.7,.14,.21,.033,.83], wood:[9,2.4,2.1,.078,.29,.07,.99],
    plant:[13,2.1,2.8,.13,.16,.05,1.05], grass:[12,2.3,2.2,.15,.08,.12,.84],
    snow:[17,1.8,2.4,.105,.095,.10,1.12], wool:[10,1.9,1.9,.16,.13,.16,1.06],
    metal:[7,3.1,2.8,.17,.055,.10,.80], stone:[10,2.7,2.1,.16,.14,.15,.88]
  };
  const profile=profiles[family] ?? profiles.stone!;
  let state=(run.seed ^ (id*314159) ^ run.work ^ p[0]!*71 ^ p[2]!*197)>>>0;
  const rand=()=> (state=(Math.imul(state,1664525)+1013904223)>>>0)/4294967296;
  for (let i=0;i<profile[0]!;i++) {
    const a=rand()*Math.PI*2, speed=(.3+rand()*.7)*profile[1]!, k=.55+rand()*.8;
    const size: TVVector=[profile[3]!*k,profile[4]!*k,profile[5]!*k];
    const position=p.map((n,axis)=>{
      const margin=Math.max(.19,size[axis]!/2+.001);
      return n+margin+rand()*(1-2*margin);
    }) as TVVector;
    run.fragments.push({id:run.nextFragmentID++,p:position,
      v:[Math.cos(a)*speed,profile[2]!*(.3+rand()),Math.sin(a)*speed],
      tile:i%3 ? def.textures.side : def.textures.top,
      size,angle:0,spin:(rand()-.5)*17,
      age:0,life:profile[6]!*(.8+rand()*.35)});
  }
  if (run.fragments.length>72) run.fragments.splice(0,run.fragments.length-72);
}

// Sweep the leading face of a chip as it crosses a cell boundary. Snapping
// to the contact plane avoids the backwards jump from restoring a previous
// frame, and lets settled chips start falling again if their support is mined.
function moveChip(run:Run, f:Fragment, axis:0|1|2, dt:number) {
  const delta=f.v[axis]*dt;
  if (!delta) return;
  const sign=Math.sign(delta);
  const offset=sign*f.size[axis]/2;
  const face=f.p[axis]+offset;
  const cell=Math.floor(face+delta);
  f.p[axis]+=delta;
  if (cell===Math.floor(face)) return;
  const [x,y,z]=f.p, [w,h,d]=f.size;
  for (let i=Math.floor(x-w/2);i<=x+w/2;i++) {
    if (axis===0 && i!==cell) continue;
    for (let j=Math.floor(y-h/2);j<=y+h/2;j++) {
      if (axis===1 && j!==cell) continue;
      for (let k=Math.floor(z-d/2);k<=z+d/2;k++) {
        if (axis===2 && k!==cell) continue;
        if (!BLOCKS[run.core.world.getBlock(i,j,k)]?.solid) continue;
        f.p[axis]=cell+(sign<0 ? 1 : 0)-offset-sign*1e-5;
        // One small rebound, then slide to rest instead of vibrating.
        f.v[axis]=Math.abs(f.v[axis])>1.2 ? -.14*f.v[axis] : 0;
        if (axis===1 && sign<0) {
          f.v[0]*=.72; f.v[2]*=.72; f.spin*=.65;
        }
        return;
      }
    }
  }
}

function advanceFragments(run:Run, dt:number) {
  if (!dt || !run.fragments.length) return;
  // A 50 ms engine frame and a 75 ms frame both use the same 120 Hz physics.
  const ticks=Math.ceil(dt*120), h=dt/ticks;
  run.fragments=run.fragments.filter(f=>{
    f.age+=dt;
    if (f.age>=f.life) return false;
    for(let i=0;i<ticks;i++) {
      f.angle+=f.spin*h;
      f.v[1]-=10.8*h;
      moveChip(run,f,0,h);
      moveChip(run,f,2,h);
      moveChip(run,f,1,h);
    }
    return true;
  });
}

const pantry = [
  "apple","bakedPotato","beetroot","beetrootSoup","bread","carrot","chorusFruit",
  "cookedChicken","cookedCod","cookedMutton","cookedPorkchop","cookedRabbit","cookedSalmon",
  "cookie","driedKelp","enchantedGoldenApple","glowBerries","goldenApple","goldenCarrot",
  "honeyBottle","melonSlice","mushroomStew","poisonousPotato","potato","pufferfish",
  "pumpkinPie","rabbitStew","rawBeef","rawChicken","rawCod","rawMutton","rawPorkchop",
  "rawRabbit","rawSalmon","rottenFlesh","spiderEye","steak","suspiciousStew","sweetBerries",
  "tropicalFish","cake","milkBucket"
];
// Keep the complete pantry in the pack. Choose safe snacks for a children's timer.
const snacks=pantry.filter(name=>!name.startsWith("raw") &&
  !["poisonousPotato","pufferfish","rottenFlesh","spiderEye","suspiciousStew","tropicalFish"].includes(name));
type Action = { progress:number; duration:number; snack?:string; incoming?:number; slot:number };
function planAction(run: Run) {
  const queue=run.projects[run.completed]?.queue;
  if (!run.firstPerson || !queue?.length || run.mining || run.nextBlock-run.elapsed>placementInterval-.16) return;
  if (run.hunger>=run.mealAt) {
    const snack=snacks[(run.seed+run.meals*13)%snacks.length]!;
    run.action={progress:0,duration:mealDuration,snack,slot:run.slots.length-1};
    return;
  }
  const change=swapFor(queue,run.slots,0);
  if (change) run.action={progress:0,duration:swapDuration,...change};
}

function swapFor(queue:Placement[], slots:number[], offset:number) {
  const end=offset+batchSize(queue,offset);
  let incoming;
  for(let i=offset;i<end;i++) {
    if(!slots.includes(queue[i]!.t)) { incoming=queue[i]!.t; break; }
  }
  if (incoming===undefined) return;
  // Evict the material needed farthest in the future. Slot zero holds tools.
  let slot=1, farthest=-1;
  for(let i=1;i<slots.length;i++) {
    let next=offset;
    while(next<queue.length && queue[next]!.t!==slots[i]) next++;
    if (next>farthest) { farthest=next; slot=i; }
  }
  return {incoming,slot};
}
// Keep one itinerary per countdown. Carry it through a handoff only when
// the caller requests the next lot. A restart has a fresh itinerary.
type Schedule = {
  remaining: number; nextLotAt: number; tour: number;
  swings: number; swaps: number; itinerary: number[];
};
const mealDuration=3.25, swapDuration=1.65;
const minimumHandoff=30;

function chooseProject(seconds: number, cabin: boolean, seed: number, visited: number[]) {
  const stillAvailable = (cabin ? residences.length : monuments.length)
    - visited.filter(id=>id<30).length;
  // All remaining time belongs to the last distinct project when the
  // available catalogue would otherwise run out on a very long timer.
  const lots = Math.max(1,Math.min(stillAvailable,Math.ceil(seconds/1200)));
  const span=seconds/lots;
  function pick(...groups:number[][]) {
    for(const group of groups) {
      const available=group.filter(id=>!visited.includes(id));
      if (available.length) return {index:available[seed%available.length]!,span};
    }
    return undefined;
  }
  if (span<270) {
    const tier=span<45 ? 0 : Math.max(1,Math.round(span/60));
    // A late time extension can fund a small companion project.
    return pick(...Array.from({length:tier+1},(_,i)=>[30+2*(tier-i)+(cabin?0:1)]));
  }
  if (cabin) {
    const cottages=[0,2,4], workshops=[1,3,5,6,7,8,9];
    if (span<330) return pick(cottages);
    if (span<450) return pick(workshops,cottages);
    const houses=[10,11,12,13,14], villas=[15,16,17], castles=[18,19,20];
    if (span<750) {
      if (!visited.length && lots===1) return pick([...houses,...villas]);
      return lots%2 ? pick(villas,houses,workshops,cottages) : pick(houses,villas,workshops,cottages);
    }
    // Contrast the silhouettes. Follow a pool villa with a fortified
    // garden rather than two variations on the same walled house.
    return lots%2 ? pick(castles,houses,villas,workshops,cottages)
      : pick(villas,houses,castles,workshops,cottages);
  }
  const spires=[21,28], gateways=[23,27], landmarks=[22,24,25,26];
  if (span<330) return pick(spires);
  if (span<450) return pick(gateways,spires);
  if (span<750) return pick(landmarks,gateways,spires);
  return lots%2 ? pick([29],landmarks,gateways,spires) : pick(landmarks,gateways,spires,[29]);
}

function nextProject(run:Run) {
  const pace=run.pace;
  if (!pace || pace.remaining<minimumHandoff || pace.remaining>pace.nextLotAt) return;
  return chooseProject(pace.remaining,run.activity==="cabin",(run.seed+31)>>>0,pace.itinerary)?.index;
}

// Use the very same panel boundaries and eviction rules as the live builder.
// Simulate just slot IDs, never meshes or terrain.
function schedule(seconds:number, span:number, queue:Placement[], initial:number[], itinerary:number[]):Schedule {
  const slots=initial.slice();
  let swings=0, swaps=0;
  for(let i=0;i<queue.length;) {
    const size=batchSize(queue,i);
    for(let change=swapFor(queue,slots,i);change;change=swapFor(queue,slots,i)) {
      slots[change.slot]=change.incoming;
      swaps++;
    }
    swings++;
    i+=size;
  }
  return {remaining:seconds,nextLotAt:seconds-span,tour:Math.min(8,span*.08),swings,swaps,itinerary};
}

function pacedTime(run:Run, dt:number, clock?:string) {
  const pace=run.pace;
  if (!pace || !dt) return dt;
  const before=pace.remaining;
  const now=clock===undefined ? Math.max(0,before-dt) : Number(clock);
  if (!Number.isFinite(now) || now<0) throw new Error("Invalid countdown");
  pace.remaining=now;
  if (!pace.swings) {
    // A time change during the orbit should not trigger an immediate cut
    // or leave the camera circling for the entire extension.
    if (Math.abs(before-now)>.5) pace.nextLotAt=Math.max(0,pace.nextLotAt+now-before);
    return dt;
  }
  // Recompute against the deadline, including terrain detours and time spent
  // decoding frames. A pause, seek or manual +/- minute isn't a huge frame.
  const delta=before-now;
  const tick=delta>0 && delta<.5 ? delta : dt;
  let work=(pace.swings-1)*placementInterval+Math.max(0,run.nextBlock-run.elapsed);
  let hunger=run.hunger+pace.swings-1, threshold=run.mealAt, meal=run.meals;
  while (hunger>=threshold) {
    work+=mealDuration;
    hunger-=threshold;
    threshold=48+(run.seed+(++meal)*17)%21;
  }
  work+=pace.swaps*swapDuration;
  if (run.action) work-=run.action.progress*run.action.duration;
  if (delta < -minimumHandoff) {
    // Adding a minute should fund a distinct follow-up instead of stretching
    // the last few swings over the entire extension.
    const extra=pace.nextLotAt-delta;
    if (chooseProject(extra,run.activity==="cabin",(run.seed+31)>>>0,pace.itinerary)) {
      pace.nextLotAt=extra;
    }
  } else if (delta>.5) {
    // Reserve enough time to complete the current project before offering
    // another one. Shrink the orbit only on a drastic cut to the deadline.
    pace.tour=Math.min(pace.tour,Math.max(1,now-work/60));
    const spare=Math.min(pace.nextLotAt*now/before,now-pace.tour-work*.7);
    pace.nextLotAt=spare>minimumHandoff+1 ? spare : 0;
  }
  const left=Math.max(tick,now+tick-pace.nextLotAt-pace.tour);
  // Ordinary playback is one swing at a time. Allow bounded catch-up on
  // dropped frames, including a timer shortened while the scene was open.
  return Math.min(8,Math.max(.001,tick*work/left));
}

function stack(run:Run, id:number) {
  const {top,side}=BLOCKS[id as BlockType].textures;
  // Work through partial stacks first, then take fresh stacks of 64 from supplies.
  const left=run.stock[id] ?? 0;
  return {id,top,side,count:left>0 ? ((left-1)%64)+1 : 0};
}

// Slot zero is the clearing tool. Keep the other slots stable between edits.
function builderKit(run: Run) {
  const upcoming = run.mining ? BlockType.Air : run.projects[run.completed]?.queue[0]?.t;
  const until = run.nextBlock - run.elapsed;
  const since = placementInterval - until;
  const recovering = run.lastEdit !== undefined && since < 0.16;
  const held = (recovering ? run.lastEdit : upcoming) ?? run.lastEdit ?? BlockType.Air;
  const action = run.action;
  const target = run.mining ?? run.projects[run.completed]?.queue[0]?.p;
  const tool = !recovering && upcoming===BlockType.Air && target ?
    toolFor(run.core.world.getBlock(target[0]!,target[1]!,target[2]!)) : run.tool;
  // Ease into contact and recover on the same clock as the voxel edit, including pause.
  const reach = recovering ? 1 - since / 0.16 : upcoming === undefined ? 0 : Math.max(0, 1 - until / 0.18);
  return {
    tool, slots: run.slots.map(id=>id===BlockType.Air ? null : stack(run,id)),
    recovering,
    selected: action?.slot ?? Math.max(0,run.slots.indexOf(held)),
    snack: action?.snack, actionProgress: action?.progress ?? 0,
    incoming: action?.incoming ? stack(run,action.incoming) : undefined,
    reserve: action ? run.inventory.map(id=>stack(run,id)) : [],
    pantry: action?.snack ? pantry : [],
    swing: action ? 0 : reach * reach * (3 - 2 * reach),
    health: 10, food: Math.max(1, 10 - Math.floor(run.hunger / 12)),
  };
}

function sample(run: Run): Sample {
  const frame = run.core.frame();
  if (run.coldStart.length) {
    frame.chunks.unshift(...run.coldStart);
    run.coldStart = [];
  }
  // Keep streaming centered on the village. Move only the spectator, so
  // looking around never unloads completed projects or walks into a wall.
  const current = run.projects[run.completed];
  if (run.firstPerson && run.site && !current) {
    const {center, radius, height, index} = run.site;
    const age = Math.max(0,run.elapsed-run.nextBlock);
    const yaw = 0.42 + age*(index===29 ? 0.065 : 0.12);
    const distance = index===29 ? radius*1.52 : Math.max(radius*1.85, height*1.30);
    const rise = index===29 ? radius*0.48 : Math.max(radius*0.92,height*0.30);
    const position: TVVector = [center[0]+distance*Math.sin(yaw),center[1]+rise-1.6,center[2]+distance*Math.cos(yaw)];
    const next = run.activity === "cabin" ? (index+1)%residences.length :
      residences.length + (index-residences.length+1)%monuments.length;
    return {...frame, position, yaw, pitch:-Math.atan2(rise,distance), kit:builderKit(run),
      touring:true, nextDesign:run.pace ? nextProject(run) : (age>=18 ? next : undefined), site:run.site,
      completed: run.completed, overview:center, target:null, remotes:[], notice:null,
      biome:run.biome, activity:run.activity, blocksPlaced:run.blocksPlaced};
  }
  if (run.firstPerson) {
    // Stand just outside the working face. Follow the next voxel with the eyes,
    // keeping the feet steadier than the gaze. Hold briefly after each placement.
    const next = current?.queue[0]?.p;
    if (next && run.nextBlock - run.elapsed < 0.48 / builderSpeed) {
      for (const i of [0,1,2] as const) run.aim[i] += (next[i]! + 0.5 - run.aim[i]) * gazeBlend;
    }
    const site = current?.focus ?? run.projects[run.projects.length-1]!.focus;
    const x = site[0] + (run.aim[0]-site[0])*0.55;
    const z = Math.max(site[2]+3.4, run.aim[2]+3.1);
    const y = Math.max(site[1]-1.5, run.aim[1]-0.25);
    // Look down into open rooms before the roof goes on. Track the active row
    // locally instead of looking through the entire width of a large building.
    const desired = run.site?.index === 29 ? [run.aim[0]+1.95,run.aim[1]+8.6,run.aim[2]+12] :
      run.site ? [run.aim[0]+0.65,run.aim[1]+1.8,run.aim[2]+4] : [x,y,z];
    for (const i of [0,1,2] as const) run.focus[i] += (desired[i]! - run.focus[i]) * 0.125;
    const dx = run.focus[0]-run.aim[0], dz = run.focus[2]-run.aim[2];
    const pitch = Math.atan2(run.aim[1] - run.focus[1] - 1.6, Math.hypot(dx,dz)) + 0.08;
    return { ...frame, site:run.site, kit: builderKit(run), position: [...run.focus], yaw: Math.atan2(dx,dz), pitch,
      completed: run.completed, overview: [run.x, run.y+2, run.z], target: null, remotes: [], notice: null,
      biome: run.biome, activity: run.activity, blocksPlaced: run.blocksPlaced };
  }
  const tour = current ? 0 : Math.min(1, Math.max(0, (run.elapsed-run.nextBlock)/3));
  const focus: TVVector = current?.focus ?? [run.x, run.y + 2, run.z];
  for (const i of [0,1,2] as const) run.focus[i] += (focus[i] - run.focus[i]) * 0.085;
  const yaw = 0.82 * Math.sin(run.elapsed * 0.26) + tour * 0.55 * (1 - Math.cos(run.elapsed * 0.14));
  const radius = 12.5 + 5 * tour + Math.sin(run.elapsed * 0.62);
  const rise = radius * (0.83 + 0.1 * Math.cos(run.elapsed * 0.35));
  const position: TVVector = [run.focus[0]+radius*Math.sin(yaw), run.focus[1]+rise-1.6, run.focus[2]+radius*Math.cos(yaw)];
  return { ...frame, position, yaw, pitch: -Math.atan2(rise, radius) + 0.10,
    completed: run.completed, overview: [run.x, run.y+2, run.z], target: null, remotes: [], notice: null,
    biome: run.biome, activity: run.activity, blocksPlaced: run.blocksPlaced };
}

type Site = { index: number; center: TVVector; radius: number; height: number };

// Find unobstructed runs of level ground around the planned footprint once,
// while the world is warm. Feet, future walls and actual terrain share a grid.
// Route wire format: x, floor, z, endX, endZ, ground (0), water (1) or sky (2).
function wildlifePaths(run: Run): number[][] {
  const world=run.core.world;
  let left=run.x, right=left, back=run.z, front=back, roof=run.y+1;
  for (const project of run.projects) for (const edit of project.queue) {
    const [x,y,z]=edit.p as TVVector;
    left=Math.min(left,x); right=Math.max(right,x);
    back=Math.min(back,z); front=Math.max(front,z);
    roof=Math.max(roof,y);
  }
  const routes:number[][]=[];
  const ground=new Set([BlockType.Grass,BlockType.Sand,BlockType.RedSand,BlockType.SnowBlock,
    BlockType.Dirt,BlockType.Podzol,BlockType.Gravel,BlockType.Stone,BlockType.CoarseDirt]);
  function floorAt(x:number,z:number) {
    for(let y=run.y+5;y>=run.y-6;y--) {
      const t=world.getBlock(x,y,z);
      if(t===BlockType.Air || t===BlockType.TallGrass || t===BlockType.Flower || t===BlockType.Snow) continue;
      if(!ground.has(t)) break;
      const top=world.getBlock(x,y+1,z);
      if(world.getBlock(x,y+2,z)!==BlockType.Air) break;
      return y+1+(top===BlockType.Snow ? 1/16 : 0);
    }
    return undefined;
  }
  function lane(vertical:boolean, edge:number, side:number) {
    for(let gap=2;gap<=7;gap++) {
      const fixed=edge+side*gap;
      const lo=vertical ? back : left-3, hi=vertical ? front : right+3;
      let start=lo, floor;
      for(let n=lo;n<=hi+1;n++) {
        const y=n>hi ? undefined : vertical ? floorAt(fixed,n) : floorAt(n,fixed);
        if(y===floor) continue;
        if(floor!==undefined && n-start>=5) {
          // Inset the ends so even a turning tail has space.
          routes.push(vertical ? [fixed+.5,floor,start+1,fixed+.5,n-1,0] :
            [start+1,floor,fixed+.5,n-1,fixed+.5,0]);
          return;
        }
        start=n; floor=y;
      }
    }
  }
  if(run.site?.index===29) {
    // The harbour perimeter is a two-block-wide ring of water.
    for(const dz of [-24,24]) routes.push([run.x-25,run.y+1.87,run.z+dz+.5,run.x+25,run.z+dz+.5,1]);
  } else {
    lane(false,back,-1);
    lane(true,left,-1);
    lane(true,right,1);
    lane(false,front,1);
  }
  // A separate flight line above the whole lot for passing birds and bats.
  const x0=left-5, x1=right+6, z=back-1;
  let y=roof+3;
  for(let x=x0;x<=x1;x++) for(let k=run.y;k<=run.y+16;k++) {
    if(world.getBlock(x,k,z)!==BlockType.Air) y=Math.max(y,k+3);
  }
  routes.push([x0,y,z+.5,x1,z+.5,2]);
  return routes;
}

function foundation(core: NativeTVCore, index: number, seed:number, x: number, y: number, z: number, context: ReturnType<typeof createGenContext>) {
  const {edits} = design(index,seed);
  const xs = edits.map(e=>e.p[0]), zs = edits.map(e=>e.p[2]);
  const left=Math.min(...xs), right=Math.max(...xs), back=Math.min(...zs), front=Math.max(...zs);
  const height=Math.max(...edits.map(e=>e.p[1]))+1;
  const site: Site = {index, height, radius: Math.hypot(right-left+1,front-back+1)/2,
    center:[x+(left+right+1)/2,y+1+height*(index===29 ? 0.46 : 0.4),z+(back+front+1)/2]};
  if (index===29) {
    // Center the harbour in a five-by-five chunk window. Align the bed to a
    // chunk boundary so all 45 vertical levels stay resident during the tour.
    core.position.set(x+0.5,y+23,z+0.5);
    for (let n=0;n<75;n++) core.step(0,idleInput());
    for (let i=-40;i<40;i++) for (let k=-40;k<40;k++) {
      const X=x+i,Z=z+k;
      for (let j=2;j<48;j++) {
        if (core.world.getBlock(X,y+j,Z)!==BlockType.Air) core.world.setBlock(X,y+j,Z,BlockType.Air);
      }
      core.world.setBlock(X,y,Z,BlockType.Prismarine);
      core.world.setBlock(X,y+1,Z,BlockType.Water);
    }
    // One swing installs one nearby panel. Its detailed voxels are authored
    // independently; no texture stretching or scaled block meshes.
    const panels = new Map<number,Placement[]>();
    for (const {p:[i,j,k],t} of edits) {
      const panel=Math.floor((j+1)/3)*1000+Math.floor((k+25)/3)*32+Math.floor((i+37)/3);
      if (!panels.has(panel)) panels.set(panel,[]);
      panels.get(panel)!.push({p:[x+i,y+1+j,z+k],t,panel});
    }
    const queue = [...panels.values()].flat();
    return {site,queue};
  }
  // Preload the full 3x3x3 neighborhood before changing blocks. Writing
  // into a missing chunk would otherwise replace its terrain with empty air.
  core.position.set(x+0.5,y+8,z+0.5);
  for (let n=0;n<27;n++) core.step(0,idleInput());
  const queue: Placement[] = [];
  const stalks = new Map<number,Placement[]>();
  for (let k=back;k<=front;k++) for (let i=left;i<=right;i++) {
    const X=x+i,Z=z+k;
    const h=heightAt(X,Z,context);
    const surface = snowyAt(X,Z,context) ? BlockType.SnowBlock :
      dryGroundAt(X,Z,context)?.top ?? BlockType.Grass;
    // Grade the plot before the first frame. Mine standing stalks row by
    // row, so a forest of small decorations cannot delay the foundation.
    for (let j=h+1;j<y;j++) core.world.setBlock(X,j,Z,BlockType.Stone);
    core.world.setBlock(X,y,Z,surface);
    for (let j=h;j>y;j--) core.world.setBlock(X,j,Z,BlockType.Air);
    for (let j=y+24;j>y;j--) {
      const t=core.world.getBlock(X,j,Z);
      if (t===BlockType.Air || !BLOCKS[t]?.breakable) continue;
      if (t===BlockType.Cactus || t===BlockType.Bamboo || t===BlockType.SugarCane) {
        if (!stalks.has(k)) stalks.set(k,[]);
        stalks.get(k)!.push({p:[X,j,Z],t:BlockType.Air});
      } else core.world.setBlock(X,j,Z,BlockType.Air);
    }
  }
  for (const {p:[i,j,k],t} of edits) {
    if (stalks.has(k)) {
      queue.push(...stalks.get(k)!);
      stalks.delete(k);
    }
    queue.push({p:[x+i,y+1+j,z+k],t});
  }
  for (const row of stalks.values()) queue.push(...row);
  return {site,queue};
}

function start(seedText: string, world: string, task: string, firstPerson: boolean, selection?: string, duration?:string): Sample {
  const seconds=duration===undefined ? 0 : Number(duration);
  if (!Number.isFinite(seconds) || seconds<0) throw new Error("Invalid duration");
  const seed = Number(seedText);
  if (!Number.isInteger(seed) || seed < 0 || seed > 0xffffffff ||
      !(world === "surprise" || worldOptions.includes(world as Biome)) ||
      !(task === "surprise" || activityOptions.includes(task as Activity))) throw new Error("Invalid timer world");
  const biome = world === "surprise" ? worldOptions[seed % worldOptions.length]! : world as Biome;
  const activity = task === "surprise" ? activityOptions[Math.floor(seed / 7) % activityOptions.length]! : task as Activity;
  // The controller sends the proposed index after the completed tour.
  // Recheck the budget here in case the clock changed between bridge calls.
  const visited = seconds && game?.pace && game.completed && game.activity===activity &&
    game.biome===biome && selection!==undefined && selection!=="" && nextProject(game)===Number(selection)
    ? game.pace.itinerary : [];
  const project = seconds && firstPerson && (activity==="cabin" || activity==="tower")
    ? chooseProject(seconds,activity==="cabin",seed,visited) : undefined;
  game?.core.dispose();
  game = undefined;
  const core = new NativeTVCore({ seed, playerID: "countdown-autoplay", username: "Autoplay" });
  try {
    let [x, y, z] = land(seed, biome);
    const context = createGenContext(seed, terrain);
    const coldStart: TVFrame["chunks"] = [];
    const B = BlockType;
    const projects: Run["projects"] = [];
    let site: Site | undefined;
    if (firstPerson && (activity === "cabin" || activity === "tower")) {
      const offset = activity === "cabin" ? 0 : residences.length;
      const count = activity === "cabin" ? residences.length : monuments.length;
      const index = project?.index ?? (selection === undefined ? offset + (seed % count) : Number(selection));
      if (!Number.isInteger(index) || index < offset || (!seconds && index >= offset+count)) throw new Error("Unknown design");
      if (index===29) {
        x=Math.floor(x/16)*16+8;
        z=Math.floor(z/16)*16+8;
        y=Math.round(y/16)*16;
      }
      const lot = foundation(core,index,seed,x,y,z,context);
      site = lot.site;
      projects.push({focus:[x+0.5,y+1.5,z+0.5],queue:lot.queue});
    }
    const sites: [number,number][] = site ? [] : [[0,0],[-7,0],[-7,-7],[0,-7],[7,-7],[7,0],[7,7],[0,7],[-7,7]];
    for (const [index, [dx,dz]] of sites.entries()) {
      const cx = x+dx, cz = z+dz;
      const queue: Placement[] = [];
      const base = heightAt(cx, cz, context)+1;
      const put = (i:number, j:number, k:number, t:BlockType) => queue.push({p:[cx+i,base+j,cz+k], t});
      if (activity === "explore") {
        // Leave a traversable route and a raised beacon at each discovery.
        const [px,pz] = sites[Math.max(0,index-1)]!;
        for (let n=1; n<=(firstPerson && index===0 ? 1 : 7); n++) {
          const tx=x+px+(dx-px)*n/7, tz=z+pz+(dz-pz)*n/7;
          const h=heightAt(tx,tz,context);
          queue.push({p:[tx,h,tz],t:B.VillagePath}, {p:[tx,h+1,tz],t:B.Air});
        }
        put(0,0,0,B.StoneBricks); put(0,1,0,B.Log); put(0,2,0,B.Lamp);
        put(1,2,0,index%2 ? B.GoldBlock : B.DiamondBlock);
        put(1,1,0,B.Wool);
      } else {
        const towerFirst = activity === "tower";
        const tall = activity !== "barter" && (index%3 === 0 ? towerFirst : !towerFirst);
        const half = tall ? 1 : 2;
        // Cut into high ground and support the low corners before adding walls.
        for (let i=-half; i<=half; i++) for (let k=-half; k<=half; k++) {
          const h = heightAt(cx+i,cz+k,context);
          for (let j=h+1; j<base; j++) put(i,j-base,k,B.Stone);
          for (let j=base; j<=h; j++) put(i,j-base,k,B.Air);
        }
        if (activity === "barter") {
          // A travelling market. Each offer crosses the counter, is spent,
          // and leaves a different stack of goods on the display side.
          for (let i=-2;i<=2;i++) put(i,0,0,B.Planks);
          for (const i of [-2,2]) for (let j=1;j<=3;j++) put(i,j,0,B.Log);
          for (let k=-1;k<=1;k++) for (let i=-2;i<=2;i++)
            put(i,4,k,i%2 ? B.Wool : index%2 ? B.CrimsonPlanks : B.WarpedPlanks);
          for (let i=-1; i<=1; i++) {
            put(i,1,1,B.EmeraldBlock); put(i,1,1,B.Air); put(i,1,0,B.EmeraldBlock);
            put(i,1,0,B.Air); put(i,1,0,[B.GoldBlock,B.DiamondBlock,B.Lamp][(index+i+1)%3]!);
          }
        } else {
          const blocks = (tall ? tower : hut).blocks.slice().sort((a,b)=>a.p[1]!-b.p[1]! || a.p[2]!-b.p[2]! || a.p[0]!-b.p[0]!);
          const roof = [B.Bricks, B.WarpedPlanks, B.CrimsonPlanks][index%3]!;
          for (const {p,t} of blocks) {
            const [i,j,k] = [p[0]!-half,p[1]!,p[2]!-half];
            let tile = t as BlockType;
            if (tall) {
              tile = j===0 || j===7 ? B.DeepslateBricks : B.StoneBricks;
              if ((j===3 || j===5) && (i===0 || k===0)) tile = B.Lamp;
            } else if (j===3) tile = roof;
            else if (j>0 && Math.abs(i)===2 && Math.abs(k)===2) tile = B.Log;
            else if (j>0 && (i===0 || k===0)) tile = B.Lamp;
            put(i,j,k,tile);
          }
          if (tall) {
            for (const i of [-1,1]) for (const k of [-1,1]) put(i,8,k,B.StoneBricks);
            put(0,8,0,B.Log); put(0,9,0,B.Log); put(0,10,0,B.GoldBlock);
            put(1,10,0,roof); put(2,10,0,roof); put(1,9,0,roof);
          } else {
            for (let j=4;j<=5;j++) for (let i=j-5;i<=5-j;i++)
              for (let k=-2;k<=2;k++) put(i,j,k,roof);
            put(1,5,-1,B.StoneBricks); put(1,6,-1,B.StoneBricks);
          }
        }
      }
      projects.push({focus:[cx+0.5,base+1.5,cz+0.5],queue});
    }
    if (!site) core.position.set(x+0.5,y+2.15,z+0.5);
    // Stream initial meshes at zero simulation time. A still is available even
    // when motion is disabled from the outset. Keep last mesh for each chunk.
    for (let i = 0; i < (site?.index===29 ? 84 : 12); i++) {
      core.step(0, idleInput());
      coldStart.push(...core.frame().chunks);
    }
    // Aim only at edits that will change the world. Track planned changes
    // as well, because the market deliberately removes and replaces items.
    const built = new Set<string>();
    if (firstPerson) {
      const planned = new Map<string, number>();
      for (const project of projects) {
        project.queue = project.queue.filter(({p,t}) => {
          const key = p.join(",");
          const before = planned.get(key) ?? core.world.getBlock(p[0]!,p[1]!,p[2]!);
          if (before === t) {
            if (t !== BlockType.Air) built.add(key);
            return false;
          }
          planned.set(key,t);
          return true;
        });
      }
    }
    const first = projects[0]!;
    const aim = first.queue[0]!.p.map(n => n + 0.5) as TVVector;
    const inventory = [...new Set(projects.flatMap(site => site.queue.map(edit => edit.t)))].filter(t=>t!==BlockType.Air);
    const slots = [BlockType.Air,...inventory.slice(0,8)];
    const stock:number[]=[];
    for(const project of projects) for(const edit of project.queue) {
      stock[edit.t]=(stock[edit.t] ?? 0)+1;
    }
    game = { tool:"pickaxe", seed:seed>>>0, inventory:inventory.slice(8), stock, fragments:[], nextFragmentID:1, hunger:0, meals:0, mealAt:48+(seed>>>0)%21,
      core, biome, activity, site, built, slots, work: 0, x, y, z, firstPerson, aim, elapsed: 0, nextBlock: firstPerson ? 0.65 / builderSpeed : 0,
      blocksPlaced: 0, projects, completed: 0, focus: site?.index===29 ? [aim[0]+1.95,aim[1]+8.6,aim[2]+12] : site ? [aim[0],aim[1]+1.8,aim[2]+4] : firstPerson ? [first.focus[0],first.focus[1]-1.5,first.focus[2]+3.6] : [...first.focus],
      coldStart: [...new Map(coldStart.map(chunk => [chunk.id, chunk])).values()] };
    if (site && project) game.pace=schedule(seconds,project.span,first.queue,slots,[...visited,site.index]);
    const initial=present(game);
    initial.wildlife=wildlifePaths(game);
    return initial;
  } catch (error) { core.dispose(); throw error; }
}

function step(dtText: string, clock?:string): Sample {
  const run = game;
  if (!run) throw new Error("No local world");
  const dt = Number(dtText);
  if (!Number.isFinite(dt) || dt < 0 || dt > 0.075) throw new Error("Invalid local world step");
  advanceFragments(run,dt);
  const time=pacedTime(run,dt,clock);
  const count=Math.max(1,Math.ceil(time/.075));
  const broken: TVVector[]=[];
  for(let i=0;i<count;i++) {
    const point=advance(run,time/count);
    if(point) broken.push(point);
  }
  run.core.step(0,idleInput());
  const frame=present(run);
  for (const point of broken) frame.events.push({kind:"break",point});
  return frame;
}

function advance(run:Run,dt:number) {
  const c=run.core;
  if (dt>0 && !run.action) {
    run.elapsed += dt;
    planAction(run);
  }
  const action=run.action;
  if (action) {
    action.progress+=dt/action.duration;
    if (action.progress>=1) {
      if (action.incoming) {
        // The cursor carries the displaced stack back to the vacated cell.
        // All unrelated inventory cells keep their positions.
        const src=run.inventory.indexOf(action.incoming);
        if (src<0) throw new Error("Missing inventory stack");
        run.inventory[src]=run.slots[action.slot]!;
        run.slots[action.slot]=action.incoming;
        if(run.pace) run.pace.swaps=Math.max(0,run.pace.swaps-1);
      }
      if (action.snack) {
        run.hunger=0;
        run.meals++;
        run.mealAt=48+(run.seed+run.meals*17)%21;
      }
      run.action=undefined;
      planAction(run);
    }
    return;
  }
  const project = run.projects[run.completed];
  // Select the mining tool before the swing. Keep the original edit at the
  // head of the queue so the camera stays trained on the work behind it.
  if (dt > 0 && run.firstPerson && project?.queue[0] && !run.mining &&
      run.nextBlock - run.elapsed <= 0.25) {
    run.mining = obstruction(run, project.queue[0]);
    // If the moving eye only just entered the obstacle, give the tool a wind-up.
    if (run.mining && run.nextBlock - run.elapsed < 0.12) run.nextBlock = run.elapsed + 0.18;
  }
  let broken: TVVector | undefined;
  if (dt > 0 && project && run.elapsed >= run.nextBlock) {
    const batch = run.firstPerson ? 1 : run.activity === "barter" ? (project.queue.length <= 15 ? 1 : 5)
      : run.activity === "explore" ? 2 : 8;
    const size=run.firstPerson ? batchSize(project.queue) : batch;
    const edits = run.mining ? [{p: run.mining, t: BlockType.Air}] : project.queue.splice(0,size);
    if(run.pace && !run.mining) run.pace.swings--;
    run.lastEdit = edits[0]?.t;
    run.work++;
    run.hunger++;
    for (const {p,t} of edits) {
      const old=c.world.getBlock(p[0]!,p[1]!,p[2]!);
      if (c.world.setBlock(p[0]!,p[1]!,p[2]!, t as BlockType)) {
        if (t === BlockType.Air) {
          run.built.delete(p.join(","));
          run.tool=toolFor(old);
          fracture(run,p,old);
          broken = p as TVVector;
          if (run.site) {
            // A ray may already have cleared a later row.
            const later = project.queue.findIndex(e=>e.t===BlockType.Air && e.p.every((v,i)=>v===p[i]));
            if (later>=0) {
              project.queue.splice(later,1);
              if(run.pace) run.pace.swings--;
            }
          }
        } else {
          run.blocksPlaced++;
          run.stock[t]=Math.max(0,(run.stock[t] ?? 0)-1);
          if (run.firstPerson) run.built.add(p.join(","));
        }
      }
    }
    run.mining = undefined;
    // Carry fractional ticks forward so the 50 ms frame grid doesn't slow construction.
    run.nextBlock = run.firstPerson ? run.nextBlock + placementInterval : run.elapsed + 0.18;
    if (!project.queue.length) {
      run.completed++;
      run.work = 0;
      if (!run.firstPerson) run.nextBlock += 0.85;
      else {
        // Cut directly to the next worksite instead of flying through walls.
        // The next block still takes a full placement interval.
        const site = run.projects[run.completed];
        if (site) {
          const p = site.queue[0]!.p;
          run.aim = [p[0]!+.5,p[1]!+.5,p[2]!+.5];
          run.focus = [site.focus[0],site.focus[1]-1.5,site.focus[2]+3.6];
        }
      }
    }
  }
  return broken;
}

// The running world merges adjacent faces. At zero, detach just the authored
// cells, leaving the original landscape behind. Send one complete local mesh
// per material so even stairs, doors and rails keep their native silhouettes.
function dismantle() {
  if (!game) throw new Error("No local world");
  const {core,built}=game;
  const groups = new Map<BlockType, TVVector[]>();
  for (const key of built) {
    const p=key.split(",").map(Number) as TVVector;
    const id=core.world.getBlock(...p);
    if (id===BlockType.Air) continue;
    if (!groups.has(id)) groups.set(id,[]);
    groups.get(id)!.push(p);
    core.world.setBlock(...p,BlockType.Air);
  }
  built.clear();
  const chunks: TVFrame["chunks"]=[];
  // Drain pending boundary remeshes without ticking the simulation.
  for (let i=0;i<256;i++) {
    const update=core.frame().chunks;
    if (!update.length) break;
    chunks.push(...update);
  }
  const wire = (m: MeshData) => ({
    positions:[...m.positions], normals:[...m.normals], colors:[...m.colors],
    layers:[...m.layers], uvs:[...m.uvs], indices:[...m.indices]
  });
  const pieces = [...groups].map(([id,positions])=>{
    const blocks=new Uint8Array(CHUNK_VOLUME);
    blocks[0]=id;
    const shape=mesh({blocks,neighbors:{px:null,nx:null,py:null,ny:null,pz:null,nz:null}});
    return {positions,opaque:wire(shape.opaque),transparent:wire(shape.transparent)};
  });
  return {chunks,pieces};
}

const offline = {
  reveal: () => shell(reveal),
  dismantle: () => shell(dismantle),
  start: (seed: string, world: string, task: string, view?: string, selection?: string, duration?:string) => shell(() => start(seed, world, task, view === "builder", selection,duration)),
  step: (dt:string, clock?:string) => shell(() => step(dt,clock)),
};
(globalThis as unknown as { WebslingTV: typeof offline }).WebslingTV = offline;
