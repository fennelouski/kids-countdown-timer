// Local cinematic driver for the original native WebSling voxel core.
// Bundled as a separate entry; ordinary WebSling UI, services and saves are not used.
import { lotAt, variation, type Activity, type Lot } from "./itinerary";
import { eyeHeight, obstruction, station, travel, type Stance } from "./footing";
import { design, residences, monuments } from "./architecture";
import { BLOCKS, player, terrain } from "@/config";
import hut from "@/data/blueprints/hut.json";
import tower from "@/data/blueprints/tower.json";
import { createGenContext } from "@/engine/gen/context";
import { heightAt } from "@/engine/gen/height";
import { dryGroundAt } from "@/engine/gen/desert";
import { snowyAt } from "@/engine/gen/snowy";
import { swampAt } from "@/engine/gen/swamp";
import { BlockType } from "@/types/game";
import { sceneryMesh as mesh, type MeshData } from "@/engine/mesh";
import { CHUNK, CHUNK_VOLUME } from "@/engine/chunk";
import { NativeTVCore } from "./core";
import { idleInput, type TVFrame, type TVVector } from "./protocol";

type Biome = "meadow" | "snowfield" | "desert";
type Placement = { p: number[]; t: number; panel?: number };
type Sample = TVFrame & { wildlife?: number[][]; lotSeed?: number; cut?: boolean; fragments?: Fragment[]; site?: Site; touring?: boolean; nextDesign?: number; kit?: ReturnType<typeof builderKit>; biome: Biome; activity: Activity; blocksPlaced: number; completed: number; overview: TVVector };
const worldOptions: Biome[] = ["meadow", "snowfield", "desert"];
const activityOptions: Activity[] = ["explore", "cabin", "tower", "barter"];
const builderSpeed = 1.7;
const placementInterval = 0.70 / builderSpeed;
type Run = {
  pace?: Schedule; shot?: number; stride?: number;
  supports?: {points:TVVector[]; under:BlockType[]};
  eye?: TVVector; eyeSite?: number; fragments: Fragment[]; nextFragmentID: number; seed: number;
  tool: Tool; hunger: number; meals: number; mealAt: number; action?: Action; inventory: number[]; stock:number[];
  site?: Site; built: Set<string>;
  slots: number[]; lastEdit?: number; work: number;
  firstPerson: boolean; aim: TVVector;
  core: NativeTVCore; biome: Biome; activity: Activity;
  x: number; y: number; z: number; elapsed: number; nextBlock: number; blocksPlaced: number;
  projects: { focus: TVVector; queue: Placement[] }[]; completed: number;
  visible: Set<string>; coldStart: TVFrame["chunks"]; focus: TVVector;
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

function stalk(id:BlockType) {
  return id===BlockType.Cactus || id===BlockType.SugarCane || id===BlockType.Bamboo;
}

// Clear a stalk on the approach top-down. For a wall or hillside the
// planner will find a better vantage point without excavating the scenery.
function clearStalk(edit:Placement, aim:TVVector, read:(x:number,y:number,z:number)=>BlockType) {
  const eye:TVVector=[aim[0],aim[1]-.5+eyeHeight,aim[2]+3];
  const hit=obstruction(eye,aim,read);
  const approach=hit && stalk(read(...hit)) ? hit : undefined;
  const [x,y,z]=approach ?? (edit.p as TVVector);
  let top=y;
  // A hillside can have a cactus growing directly over a planned cut.
  if (!approach && stalk(read(x,y+1,z))) top++;
  const id=read(x,top,z);
  if (!stalk(id)) return;
  while (read(x,top+1,z)===id) top++;
  if (!approach && edit.t===BlockType.Air && top===y) return;
  return [x,top,z] as TVVector;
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
  const eye: TVVector=[x,y+eyeHeight,z];
  const previous=run.eye;
  // External world edits can invalidate an otherwise clear stance.
  while (!openEye(run,eye)) eye[1]=Math.floor(eye[1]+0.28)+1+eyeHeight;
  if (eye[1]!==y+eyeHeight) {
    const aim=frame.touring ? frame.overview : run.firstPerson ? run.aim : run.focus;
    frame.pitch=Math.atan2(aim[1]-eye[1],Math.hypot(x-aim[0],z-aim[2]));
  }
  frame.position=[x,eye[1]-eyeHeight,z];
  frame.cut=eye[1]!==y+eyeHeight || !previous || run.completed!==run.eyeSite || !clearSweep(run,previous,eye);
  run.eye=eye;
  run.eyeSite=run.completed;
  frame.fragments=run.fragments;
  for (const id of frame.removedChunks) run.visible.delete(id);
  for (const chunk of frame.chunks) run.visible.add(chunk.id);
  return frame;
}

// A covered floor and an uninterrupted two-block opening are required.
// Probe from the middle out so a window or a gap under an eave never wins.
// All three legs, including the dolly from the exterior framing, are swept
// with the same padded eye as gameplay. Reverse exactly those legs to leave.
function interior(run: Run, end: TVVector) {
  if (!run.site || !run.completed || !run.built.size) return undefined;
  const {center,radius}=run.site;
  const authored = (x:number,y:number,z:number) => run.built.has([x,y,z].join(","));
  const floor = [...run.built].map(key=>key.split(",").map(Number) as TVVector)
    .filter(([x,y,z])=> y < center[1] && [3,4,5,6,7,8].some(h=>authored(x,y+h,z)));
  const rank = ([x,y,z]:TVVector) => Math.hypot(x+.5-center[0],z+.5-center[2]) + .2*(center[1]-y);
  floor.sort((a,b)=>rank(a)-rank(b));
  for (const [x,y,z] of floor.slice(0,256)) {
    const room: TVVector=[x+.5,y+2.42,z+.5];
    if (!openEye(run,room)) continue;
    for (const [dx,dz] of [[0,1],[1,0],[-1,0],[0,-1]] as const) {
      // Require space to see into the room beyond the end of the move.
      const front: TVVector=[room[0]-dx*1.45,room[1],room[2]-dz*1.45];
      const porch: TVVector=[room[0]+dx*(radius+2),room[1],room[2]+dz*(radius+2)];
      if (!clearSweep(run,front,room) || !clearSweep(run,room,porch)) continue;
      const low: TVVector=[room[0],y+1.44,room[2]];
      if (!clearSweep(run,low,[porch[0],low[1],porch[2]]) || !clearSweep(run,end,porch)) continue;
      return {porch,room,heading:Math.atan2(dx,dz)};
    }
  }
  return undefined;
}

// Choose a clear final framing and a safe path through the actual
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
    const pose={end,yaw,pitch,detail:start,tour:interior(run,end)};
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

const mealDuration=3.25, swapDuration=1.65;
type Loadout = { slots:number[]; inventory:number[]; hunger:number };
type Break = Loadout & { begin:number; action:Action };
type Change = { p:TVVector; t:BlockType; before:BlockType; wasBuilt:boolean; meta?:Record<string,unknown> };
type Swing = Loadout & {
  stance:Stance; shot:number; depart:number;
  at:number; project:number; aim:TVVector; changes:Change[]; breaks:Break[]; tool:Tool;
};
type Schedule = {
  seed:number; duration:number; remaining:number; lot:Lot;
  swings:Swing[]; cursor:number; buildTime:number;
};

// Compile one lot, never the whole countdown. A sparse overlay lets us check
// sight lines, even for an obstructing stalk that will be mined in a later row.
// No world writes, frame simulation or intermediate meshes during planning.
function schedule(run:Run, seed:number, duration:number, lot:Lot):Schedule {
  const world=run.core.world, staged=new Map<string,BlockType>();
  const read=(x:number,y:number,z:number)=>staged.get([x,y,z].join(",")) ?? world.getBlock(x,y,z);
  const swings:Swing[]=[];
  let {slots,inventory,hunger,mealAt,meals,tool}=run;
  let time=run.nextBlock-placementInterval;
  for (const [project,{queue}] of run.projects.entries()) {
    for (let i=0;i<queue.length;) {
      const edit=queue[i]!;
      const aim=edit.p.map(v=>v+.5) as TVVector;
      // Clear vegetation along the approach before choosing a stance.
      const blocked=clearStalk(edit,aim,read);
      const end=i+batchSize(queue,i);
      const batch=blocked ? [{p:blocked,t:BlockType.Air}] : queue.slice(i,end);
      const offset=i;
      if (!blocked) i=end;
      const changes:Change[]=[];
      for (const {p,t} of batch) {
        const point=p as TVVector, key=p.join(","), before=read(...point);
        if (t===before) continue;
        const wasBuilt=staged.has(key) ? before!==BlockType.Air : run.built.has(key);
        const meta=t===BlockType.Air ? world.getMeta(...point) : undefined;
        changes.push({p:point,t,before,wasBuilt,meta});
        if (t===BlockType.Air) tool=toolFor(before);
      }
      if (!changes.length) continue;
      const breaks:Break[]=[];
      function pause(action:Action) {
        breaks.push({begin:time+.16,action,slots,inventory,hunger});
        time+=action.duration;
      }
      if (hunger>=mealAt) {
        const snack=snacks[(run.seed+meals*13)%snacks.length]!;
        pause({progress:0,duration:mealDuration,snack,slot:slots.length-1});
        hunger=0;
        mealAt=48+(run.seed+(++meals)*17)%21;
      }
      if (!blocked) {
        for(let trade=swapFor(queue,slots,offset);trade;trade=swapFor(queue,slots,offset)) {
          pause({progress:0,duration:swapDuration,...trade});
          // Share the same snapshot across all swings until the next exchange.
          const src=inventory.indexOf(trade.incoming);
          if (src<0) throw new Error("Missing inventory stack");
          inventory=inventory.slice();
          slots=slots.slice();
          inventory[src]=slots[trade.slot]!;
          slots[trade.slot]=trade.incoming;
        }
      }
      // Aim at the actual obstruction or front face of a harbour panel.
      const face=changes.reduce((a,b)=>b.p[2]>a.p[2] || (b.p[2]===a.p[2] && b.p[1]>a.p[1]) ? b : a);
      const target=face.p.map(n=>n+.5) as TVVector;
      const prev=swings[swings.length-1];
      const stance=station(read,changes,target,prev?.stance);
      for (const change of changes) staged.set(change.p.join(","),change.t);
      const linked=prev?.project===project && stance.linked;
      const shot=linked ? prev.shot : swings.length;
      const depart=time+(breaks.length ? .16 : .03);
      let span=placementInterval;
      if (linked) {
        const a=prev.stance.feet, b=stance.feet;
        const distance=Math.hypot(a[0]-b[0],a[2]-b[2]);
        const speed=duration ? player.walkSpeed : player.runSpeed/1.5;
        span=Math.max(span,depart-time+.03+distance/speed+(a[1]===b[1] ? 0 : .24));
      }
      time+=span;
      swings.push({at:time,project,aim:target,stance,depart,shot,changes,breaks,slots,inventory,hunger,tool});
      hunger++;
    }
  }
  return {seed,duration,remaining:lot.startsAt,lot,swings,cursor:0,
    buildTime:lot.span-Math.min(8,lot.span*.08)};
}

// Scaffolds are temporary equipment, never counted as authored blocks.
// Restore the original cells before an edit, seek, or dismantling.
function support(run:Run, points?:TVVector[]) {
  if (run.supports?.points===points) return;
  const world=run.core.world;
  if (run.supports) {
    const old=run.supports;
    old.points.forEach((p,i)=>world.setBlock(...p,old.under[i]!));
    run.supports=undefined;
  }
  if (points?.length) {
    run.supports={points,under:points.map(p=>world.getBlock(...p))};
    points.forEach((p,i)=>world.setBlock(...p,i ? BlockType.Fence : BlockType.Planks));
  }
}

// Maintain walking speed across successive equal steps in a straight row.
// Ease in or out at a corner, pause, jump or cut.
function straight(a?:Swing,b?:Swing,c?:Swing) {
  if (!a || !b || !c || a.shot!==c.shot || b.breaks.length || c.breaks.length) return false;
  const p=a.stance.feet,q=b.stance.feet,r=c.stance.feet;
  return p[1]===q[1] && q[1]===r[1] && (p[0]!==q[0] || p[2]!==q[2]) &&
    q[0]-p[0]===r[0]-q[0] && q[2]-p[2]===r[2]-q[2];
}

function follow(run:Run, prev:Swing|undefined, next:Swing, time:number) {
  const {swings,cursor}=run.pace!;
  const rollingIn=straight(swings[cursor-2],prev,next);
  const rollingOut=straight(prev,next,swings[cursor+1]);
  const begin=rollingIn ? prev!.at : next.depart;
  const end=rollingOut ? next.at : next.at-.03;
  const t=Math.max(0,Math.min(1,(time-begin)/(end-begin)));
  const from=prev && t<1 ? prev : next;
  const linked=from.shot===next.shot;
  const view=t>0 && (linked || t>=.25) ? next : from;
  if (view.shot!==run.shot) run.eye=undefined;
  run.shot=view.shot;
  support(run,view.stance.platform);
  run.stride=0;
  run.aim=view.aim;
  run.focus=view.stance.feet;
  if (!linked || from===next || !t) return;
  const a=from.stance.feet,b=next.stance.feet;
  const u=t*t*(3-2*t)+t*(1-t)*((rollingIn ? 1-t : 0)-(rollingOut ? t : 0));
  run.focus=a[1]===b[1] ? between(a,b,u) : travel(a,b,t);
  // Look independently of the feet, holding on the work during contact.
  const gaze=between(from.aim,next.aim,u);
  const feet=between(a,b,u);
  run.aim=[run.focus[0]+gaze[0]-feet[0],gaze[1],run.focus[2]+gaze[2]-feet[2]];
  const walk=Math.hypot(b[0]-a[0],b[2]-a[2]);
  if (walk) run.stride=Math.sin(t*Math.PI)*Math.sin(u*walk*Math.PI)*(cursor%2 ? 1 : -1);
}

// Apply only the edits crossed by the playhead. Reversing a market trade
// restores the previous goods; reversing a dig restores the original terrain.
function positionBuilder(run:Run, remaining:number, jump:boolean) {
  const pace=run.pace!, {swings,lot,buildTime}=pace;
  const last=swings[swings.length-1]!;
  const age=Math.max(0,lot.startsAt-remaining);
  const time=!pace.duration ? age : age>=buildTime ? last.at+(age-buildTime) : last.at*(age/buildTime);
  const broken:TVVector[]=[];
  pace.remaining=remaining;
  if (jump) {
    run.eye=undefined;
    run.fragments=[];
  }
  function apply(swing:Swing, forward:boolean) {
    for(const {p,t,before,wasBuilt,meta} of swing.changes) {
      const world=run.core.world;
      const live=t===BlockType.Air && forward && !jump ? world.getBlock(...p) : before;
      world.setBlock(...p,forward ? t : before);
      if (!forward && meta) world.setMeta(...p,meta);
      const key=p.join(",");
      if (forward ? t!==BlockType.Air : wasBuilt) run.built.add(key);
      else run.built.delete(key);
      if (t!==BlockType.Air) {
        run.blocksPlaced+=forward ? 1 : -1;
        run.stock[t]=run.stock[t]!+(forward ? -1 : 1);
      } else if (forward && !jump) {
        run.work=pace.cursor;
        swing.tool=toolFor(live);
        fracture(run,p,live);
        broken.push(p);
      }
    }
  }
  if ((pace.cursor && swings[pace.cursor-1]!.at>time) || (swings[pace.cursor] && swings[pace.cursor]!.at<=time)) support(run);
  while(pace.cursor && swings[pace.cursor-1]!.at>time) apply(swings[--pace.cursor]!,false);
  while(swings[pace.cursor] && swings[pace.cursor]!.at<=time) apply(swings[pace.cursor++]!,true);
  const prev=swings[pace.cursor-1], next=swings[pace.cursor];
  const pause=next?.breaks.find(b=>time<b.begin+b.action.duration);
  const kit=pause ?? next ?? last;
  run.slots=kit.slots;
  run.inventory=kit.inventory;
  run.hunger=kit.hunger+(next ? 0 : 1);
  run.action=pause && time>=pause.begin ? {...pause.action,progress:(time-pause.begin)/pause.action.duration} : undefined;
  run.tool=prev?.tool ?? "pickaxe";
  run.lastEdit=prev?.changes[0]!.t;
  run.completed=next?.project ?? run.projects.length;
  run.nextBlock=next?.at ?? last.at;
  run.elapsed=time;
  if (next) follow(run,prev,next,time);
  else support(run);
  return broken;
}

function stack(run:Run, id:number) {
  const {top,side}=BLOCKS[id as BlockType].textures;
  // Work through partial stacks first, then take fresh stacks of 64 from supplies.
  const left=run.stock[id] ?? 0;
  return {id,top,side,count:left>0 ? ((left-1)%64)+1 : 0};
}

// Slot zero is the clearing tool. Keep the other slots stable between edits.
function builderKit(run: Run) {
  const edit = run.pace?.swings[run.pace.cursor]?.changes[0];
  const upcoming = edit?.t;
  const until = run.nextBlock - run.elapsed;
  const since = run.pace && run.pace.cursor ? run.elapsed-run.pace.swings[run.pace.cursor-1]!.at : placementInterval-until;
  const recovering = run.lastEdit !== undefined && since < 0.16;
  const held = (recovering ? run.lastEdit : upcoming) ?? run.lastEdit ?? BlockType.Air;
  const action = run.action;
  const target = edit?.p;
  const tool = !recovering && upcoming===BlockType.Air && target ?
    toolFor(run.core.world.getBlock(target[0]!,target[1]!,target[2]!)) : run.tool;
  // Ease into contact and recover on the same clock as the voxel edit, including pause.
  const reach = recovering ? 1 - since / 0.16 : upcoming === undefined ? 0 : Math.max(0, 1 - until / 0.18);
  return {
    tool, stride:run.stride ?? 0, slots: run.slots.map(id=>id===BlockType.Air ? null : stack(run,id)),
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
    frame.chunks=[...new Map([...run.coldStart,...frame.chunks].map(c=>[c.id,c])).values()];
    run.coldStart = [];
  }
  // Keep streaming centred on the site while the builder moves so distant
  // parts of the project stay loaded during the tour and on a rewind.
  const current = run.projects[run.completed];
  if (run.firstPerson && !current) {
    const {center, radius, height, index} = run.site ?? {center:[run.x,run.y+2,run.z] as TVVector, radius:12, height:6, index:-1};
    const age = Math.max(0,run.elapsed-run.nextBlock);
    const yaw = 0.42 + age*(index===29 ? 0.065 : 0.12);
    const distance = index===29 ? radius*1.52 : Math.max(radius*1.85, height*1.30);
    const rise = index===29 ? radius*0.48 : Math.max(radius*0.92,height*0.30);
    const position: TVVector = [center[0]+distance*Math.sin(yaw),center[1]+rise-1.6,center[2]+distance*Math.cos(yaw)];
    // For an untimed route the native controller advances the landscape
    // seed after the tour. Only architectural activities use the design ID.
    const next = !run.site ? 0 : run.activity === "cabin" ? (index+1)%residences.length :
      residences.length + (index-residences.length+1)%monuments.length;
    return {...frame, position, yaw, pitch:-Math.atan2(rise,distance), kit:builderKit(run),
      touring:true, nextDesign:!run.pace?.duration && age>=18 ? next : undefined, site:run.site,
      completed: run.completed, overview:center, target:null, remotes:[], notice:null,
      biome:run.biome, activity:run.activity, blocksPlaced:run.blocksPlaced};
  }
  if (run.firstPerson) {
    const dx = run.focus[0]-run.aim[0], dz = run.focus[2]-run.aim[2];
    const pitch = Math.atan2(run.aim[1] - run.focus[1] - eyeHeight, Math.hypot(dx,dz));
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

// Follow the perimeter around corners instead of shuttling across an
// empty room at the end of every row. Retain the original order on ties.
function byLayer<T>(pieces:T[], point:(piece:T)=>number[]) {
  const ordered:T[]=[];
  for (let i=0;i<pieces.length;) {
    const row=point(pieces[i]!)[1];
    let end=i+1;
    while(end<pieces.length && point(pieces[end]!)[1]===row) end++;
    const pending=pieces.slice(i,end);
    while(pending.length) {
      const prev=ordered[ordered.length-1];
      let best=0,distance=Infinity;
      if (prev) {
        const origin=point(prev);
        for (let j=0;j<pending.length;j++) {
          const p=point(pending[j]!);
          const d=(p[0]!-origin[0]!)**2+(p[2]!-origin[2]!)**2;
          if (d<distance) { distance=d; best=j; }
        }
      }
      ordered.push(pending.splice(best,1)[0]!);
    }
    i=end;
  }
  return ordered;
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
      if (core.world.getBlock(x+i,y+1+j,z+k)===t) continue;
      const panel=Math.floor((j+1)/3)*1000+Math.floor((k+25)/3)*32+Math.floor((i+37)/3);
      if (!panels.has(panel)) panels.set(panel,[]);
      panels.get(panel)!.push({p:[x+i,y+1+j,z+k],t,panel});
    }
    const cells=[...panels].map(([id,edits])=>({edits,p:[id%1000%32,Math.floor(id/1000),Math.floor(id%1000/32)]}));
    const queue = byLayer(cells,c=>c.p).flatMap(c=>c.edits);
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
      if (stalk(t)) {
        if (!stalks.has(k)) stalks.set(k,[]);
        stalks.get(k)!.push({p:[X,j,Z],t:BlockType.Air});
      } else core.world.setBlock(X,j,Z,BlockType.Air);
    }
  }
  for (const {p:[i,j,k],t} of byLayer(edits,e=>e.p)) {
    if (stalks.has(k)) {
      queue.push(...stalks.get(k)!);
      stalks.delete(k);
    }
    queue.push({p:[x+i,y+1+j,z+k],t});
  }
  for (const row of stalks.values()) queue.push(...row);
  return {site,queue};
}

function start(seedText: string, world: string, task: string, firstPerson: boolean, selection?: string, duration?:string, clock?:string): Sample {
  const seconds=duration===undefined ? 0 : Number(duration);
  const remaining=clock===undefined ? seconds : Number(clock);
  if (!Number.isFinite(seconds) || seconds<0 || !Number.isFinite(remaining) || remaining<0)
    throw new Error("Invalid countdown");
  const root = Number(seedText);
  if (!Number.isInteger(root) || root < 0 || root > 0xffffffff ||
      !(world === "surprise" || worldOptions.includes(world as Biome)) ||
      !(task === "surprise" || activityOptions.includes(task as Activity))) throw new Error("Invalid timer world");
  const biome = world === "surprise" ? worldOptions[root % worldOptions.length]! : world as Biome;
  const activity = task === "surprise" ? activityOptions[Math.floor(root / 7) % activityOptions.length]! : task as Activity;
  const project = seconds && firstPerson ? lotAt(root,activity,seconds,remaining) : undefined;
  const seed = project?.seed ?? root;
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
    // Short timers need fewer stops to keep walking and trades legible.
    // A full route visits all nine shape/colour combinations exactly once.
    const stops=project ? Math.max(1,Math.floor(project.span/(activity==="barter" ? 16.5 : 7))) : sites.length;
    for (const [index, [dx,dz]] of sites.slice(0,stops).entries()) {
      const style=(variation(seed)+index*4)%9;
      const profile=firstPerson ? style%3 : 0;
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
          queue.push({p:[tx,h+1,tz],t:B.Air}, {p:[tx,h,tz],t:B.VillagePath});
        }
        put(0,0,0,B.StoneBricks); put(0,1,0,B.Log); put(0,2,0,B.Lamp);
        const gem=firstPerson ? [B.GoldBlock,B.DiamondBlock,B.EmeraldBlock][Math.floor(style/3)]! :
          index%2 ? B.GoldBlock : B.DiamondBlock;
        if (profile===1) {
          put(-1,2,0,B.Wool); put(1,2,0,B.Wool); put(0,3,0,gem);
        } else if (profile===2) {
          put(0,3,0,B.Log); put(0,4,0,gem); put(-1,4,0,B.Wool); put(-2,4,0,B.Wool);
        } else {
          put(1,2,0,gem); put(1,1,0,B.Wool);
        }
      } else {
        const towerFirst = activity === "tower";
        const tall = activity !== "barter" && (index%3 === 0 ? towerFirst : !towerFirst);
        const half = tall ? 1 : 2;
        // Cut into high ground and support the low corners before adding walls.
        for (let i=-half; i<=half; i++) for (let k=-half; k<=half; k++) {
          const h = heightAt(cx+i,cz+k,context);
          for (let j=h+1; j<base; j++) put(i,j-base,k,B.Stone);
          for (let j=h; j>=base; j--) put(i,j-base,k,B.Air);
        }
        if (activity === "barter") {
          // A travelling market. Each offer crosses the counter, is spent,
          // and leaves a different stack of goods on the display side.
          for (let i=-2;i<=2;i++) put(i,0,0,B.Planks);
          for (const i of [-2,2]) for (let j=1;j<=3;j++) put(i,j,0,B.Log);
          const cloth=firstPerson ? [B.CrimsonPlanks,B.WarpedPlanks,B.HayBale][Math.floor(style/3)]! :
            index%2 ? B.CrimsonPlanks : B.WarpedPlanks;
          for (let k=-1;k<=1;k++) for (let i=-2;i<=2;i++) {
            const rise=profile===1 ? 2-Math.abs(i) : profile===2 && Math.abs(i)===2 ? 1 : 0;
            for (let j=0;j<rise;j++) put(i,4+j,k,cloth);
            put(i,4+rise,k,i%2 ? B.Wool : cloth);
          }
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
    if (!site) {
      core.position.set(x+0.5,y+2.15,z+0.5);
      // Freeze terrain under every stop before compiling the timed route.
      if (firstPerson) {
        for (let n=0;n<27;n++) core.step(0,idleInput());
        // Prepare a narrow clearing at each market or trail stop. Keep the
        // terrain and stalks to mine, but don't bury work inside tree crowns.
        const cleared=new Set<string>();
        for (const {queue} of projects) for (const edit of queue) {
          const [i,,k]=edit.p as TVVector;
          for (let X=i-1;X<=i+1;X++) for (let Z=k-1;Z<=k+1;Z++) {
            const key=X+","+Z;
            if (cleared.has(key)) continue;
            cleared.add(key);
            const floor=heightAt(X,Z,context);
            for (let j=floor+1;j<=floor+16;j++) {
              const id=core.world.getBlock(X,j,Z);
              if (id!==B.Air && !stalk(id) && BLOCKS[id]?.breakable) core.world.setBlock(X,j,Z,B.Air);
            }
          }
        }
      }
    }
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
      blocksPlaced: 0, projects, completed: 0, focus: [...first.focus],
      visible: new Set(), coldStart };
    const wildlife=wildlifePaths(game);
    if (firstPerson) {
      game.pace=schedule(game,root,seconds,project ?? {ordinal:0,seed,span:0,startsAt:0});
      positionBuilder(game,remaining,true);
    }
    const initial=present(game);
    initial.wildlife=wildlife;
    initial.lotSeed=seed;
    return initial;
  } catch (error) { core.dispose(); throw error; }
}

function step(dtText: string, clock?:string): Sample {
  const run = game;
  if (!run) throw new Error("No local world");
  const dt = Number(dtText);
  if (!Number.isFinite(dt) || dt < 0 || dt > 0.075) throw new Error("Invalid local world step");
  let broken:TVVector[]=[];
  if (run.pace && !run.pace.duration) {
    advanceFragments(run,dt);
    broken=positionBuilder(run,-(run.elapsed+dt),false);
  } else if (run.pace) {
    const {remaining,lot,duration,seed}=run.pace;
    const now=clock===undefined ? Math.max(0,remaining-dt) : Number(clock);
    if (!Number.isFinite(now) || now<0) throw new Error("Invalid countdown");
    const end=lot.startsAt-lot.span;
    if (now>lot.startsAt || (end>1e-6 && now<=end)) {
      return start(String(seed),run.biome,run.activity,true,"",String(duration),String(now));
    }
    const delta=remaining-now;
    const jump=delta<0 || delta>.5;
    if (!jump) advanceFragments(run,delta);
    broken=positionBuilder(run,now,jump);
  } else {
    advanceFragments(run,dt);
    advanceSpectator(run,dt);
  }
  run.core.step(0,idleInput());
  const frame=present(run);
  for (const point of broken) frame.events.push({kind:"break",point});
  return frame;
}

function advanceSpectator(run:Run,dt:number) {
  run.elapsed+=dt;
  const project=run.projects[run.completed];
  if (!dt || !project || run.elapsed<run.nextBlock) return;
  const batch=run.activity==="barter" ? (project.queue.length<=15 ? 1 : 5) : run.activity==="explore" ? 2 : 8;
  for (const {p,t} of project.queue.splice(0,batch)) {
    if (run.core.world.setBlock(...p as TVVector,t as BlockType) && t!==BlockType.Air) {
      run.blocksPlaced++;
      run.built.add(p.join(","));
    }
  }
  run.nextBlock=run.elapsed+.18;
  if (!project.queue.length) {run.completed++; run.nextBlock+=.85;}
}

// The landscape and the build share chunk meshes. Remove only natural
// decoration in resident chunks. The built set protects matching materials
// placed by the builder, including logs, flowers and garden hedges.
const props = new Set<BlockType>([
  BlockType.TallGrass, BlockType.Flower, BlockType.Log, BlockType.Leaves, BlockType.Sapling,
  BlockType.Cactus, BlockType.SugarCane, BlockType.Bamboo, BlockType.LilyPad, BlockType.Vine,
  BlockType.BrownMushroom, BlockType.RedMushroom, BlockType.MushroomStem, BlockType.DeadBush,
  BlockType.Pumpkin, BlockType.Melon
]);
function dismantle() {
  if (!game) throw new Error("No local world");
  support(game);
  const {core,built}=game;
  const groups = new Map<BlockType, TVVector[]>();
  for (const {chunkId,position:[x,y,z],blocks} of core.world.chunks.values()) {
    // Terrain can be generated several frames ahead of its first visible mesh.
    if (!game.visible.has(chunkId)) continue;
    for (let i=0;i<blocks.length;i++) {
      const id=blocks[i] as BlockType;
      if (!id || !props.has(id)) continue;
      const p:TVVector=[x+i%CHUNK,y+Math.floor(i/(CHUNK*CHUNK)),z+Math.floor(i/CHUNK)%CHUNK];
      if (built.has(p.join(","))) continue;
      if (!groups.has(id)) groups.set(id,[]);
      groups.get(id)!.push(p);
      core.world.setBlock(...p,BlockType.Air);
    }
  }
  const chunks: TVFrame["chunks"]=[];
  // Drain pending boundary remeshes without ticking the simulation.
  for (let i=0;i<256;i++) {
    const update=core.frame().chunks;
    if (!update.length) break;
    chunks.push(...update.filter(c=>game!.visible.has(c.id)));
  }
  const wire = (m: MeshData) => ({
    positions:[...m.positions], normals:[...m.normals], colors:[...m.colors],
    layers:[...m.layers], uvs:[...m.uvs], indices:[...m.indices]
  });
  const pieces = [...groups].map(([id,positions])=>{
    const blocks=new Uint8Array(CHUNK_VOLUME);
    blocks[0]=id;
    const shape=mesh({blocks,neighbors:{px:null,nx:null,py:null,ny:null,pz:null,nz:null}});
    return {id,positions,opaque:wire(shape.opaque),transparent:wire(shape.transparent)};
  });
  const intact = [...built].every(key=>core.world.getBlock(...key.split(",").map(Number) as TVVector)!==BlockType.Air);
  return {chunks,pieces,retained:built.size,intact};
}

const offline = {
  reveal: () => shell(reveal),
  dismantle: () => shell(dismantle),
  start: (seed: string, world: string, task: string, view?: string, selection?: string, duration?:string, clock?:string) => shell(() => start(seed, world, task, view === "builder", selection,duration,clock)),
  step: (dt:string, clock?:string) => shell(() => step(dt,clock)),
};
(globalThis as unknown as { WebslingTV: typeof offline }).WebslingTV = offline;
