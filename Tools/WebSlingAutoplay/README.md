# WebSling Autoplay on Apple TV, iPhone, iPad and Mac

Select **Background → WebSling Autoplay** and choose a world and activity.
Existing timers store the theme identifier `webSling`, so they open directly
in this category with their original world, activity and seed. Surprise Me
resolves locally from the run seed, which rerolls on restart.

Duration timers choose a complete project for the available time. The two
building activities have ten compact plans before the full-size library.

| Duration | Build a Cabin | Build a Tower |
| --- | --- | --- |
| 30 seconds | Orchard Stand | Lantern Spire |
| 1 minute | Hearth Hut | Signal Beacon |
| 2 minutes | Fisher's Cottage | Tidewatch Lighthouse |
| 3 minutes | Alpine Workshop | Bell Tower |
| 4 minutes | Garden Tea House | Clock Gate |

From five minutes up, runs draw on 21 residences and nine world landmarks.
The first five residences have dining rooms and bedrooms, the next five add
pitched roofs, timbers and kitchens, and the next five have two bedrooms.
The last six add pools, with walls, towers and gardens on the last three.
The run seed varies rooflines, side additions, turret crowns and palettes.
Runs over 20 minutes divide time between projects in a seeded order. On
very long timers the full catalogue plays before the order repeats, with
a new landscape seed on every lot. Explore uses routes of up to 100 seconds
and Barter uses markets of up to 220 seconds. A full route visits nine
different stops. Shorter timers visit fewer to allow time for walking.

For a duration timer, pass the original preset duration and current seconds
left to `start(seed, world, activity, "builder", "", duration, remaining)`.
The same clock drives `step(dt, remaining)`, even for a paused seek with
`dt = 0`. A minute jump moves one minute along the original itinerary.
Adding time past the opening creates short projects before the original
first lot. The last 8% of each lot, capped at eight seconds, is a tour.

The driver plans only the active lot. It schedules placements, mining,
harbour panels, inventory trades, meals and camera travel before playback.
Moving backward restores the prior cells and inventory. A seek across lots
builds the destination world directly. Its frame includes `wildlife` and
`lotSeed` so the native renderer can replace the previous world in one draw.
Each frame includes all chunks touched by the current edit or seek,
including exposed faces on the other side of chunk boundaries.
Date timers keep their 18-second tour. Explore and Barter also start a
new landscape after that tour. Everything runs offline.

Explore marks a route with beacons. Barter stages exchanges at market stalls
using temporary voxel edits. These modes and the original spectator view
use nine sites within a single world. No items, accounts, payments or saves
cross into the standalone game.
At zero the app stops simulation, keeps the current meshes and moves the
camera to a wider view. Reduce Motion keeps a still instead. The native
countdown and remote remain independent of engine frames.

## tvOS finish

At zero the builder stops. Its last lot remains intact while wildlife and
natural props drop away from the ground. Only chunks previously sent to the
renderer participate. The camera follows a pair of swept, padded segments
to a covered floor when the entrance is clear, then reverses the same path.
Enclosed buildings use an exterior view. The sun sets and the completed
build returns to view before the player fades to the clock and Start Over.
The 18.5-second sequence is measured from zero and never extends a timer.
Reduce Motion skips the tour.

## Build provenance

- Owner's original WebSling source revision `66b4e47c933b5c37aeb3fc181adbd7688876d05a`.
- Original generated block textures and blueprint definitions are CC0 as recorded
  in the bundled asset register. Native renderer/bridge code is adapted from
  that same owner checkout. Third-party runtime license notices ship in
  `Resources/native-tv/licenses/runtime/`.
- To reproduce, create a **disposable** checkout of that exact WebSling revision,
  install its locked Node dependencies with `npm ci` and set `COUNTDOWN` to
  the absolute path of this Kids Countdown checkout. From the disposable
  checkout root apply `patch -p1 < "$COUNTDOWN/Tools/WebSlingAutoplay/mesh.patch"`
  once for the shaped beds, chests, fences and edited chunk updates. Copy
  `entry.ts`, `footing.ts`, `itinerary.ts` and `architecture.ts` into the disposable checkout's
  `src/native-tv/`, and run
  `env -u NEXT_PUBLIC_PARTY_HOST node scripts/build-native-tv.mjs` (Node 24).
  Copy only `websling-tv.js`, `textures/` and `licenses/` from that output into
  `Resources/native-tv`. Save the generated `bundle-manifest.json` here as
  `upstream-build-manifest.json`. No sounds, models, web interface, or game saves ship.
  The exact upstream input/output digest inventory is recorded in
  `upstream-build-manifest.json`; its sound records describe disposable
  builder output, not files shipped by Kids Countdown.
- `node Tools/WebSlingAutoplay/verify.mjs` exercises the packaged engine.
  After building, copy `architecture.test.ts`, `camera.test.ts`, `duration.test.ts`,
  `footing.test.ts` and `mesh.test.ts` next to the sources and run
  `npx --no-install vitest run src/native-tv/{architecture,camera,duration,footing,mesh}.test.ts --maxWorkers=1`.
  Native tests exercise the JavaScriptCore bridge, SceneKit, timer preset model,
  and the Apple TV simulator's selection and pause flow.

## Builder movement

The driver groups nearby work on each layer and removes repeated edits.
Each swing needs solid footing, space for the player and a clear view of
the work within WebSling's five-block reach. The eye stays 1.6 blocks above
the feet and turns independently. The player can stand still, walk along
a row, or hop onto a one-block ledge with a 1.25-block apex. The hand
follows the stride. Walking checks the floor and the width of the player's
body along the route. A gap, a wall or a distant work area can require a
cut to another supported position. High work without a natural foothold
uses a temporary plank on a post. Seeking restores the underlying terrain.

The base pace is one edit every 0.412 seconds with extra time for walking,
jumps and inventory actions. Duration timers scale the whole sequence to
fit the lot. Seeking samples the same position, gaze and hand motion as
continuous playback. Date timers use the base pace.

The builder's nine-slot bar and hand read the same planned edit as the camera.
The first slot automatically equips a pickaxe, axe, shears, hoe or shovel
for the live cell. The other eight slots hold construction materials.
For a missing material the builder opens the reserve and trades out the
material needed farthest in the future. Even multi-material Sydney panels
must fit in the bar. A 1.65-second exchange shows the cursor pick up a stack,
place it in the bar and return the displaced stack to the same reserve cell.
The inventory grid shows 27 cells per page. Counts show the current stack,
up to 64 units. A meal temporarily borrows the last slot. Each twelve
swings use one food icon. After 48–68 swings the builder chooses a snack
from the pack, takes three bites and restores the meter. Raw meat and
hazardous items stay in the pack. The final overview hides the overlay.

Mining releases small pieces with the original block's textures. Material
controls shape, velocity, count and lifetime. The simulation advances
gravity and collisions in substeps of at most 1/120 second. Each piece keeps
its identity and rotation through impact and settling. SceneKit reuses up to
72 nodes, fading them before expiry. Native materials share the same
locally generated 16 × 16 tiles across terrain, debris and held blocks.

The first frame supplies straight, clear wildlife paths outside the building
footprint. Animals walk, forage, turn, fly or swim on their own schedules.
A duration of 21 minutes or longer enables a repeating 1,200-second solar
cycle. Twilight begins at 600 and 1,150 seconds. The sky follows elapsed
timer time across pauses and changes of lot. Night visitors slip away at
dawn and never target the builder.

The driver rechecks the eye and camera path against the live voxel world.
An unexpected obstruction triggers a cut to open air. The final shot tests
exterior sight lines and can cut outside before the camera pulls back.

The builder clears cacti, bamboo and cane from the top down before working
on the ground beneath them. The camera follows the active tool and returns
to the planned placement. Terrain and completed walls stay intact when
the player needs another angle.

Sydney uses a 75 × 51 × 45 harbour model, including its submerged base.
A builder swing assembles a local panel of up to 3 × 3 × 3 individually
specified voxels. The wider streaming window holds the entire waterfront
during the tour. The other designs still place one voxel per swing.
