# Behind The Clock landscapes

**Scenery** offers seven animated paintings and twelve animated illustrations for both duration and date timers. The seven original paintings retain their saved IDs and individual motion masks.

## Shared illustrations

The twelve illustration themes originated in backgroundclock commit `203bbb3`. Kids Countdown now draws them in `Sources/Illustrations.swift` and `Sources/SceneryStories.swift` using the elapsed countdown time. They retain the earlier asset names and do not use the seven Metal motion masks.

To regenerate the still previews on macOS, run `Tools/render-illustrations .build/illustrations`. This draws the same SwiftUI scenes at 2560 × 1440 for the matching `Standby*.dataset` directories and at 1920 × 1080 for `Shelf/Artwork`. An optional second argument specifies the number of preview frames per scene at 15 fps. Only replace files with matching names after verifying the results.

## Source and permission

The owner authorized first-party reuse in Kids Countdown. The source repository is `fennelouski/backgroundclock`, pinned to `f4cea5a09098254676cf501a10a0981b54c1e57c`.

The three additional paintings and their tvOS manifests were introduced in `e99919d8b29e7736d5fa050c0b3c19eeb05478bc` by the same owner as the original album. Its authored Metal program was introduced in `e73ec282d41541c7d26e69a90474d18fdff45fbf`. The source's `Release/TV-Background-Album.md`, `BehindTheClock/TVStandbyScene.swift` and `BehindTheClock/TVLivingLandscape.swift` identify these original offline paintings and their corresponding shader branches. No external photo feed, personal photos, screenshots, later still illustrations or third-party library are included. The source contains no separate redistribution grant for these paintings. This reuse is limited to the owner's approved app.

## Atolls revision

The local Atolls painting and Top Shelf preview use a bird-free retouch of StandbyAtolls. The separate AtollSky panorama was generated for this app from the same reference. The local ClockMotionSource composites the panorama behind a skyline traced in the 1672 × 941 painting. The animated coastal flock remains independent of both images.

## Asset map

For each dataset below, the original files are `BehindTheClock/Assets.xcassets/<dataset>.dataset/<dataset>.jpg` and the adjacent `Contents.json`. The shared motion program is `BehindTheClock/Assets.xcassets/ClockMotionSource.dataset/ClockMotionSource.txt`. The matching datasets are bundled under `Sources/BehindClock.xcassets`.

| Saved ID | Dataset | Plate | Motion |
| --- | --- | ---: | --- |
| clockRedwoods | StandbyRedwoods | 3 | Forest light |
| clockNebula | StandbyNebula | 7 | Nebula light |
| clockTide | StandbyTide | 9 | Coastal water |
| clockSolstice | StandbySolstice | 8 | Falling snow, lit cabin and reflected moonlight |
| clockValley | StandbyValley | 2 | Rooted grass, seed heads and independently moving poppies |
| clockAtolls | StandbyAtolls | 4 | Independent Metal cloud panorama, lagoon ripples, refracted sunlight on the sandbar and palm movement |
| clockGlacier | StandbyGlacier | 11 | Prismatic ice light, sea reflections and mist |

## Playback and verification

**Animate landscape** applies to the editor preview and playback for each timer. Older records default to motion on. The still painting fills the display until the GPU is ready or if motion is unavailable. The existing viewer suspends animation for pause, completion, inactivity, Reduce Motion, low power and serious thermal pressure. Countdown timing is independent of the renderer.

`BehindClockBackdropTests` checks the installed JPEG and Metal fingerprints, saved choices, repeatable GPU rendering at the same instant, and motion at a different instant without any clock overlay. The regional checks cover the Valley foreground, Atolls lagoon and Glacier sea. `RemoteFlowTests` opens each new choice through the timer editor, saves it, captures playback with the controls hidden, reopens the editor and toggles motion.

## Spring meadow in Kids Countdown

The original Valley JPEG and imported motion source remain byte-identical. Animated Valley bypasses the imported warp branch. The app's SpringMeadow.metal uses 21 regions of the original painting as a petal atlas, fills their exposed ground with fixed patches of nearby grass, and draws the blooms on curved stems. Smaller instanced flowers, blades and seed heads use the same 1672 × 941 reference frame. The ground pass alternates a nine-second gust inside the middle hill with fourteen seconds of rolling mist behind the villa. One event starts per minute with a variable delay. Both masks fade to zero between events, leaving the road, villa, trees and skyline fixed. The still painting remains the fallback when landscape motion is disabled.

## Castle sky and foreground motion

Goodnight Castle and animated Moon Castle use a vector stage based on the existing Moon Castle composition. The still JPEG remains available for the library and reduced motion. The 15 rooms play a paper lantern story over 20 minutes, stretched for longer timers. Shorter timers play an excerpt. Restart shuffles the rooms, while pause and resume retain the order. Other scenery uses independent foreground elements over the existing paintings and motion passes.

The 276 positions in `CastleStars.dataset/CastleStars.csv` are adapted from [HYG 4.1 by David Nash](https://github.com/astronexus/HYG-Database/blob/main/hyg/CURRENT/hygdata_v41.csv). The cropped, projected catalog remains licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The bundled file includes the credit and license. Reproduce it with `python3 Tools/castle-sky.py /path/to/hygdata_v41.csv` using input SHA-256 `d9f69fd86bbf90a4e4d52b4c5c53eacfa6dfc0bfdef85bfd94f095e0bebe4ebd`.

The view centers on J2000 RA 5h36m, declination 0°, with north up. It uses a tangent plane, excludes the Sun and includes stars through magnitude 5.7. Terrain and the illustrated moon occlude the sky. The lunar arc follows countdown progress. No location data, ephemeris or network service is used.
