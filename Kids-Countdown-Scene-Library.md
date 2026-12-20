# Countdown scene library: ride variety, timed finishes, and glowing trails

Revision requested Dec 19. All playable scenes fill the screen. Keep the readable countdown and on-demand Siri Remote controls; keep scene choice separate from duration/date semantics.

## Coaster
- Choose a real track geometry and a scenery theme independently. Multiple authored layouts must differ in shape, elevation, and rhythm, not just color. The finish banner spans the track above the car; it remains visible as the car approaches and readable at living-room distance.
- Bind the front of the train reaching the finish plane to the actual timer deadline. The displayed countdown must not reach zero as the train reaches a different point. At crossing, begin a short continuous braking motion on a safe runout; the end state is a stationary train, not a camera jump, wrap, fade to a moving track, or looping celebration.
- Keep the familiar journey at both short and long durations. Test the app's supported extremes, Nathan's 13-minute example, date mode, pause immediately before zero, relaunch while running, and reopening an already-expired timer. No offscreen/background wake promise. Expired reopen should show the parked end, not repeat a finale that elapsed away.
- Generate the scenery with stable per-run seed, intentional authored zones, terrain anchoring, density budgets, and clearance from rails, banner, and braking route. Preserve that seed on resume. A deliberate new run can choose another seed. Distinguish authored model families, actually generated geometry variants, and recolors in any release claim. Check two seeds on the same layout/theme and same-seed retesting.
- Verify behavioral math in unit tests and collect native footage showing the final approach, the actual zero crossing and the full stop, plus alternate layouts. For diagnostic frames, cover digits and see whether progression is legible. An accelerated fixture may prove an edge case only if labeled; it is not a normal-speed experience claim.

## Ambient animated scenes
- Use eligible original animated Behind the Clock material, preserving the existing scene's shader motion and asset provenance rather than taking a screenshot. The timer needs only the backgrounds, not the clock app's UI or settings.
- Each imported scene is independently selectable. Respect Reduce Motion; time continues even when decorative motion is off. Benchmark memory and frame pacing on actual hardware separately if authorized.

## Glowing-trail examples
- A shortening path makes elapsed time legible even with digits masked; the destination changes at zero. Make each ending distinct and suitable for kids, including a visually readable finish with sound off. Avoid weapon imagery, startling flashes and mandatory audio.
- First examples can cover contrasting energy levels (pumpkin brightening, candy-cane flurry, lantern light). The thirty proposed endings are a concept backlog, not a launch requirement or a claim they are implemented.

## Integration checklist
- Old saved timers and unrelated visual choices still open; corrupt/default fallback retains existing safety.
- Re-run the native timer library flow, duration pause/resume, exact date editing, focus after chrome hide, and every new renderer branch.
- Verify each shader is actually linked/copied as applicable, resources load offline, and multiple scenes stay distinct in moving capture.
- Do not publish or install on the household TV solely on a simulator result.
