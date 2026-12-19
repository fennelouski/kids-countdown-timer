# Kids Countdown Timer

**Product requirements · v1 · 19 December 2026**  
**Platform:** Apple TV (native tvOS) · **Name:** working title, not reserved

## 1. What we’re building

A television countdown that children can understand from across the room and parents can start without pulling up a video. A parent can start a ten-minute cleanup timer again tomorrow or make a countdown to a vacation, Christmas, Halloween, a birthday, or any date. The clock—not a running video, downloaded clip, or animation frame—is the source of truth. The scene makes time visible for children who do not read numbers yet.

**Primary users:** A parent or caregiver with the Siri Remote, and children watching from anywhere in the room.  
**Core jobs:** Start a repeatable routine quickly; create a one-off anticipation countdown; see how much time is left with or without reading numbers; finish with a satisfying but non-startling cue.

**Not in v1:** Ads, accounts, a recommendation feed, external video playback, screen-time enforcement, multi-device sync, a promise to alert while the app is closed, or private names being sent to an AI service. No physical Apple TV installation, App Store submission, or name reservation is implied by a simulator build.

## 2. Library and navigation

- Launch into **My Timers**, a focusable grid with an unmistakable **+ New Timer** tile. A tile shows its name, mode, background thumbnail, and duration or date. An active timer is visibly different from a ready-to-start preset; a finished one says so rather than showing negative numbers.
- The remote’s directional pad, Select and Back/Menu should be sufficient. Use consistent, visible focus; never hide the focused control, steal focus when the clock ticks, or require hover. Return focus to the originating tile when closing the player. Handle zero timers, long names, and enough tiles to scroll.
- Select a saved duration timer to start it or reopen its active countdown. Select a date tile to show the same event, not create another deadline. Keep **Edit** and **Delete** separate from opening the tile; confirm deletion and leave other timers intact.
- **New Timer → Duration or Date → Name and timing → Suggested scene → Save & Show**. Saving commits the preset before transitioning to the full-screen player. Cancel leaves the library unchanged. If tvOS keyboard entry is awkward, presets and clear examples keep setup short.

## 3. Duration and date

| | Duration | Date |
|---|---|---|
| Set up | One-tap 1, 5, 10, 15, 20, and 30 minutes, plus custom input (13 minutes must work). Give a default title if the name is blank. | Set future local date and time; optional suggestions such as Christmas and Halloween. Show the resolved date, time, and time zone before saving; let the parent edit the suggestion. |
| In the player | Large `M:SS` or `H:MM:SS`; pause, resume, restart, and return to library. | Show whole days when distant, then hours/minutes/seconds as the event approaches; keep the event date accessible. No pause or restart of a calendar deadline. |
| On exit and reopen | A running timer continues based on its deadline. A paused timer stays paused with the same remaining time. A completed preset remains reusable. | Reopen the same absolute deadline even if the device changes time zone. Display the original event time zone where it matters. |
| At zero | Stop at zero, show a short finish cue and a durable “Time’s up” state. Never repeat the cue every render or relaunch. | Mark the date countdown complete; show “It’s here!” without automatically creating next year’s event. |

The display must never drift because a frame was skipped. Persist the start/deadline, pause state, and scene selection. Recompute from the clock on foreground/launch; do not “catch up” by replaying missed effects. If the system clock changes, reconcile the displayed duration with the stored deadline rather than running a stale in-memory tick counter. The app is not a precision wake-up alarm.

## 4. Full-screen player

The timer is the largest element on screen, with tabular digits, sufficient contrast over the brightest frame, a quiet title and unclipped text. Keep focusable controls inside TV-safe margins, with enough separation that children cannot accidentally dismiss or restart a timer. Use a scrim or stable text surface rather than dimming the scene until detail disappears. For a long date countdown, progress is based on time between creation and target, not a loop that implies an event is about to happen.

Honor system Reduce Motion and add a per-timer calm option where practical. Reduce Motion keeps the scene’s colors, an understandable static progress indicator, and the completion state, but disables travel, zoom, and bursts. Don’t use strobes, repeated screen-wide flashes, or a loud default finish. Any sound option should be separate from progress art; essential information must be visible without sound or color.

## 5. Backgrounds: selection and art

**Visual revision:** [Full-bleed Metal worlds](Kids-Countdown-Visual-Direction.md) supersedes the initial backdrop treatment below.

**Suggest fast, always let the parent override.** Start by matching the name, kind, and chosen date locally against tagged scenes: “put shoes on” can get a travel theme, “cleanup” an energetic one, “bedtime” a quiet one, and a December holiday an appropriate seasonal scene. Unrecognized titles default to a neutral look; the timer must never wait on a suggestion. Store the selected scene, not the suggestion score, and don’t silently replace a manual choice when editing the title. An on-device small classifier is a later improvement if real examples show keyword matching misses too often. No external inference is needed for the first build.

| Family | Direction |
|---|---|
| Quiet textures | Warm paper, soft dusk sky, slow gradients or sparse fireflies; bedtime stays calm. |
| Light show | Smooth moving ribbons and beams; no strobing. The movement can increase gently without competing with the digits. |
| Coaster ride | Original viewpoint animation that shows where the track is headed, with a still alternative and no compulsory camera travel. A simple procedural scene is fine for the first build; richer art comes later. |
| Build or dissolve | Tiles, stars, or confetti shapes accumulate or clear in proportion to elapsed time. Both directions should visually read as progress. |
| Spark trail | A glowing path winds around a pumpkin, ornament, candy cane, or other themed object. The visible spark advances with elapsed time; the finish is stylized confetti, snow, or stars. Never use a recognizable weapon or a realistic device. |

Package the starter set with the app so clocks and basic scenes work offline. Keep scene metadata (ID, name, tags, motion level, progress behavior, completion cue, and static poster) separate from timer records so adding backgrounds does not invalidate saved timers. Add a large, curated set in batches after the chooser and rendering performance are proven. Reuse art concepts from the portfolio only where we have rights and where they still read well behind this timer; don’t make another app a runtime dependency.

## 6. Deliverables and launch checks

**First testable build:** Native library, both timer modes, persistence, automatic local suggestions with manual override, full-screen playback, representative scenes from the families above, and Reduce Motion. Build and test on a dedicated tvOS simulator.  
**Release candidate:** Broader, reviewed background catalog and seasonal versions; check remote navigation and readability on actual Apple TV hardware with permission; profile representative scenes on-device; verify store naming in App Store Connect and prepare store assets only after the product is ready.

**Acceptance tests**
1. Create **Cleanup · 10 min**, accept the suggested scene, save directly into full-screen, and reopen it from the library.
2. Create **Shoes on · 13 min**, change the background, pause, leave, reopen, resume, restart, and verify the override survives an app restart.
3. Create a date countdown, verify its resolved local date/time, change the system time zone in a test fixture, and confirm the same event instant.
4. Return from background after a deadline and show completion once, no negative time or replay loop. Keep unrelated timers and their current states intact.
5. Compare build/dissolve or spark trail near 0%, 25%, 75%, and 100%; the clock and visual progress must agree. Confirm a still, readable alternative with Reduce Motion.
6. Navigate the empty and populated library using only remote controls. Check focus return, long-name truncation, contrast, and behavior offline.
7. Confirm timer names stay on-device and no scene makes a network request as a precondition for starting.

**What success looks like:** A parent starts a familiar timer in two remote actions or fewer after launch; a new timer can be created without instructions; a child can tell that time is passing even when the digits aren’t readable to them yet. No analytics are required to measure these in a moderated test.
