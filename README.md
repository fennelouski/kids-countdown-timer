# Kids Countdown Timer (tvOS)

Native SwiftUI prototype for Apple TV. New timer opens a Remote-friendly editor. Choose Minutes or Date, optionally name it and pick a look, then choose Save and start. The timer becomes full screen and is available in the local library. No account, network call, media download, or external content is required.

- **Minutes:** presets from 1 to 30 minutes and one- or ten-minute adjustments up to 24 hours. Running timers are anchored to absolute deadlines. Pause/resume and restart persist; opening an expired quick timer starts it again.
- **Date:** choose a preset or set a custom date; adjust the hour and minutes with the Remote. Saves the absolute deadline and the chosen time-zone identifier. The editor shows the local date, time and zone. In full screen, the countdown exposes the saved deadline and remaining time as one VoiceOver element. Date timers cannot be paused or restarted.
- **Looks:** nine original procedural looks. Names suggest a look using deterministic on-device keywords. Any look can be picked manually; there is no AI API or remote inference in this prototype.
- **Visual progress:** calm textured skies and water, smooth non-strobing light beams, animated coaster track, building blocks, and themed glowing ribbons with a short celebratory particle burst. System Reduce Motion keeps the still backdrop, numeric timer, and progress.
- **Local persistence:** creation, pause, resume, edits, and deletion stay in tvOS preferences. No cross-device sync. Navigation uses the Siri Remote and the system TV keyboard.
- **Not a public release:** brand assets, a larger production media catalog, a semantic model, sound/physical-device QA, signing, and App Store submission are outside this development build.

## Reproduce

On the Studio with XcodeGen and the tvOS 26.4 simulator runtime:

```sh
xcodegen generate
SIM_ID=$(xcrun simctl create 'Kids Countdown Isolated QA' \
  'com.apple.CoreSimulator.SimDeviceType.Apple-TV-4K-3rd-generation-1080p' \
  'com.apple.CoreSimulator.SimRuntime.tvOS-26-4')
xcrun simctl boot "$SIM_ID"
xcodebuild -project KidsCountdown.xcodeproj -scheme KidsCountdown \
  -destination "platform=tvOS Simulator,id=$SIM_ID" \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test
```

Use a new simulator for clean library data. The UI tests press the native remote instead of invoking view actions or pre-seeding the library.

## Metal visual revision

Full-screen playback uses a bundled, native Metal render pipeline: indexed world geometry, hardware depth testing, a perspective camera, shaded steel and rock, layered distant fog, moving light, and spatial finish particles. The first original worlds are **Canyon Run** (a ride through a sunset canyon and finish checkpoint) and **Moon Garden** (a mirrored lake, glass archway, and a spark that approaches a central lantern). The other look presets use the garden scene and vary its color direction in this first pass, not nine authored 3D worlds. Playback centers the countdown at 50% opacity without scene names, status captions, or celebration text. Duration playback holds a leading minute zero for seven seconds, fades it over two seconds, then fades the now-leading colon over the next two seconds. Optional progress uses a five-point line at 20% opacity flush with the bottom edge. The Remote restores controls when hidden. Pause freezes both time and ambient phase; Reduce Motion uses a fixed camera and no moving particle burst.

For a private, isolated-simulator capture, the Debug app accepts `SIMCTL_CHILD_KIDS_METAL_PREVIEW=coaster` or `garden` as a launch environment variable. `SIMCTL_CHILD_KIDS_METAL_PREVIEW_SECONDS=22` makes a short real-time demo countdown; it does not speed up the clock. Both conditions use the actual production playback and renderer; Release has no demo entry.

### Glowing trail countdown worlds

- **Pumpkin Glow**: the spark runs along the amber trail; at zero it lights up the pumpkin's smile and warm star confetti drifts away.
- **Candy Cane Snow**: an icy ribbon shortens toward the striped candy cane; snowflakes fall across the scene at zero.
- **Lantern Trail**: a golden spark follows a meandering trail; the lantern lights and fireflies drift out and upward at zero.

Each scene is generated in Metal from the same elapsed fraction and deadline as the clock. Pause freezes the spark. With Reduce Motion the numeric clock and progress remain, the trail updates at the timer cadence, and the zero pose lights up without particle motion.

## Roller coaster courses

Pick a layout, its scenery, and a rail color independently in the timer editor. Canyon Bend, Ridge Runner, Cloud Figure Eight, and Island Rings are separate arc-length-sampled 3D tracks. The finish cloth appears only on the final approach; the driver's viewpoint crosses the real banner plane at the deadline and coasts to a full stop over four seconds. Long timers add complete laps at the same cruise speed instead of slowing the whole ride down or accelerating the last part. Pausing and reopening keep the current course phase and scenery seed; a deliberate restart rerolls prop placement, cloud phase and lighting within the chosen palette. In **Track, setting & paint**, enable **Change each run** independently for scenery and rail paint. Each enabled choice changes on restart or **Remix scenery**. Picking a specific option pins that column again. The track stays fixed. The editor shows a frozen frame of the actual Metal route. An expired coaster reopens on the Start Over screen. System Reduce Motion uses fixed views and no moving finish. This is a simulator iteration, not a physical-hardware performance test.

Each world has three original landmarks. Sandstone Sunset has a rock arch, wind pump and water tower. Alpine Morning has a chalet, ski gondola and snowman. Lantern Lagoon has a lighthouse, sailboat and pagoda. Candy Dunes has a sundae, frosted doughnut and wrapped sweet. Crystal Night has an orrery, star spire and crescent moon.

Restarting a pinned world or choosing **Remix scenery** cycles the landmark on the last bend, visible with about 11 seconds remaining. Reopening the same saved ride preserves the design. Rides saved before the three-design library retain their original two-design sequence until a restart or remix. The 15 landmark designs share the track with six procedural shape families. The families have eight profiles and eight ornament options each, for 384 mesh combinations. Color, orientation and placement do not add to the inventory. Landmark clusters alternate sides of the route, with smaller companions, a separate distant layer, and clearance for the track, banner and braking area. Layout and colors are still predictable even when the specific objects vary. Existing timer designs load without migration through backward-compatible defaults.

Debug capture can set `KIDS_METAL_RIDE_LAYOUT`, `KIDS_METAL_RIDE_SCENERY`, `KIDS_METAL_RIDE_PAINT`, and `KIDS_METAL_RIDE_SEED` as simulator app environment values (prefix with `SIMCTL_CHILD_` when launching from the command line).

## Centered Magic Trail collection

The 32 themes in `FuseCatalog.swift` are separately selectable and persist by theme identifier. The original 30 are joined by Santa’s Sleigh and Christmas Tree. Each centerpiece is its own original, transparent ImageGen PNG. Source artwork and the three original prop atlases live in `Sources/FuseArt.xcassets`; `docs/fuse-artwork-manifest.json` records every image and its source hash. The generator prompts specify detailed miniature product photography, original materials, a clean transparent silhouette, and no UI elements; the subject names are listed in the manifest. The app fits the visible artwork without changing its proportions; there is no code-drawn centerpiece fallback.

The spark winds around the artwork and reaches it at zero. Seven seconds of original themed particle effects are accompanied by two bursts of recognizable raster props, not just confetti recolors. For example, Halloween has wrapped candy, the candy cane has peppermints, the sleigh scatters gifts, the Christmas tree has ornaments/tinsel/bulbs, and the Easter egg has jelly beans, a sugared marshmallow chick, and a chocolate rabbit. Reduce Motion skips particle and illustration motion without changing timing. Completed timers show the resting image on reopen instead of replaying the burst.

## Coaster finale

All four routes enter a horizontal straight section at the exact zero banner crossing, brake physically for four seconds, then park for ten seconds. Visible scenery and track parts begin dropping every 150 ms with a seeded duration between one and four seconds per part. Terrain and sky remain until the final fade; the only action on black is Start Over, beside a small live local time and date in the upper corners. An already-ended coaster opens directly to that screen. Date timers open their editor to choose a fresh date. System Reduce Motion skips falling movement.
