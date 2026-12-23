# Performance

Target: 60 frames per second on a low-end Chromebook.

**This target is not proven. SNAPSHOT has never run on a Chromebook.** Every number here comes from an Apple M2 Mac, which is many times faster. The numbers are good for comparing two builds, and for nothing else.

## Measured on 22 December 2026, version 0.2.0 (Apple M2, 8 GB)

Browser build in the Claude desktop app's Chromium pane, 1366 × 641 page, `?perf=performance`:

| | Average | Slowest 1% | Worst frame |
| --- | --- | --- | --- |
| Park | 60.0 FPS (screen limit) | 56.2 FPS | 17.9 ms |
| Pressing the shutter | | | 18 to 20 ms |
| Editing, moving sliders without a pause | 60.0 FPS | 56.5 FPS | 17.7 ms |
| Editing, switching photos and presets | 60.0 FPS | 56.5 FPS | 17.7 ms |

An earlier run of nearly the same build had a worst frame of 29.6 ms while switching photos, so expect some spread.

Desktop build, `tools/perf.sh`, 1366 × 768 window, no frame limit:

| Profile | 3D size | Park FPS | Slowest 1% | Editing FPS | Slowest 1% | Peak draw calls | Peak triangles | Video memory |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Performance | 853 × 480 | 204 | 76 | 246 to 254 | 84 | 314 | 173,000 | 68 MB |
| Balanced | 1024 × 576 | 183 | 76 | 229 to 244 | 81 | 341 | 228,000 | 74 MB |
| Quality (0.1.0) | 1366 × 768 | 115 | 53 | not measured | | 439 | 367,000 | 88 MB |

Frame rates on this Mac moved by a third between identical runs, because the chip changes its own speed and macOS limits windows. Treat draw calls, triangles and memory as the reliable columns.

Download size: 18.6 MB compressed (engine 9.6 MB, game 8.9 MB).

## Budgets for the Performance profile

| | Budget | Now |
| --- | --- | --- |
| Draw calls in the park | 350 | 319 |
| Draw calls while editing | 250 | 186 |
| Triangles | 200,000 | 179,000 |
| Video memory | 120 MB | 68 MB (99 MB in the browser on a high-resolution screen) |
| Download | 25 MB | 18.6 MB |

The budgets are estimates. Change them after the first real Chromebook test.

## What keeps it cheap

- No real-time lights, shadows, reflections or global illumination.
- Light is worked out per corner of each shape, not per pixel, for everything except ground, water and sky.
- Far trees use simple shapes. Grass gets thinner and ends sooner on lower profiles. Photo subjects are never thinned out.
- Focus blur is off in the live view on the Performance profile. Photos always have it.
- The park is not drawn while photos are edited, and a slider redraws only the cards it changed.
- `Auto` starts at Balanced and lowers the 3D size, then the profile, when frames run late.

## Found and fixed

The photo blur (40 samples per pixel) was being drawn over the live game on every frame. Removing it took the Quality profile from 95 to 145 FPS in back-to-back runs.

Each slider step redrew all five photo cards and all three preset cards, about 0.37 ms of script time. It now redraws only what changed, about 0.05 ms.

## Next: a real Chromebook

1. Open the browser build with `?perf=performance` on the slowest Chromebook available, on battery.
2. Copy the `[perf]` line from the console into this file, with the exact model name.
3. If it is under 60 FPS, first try a 640 × 360 3D size, then cut ground cover, the largest single cost.
