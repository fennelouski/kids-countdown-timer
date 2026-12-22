# WebSling Autoplay on Apple TV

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
Runs over 20 minutes divide time between distinct projects, with a new
silhouette on each lot. The driver remembers completed designs across lots
until restart. A time extension can fund a smaller companion project.
A handoff requires at least 30 seconds and an unused design in budget.
When no suitable project remains, the camera stays with the finished build.

The driver counts placement swings, including grouped harbour panels, and
predicts inventory trades with the live eviction rules. It accounts for
meals and adjusts to the remaining clock after pauses, mining and manual
time changes. The last 8% of each project, capped at eight seconds, shows
the finished structure. The last site stays until the countdown ends.
Date timers and the original undated engine API retain the seeded rotation
and 18-second tour. Everything runs offline.

Explore marks a route with beacons. Barter stages exchanges at market stalls
using temporary voxel edits. These modes and the original spectator view
use nine sites within a single world. No items, accounts, payments or saves
cross into the standalone game.
At zero the app stops simulation, keeps the current meshes and moves the
camera to a wider view. Reduce Motion keeps a still instead. The native
countdown and remote remain independent of engine frames.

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
  once for the shaped beds, chests and fences. Copy `entry.ts` and
  `architecture.ts` into the disposable checkout's `src/native-tv/`, and run
  `env -u NEXT_PUBLIC_PARTY_HOST node scripts/build-native-tv.mjs` (Node 24).
  Copy only `websling-tv.js`, `textures/` and `licenses/` from that output into
  `Resources/native-tv`. No sounds, models, web interface, or game saves ship.
  The exact upstream input/output digest inventory is recorded in
  `upstream-build-manifest.json`; its sound records describe disposable
  builder output, not files shipped by Kids Countdown.
- `node Tools/WebSlingAutoplay/verify.mjs` exercises the packaged engine.
  After building, copy `architecture.test.ts`, `camera.test.ts`, `duration.test.ts` and `mesh.test.ts` next to the sources and run
  `npx --no-install vitest run src/native-tv/{architecture,camera,duration,mesh}.test.ts --maxWorkers=1`.
  Native tests exercise the JavaScriptCore bridge, SceneKit, timer preset model,
  and the Apple TV simulator's selection and pause flow.

On Apple TV, iPhone and iPad the shared bridge passes the optional builder viewpoint to
the offline driver. Its base pace is one edit every 0.412 seconds between actions, following
the next placement at eye height before the final overview. Repeated edits
are removed before playback. Between sites, the camera cuts to the next build
without accelerating block placement.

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

The driver checks the eye and the interpolated segment against the current
voxel world. A blocked viewpoint rises to open air. The final shot tests
exterior sight lines and, when the player is inside a structure, can cut
to the open part of the pullback before animating. No edits are needed
for camera clearance.

When the builder's eye-to-work ray meets a breakable obstruction, the matching tool
takes a turn before the pending edit. Cacti, bamboo and cane are cleared from
the top down. The camera keeps its original target. Completed construction,
unbreakable blocks and blended surfaces are left intact by the sight check.

Sydney uses a 75 × 51 × 45 harbour model, including its submerged base.
A builder swing assembles a local panel of up to 3 × 3 × 3 individually
specified voxels. The wider streaming window holds the entire waterfront
during the tour. The other designs still place one voxel per swing.
