# Working on Kids Countdown Timer

[Back to the project](../README.md) · [Mac](../Mac/README.md) · [WebSling](../Tools/WebSlingAutoplay/README.md) · [Localization](../Localization/README.md)

## Choose a check

Run these commands from the repository root. The Swift and catalog checks need macOS with Xcode. The JavaScript checks use Node 24 and the bundled code.

| Command | What it checks |
| --- | --- |
| `python3 Tools/localize.py --check` | Prepared language tables and generated string catalogs agree. |
| `Tools/check-locales` | Compiled catalogs, localized timer requests, voice labels and number formatting. |
| `Tools/check-usage` | Counter consent, local persistence and erasure. |
| `node --test Tests/usage.test.mjs` | [Private dashboard](../Tools/Insights/README.md), accepted counters, deduplication and report isolation. |
| `Tools/check-mobile-media` | Local photo and video imports, saved timers and removal using synthetic files in a temporary folder. |
| `Tools/audit-fuse-catalog` | Artwork, theme identifiers, particle references and the fuse manifest. |
| `node --test Tests/timer-api.test.cjs` | Timer suggestions, request privacy and API validation. |
| `node Tools/WebSlingAutoplay/verify.mjs` | The actual bundled engine, including mining, inventory, meals and the final reveal. |

The Xcode projects are checked in. When adding a target, dependency or resource, edit [project.yml](../project.yml) or [Mac/project.yml](../Mac/project.yml) and run `xcodegen generate` from the matching directory. Check the generated diff before committing.

## Test a ride

Choose an available tvOS simulator in Xcode or list destinations with the first command below. Set `TV_SIMULATOR_ID` to the ID of your selected simulator.

```sh
xcodebuild -project KidsCountdown.xcodeproj -scheme KidsCountdown -showdestinations

xcodebuild -project KidsCountdown.xcodeproj -scheme KidsCountdown \
  -destination "platform=tvOS Simulator,id=${TV_SIMULATOR_ID:?Choose a tvOS simulator}" \
  -jobs 1 -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:KidsCountdownTests/CoasterCourseTests test
```

For a short Debug run, use the scheme's launch environment. Set `KIDS_METAL_PREVIEW` to `coaster` and `KIDS_METAL_PREVIEW_SECONDS` to `22`. The clock runs in real time. For a matched pair of captures keep the same layout, scenery, paint and seed. See the [app entry point](../Sources/App.swift) for the available overrides.

Check the approach, the last ten seconds and the moment the camera crosses the banner. Pause on a slope, resume, then restart. Check the final frame with Reduce Motion enabled too.

## Test HWvH Autoplay

Choose **HWvH Autoplay** and pick a track. **Random** shuffles all seven courses once per timer start. Longer timers repeat the rotation with different cars and overtakes. The clock determines the current race, car positions and camera angle. The last race finishes at zero.

For a reproducible Apple TV preview, set `KIDS_METAL_PREVIEW=hwvh`, `KIDS_HWVH_TRACK=4` and `KIDS_METAL_PREVIEW_SECONDS=60` in a Debug run. This shows two races on Loop-de-Leap. Omit the track to preview Random. For interactive checks, use the normal player or run the following tests on a tvOS simulator.

```sh
xcodebuild -project KidsCountdown.xcodeproj -scheme KidsCountdown \
  -destination "platform=tvOS Simulator,id=${TV_SIMULATOR_ID:?Choose a tvOS simulator}" \
  -parallel-testing-enabled NO \
  -only-testing:KidsCountdownTests/HWvHCourseTests \
  -only-testing:KidsCountdownTests/HWvHRaceTests \
  -only-testing:KidsCountdownUITests/RemoteFlowTests/testHWvHTrackPickerAndRemotePlayback \
  -only-testing:KidsCountdownUITests/RemoteFlowTests/testHWvHMinuteJumpsAcrossTracksDuringPauseAndPlayback test
```

[HWvHCourse](../Sources/HWvHCourse.swift) adapts the seven starter layouts at revision `b9e2f31` of `hot-wheels-v-human`. To compare layouts, use `Core/Models/StarterPresets.swift` with its downhill starts and `Core/TrackKit` for the piece dimensions, loop geometry and layout solver. [HWvHRace](../Sources/HWvHRace.swift) drives the cars and camera locally, so playback works without a separate game installation.

The four [bundled car models](../Resources/native-tv/hwvh) come from the same project's Kenney Car Kit 3.1 and Toy Car Kit 1.2 source assets (CC0). The USDZ files share a unit width, a common forward axis and individual wheel pivots. The track thumbnails and Top Shelf artwork are still frames from `HWvHScene.poster`.

## Test changing displays

Use the mobile scheme. Start a timer, pause it, change orientation, then resume. When using a second display, check that playback controls remain on the phone. On iPhone Duo, try the cover, the open display, both fold directions and a narrow Split View window. The clock and buttons should stay clear of the fold.

The [layout tests](../MobileUITests/DuoLayoutTests.swift) cover the geometry independently of a live device. App-level rotation, gestures, camera cutouts and display handoffs still need a simulator or device.

## Share a useful report

Include the platform, OS version, timer duration, background and the steps that reproduce the problem. A screenshot taken just before zero is especially useful for timing issues. Use a sample timer name and remove family photos, personal dates and device identifiers before posting.
