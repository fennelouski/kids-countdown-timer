// Feet are centred over a full block. The native bridge adds eye height.
import { BLOCKS, items, player } from "@/config";
import { BlockType as B } from "@/types/game";
import type { TVVector as V } from "./protocol";

type Read = (x:number,y:number,z:number)=>B;
type Cell = {p:V};
export type Stance = { feet:V; platform?:V[]; linked:boolean; facing:number };
export const eyeHeight = 1.6;
const empty = (id:B) => id===B.Air || !!BLOCKS[id]?.invisibleInMesh;
const passable = (id:B) => empty(id) || (BLOCKS[id]?.shape==="flat" && !BLOCKS[id]?.solid);
const solid = (id:B) => BLOCKS[id]?.solid && BLOCKS[id]?.shape==="cube";
const safeFloor = (id:B) => solid(id) && id!==B.Cactus;

// Walk the ray up to but not into the work cell. A wall may hide the
// centre of a recessed block but leave a clear shot at its upper face.
export function obstruction(eye:V, aim:V, read:Read) {
  const cell=eye.map(Math.floor) as V, end=aim.map(Math.floor);
  const delta=aim.map((n,i)=>n-eye[i]!);
  const dir=delta.map(Math.sign);
  const step=delta.map(n=>n===0 ? Infinity : 1/Math.abs(n));
  const edge=delta.map((n,i)=>n===0 ? Infinity : (cell[i]!+(n>0 ? 1 : 0)-eye[i]!)/n);
  while(cell[0]!==end[0] || cell[1]!==end[1] || cell[2]!==end[2]) {
    if (solid(read(...cell))) return cell;
    const t=Math.min(...edge);
    if (t>=1) break;
    for (let i=0;i<3;i++) if (edge[i]!<=t+1e-9) {
      cell[i]=cell[i]!+dir[i]!;
      edge[i]=edge[i]!+step[i]!;
    }
  }
}

// Prefer looking across a row from three blocks away. Test cheaper
// candidates first so plain floor edits need only a few world queries.
const offsets:{x:number;z:number;cost:number}[]=[];
for(let x=-4;x<=4;x++) for(let z=-4;z<=4;z++) {
  const d=Math.hypot(x,z);
  if(d>items.reach || !d) continue;
  offsets.push({x,z,cost:Math.abs(d-3)*1.3 + (1-z/d)*3.6});
}
offsets.sort((a,b)=>a.cost-b.cost);

function platform(x:number,y:number,z:number,read:Read) {
  const stack:V[]=[];
  for(let j=y-1;j>=y-48;j--) {
    const id=read(x,j,z);
    if (safeFloor(id)) return stack;
    if (!(passable(id) || id===B.Water)) break;
    stack.push([x,j,z]);
  }
}

export function station(read:Read, changes:Cell[], aim:V, prior?:Stance):Stance {
  const [x,y,z]=aim.map(Math.floor) as V;
  let best:Stance|undefined, score=Infinity;
  const previous=prior?.feet;
  // A placement cannot pass through the player or remove their footing.
  const occupies=(i:number,j:number,k:number)=>changes.some(({p})=>
    p[0]===i && p[2]===k && p[1]>=j-1 && p[1]<=j+1);

  function choose(temporary:boolean) {
    for(const offset of offsets) {
      if (offset.cost>=score) break;
      const i=x+offset.x,k=z+offset.z;
      const dx=previous ? i+.5-previous[0] : 0, dz=previous ? k+.5-previous[2] : 0;
      const walk=Math.hypot(dx,dz);
      const facing=Math.atan2(offset.x,offset.z);
      const turn=prior ? 1-Math.cos(facing-prior.facing) : 0;
      const base=offset.cost+Math.min(5,walk*.74)+turn*3;
      if (base>=score) continue;
      for (const dy of (temporary ? [0,-1,1] : [0,-1,1,-2,-3,2,-4,-5])) {
        const j=y+dy;
        const rise=previous ? Math.abs(j-previous[1]) : 0;
        const cost=base+Math.abs(dy)*.55+Math.min(3,rise*.95);
        if (cost>=score || Math.hypot(offset.x,offset.z,j+eyeHeight-aim[1])>items.reach) continue;
        if (!temporary && !safeFloor(read(i,j-1,k))) continue;
        if (!passable(read(i,j,k)) || !empty(read(i,j+1,k)) || occupies(i,j,k)) continue;
        const eye:V=[i+.5,j+eyeHeight,k+.5];
        if (obstruction(eye,aim,read)) continue;
        const post=temporary ? platform(i,j,k,read) : undefined;
        if (temporary && (!post || post.some(([x,y,z])=>changes.some(c=>
          c.p[0]===x && c.p[1]===y && c.p[2]===z)))) continue;
        const feet:V=[i+.5,j,k+.5];
        const linked=!!prior && !prior.platform && !post && turn<1.1 && canWalk(prior.feet,feet,read);
        const total=cost+(prior && !linked ? 7 : 0);
        if(total>=score) continue;
        best={feet,platform:post,linked,facing};
        score=total;
      }
    }
  }
  choose(false);
  if (!best) {
    aim[1]=y+.98;
    choose(false);
  }
  if (!best) {
    aim[1]=y+.5;
    choose(true);
  }
  if (!best) {
    aim[1]=y+.98;
    choose(true);
  }
  if (!best) throw Error("No footing for "+[x,y,z]);
  return best;
}

const arc=Math.pow(Math.sqrt(player.jumpHeight)+Math.sqrt(player.jumpHeight-1),2);

export function travel(a:V,b:V,t:number):V {
  const rise=b[1]-a[1];
  // Clear the lip before crossing onto a step. Descending follows the
  // same trajectory backwards. A one-block jump peaks at 1.25 m.
  const f=rise<0 ? 1-t : t;
  const along=rise===0 ? t : Math.max(0,(f-.30)/.70);
  const u=along*along*(3-2*along), v=rise<0 ? 1-u : u;
  return [a[0]+(b[0]-a[0])*v,a[1]+rise*t+(rise ? arc*t*(1-t) : 0),a[2]+(b[2]-a[2])*v];
}

// A continuous move needs a clear body sweep, not just a clear eye.
// A distant work face, gap or closed wall starts a new shot.
function canWalk(from:V,to:V,read:Read) {
  const rise=Math.abs(from[1]-to[1]);
  const distance=Math.hypot(from[0]-to[0],from[2]-to[2]);
  if (!distance) return !rise;
  if (rise>player.stepHeight || distance>(rise ? 1.5 : 4)) return false;
  const steps=Math.ceil(distance/.12);
  const r=player.capsule.radius;
  for(let n=1;n<steps;n++) {
    const [x,y,z]=travel(from,to,n/steps);
    if (!rise && !safeFloor(read(Math.floor(x),y-1,Math.floor(z)))) return false;
    for(let i=Math.floor(x-r);i<=x+r;i++) for(let k=Math.floor(z-r);k<=z+r;k++)
      for(let j=Math.floor(y);j<y+eyeHeight+.28;j++) {
        const id=read(i,j,k);
        if (j<=y ? !passable(id) : !empty(id)) return false;
      }
  }
  return true;
}
