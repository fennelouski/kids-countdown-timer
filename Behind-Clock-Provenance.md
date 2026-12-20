# Behind The Clock landscapes

Redwoods, Nebula, and Tide are copied from the integrated Behind The Clock tvOS
build revision `f4cea5a09098254676cf501a10a0981b54c1e57c` in `backgroundclock`.
The three JPEG paintings, asset metadata, and ClockMotionSource dataset are
copied byte-for-byte. They use the source's respective shader plate IDs
3, 7, and 9. The countdown's own custom Metal worlds are separate.

The adapted renderer preserves the authored full-frame Metal sampling, texture
aspect-fill, lifecycle and Reduce Motion policy. The original still painting
appears instantly as a safe fallback whenever playback is off or unavailable.
Pause, completion, reduced motion, low power, serious thermal state, and
inactive views prevent motion; the countdown is independent of the renderer.

Select under **Choose a look** for either Minutes or Date, without changing any
timer values. The newly added backgrounds do not replace existing themes or
alter old saved theme values.

## Playback choice and verification

**Animate landscape** belongs to each countdown. It controls both the editor preview
and playback. Off keeps the original still painting visible. On allows the bundled
shader when motion, power and lifecycle policies permit. Older saved countdowns
retain their previous behavior.

`BehindClockBackdropTests.testImportedPaintingsAndShaderMatchOriginalIntegration`
checks the bytes from the installed tvOS datasets against the local import in
`30fcb9c99db21a60f938fae69e517daa2b9b23b3`. To compare the source files locally,
run `git diff 30fcb9c -- Sources/BehindClock.xcassets`. The GPU test samples
each plate twice at the same instant, then again later, to distinguish actual
landscape animation from changes to the countdown overlay.
