# Performance

Target: 60 frames per second on a low-end Chromebook.

**This target is not proven. SNAPSHOT has never run on a Chromebook.** Every number here comes from an Apple M2 Mac, which is many times faster. The numbers are good for comparing two builds, and for nothing else.

## Measured on 22 December 2026 (Apple M2, 8 GB)

Browser build in the Claude desktop app's Chromium pane, 1366 × 768 page, `?perf=performance`:

| Average | Slowest 1% | Worst frame | Frame on shutter press |
| --- | --- | --- | --- |
| 60.0 FPS (screen limit) | 52.1 FPS | 23.6 ms | 17 to 23 ms |

Desktop build, `tools/perf.sh`, 1366 × 768 window, no frame limit:

| Profile | 3D size | Average FPS | Slowest 1% | Peak draw calls | Peak triangles | Video memory |
| --- | --- | --- | --- | --- | --- | --- |
| Performance | 853 × 480 | 197 | 75 | 315 | 173,000 | 65 MB |
| Balanced | 1024 × 576 | 110 | 45 | 331 | 231,000 | 73 MB |
| Quality | 1366 × 768 | 115 | 53 | 439 | 367,000 | 88 MB |

Frame rates on this Mac moved by a third between identical runs, because the chip changes its own speed and macOS limits windows. Balanced is not really slower than Quality. Treat draw calls, triangles and memory as the reliable columns.

Download size: 18.4 MB compressed (engine 9.6 MB, game 8.7 MB).

## Budgets for the Performance profile

| | Budget | Now |
| --- | --- | --- |
| Draw calls | 350 | 315 |
| Triangles | 200,000 | 173,000 |
| Video memory | 120 MB | 65 MB |
| Download | 25 MB | 18.4 MB |

The budgets are estimates. Change them after the first real Chromebook test.

## What keeps it cheap

- No real-time lights, shadows, reflections or global illumination.
- Light is worked out per corner of each shape, not per pixel, for everything except ground, water and sky.
- Far trees use simple shapes. Grass gets thinner and ends sooner on lower profiles. Photo subjects are never thinned out.
- Focus blur is off in the live view on the Performance profile. Photos always have it.
- `Auto` starts at Balanced and lowers the 3D size, then the profile, when frames run late.

## Found and fixed

The photo blur (40 samples per pixel) was being drawn over the live game on every frame. Removing it took the Quality profile from 95 to 145 FPS in back-to-back runs.

## Next: a real Chromebook

1. Open the browser build with `?perf=performance` on the slowest Chromebook available, on battery.
2. Copy the `[perf]` line from the console into this file, with the exact model name.
3. If it is under 60 FPS, first try a 640 × 360 3D size, then cut ground cover, the largest single cost.
