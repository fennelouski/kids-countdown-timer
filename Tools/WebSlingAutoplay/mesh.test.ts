import { expect, test } from "vitest";
import { BlockType as B } from "@/types/game";
import { BLOCKS } from "@/config";
import { CHUNK, CHUNK_VOLUME, blockIndex } from "@/engine/chunk";
import { mesh, sceneryMesh, type MeshInput, type MeshData } from "@/engine/mesh";

function piece(type:B):MeshInput {
  const blocks=new Uint8Array(CHUNK_VOLUME);
  blocks[0]=type;
  return {blocks,neighbors:{px:null,nx:null,py:null,ny:null,pz:null,nz:null}};
}
function yValues(data:MeshData) {
  return Array.from(data.positions).filter((_,i)=>i%3===1);
}

test("dismantled furnishings use their detailed mesh and keep the original collision",()=>{
  for (const [type,height] of [[B.Bed,10/16],[B.Chest,14/16],[B.Fence,1]] as const) {
    const input=piece(type);
    const collision=mesh(input).collision;
    const {opaque}=sceneryMesh(input);
    expect(Math.max(...yValues(opaque))).toBe(height);
    expect(Math.min(...yValues(opaque))).toBe(0);
    expect(opaque.positions.every(v=>v>=0 && v<=1)).toBe(true);
    expect(opaque.indices.every(index=>index<opaque.layers.length)).toBe(true);
    expect(opaque.uvs.length).toBe(opaque.layers.length*2);
    expect(opaque.anims.length).toBe(opaque.layers.length);
    expect(input.blocks[0]).toBe(type);
    expect(mesh(input).collision).toEqual(collision);
    if(type===B.Bed) {
      expect(yValues(opaque).filter(y=>y===0)).toHaveLength(4*12);
      expect(opaque.layers).toContain(BLOCKS[B.Wool].textures.top);
    }
    if(type===B.Chest) {
      expect(opaque.layers).toContain(BLOCKS[B.GoldBlock].textures.side);
      expect(opaque.layers).toContain(BLOCKS[B.IronBlock].textures.side);
    }
  }
});

test("connected beds share a single pillow and expose the floor between legs",()=>{
  const input=piece(B.Air);
  for(let z=0;z<2;z++) {
    input.blocks[blockIndex(0,0,z)]=B.Stone;
    input.blocks[blockIndex(0,1,z)]=B.Bed;
  }
  const display=sceneryMesh(input).opaque;
  expect(Array.from(display.layers).filter(n=>n===BLOCKS[B.Wool].textures.top)).toHaveLength(5*4);
  expect(display.layers.some((n,i)=>n===BLOCKS[B.Stone].textures.top && display.normals[i*3+1]===1)).toBe(true);
  // The edge of a second chunk must see the wall beside an inset chest.
  const wall=piece(B.Stone);
  wall.neighbors.nx=new Uint8Array(CHUNK_VOLUME);
  wall.neighbors.nx[blockIndex(CHUNK-1,0,0)]=B.Chest;
  const exposed=sceneryMesh(wall).opaque;
  expect(exposed.normals.some((n,i)=>i%3===0 && n===-1)).toBe(true);
});

test("fence spans are thinner than posts and join across chunk boundaries",()=>{
  const input=piece(B.Fence);
  input.neighbors.nx=new Uint8Array(CHUNK_VOLUME);
  input.neighbors.nx[blockIndex(CHUNK-1,0,0)]=B.Fence;
  const {positions}=sceneryMesh(input).opaque;
  const ends=new Set<number>();
  for(let i=0;i<positions.length;i+=3) if(positions[i]===0) ends.add(positions[i+2]!);
  expect([...ends].sort((a,b)=>a-b)).toEqual([7/16,9/16]);
});
