# Kids Countdown Timer for Mac

Open `KidsCountdownMac.xcodeproj`, choose the KidsCountdownMac scheme, and run on My Mac. Or run `./script/build_and_run.sh --verify` for a local unsigned development build. The target shares the Apple TV countdown model, timing, saved timer format, world renderer, localized theme names, and source artwork without sharing a database or requiring an account.

- **Command–N** opens a new timer. **Space** pauses or resumes a duration timer. On a date countdown, press **Space** to start fireworks and press it again to let the last bursts finish. The clock keeps running. **Command–R** restarts a duration timer. **Command–E** exports a video. **Escape** returns to the library or dismisses editing.
- Start a quick timer or save a duration or event countdown. Pause state and end times persist when the window or library is reopened. Clock sizes are requests: the entire time scales down if the window is too narrow.
- Describe a timer, such as “18 minutes for reading”, and select the sparkles to fill in the editor. Names stay local. Choose a background by category, customize a coaster or fuse, or select a WebSling world and activity. Behind the Clock uses the original stills on Mac.
- Playback shares the Apple TV final ten seconds, including the quieter Goodnight countdown and Reduce Motion support.

- Add local photo slides in the editor. Reorder or remove them, preview the slideshow, set its pace, and choose Cut, Crossfade, or Slide left. The timer saves normalized copies inside the app; it does not need continued access to the original files or send them anywhere.
- Export creates an H.264 1080p MP4 where you choose. Export the full countdown or explicitly select the final segment. The export panel, suggested file name and countdown numerals follow your language and region. Custom titles keep their spelling. The export retains one second at zero, uses ordered photos and transitions, and uses a simple background if no photos are selected rather than capturing a built-in Metal world.

`xcodegen generate` regenerates the committed Xcode project when `project.yml` changes. The app scheme includes model and native desktop UI tests.
