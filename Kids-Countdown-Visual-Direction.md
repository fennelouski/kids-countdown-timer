# Kids Countdown Timer — full-screen world direction
December 19, 2026 • Revision to the visual requirements, not a change to timer behavior

The play screen is a place, not a control panel. Turn off the numbers in a review build and the image should still read as an animated, authored 3D world. Turn the numbers back on and a child across the room should know how much time is left immediately.

## Reference patterns
- [Crazy Timers: 10 Minute Rocket Timer](https://www.youtube.com/watch?v=CTQB4yiWZoI): the creator describes a visible progress mechanism and a launch on zero. Use that anticipation/payoff relationship, not its artwork or layout.
- [Timer Machine: Candy Ocean Timer](https://www.youtube.com/watch?v=tnNEjdkeKfI): the creator describes an ambient underwater setting, a useful contrast to the high-energy timer. Use distinct motion at separate depths and different energy levels for cleanup and bedtime.
- [Epic Timers: roller-coaster reference](https://www.youtube.com/watch?v=f5i0q4wk0zY): a point-of-view journey provides camera motion and foreground passing cues. This is a ride reference; its current YouTube title no longer promises a timer.
- The references are publicly viewable source pages and reference previews. Cloud playback stalled; no frame-by-frame claim or video import.

## Play-screen acceptance
1. Full screen: Metal art fills all four edges, outside safe-area insets. Only numbers and controls respect the television's safe area. No rounded stage, picture frame, permanent card, or gradient as the hero.
2. Native 3D: perspective, authored meshes, depth-tested occlusion, original art direction, and distinguishable foreground/midground/background. Perceived motion should not rely on moving a flat texture.
3. Visual progress: the loop can breathe, but remaining time still changes a visible part of the world. The forward ride arrives rather than abruptly cutting off; the calm setting has a quiet ending. No jump-scare or strobe.
4. Readability: use a naturally quiet region behind large, stable digits; a subtle outline or shadow may support them. Buttons appear on demand and never strand Siri Remote focus.
5. Reduced Motion: static framing and no moving particles or camera roll; digits, pause/resume and completion remain understandable. Date mode must not need to render animations while backgrounded.
6. Leave timer creation, saving, rerun, pause and persistent deadlines intact. Theme previews must accurately represent the scene families available; placeholder tints are not a shipped full catalog.
7. Review moving footage at normal speed and the real zero state, not just single frames. Verify edge pixels, elapsed-driven progress, assistive settings and simulator integration. Confirm physical GPU performance and living-room contrast only once real Apple TV testing is authorized.

## Initial art direction
- **Canyon coaster:** cockpit-height camera above twin rails. Supports and portals sweep past close to the viewer while tall mesas drift slowly in the distance. A luminous arrival gate supplies a visible destination.
- **Moon garden:** jewel-toned water, shrine arch, stepping stones and low fog. A soft spark advances toward the shrine as time runs out; a small bloom or lantern sparkle ends the timer quietly.

Broader original worlds (holiday objects, ocean and light show) are separate production work, not finished merely because nine theme presets exist. No references, ads, recognizable third-party characters, or external streaming at runtime.
