// Local coordinates: +Z is the entrance. A plan contains only the final
// material at each address. Build back to front so we can see into the rooms.
import { BlockType as B } from "@/types/game";
import { variation } from "./itinerary";

export const residences = [
  "Honeycomb Cottage", "Saltwind Casita", "Fern Library", "Rosewater Court", "Sunroom House",
  "Copper Mill", "Bluebell Chalet", "Apple Barn", "Cedar Lantern", "Slate Lodge",
  "Juniper Twins", "Marigold Hall", "Heather Grange", "Silkwood Manor", "Alpine Retreat",
  "Lagoon Villa", "Sunset Lido", "Moonlight Baths",
  "Citadel of Roses", "Jade Keep", "Golden Orchard",
];
export const monuments = [
  "Eiffel Tower", "Taj Mahal", "Great Pyramid of Giza", "El Castillo at Chichén Itzá",
  "Colosseum", "Great Wall at Badaling", "Great Torii of Itsukushima",
  "Elizabeth Tower", "Sydney Opera House",
];

export type Edit = { p: [number, number, number]; t: B };
type Palette = [B, B, B, B]; // plaster, posts, roof, trim
const palettes: Palette[] = [
  [B.SmoothSandstone,B.Log,B.Bricks,B.HayBale],
  [B.Calcite,B.StrippedLog,B.WarpedPlanks,B.Prismarine],
  [B.Planks,B.Log,B.MossBlock,B.StoneBricks],
  [B.PolishedGranite,B.CrimsonStem,B.CrimsonPlanks,B.QuartzBlock],
  [B.QuartzBlock,B.Basalt,B.CopperBlock,B.GoldBlock],
  [B.Bricks,B.Log,B.CopperBlock,B.SmoothSandstone],
  [B.Calcite,B.WarpedStem,B.Prismarine,B.BlueIce],
  [B.CrimsonPlanks,B.StrippedLog,B.DeepslateTiles,B.BoneBlock],
  [B.BambooBlock,B.Log,B.RedNetherBricks,B.Shroomlight],
  [B.StoneBricks,B.Basalt,B.DeepslateTiles,B.PolishedDiorite],
  [B.SmoothSandstone,B.Log,B.WarpedPlanks,B.Calcite],
  [B.RedSandstone,B.StrippedLog,B.Bricks,B.GoldBlock],
  [B.Calcite,B.CrimsonStem,B.PurpurBlock,B.PurpurPillar],
  [B.BoneBlock,B.Log,B.Blackstone,B.CopperBlock],
  [B.Planks,B.StrippedLog,B.DeepslateTiles,B.SnowBlock],
  [B.QuartzBlock,B.WarpedStem,B.WarpedPlanks,B.SeaLantern],
  [B.SmoothSandstone,B.Granite,B.RedNetherBricks,B.GoldBlock],
  [B.Calcite,B.Basalt,B.Prismarine,B.AmethystBlock],
  [B.StoneBricks,B.Log,B.CrimsonPlanks,B.ChiseledStoneBricks],
  [B.BoneBlock,B.WarpedStem,B.Prismarine,B.GoldBlock],
  [B.SmoothSandstone,B.PolishedGranite,B.CopperBlock,B.GoldBlock],
];

class Plan {
  cells = new Map<string, Edit>();
  put(x: number, y: number, z: number, t: B) {
    const key = [x,y,z].join(",");
    if (t === B.Air) this.cells.delete(key);
    else this.cells.set(key, {p:[x,y,z], t});
  }
  box(x: number, y: number, z: number, X: number, Y: number, Z: number, t: B) {
    for (let j=y;j<=Y;j++) for (let k=z;k<=Z;k++) for (let i=x;i<=X;i++) this.put(i,j,k,t);
  }
  post(x: number, z: number, bottom: number, top: number, t: B) {
    this.box(x,bottom,z,x,top,z,t);
  }
  rim(x: number, y: number, z: number, X: number, Z: number, t: B) {
    for (const i of [x,X]) this.box(i,y,z,i,y,Z,t);
    for (const k of [z,Z]) this.box(x,y,k,X,y,k,t);
  }
  terrace(x: number, z: number, w: number, d: number, y: number, t: B) {
    this.box(x-w,y,z-d,x+w,y,z+d,t);
  }
}
const signs = [-1,1];

// A flat deck, swept corners, a ridged cap or a pyramid. Return the actual
// summit so the finial, flag or light stays attached to every roof.
function crown(a: Plan, x: number, z: number, y: number, r: number, profile: number, roof: B, trim: B) {
  a.terrace(x,z,r,r,y,roof);
  if (!profile) return y;
  if (profile===1) {
    for (const s of signs) for (const t of signs) a.put(x+s*r,y+1,z+t*r,trim);
  }
  for (let i=1;i<=r;i++) {
    a.terrace(x,z,r-i,profile===2 ? r : r-i,y+i,i===r ? trim : roof);
  }
  return y+r;
}

function home(a: Plan, id: number, variant: number) {
  const [wall,beam] = palettes[id]!;
  const [,,roof,trim] = palettes[(id+Math.floor(variant/5))%palettes.length]!;
  const timber = id >= 5, family = id >= 10, resort = id >= 15, castle = id >= 18;
  const w = family ? 7 : 5 + id % 2, d = family ? 5 : 4;
  const style = (id+variant) % 5;
  // Chamfered corners, deep window seats, a continuous cornice and a front stoop.
  a.terrace(0,0,w,d,0,B.Planks);
  a.rim(-w,0,-d,w,d,beam);
  for (let y=1;y<=4;y++) {
    a.rim(-w,y,-d,w,d,y===4 ? beam : wall);
    for (const s of signs) {
      for (const r of signs) a.put(s*w,y,r*d,beam);
      for (let x=1;x<w;x++) for (const z of [-d,d]) {
        if (x===w-3 && timber) a.put(s*x,y,z,beam);
        else if ((x===w-1 || x===w-2 || (w>5 && x===2)) && (y===2 || y===3))
          a.put(s*x,y,z,B.Glass);
      }
      for (const z of [-d+2,-d+3,1,2]) if (y===2 || y===3) a.put(s*w,y,z,B.Glass);
      if (timber) for (const z of [-d,0,d]) a.put(w*s,y,z,beam);
      a.put(s,y,d,y===3 ? B.Lamp : beam);
    }
  }
  a.post(0,d,1,2,B.Door);
  a.put(0,3,d,trim);
  a.box(-2,0,d+1,2,0,d+1,B.SmoothStone);
  a.box(-1,0,d+2,1,0,d+2,B.Slab);
  // Full-height partition with clear corridors. Bedrooms face the rear garden.
  a.box(1-w,1,-1,w-1,4,-1,wall);
  if (family) a.box(0,1,1-d,0,4,-2,beam);
  for (const s of family ? signs : [-1]) {
    a.post(s*2,-1,1,2,B.Door);
    a.put(s*(w-2),1,1-d,B.Bed);
    a.put(s*(w-2),1,2-d,B.Bed);
    a.put(s*(w-3),1,1-d,B.Barrel);
    a.put(s*(w-3),2,1-d,B.Lantern);
    a.post(s*(w-1),-2,1,2,B.Bookshelf);
    a.put(s*2,1,-2,B.Carpet);
  }
  if (!family) {
    a.box(1,1,1-d,w-1,2,1-d,B.Bookshelf);
    a.put(3,1,-2,B.Lectern);
  }
  // Dining table, two benches, hanging light and a separate fitted kitchen.
  const table = 2-w;
  a.box(table,1,1,table+1,1,2,B.StrippedLog);
  for (const z of [0,3]) a.box(table,1,z,table+1,1,z,B.Slab);
  a.put(table,3,1,B.Lantern);
  a.put(table,4,1,B.Chain);
  if (timber) {
    [B.Furnace,B.Smoker,B.Cauldron,B.CraftingTable].forEach((t,z)=>a.put(w-1,1,z,t));
    a.box(w-1,3,0,w-1,3,3,B.Barrel);
    a.box(w-3,1,1,w-3,1,2,B.PolishedDiorite);
    for (const x of [-w+2,0,w-2]) a.box(x,4,1-d,x,4,d-1,beam);
  } else a.put(w-2,1,1,B.Chest);

  if (!timber) {
    a.terrace(0,0,w+1,d+1,5,roof);
    if (style===0) { // sunflower awning and brick chimney
      if (id!==0) a.post(-3,-2,5,7,B.Bricks);
      for (let x=-3;x<=3;x++) a.put(x,4,d+1,x%2 ? trim : B.Wool);
    } else if (style===1) { // stepped adobe skyline
      a.rim(-w,6,-d,w,d,wall);
      for (const s of signs) a.box(s*4,7,-d,s*4,7,d,wall);
      a.box(-2,7,d,2,7,d,trim);
      a.put(0,8,d,B.Lamp);
    } else if (style===2) { // planted roof and loggia
      a.rim(-w,6,-d,w,d,B.Leaves);
      for (let x=-w;x<=w;x+=2) a.put(x,7,d,B.Flower);
      a.box(-w,4,d+1,w,4,d+2,beam);
      for (const x of [-w,-2,2,w]) a.post(x,d+2,0,3,beam);
    } else if (style===3) {
      a.terrace(0,0,3,2,6,B.Glass);
      a.rim(-3,6,-2,3,2,trim);
      a.terrace(0,0,2,1,7,roof);
      for (const s of signs) a.post(s*4,d+1,0,5,beam);
    } else {
      a.terrace(0,0,3,2,5,B.Glass);
      for (const s of signs) {
        a.box(s*3,2,d,s*3,4,d,B.Glass);
        a.post(s*4,d+1,0,6,trim);
      }
      a.box(-4,6,d+1,4,6,d+1,roof);
    }
  } else {
    // Gable, hip, gambrel, offset ridge and cross-gable profiles.
    for (let z=-d-1;z<=d+1;z++) for (let x=-w-1;x<=w+1;x++) {
      const u=w+1-Math.abs(x), v=d+1-Math.abs(z);
      const rise = [Math.ceil(u*0.72),Math.min(u,v),Math.min(u,3)+Math.floor(Math.max(0,u-3)/2),
        Math.floor(Math.min(u, (w+1+x)*0.55)),Math.max(v,4-Math.abs(x))][style]!;
      const h=5+rise;
      const verge=u===0 || v===0;
      a.put(x,h,z,verge ? trim : roof);
      if (Math.abs(x)===w && v>0 || Math.abs(z)===d && u>0) {
        for (let y=5;y<h;y++) a.put(x,y,z,x===0 || z===0 || y===h-1 ? beam : wall);
        if (h>=8 && Math.abs(x)===1) a.put(x,6,z,B.Glass);
      }
    }
    for (const s of signs) {
      a.post(s*2,d+1,1,3,beam);
      a.put(s*2,3,d+2,B.Lantern);
    }
    a.box(-2,4,d+1,2,4,d+2,roof);
    if (style===4) a.box(-1,5,d+1,1,5,d+2,trim);
    a.post(w-2,-2,5,style===4 ? 12 : 10,B.Bricks);
    a.put(w-2,style===4 ? 13 : 11,-2,B.Slab);
  }
  // Window boxes, shutters, doorstep lanterns and a lit attic.
  for (const s of signs) {
    const edge=s*(w-1);
    a.put(edge,1,d+1,B.Leaves);
    a.put(edge-s,1,d+1,B.Leaves);
    a.put(edge,2,d+1,B.Flower);
    a.put(edge-s,2,d+1,B.Flower);
    a.post(s*w,d+1,1,3,beam);
    a.put(s*w,4,d+1,trim);
    if (style!==2 || timber) a.put(s,3,d+1,B.Lantern);
    if (timber && style!==1) {
      a.put(s,6,d,B.Glass);
      a.put(s,6,d-1,B.Lamp);
    }
  }
  if (timber && style===1) {
    // A projecting dormer breaks the long slope of the hipped roof.
    a.box(-2,5,d-1,2,6,d,beam);
    a.box(-1,6,d,1,6,d,B.Glass);
    a.put(0,6,d-1,B.Lamp);
    a.box(-2,7,d-1,2,7,d+1,trim);
    a.box(-1,8,d-1,1,8,d,roof);
  }
  // Give the smaller houses distinct outlines even when two lots roll the
  // same roof. The wider homes below already have their own wings and bays.
  if (id===0 || id===5) {
    a.post(-w-1,-2,0,8,B.Bricks);
    a.put(-w-1,9,-2,B.Slab);
  } else if (id===2 || id===7) {
    // An open pergola with a leafy canopy beside the dining room.
    for (const z of [-2,2]) a.post(-w-3,z,0,4,beam);
    a.box(-w-3,4,-2,-w-3,4,2,beam);
    for (const z of [-2,0,2]) {
      a.box(-w-3,4,z,-w-1,4,z,beam);
      a.box(-w-3,5,z,-w-2,5,z,B.Leaves);
    }
  } else if (id===3 || id===8) {
    // A flowering arch over the front path.
    for (const s of signs) a.post(s*2,d+4,0,3,beam);
    a.box(-2,4,d+4,2,4,d+4,B.Leaves);
    for (const x of [-2,0,2]) a.put(x,5,d+4,B.Flower);
  }
  // Distinct additions to the family floor plans.
  if (family) {
    const side = id%2 ? -1 : 1;
    const e = side*(w+1);
    for (let z=-3;z<=3;z++) {
      a.put(e,0,z,trim);
      a.put(e,1,z,B.Leaves);
      if (z%2===0) a.put(e,2,z,B.Flower);
    }
    if (id===10 || id===14 || id===18) {
      for (const s of signs) {
        a.post(s*(w-1),d+1,0,4,beam);
        a.box(s*(w-1),4,d+2,s*(w-1),4,d+2,trim);
      }
      a.box(-w+1,4,d+1,w-1,4,d+2,roof);
    } else if (id===11 || id===15 || id===19) {
      a.terrace(0,-d-1,3,1,0,trim);
      for (const x of [-3,3]) a.post(x,-d-2,1,4,beam);
      a.terrace(0,-d-1,3,1,5,B.Glass);
      a.post(-2,-d,1,2,B.Door);
    } else {
      for (const s of signs) {
        a.box(s*w,1,-3,s*w,3,-2,B.Glass);
        a.post(s*w,-2,4,7,beam);
        a.put(s*w,8,-2,trim);
      }
    }
  }
  // Distinct street elevations beyond the core timber frames.
  if (id===10 || id===18) {
    // A pair of glazed bays around the sheltered entry.
    for (const x of [-4,4]) {
      a.box(x-1,0,d+1,x+1,1,d+2,wall);
      a.box(x-1,2,d,x+1,3,d+2,B.Glass);
      a.box(x-1,4,d+1,x+1,4,d+2,beam);
      a.box(x-1,5,d+1,x+1,5,d+2,roof);
      a.put(x,6,d+1,trim);
    }
  }
  if (id===11 || id===17) {
    // Skylit cupola, belfry posts and a weather vane.
    a.terrace(0,0,2,2,10,beam);
    a.terrace(0,0,1,1,11,B.Glass);
    for (const s of signs) for (const t of signs) a.put(s,11,t,beam);
    a.put(0,11,0,B.Lamp);
    a.terrace(0,0,2,2,12,roof);
    a.terrace(0,0,1,1,13,trim);
    a.post(0,0,14,15,B.Fence);
    a.put(1,15,0,trim);
  }
  if (id===12 || id===16) {
    // A sunroom wing, with a glazed end and inset lanterns.
    a.box(-10,0,-3,-7,0,3,B.Planks);
    for (let y=1;y<5;y++) a.rim(-10,y,-3,-7,3,y===1 ? wall : B.Glass);
    a.box(-7,1,1,-7,3,2,B.Air);
    for (const z of [-3,3]) a.post(-10,z,1,4,beam);
    a.box(-11,5,-4,-7,5,4,roof);
    a.box(-10,6,-3,-7,6,3,trim);
    a.put(-9,4,0,B.Lantern);
  }
  if (id===13 || id===19) {
    // Project a high watch room out of one side of the roof.
    for (let y=0;y<=9;y++) a.rim(4,y,3,7,5,y===5 || y===9 ? beam : wall);
    a.box(4,1,3,6,3,3,B.Air);
    a.put(6,1,3,B.CraftingTable);
    a.box(4,1,4,4,3,4,B.Air);
    a.box(5,2,5,6,3,5,B.Glass);
    a.box(5,7,5,6,8,5,B.Glass);
    a.box(7,7,3,7,8,4,B.Glass);
    a.box(3,10,1,8,10,6,roof);
    a.box(4,11,2,7,11,5,roof);
    a.box(5,12,3,6,12,4,trim);
    a.post(5,4,13,14,B.Fence);
    a.put(6,14,4,roof);
  }
  if (id===14) {
    for (const x of [-5,5]) {
      a.box(x-1,6,3,x+1,8,5,wall);
      a.put(x,7,5,B.Glass);
      a.box(x-2,9,2,x+2,9,6,roof);
      a.box(x-1,10,2,x+1,10,6,trim);
    }
  }
  if (!castle) {
    for (const s of signs) {
      for (let k=d+3;k<=d+4;k++) {
        a.put(s,0,k,B.VillagePath);
        a.put(0,0,k,B.VillagePath);
      }
      if (!resort) {
        a.box(s*3,0,d+2,s*3,0,d+4,B.Leaves);
        a.put(s*3,1,d+2,B.Flower);
        a.put(s*3,1,d+4,B.Flower);
      }
    }
  }
  if (resort) {
    const left = id%2===0 ? 2 : -7;
    for (let i=0;i<=5;i++) for (let j=0;j<=4;j++) {
      if (id%3===0 && (i===0 || i===5) && (j===0 || j===4)) continue;
      const x=left+i,z=d+2+j;
      const edge=i===0 || i===5 || j===0 || j===4;
      a.put(x,0,z,edge ? B.SmoothSandstone : B.Water);
      a.put(x,-1,z,edge ? B.Prismarine : (i+j)%3 ? B.BlueIce : B.SeaLantern);
    }
    const umbrella=left<0 ? 4 : -4;
    a.post(umbrella,d+4,0,3,B.Fence);
    a.terrace(umbrella,d+4,1,1,4,roof);
    a.put(umbrella,5,d+4,trim);
    a.box(umbrella-1,0,d+2,umbrella+1,0,d+2,B.Slab);
  }
  if (castle) {
    const masonry=[B.StoneBricks,B.Prismarine,B.SmoothSandstone][id-18]!;
    for (let y=0;y<=3;y++) a.rim(-11,y,-10,11,13,masonry);
    for (let n=-10;n<=10;n+=2) {
      for (const z of [-10,13]) a.put(n,4,z,trim);
      for (const x of [-11,11]) a.put(x,4,n+1,trim);
    }
    for (const x of [-11,11]) for (const z of [-10,13]) {
      for (let y=0;y<=5;y++) a.rim(x-1,y,z-1,x+1,z+1,masonry);
      const cap=crown(a,x,z,6,1,variant%4,roof,trim);
      a.put(x,cap+1,z,B.Lamp);
      a.put(x,cap+2,z,trim);
      a.post(x,z,cap+3,cap+5,B.Fence);
      a.box(x+1,cap+4,z,x+2,cap+5,z,roof);
      a.put(x+3,cap+5,z,trim);
    }
    a.box(-1,1,13,1,3,13,B.Air);
    a.box(-2,4,13,2,4,13,beam);
    for (const x of [-2,2]) a.post(x,13,1,5,beam);
    for (let i=0;i<3;i++) a.box(i-3,5+i,13,3-i,5+i,13,roof);
    a.put(0,6,13,B.Lamp);
    a.box(-1,0,d+2,1,0,14,B.VillagePath);
    for (const s of signs) {
      for (let z=-8;z<=10;z++) {
        a.put(s*9,0,z,B.Grass);
        a.put(s*9,1,z,z%3 ? B.Leaves : B.Flower);
      }
      if (s===1) for (let x=-8;x<=8;x++) {
        a.put(x,0,-8,B.Grass);
        a.put(x,1,-8,x%2 ? B.Flower : B.Leaves);
        if (Math.abs(x)>1) {
          a.put(x,0,12,B.Grass);
          a.put(x,1,12,x%2 ? B.Leaves : B.Flower);
        }
      }
      for (const z of [-7,7]) {
        a.post(s*8,z,0,3,B.Log);
        a.terrace(s*8,z,1,1,4,B.Leaves);
        a.put(s*8,5,z,B.Leaves);
      }
    }
  }
}

function landmark(a: Plan, id: number) {
  const white=B.QuartzBlock, gold=B.GoldBlock, light=B.SeaLantern, sand=B.SmoothSandstone;
  switch (id) {
    case 0: { // Paris: four splayed piers, trussed arch, three illuminated decks.
      const iron=B.PolishedDeepslate;
      for (const x of [-7,7]) for (const z of [-7,7]) a.terrace(x,z,1,1,0,B.StoneBricks);
      for (let y=0;y<=20;y++) {
        const r=[7,7,6,6,5,5,4,4,4,3,3,3,2,2,2,2,1,1,1,1,1][y]!;
        for (const s of signs) for (const t of signs) {
          a.put(r*s,y,r*t,iron);
          if ([2,4,6,9,12,16].includes(y)) {
            a.box(Math.min(r*s,(r+1)*s),y-1,Math.min(r*t,(r+1)*t),
                  Math.max(r*s,(r+1)*s),y-1,Math.max(r*t,(r+1)*t),iron);
          }
          if (y<13) {
            a.put((r-1)*s,y,r*t,B.CopperBlock);
            a.put(r*s,y,(r-1)*t,iron);
          }
          const brace=[6,5,4,3,2,0,0,0,1,2,1,0,0,0,1,0][y];
          if (brace!==undefined) {
            a.put(brace*s,y,t*r,iron);
            a.put(s*r,y,brace*t,iron);
          }
        }
        if (y===6 || y===12 || y===20) {
          a.terrace(0,0,r+1,r+1,y,iron);
          a.rim(-r-1,y+1,-r-1,r+1,r+1,B.IronBars);
          for (const s of signs) for (const t of signs) a.put((r+1)*s,y,(r+1)*t,gold);
        }
      }
      for (let y=1;y<=5;y++) {
        const r=8-Math.ceil(y/2);
        const width=6-y;
        for (const s of signs) for (const t of signs) {
          a.put(width*s,y,t*r,iron); a.put(s*r,y,width*t,iron);
          a.put(width*s,y+1,t*r,iron); a.put(s*r,y+1,width*t,iron);
        }
      }
      a.post(0,0,21,23,B.IronBlock);
      a.put(0,24,0,light);
      break;
    }
    case 1: { // Agra: onion dome, four chhatris and detached corner minarets.
      a.terrace(0,0,10,8,0,white);
      for (const x of [-3,3]) for (const z of [9,11,13]) {
        a.post(x,z,0,1,B.Leaves);
        a.put(x,2,z,B.MossBlock);
      }
      for (let y=1;y<=7;y++) a.rim(-6,y,-5,6,5,y===7 ? B.ChiseledQuartz : white);
      for (const z of [-5,5]) for (const x of [-4,0,4]) {
        const h=x===0 ? 7 : 5;
        a.post(x,z,1,h-1,B.LapisBlock);
        for (const s of signs) a.post(x+s,z,1,h-2,B.Prismarine);
        a.put(x,h,z,gold);
        if (x===0) for (const s of signs) a.post(s*2,z,1,8,white);
      }
      a.terrace(0,0,6,5,7,white);
      for (const s of signs) for (const t of signs) {
        const x=s*9,z=t*7;
        a.post(x,z,1,11,white);
        for (const y of [4,8,11]) a.terrace(x,z,1,1,y,B.ChiseledQuartz);
        a.post(x,z,12,13,white); a.put(x,14,z,gold);
        a.terrace(s*5,t*4,1,1,8,white); a.put(s*5,9,t*4,gold);
      }
      [3,4,4,4,3,2,1].forEach((r,j)=>{
        for (let i=-r;i<=r;i++) for (let k=-r;k<=r;k++)
          if (Math.hypot(i,k)<=r+0.3) a.put(i,8+j,k,white);
      });
      a.post(0,0,15,16,gold);
      a.box(-1,0,7,1,0,13,B.Water);
      a.box(-1,-1,7,1,-1,13,B.Prismarine);
      break;
    }
    case 2: { // Giza: smooth limestone crown, weathered base and satellite pyramids.
      for (const [x,z,size] of [[-2,-2,9],[9,6,3],[9,-3,2],[-9,10,2]] as const) {
        for (let r: number=size;r>=0;r--) {
          const y=size-r;
          a.rim(x-r,y,z-r,x+r,z+r,r===0 ? gold : r<3 ? B.Calcite : r%3 ? sand : B.Sandstone);
          if (r>0) a.rim(x-r+1,y,z-r+1,x+r-1,z+r-1,sand);
        }
      }
      a.post(-2,7,0,1,B.Blackstone);
      a.put(-2,2,6,B.ChiseledSandstone);
      break;
    }
    case 3: { // Yucatán: nine terraces, four climbing stairways and summit shrine.
      for (let y=0;y<9;y++) {
        const r=11-y;
        a.rim(-r,y,-r,r,r,B.StoneBricks);
        a.rim(1-r,y,1-r,r-1,r-1,B.SmoothStone);
        for (const s of signs) {
          a.box(-1,y,s*r,1,y,s*r,sand);
          a.box(s*r,y,-1,s*r,y,1,sand);
          for (const t of signs) {
            a.put(2*t,y+1,s*r,B.ChiseledStoneBricks);
            a.put(s*r,y+1,2*t,B.ChiseledStoneBricks);
          }
        }
      }
      a.terrace(0,0,3,3,9,sand);
      for (let j=10;j<=12;j++) a.rim(-2,j,-2,2,2,B.Sandstone);
      a.post(0,2,10,11,B.Blackstone);
      a.terrace(0,0,3,3,13,B.ChiseledSandstone);
      break;
    }
    case 4: { // Rome: broken ellipse with three open arcades and raked seating.
      for (let x=-12;x<=12;x++) for (let z=-9;z<=9;z++) {
        const radius=Math.hypot(x/12,z/9);
        const sector=Math.round(Math.atan2(z/9,x/12)*16/Math.PI);
        if (radius<0.46) a.put(x,0,z,B.Sand);
        if (radius>0.90 && radius<1.055) {
          const levels=z>3 ? 1 : z>0 || x>8 ? 2 : 3;
          for (let l=0;l<levels;l++) {
            if (sector%2===0) a.post(x,z,3*l,3*l+1,sand);
            a.put(x,l*3+2,z,B.Calcite);
          }
          if (levels===3 && x<4) a.put(x,9,z,B.ChiseledSandstone);
        } else if (radius>0.80 && radius<=0.90) {
          const levels=z>3 ? 1 : z>0 || x>8 ? 2 : 3;
          for (let l=0;l<levels;l++) {
            if (sector%2===0) a.post(x,z,3*l,3*l+1,B.Sandstone);
            a.put(x,l*3+2,z,B.ChiseledSandstone);
          }
        } else if (radius>0.45 && radius<=0.8) {
          const y=Math.floor((radius-0.45)*9);
          a.put(x,y,z,B.PolishedGranite);
          if (y>0) a.put(x,y-1,z,B.Bricks);
        }
      }
      break;
    }
    case 5: { // Badaling: crenellations winding up a green ridge between watchtowers.
      for (let x=-12;x<=12;x++) {
        const z=Math.round(3*Math.sin(x*0.32)), y=Math.floor((x+12)/4);
        for (let k=-4;k<=4;k++) {
          const h=Math.max(0,y-Math.max(0,Math.abs(k)-2));
          a.post(x,z+k,0,h,B.MossBlock);
          if (Math.abs(k)<=2) a.post(x,z+k,h,y+1,B.StoneBricks);
          if (Math.abs(k)===2) a.post(x,z+k,y+2,y+2+Math.abs(x%2),B.Cobblestone);
        }
      }
      for (const x of [-9,9]) {
        const z=Math.round(3*Math.sin(x*0.32)), y=Math.floor((x+12)/4);
        for (let i=0;i<=y+6;i++) a.rim(x-2,i,z-2,x+2,z+2,B.StoneBricks);
        a.put(x,y+5,z+2,B.Lamp);
        a.terrace(x,z,3,3,y+7,B.DeepslateTiles);
        a.terrace(x,z,2,2,y+8,B.DeepslateTiles);
        a.terrace(x,z,1,1,y+9,B.Bricks);
      }
      break;
    }
    case 6: { // Miyajima: vermilion six-post sea gate and upturned black cap.
      const red=B.RedNetherBricks;
      a.terrace(0,0,10,5,-1,B.Prismarine);
      a.terrace(0,0,10,5,0,B.Water);
      for (const x of [-5,5]) {
        a.box(Math.min(x,x-Math.sign(x)),1,0,Math.max(x,x-Math.sign(x)),11,0,red);
        a.box(x-1,3,-4,x,3,4,red);
        for (const z of [-3,3]) a.post(x,z,1,4,red);
        a.box(x-1,1,0,x,1,0,B.Blackstone);
      }
      a.box(-8,8,0,8,8,0,red);
      a.box(-9,11,-1,9,11,1,red);
      a.box(-10,12,-1,10,12,1,B.Blackstone);
      for (const s of signs) a.terrace(10*s,0,1,1,13,B.Blackstone);
      a.post(0,0,9,10,gold);
      break;
    }
    case 7: { // London: four clock faces, gilded belfry and a stepped copper spire.
      for (let y=0;y<=15;y++) {
        a.rim(-3,y,-3,3,3,y%5===0 ? B.ChiseledSandstone : sand);
        for (const s of signs) for (let x=-2;x<=2;x+=2) {
          if (y<10 && y%5!==0) {
            a.put(x,y,3*s,B.Blackstone); a.put(3*s,y,x,B.Blackstone);
          }
        }
      }
      for (const s of signs) for (let u=-2;u<=2;u++) for (let v=-2;v<=2;v++) {
        const t=u*u+v*v>5 ? gold : u===0 && v>=0 || v===0 && u<=0 ? B.Blackstone : light;
        a.put(u,13+v,s*3,t); a.put(s*3,13+v,u,t);
      }
      a.terrace(0,0,4,4,16,gold);
      for (const x of [-2,2]) for (const z of [-2,2]) a.post(x,z,17,18,sand);
      for (let j=0;j<4;j++) a.terrace(0,0,3-j,3-j,19+j,B.Prismarine);
      a.post(0,0,23,24,gold);
      break;
    }
    case 8: operaHouse(a); break;
  }
}

// Bennelong Point. Each former 3-D cell now has a 3x3x3 working volume.
// Plan dimensions, including the submerged apron, are 75 x 51 x 45.
function operaHouse(a: Plan) {
  const stone=B.PolishedGranite, coping=B.SmoothSandstone, cream=B.Calcite;
  const rib=B.BoneBlock, tile=B.QuartzBlock, bronze=B.CopperBlock;
  // Tide line, cut-away quay corners, sandstone paving and a lit seawall.
  a.terrace(0,0,37,25,-1,B.Prismarine);
  a.terrace(0,0,37,25,0,B.Water);
  for (let x=-34;x<=34;x++) for (let z=-22;z<=22;z++) {
    const u=Math.abs(x), v=Math.abs(z);
    if (u+v>49) continue;
    const edge=u===34 || v===22 || u+v===49;
    if (edge) a.post(x,z,0,1, (x+z)%7===0 ? B.SeaLantern : stone);
    a.put(x,2,z,edge ? coping : (x%6===0 || z%6===0 ? B.PolishedAndesite : B.SmoothStone));
    // Broad ceremonial stairs climbing to the twin halls on the east.
    if (u>31 || v>17 || u+v>45) continue;
    const level=x>21 ? Math.min(8,3+Math.floor((31-x)/2)) : 8;
    if (x===-31 || v===17 || u+v===45 || x===31)
      a.post(x,z,3,level-1,v===17 && x%4!==0 && x<21 ? B.Glass : stone);
    if (v===16 && x%4===0 && x<21) a.post(x,z,3,7,bronze);
    if (v===16 && x%4===2 && x<21) a.put(x,6,z,B.Lamp);
    a.put(x,level,z,x>21 || v===17 ? coping : stone);
    if (level===8 && (x===-31 || v===17)) a.put(x,7,z,coping);
  }
  // The northern promenade carries the smaller restaurant sails.
  for (let x=-28;x<=28;x+=7) for (const z of [-20,20]) {
    a.post(x,z,3,4,B.IronBars);
    a.put(x,5,z,B.Lantern);
  }

  // Sample each rib from its springing point to the overhanging lip.
  // Paired spherical sections meet at a narrow central ridge. Moving the
  // lip back at the eaves gives the bronze-framed glass wall its rake.
  function shell(origin: number, cz: number, run: number, height: number, width: number) {
    const sign=Math.sign(run);
    for (let k=-width;k<=width;k++) {
      const v=Math.abs(k)/width;
      const span=Math.round(Math.abs(run)*(1-0.35*v*v));
      const start=Math.min(span-1,Math.round(3*v));
      const peak=height*(1-v*v);
      const z=cz+k;
      const profile=(i:number)=> {
        const u=Math.max(0,(i-start)/(span-start));
        return 9+Math.round(peak*(1-Math.pow(1-u,1.52)));
      };
      for (let i=start;i<=span;i++) {
        const x=origin+sign*i;
        const y=profile(i), prev=profile(i-1);
        const seam=k===0 || k%4===0;
        const finish=i===span || k===0 ? tile : (i+Math.abs(k))%5===0 ? cream : tile;
        // Close the shell across both the curve and the transverse ribs.
        const outer=Math.min(1,(Math.abs(k)+1)/width);
        const edge=9+Math.round((y-9)*(1-outer*outer)/Math.max(0.01,1-v*v));
        const bottom=Math.min(prev,edge);
        a.post(x,z,bottom,y,finish);
        if (seam && bottom>9) a.put(x,bottom-1,z,rib);
        if (i===span) {
          for (let j=9;j<=y;j++) {
            const setback=Math.round((y-j)*0.20);
            const X=x-sign*setback;
            const frame=k%3===0 || (j-9)%7===0;
            a.put(X-sign,j,z,j>y-6 ? cream : B.PolishedAndesite);
            a.put(X,j,z,frame ? bronze : B.Glass);
            if (j===11 && k%3===1) a.put(X,j,z,B.Lamp);
          }
          // Shaded reveal behind the folded white lip.
          a.post(x,z,Math.max(9,y-2),y,tile);
          a.post(x-sign,z,Math.max(9,y-3),y-1,cream);
        }
      }
    }
  }
  // Concert hall, opera theatre, smaller western shells and paired canopies.
  shell(-12,-8,-18,18,8);
  shell(-12,-8,21,34,8);
  shell(1,-8,17,23,8);
  shell(13,-8,11,11,7);
  shell(-11,9,-16,13,7);
  shell(-11,9,19,23,7);
  shell(2,9,15,15,7);
  shell(14,9,9,8,6);
  shell(-27,3,-4,6,3);
  shell(-27,3,5,5,3);
}

// Keep each compact project's defining features and work within its tier.
export const quickBuilds = [
  "Orchard Stand", "Lantern Spire", "Hearth Hut", "Signal Beacon",
  "Fisher's Cottage", "Tidewatch Lighthouse", "Alpine Workshop", "Bell Tower",
  "Garden Tea House", "Clock Gate",
];

function compact(a: Plan, index: number, variant: number) {
  const tier = Math.floor((index-30)/2);
  const profile = variant%4;
  const [wall,beam,roof,trim] = palettes[(Math.floor(variant/4)+tier*3)%palettes.length]!;
  if (tier===0) {
    if (index===30) {
      a.terrace(0,0,2,1,0,B.Planks);
      a.box(-2,1,1,2,1,1,beam);
      for(let x=-2;x<=2;x++) {
        const h=3+[0,2-Math.abs(x),Math.abs(x)===2 ? 1 : 0,x>0 ? 1 : 0][profile]!;
        a.post(x,-1,Math.abs(x)===2 ? 1 : 3,h-1,beam);
        a.box(x,h,-1,x,h,1,x%2 ? roof : trim);
        a.put(x,2,1,x%2 ? B.Melon : B.Pumpkin);
      }
      a.put(0,2,-1,B.Lantern);
    } else {
      a.terrace(0,0,1,1,0,wall);
      for(const x of signs) for(const z of signs) a.post(x,z,1,4,beam);
      a.post(0,0,1,2,wall);
      a.put(0,3,0,B.SeaLantern);
      for(const s of signs) {
        a.put(s,3,0,B.Glass);
        a.put(0,3,s,B.Glass);
      }
      const cap=crown(a,0,0,5,1,profile,roof,trim);
      a.put(0,cap+1,0,trim);
      a.put(0,cap+2,0,B.Lantern);
    }
    return;
  }
  if (index%2===0) {
    const w=tier+1, d=tier===1 ? 1 : tier===2 ? 2 : 3;
    const h=tier===1 ? 3 : 4;
    a.terrace(0,0,w,d,0,B.Planks);
    for(let y=1;y<=h;y++) {
      a.rim(-w,y,-d,w,d,y===h ? beam : wall);
      for(const s of signs) for(const r of signs) {
        a.put(s*w,y,r*d,beam);
        if(y===2 || (tier>=3 && y===3)) a.put(s*(w-1),y,r*d,B.Glass);
      }
    }
    a.post(0,d,1,2,B.Door);
    a.put(0,0,d+1,B.Stairs);
    a.put(0,3,d+1,B.Lantern);
    a.put(-w+1,1,0,B.Bed);
    a.put(w-1,1,0,B.CraftingTable);
    // Front or side gable, hipped roof or a single sloping shed roof.
    // Fill just the exposed wall under each eave.
    for(let x=-w;x<=w;x++) for(let z=-d-1;z<=d+1;z++) {
      const u=w-Math.abs(x), v=d+1-Math.abs(z);
      const rise=[u,v,Math.min(u,v),Math.floor((x+w)/2)][profile]!;
      if (v===1 || (u===0 && v>0)) a.post(x,z,h+1,h+rise,trim);
      a.put(x,h+1+rise,z,roof);
    }
    if(tier===1 || tier===3) {
      const x=tier===1 ? w : w-1;
      const top=h+(profile===3 ? w+1 : 4);
      a.post(x,1-d,1,top,B.Bricks);
      a.put(x,top+1,1-d,B.Slab);
    }
    if(tier===2) {
      a.box(-1,0,d+1,1,0,d+4,B.Planks);
      for(const s of signs) a.post(s,d+4,0,1,beam);
      a.put(-1,2,d+4,B.Lantern);
      a.put(1,1,d+2,B.Barrel);
    }
    if(tier>=3) {
      a.box(-w+1,1,-d+1,w-1,1,-d+1,B.Bookshelf);
      a.terrace(0,0,w-1,d-1,h,B.Planks);
      for(const s of signs) a.post(s*w,1,2,3,B.Glass);
    }
    if(tier===4) {
      a.box(-w,0,d+1,w,0,d+3,B.Planks);
      for(const s of signs) {
        a.post(s*w,d+3,1,h,beam);
        a.box(s*w,1,d,s*w,1,d+3,B.Fence);
        a.box(s*w,1,d+1,s*w,1,d+2,B.Grass);
        a.box(s*w,2,d+1,s*w,2,d+2,B.Flower);
        a.put(s*2,1,d+2,B.Stairs);
        a.put(s*3,3,d+2,B.Lantern);
      }
      a.box(-w,h,d+1,w,h,d+3,roof);
    }
    return;
  }
  if(tier===4) {
    // Twin gate towers, a stepped arch and a clock with gold hands.
    for(const s of signs) {
      const x=s*4;
      a.terrace(x,0,2,2,0,wall);
      for(let y=1;y<=8;y++) {
        a.rim(x-2,y,-2,x+2,2,y%4 ? wall : trim);
        if(y%4===2) a.put(x,y,2,B.SeaLantern);
      }
      crown(a,x,0,9,2,profile,roof,trim);
      if (profile===0) for(let i=-2;i<=2;i+=2) for(const r of signs) {
        a.put(x+i,10,r*2,beam);
        a.put(x+r*2,10,i,beam);
      }
    }
    a.box(-1,6,-1,1,8,1,beam);
    for(const s of signs) a.box(s,5,-1,s,5,1,trim);
    a.box(-2,7,2,2,11,2,B.QuartzBlock);
    a.box(-2,7,2,2,7,2,roof);
    for(const s of signs) a.post(2*s,2,7,11,roof);
    a.box(-2,11,2,2,11,2,roof);
    a.post(0,2,9,10,B.GoldBlock);
    a.put(1,9,2,B.GoldBlock);
    a.put(0,12,2,B.Lantern);
    return;
  }
  const r=tier===1 ? 1 : 2, h=3+tier*2+Math.floor(variant/4)%2;
  a.terrace(0,0,r+1,r+1,0,wall);
  for(let y=1;y<=h;y++) {
    a.rim(-r,y,-r,r,r,y%4<2 ? wall : trim);
    if(tier!==2) for(const x of signs) for(const z of signs) a.put(x*r,y,z*r,beam);
    if(y%3===0) for(const s of signs) a.put(s*r,y,0,B.Glass);
  }
  a.post(0,r,1,2,B.Door);
  a.terrace(0,0,r+1,r+1,h+1,beam);
  for(const x of signs) for(const z of signs) a.post(x*r,z*r,h+2,h+4,beam);
  if(tier===3) {
    a.rim(-3,h+2,-3,3,3,B.Fence);
    a.post(0,0,h+3,h+5,B.GoldBlock);
    a.terrace(0,0,1,1,h+3,B.GoldBlock);
    a.put(0,h+2,0,B.Lantern);
  } else {
    a.post(0,0,h+2,h+4,B.SeaLantern);
    for(let y=h+2;y<=h+4;y++) {
      a.rim(-r,y,-r,r,r,B.Glass);
      for(const x of signs) for(const z of signs) a.put(x*r,y,z*r,beam);
    }
  }
  const peak=crown(a,0,0,h+5,tier===3 ? 3 : r,profile,roof,trim)+1;
  a.post(0,0,peak,peak+1,trim);
  a.put(1,peak+1,0,roof);
}

export function design(index: number, seed = 0) {
  const plan = new Plan();
  const variant=variation(seed);
  if (index>=30) compact(plan,index,variant);
  else if (index < residences.length) home(plan,index,variant);
  else landmark(plan,index-residences.length);
  const edits = [...plan.cells.values()].sort(({p:[x,y,z]}, {p:[X,Y,Z]}) =>
    y-Y || z-Z || (z%2 ? X-x : x-X));
  return { name: [...residences,...monuments,...quickBuilds][index]!, edits };
}
