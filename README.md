<p align="center">
  <a href="https://countdown.nathanfennel.com/"><img src="docs/countdown.svg" width="100%" alt="Kids Countdown Timer for Apple TV, iPhone, iPad and Mac"></a>
</p>

<p align="center">
  <strong>Race a roller coaster to the finish line. Watch a castle fall asleep, one window at a time.</strong>
</p>
<p align="center">
  <a href="https://countdown.nathanfennel.com/"><strong>Start a web timer ↗</strong></a>
  &nbsp; · &nbsp; <a href="#pick-a-world">Explore the scenes</a>
  &nbsp; · &nbsp; <a href="#run-the-app">Run the app</a>
  &nbsp; · &nbsp; <a href="https://countdown.nathanfennel.com/support">Get help</a>
</p>

Kids Countdown gives children a way to see how much time is left. Set 30 seconds for a quick game, five minutes for cleanup, or a date for the next birthday. The scenery follows the clock, even when you pause or change the time.

## Pick a world

| [![A gold three over the finish line in a red rock canyon](docs/gallery/canyon-finish.png)](docs/gallery/canyon-finish.png) | [![A moonlit castle with silhouettes in the windows](Shelf/Artwork/shelf-clockMoonCastle.jpg)](Shelf/Artwork/shelf-clockMoonCastle.jpg) |
| :--- | :--- |
| **Canyon Bend** · Pick a track, speed and number of inversions. The coaster crosses the finish line at zero. | **Moon Castle** · Follow the little stories in 20 windows. One light goes out every 5% of the way to bedtime. |
| [![A builder with shears and two foxes near a cactus](docs/gallery/websling.png)](docs/gallery/websling.png) | [![A braided fuse winding around a red and gold dragon](Shelf/Artwork/shelf-fuseDragon.jpg)](Shelf/Artwork/shelf-fuseDragon.jpg) |
| **WebSling** · Watch a builder clear the land, trade tools and finish a project sized to the timer. Stay for sunset on runs of 21 minutes or more. | **Dragon Parade** · Follow the spark around a winding rope until the dragon springs to life. Choose from 32 illustrated fuse themes. |
| [![Hot air balloons drifting over layers of hills at dusk](Shelf/Artwork/shelf-clockBalloonValley.jpg)](Shelf/Artwork/shelf-clockBalloonValley.jpg) | [![Days, hours, minutes and seconds until Christmas Day](docs/gallery/christmas.png)](docs/gallery/christmas.png) |
| **Balloon Valley** · Take the slow way across the hills with a sky full of hot air balloons. | **Christmas Day** · Count down to a date in days, hours, minutes and seconds. Snow and twinkling lights keep the tree company. |

*Gallery images include native playback captures, a WebSling development render and Apple TV Top Shelf artwork. Select any image for a closer look.*

**[HWvH](Shelf/Artwork/shelf-hwvh.jpg)** · Watch two toy cars trade the lead through hairpins, jumps and loops. Pick one of seven tracks or choose **Random** to rotate through all seven.

## Try it with your family

- **Apple TV** — Put the app in the top row to open recent timers from the Home Screen. Hold Select on a timer to edit, move or delete it. Press Select for playback controls. On a duration timer, Play/Pause pauses or resumes, Left adds a minute and Right takes one away.
- **Date countdowns** — Press Play/Pause on the Siri Remote to start fireworks, including on New Year’s Eve. Press again to let the last fireworks finish. The clock keeps counting down. On iPhone, iPad or Mac, use **Light Show** in the playback controls or press Space.
- **iPhone and iPad** — Choose a photo or looping video from Photos or Files as your background. Tap for playback controls. Send the countdown to a second screen while keeping the buttons on your device. WebSling and HWvH play in landscape on conventional iPhones. On iPhone Duo, partially fold the display to put the scene and clock on separate panels.
- **Mac** — Add your own photos, pick a transition and export a 1080p countdown video. See the [Mac guide](Mac/README.md) for shortcuts and export details.
- **Web** — [Make a timer in a browser](https://countdown.nathanfennel.com/). Try “18-minute bedtime timer” or choose a date and use **Play fireworks** during the countdown. The browser has its own set of backgrounds.

Timer libraries stay on each device. Names of recent timers can appear on the Apple TV Home Screen. Read about [privacy and timer suggestions](https://countdown.nathanfennel.com/privacy).

## Run the app

Open a checked-in Xcode project, choose a scheme and select a compatible destination. Use Xcode 27.1 or newer to compile the iPhone Duo layout APIs.

| Platform | Project | Scheme | Deployment target |
| --- | --- | --- | --- |
| Apple TV | [KidsCountdown.xcodeproj](KidsCountdown.xcodeproj) | `KidsCountdown` | tvOS 17+ |
| iPhone and iPad | [KidsCountdown.xcodeproj](KidsCountdown.xcodeproj) | `KidsCountdownMobile` | iOS 17+ |
| Mac | [KidsCountdownMac.xcodeproj](Mac/KidsCountdownMac.xcodeproj) | `KidsCountdownMac` | macOS 14+ |

Press **⌘R** to run or **⌘U** to test. For a physical device, choose your development team and matching identifiers for the app and its extensions. The Apple TV app and Top Shelf extension share a keychain access group.

For a local web preview, run `python3 -m http.server 8000 --bind 127.0.0.1 --directory Website` and open [localhost:8000](http://localhost:8000). This serves the browser timer with local parsing. The optional [suggestion endpoint](Website/api) runs separately.

## Inside the countdown

| Explore | Start here |
| --- | --- |
| How a ride reaches the banner on time | [Course geometry](Sources/CoasterCourse.swift) · [Metal renderer](Sources/CountdownWorld.metal) |
| How the spark and finale work | [Fuse catalog](Sources/FuseCatalog.swift) · [Fuse shader](Sources/FuseWorld.metal) · [Artwork manifest](docs/fuse-artwork-manifest.json) |
| How the builder chooses a project | [Autoplay guide](Tools/WebSlingAutoplay/README.md) · [Planner](Tools/WebSlingAutoplay/entry.ts) · [Wildlife and daylight](Sources/WebSlingAmbience.swift) |
| How the cars race | [HWvH track layouts](Sources/HWvHCourse.swift) · [Race timing and camera](Sources/HWvHRace.swift) · [Player](Sources/HWvHAutoplay.swift) |
| How the clock survives pauses | [Timer model](Sources/TimerModel.swift) · [Model tests](Tests/TimerModelTests.swift) |
| How to change a translation | [57 language and regional tables](Localization/README.md) |

See the [developer guide](docs/development.md) for checks and capture instructions, [scenery credits](Behind-Clock-Provenance.md) for artwork and star data, and [runtime notices](Resources/native-tv/licenses/runtime) for bundled dependencies.
