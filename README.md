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
