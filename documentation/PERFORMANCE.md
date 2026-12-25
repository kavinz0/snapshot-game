# Performance

Target: 60 frames per second on a low-end Chromebook.

**This target is not proven. SNAPSHOT has never run on a Chromebook.** Every number here comes from an Apple M2 Mac, which is many times faster. The numbers are good for comparing two builds, and for nothing else.

## Version 0.11.0, 25 December 2026

Ranked play adds screens, nothing in the park. One desktop stress run on the M2 with eight players, seven of them bots (`tools/perf.sh performance 1366x768 bots`): 328 draw calls, 178,327 triangles and 80 MB of video memory at most, all within the budgets. The browser build was not measured again.

## Version 0.10.0, 25 December 2026

Browser build in the Claude desktop app's Chromium pane on the M2, 1366 × 768, `?perf=performance`, eight players, limited to 60 FPS. With `&bots` this device also thinks for seven bots, the most one can be asked to run. A quick match asks for three at most. Two runs each, one after the other.

| | Without bots | Running seven bots |
| --- | --- | --- |
| Park, average | 60.0 and 60.0 FPS (screen limit) | 60.0 and 60.0 FPS (screen limit) |
| Park, slowest 1% | 56.5 and 56.2 FPS | 50.4 and 50.7 FPS |
| Park, worst frame | 17.7 and 17.9 ms | 21.0 and 20.1 ms |
| All seven bots, per step of 16.7 ms | | 1.4 ms on average, at worst 4.0 ms for the bodies and 3.9 ms for thinking |
| Developing the bots' photos during editing, worst frame | | 18.9 and 17.7 ms |
| Peak draw calls | 299 | 299 |
| Peak triangles | 176,516 | 176,516 |
| Video memory | 85 MB | 85 MB |

Without bots the park is as fast as in 0.8.0. Seven bots cost two to three milliseconds in the slowest frames. A slow Chromebook would feel that more, and nobody has tried.

The desktop stress run now says how much of the time its window was visible (`uncovered`). Below 1.0 its frame rates mean nothing, because macOS does not draw covered windows. Earlier shutter times from fast computers may have measured only the first photo; now every photo is waited for.

First visit 17.0 MB.

## Version 0.8.0, 23 December 2026

Browser builds one after the other on the same Mac: the live website (0.7.0) and the new build. Chrome without a window, on the M2's graphics chip, 1366 × 768, `?perf=performance`, eight players, limited to 60 FPS. Two runs of 0.7.0, three of 0.8.0.

| | 0.7.0 | 0.8.0 |
| --- | --- | --- |
| Park, average | 60.0 FPS (screen limit) | 60.0 FPS (screen limit) |
| Park, slowest 1% | 54.9 and 56.2 FPS | 56.4 to 56.8 FPS |
| Peak draw calls | 300 | 299 |
| Peak triangles | 176,492 | 176,516 |
| First photo, worst frame | 28.9 and 30.5 ms | 27.8, 29.0 and 40.7 ms |
| Later photos, worst frame | 21.4 ms | 26.2 ms |
| Editing, sliders, worst frame | 17.5 ms | 17.7 ms |
| Editing, switching, worst frame | 19.7 ms | 21.9 ms |
| Results, counting up, worst frame | 49.4 ms | 45.7 ms |

Editing and results are from the first run of each. The differences are ordinary spread, neither a gain nor a loss.

First visit 16.9 MB instead of 16.5, mostly the five pictures of the themes.

## Version 0.7.0, 23 December 2026

Desktop build, `tools/perf.sh performance`, 1366 × 768, eight players: 209 FPS, slowest 1% 72 FPS, 331 draw calls, 179,100 triangles, 76 MB. The menu picture leaves the memory when a round starts. The menu itself draws no 3D.

First visit 16.5 MB instead of 16.0, mostly the menu picture. Speed and loading time in a browser were not measured: the browser window was in the background.

## Version 0.6.0, 23 December 2026

Desktop build, `tools/perf.sh performance`, 1366 × 768, eight players, seven ducks out of reach and a disrupted camera at the last stop: 190 FPS, slowest 1% 74 FPS, 331 draw calls, 179,100 triangles, 72 MB. With the disruption alone 196 FPS. The rings add four draw calls to the peak.

The browser build starts and draws the new shaders without errors. Its speed was not measured again, because the browser window was in the background and drew only a few frames.

## Measured on 22 December 2026, version 0.5.0 (Apple M2, 8 GB)

Browser build in the Claude desktop app's Chromium pane, 1366 × 768 page, `?perf=performance`. Seven other players run circles around the camera; `&alone` leaves them out:

| | Eight players | Alone |
| --- | --- | --- |
| Park, average | 60.0 FPS (screen limit) | 60.0 FPS (screen limit) |
| Park, slowest 1% | 56.0 FPS | 53.0 FPS |
| Park, worst frame | 17.9 ms | 21.5 ms |
| Pressing the shutter, worst frame | 37.5 ms | 29.3 ms |
| Editing, moving sliders without a pause, worst frame | 17.7 ms | 18.1 ms |
| Editing, switching photos and presets, worst frame | 21.2 ms | 35.2 ms |
| Results, counting up, worst frame | 39.1 ms | 43.3 ms |

One run each. The differences between the columns are ordinary spread, not a gain from having company. The first photo of a round and the moment the results open can each drop a frame or two.

Desktop build, `tools/perf.sh performance`, 1366 × 768 window, no frame limit:

| | Park FPS | Slowest 1% | Peak draw calls | Peak triangles | Video memory |
| --- | --- | --- | --- | --- | --- |
| Eight players | 186 | 73 | 327 | 179,100 | 72 MB |
| Alone | 199 | 72 | 319 | 173,300 | 71 MB |

Earlier, for comparison: Balanced 183 FPS, 341 draw calls, 228,000 triangles (0.2.0). Quality 115 FPS, 439 draw calls, 367,000 triangles (0.1.0).

Frame rates on this Mac moved by a third between identical runs, because the chip changes its own speed and macOS limits windows. Treat draw calls, triangles and memory as the reliable columns.

First visit: 16.0 MB (engine 6.6 MB, game 9.4 MB). Later visits load only the page until the next version.

## Budgets for the Performance profile

| | Budget | Now |
| --- | --- | --- |
| Draw calls in the park | 350 | 331 with eight players, bots or people |
| Draw calls while editing | 250 | 194 |
| Draw calls on the results screen | 250 | 98 |
| Triangles | 200,000 | 179,000 |
| Video memory | 120 MB | 76 MB (0.5.0: 115 MB in the browser on a high-resolution screen) |
| Download | 25 MB | 16.5 MB |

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
