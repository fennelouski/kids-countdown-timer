# Kids Countdown Timer (tvOS)

Native SwiftUI prototype for Apple TV. New timer opens a Remote-friendly editor. Choose Minutes or Date, optionally name it and pick a look, then choose Save and start. The timer becomes full screen and is available in the local library. No account, network call, media download, or external content is required.

- **Minutes:** presets from 1 to 30 minutes and one- or ten-minute adjustments up to 24 hours. Running timers are anchored to absolute deadlines. Pause/resume and restart persist; opening an expired quick timer starts it again.
- **Date:** choose a preset or set a custom date; adjust the hour and minutes with the Remote. Saves the absolute deadline and the chosen time-zone identifier. The time and time zone display below the full-screen date timer. Date timers do not pause.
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

Full-screen playback uses a bundled, native Metal render pipeline: indexed world geometry, hardware depth testing, a perspective camera, shaded steel and rock, layered distant fog, moving light, and spatial finish particles. The first original worlds are **Canyon Run** (a ride through a sunset canyon and finish checkpoint) and **Moon Garden** (a mirrored lake, glass archway, and a spark that approaches a central lantern). The other look presets use the garden scene and vary its color direction in this first pass, not nine authored 3D worlds. The full-screen digits are composed separately for readability, without a central card. The Remote restores controls when hidden. Pause freezes both time and ambient phase; Reduce Motion uses a fixed camera and no moving particle burst.

For a private, isolated-simulator capture, the Debug app accepts `SIMCTL_CHILD_KIDS_METAL_PREVIEW=coaster` or `garden` as a launch environment variable. `SIMCTL_CHILD_KIDS_METAL_PREVIEW_SECONDS=22` makes a short real-time demo countdown; it does not speed up the clock. Both conditions use the actual production playback and renderer; Release has no demo entry.

## Roller coaster courses

Pick a layout, its scenery, and a rail color independently in the timer editor. Canyon Bend, Ridge Runner, Cloud Figure Eight, and Island Rings are separate arc-length-sampled 3D tracks. The finish cloth appears only on the final approach; the driver's viewpoint crosses the real banner plane at the deadline and coasts to a full stop over four seconds. Long timers add complete laps at the same cruise speed instead of slowing the whole ride down or accelerating the last part. Pausing and reopening keep the current course phase and scenery seed; a deliberate restart rerolls the set without changing the parent's layout, scenery palette, or paint choice. A timer reopened after completion displays the parked position. System Reduce Motion uses fixed views and no moving finish. This is a simulator iteration, not a physical-hardware performance test.

Seeded scenic placement chooses from six geometry families with 384 real model profiles/details shared by five curated worlds. Objects stay grounded and outside the track clearance corridor. Layout and colors are still predictable even when the specific objects vary. Existing timer designs load without migration through backward-compatible defaults.

Debug capture can set `KIDS_METAL_RIDE_LAYOUT`, `KIDS_METAL_RIDE_SCENERY`, `KIDS_METAL_RIDE_PAINT`, and `KIDS_METAL_RIDE_SEED` as simulator app environment values (prefix with `SIMCTL_CHILD_` when launching from the command line).
