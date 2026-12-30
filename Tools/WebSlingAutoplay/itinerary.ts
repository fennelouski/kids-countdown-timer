// Anchor every lot to the finish line. Looking up a time is independent of
// how often the renderer ran, even on a timer lasting hundreds of days.
export type Activity = "explore" | "cabin" | "tower" | "barter";
export type Lot = {
  ordinal: number; seed: number; index?: number;
  span: number; startsAt: number;
};

// Mix nearby seeds before selecting silhouettes, palettes and project order.
export function variation(seed: number) {
  let mixed=Math.imul(seed^(seed>>>16),0x7feb352d);
  mixed=Math.imul(mixed^(mixed>>>15),0x846ca68b);
  return (mixed^(mixed>>>16))>>>0;
}

function designOrder(seed: number, cabin: boolean, span: number) {
  // Shuffle within comparable budgets. Alternate large and small silhouettes
  // before reusing a family. Exhaust every design before cycling on long runs.
  const shuffle = (ids: number[]) => {
    for (let i=ids.length-1; i>0; i--) {
      seed = variation(seed+0x9e3779b9);
      const j = Math.floor((i+1)*seed/4294967296);
      [ids[i],ids[j]] = [ids[j]!,ids[i]!];
    }
    return ids;
  };
  if (span < 270) {
    const tier = span < 45 ? 0 : Math.max(1,Math.round(span/60));
    return [30 + 2*tier + (cabin ? 0 : 1)];
  }
  if (cabin) {
    if (span < 330) return shuffle([0,2,4]);
    if (span < 450) return shuffle([1,3,5,6,7,8,9]);
    if (span < 750) return shuffle([10,11,12,13,14,15,16,17]);
    const estates = shuffle([18,19,20]), villas = shuffle([15,16,17]);
    const houses = shuffle([10,11,12,13,14]);
    const grand = estates.flatMap((id,i)=>[id,villas[i]!]);
    if (seed & 1) grand.reverse();
    return [...grand,...houses,...shuffle([0,1,2,3,4,5,6,7,8,9])];
  }
  if (span < 450) return shuffle([23,27,21,28]);
  if (span < 750) return shuffle([22,24,25,26]);
  return [...shuffle([22,24,25,26,29]), ...shuffle([21,23,27,28])];
}

export function lotAt(seed: number, activity: Activity, duration: number, remaining: number): Lot {
  const limit = activity==="explore" ? 100 : activity==="barter" ? 220 : 1200;
  const count = Math.ceil(duration/limit);
  // Rewinding past the opening shot adds minute-sized prologues, without
  // stretching the original build or leaving the builder idle at time zero.
  const extra = Math.max(0,Math.ceil((remaining-duration)/60));
  const span = extra ? 60 : duration/count;
  const ordinal = extra ? -extra :
    Math.min(count-1, Math.floor((duration-remaining)/span + 1e-9));
  const lot: Lot = {ordinal, seed:(seed+Math.imul(ordinal,31))>>>0,
    span, startsAt:duration-ordinal*span};
  if (activity==="cabin" || activity==="tower") {
    if (extra) {
      // Alternate compact plans, taking the original opening into account.
      const smallFirst = duration>=45 && duration<90;
      const small = (extra%2===1)===smallFirst;
      lot.index = (small ? 30 : 32)+(activity==="tower" ? 1 : 0);
    } else {
      const order = designOrder(seed,activity==="cabin",span);
      lot.index = order[ordinal%order.length]!;
    }
  }
  return lot;
}
