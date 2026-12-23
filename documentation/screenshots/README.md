# Screenshots

Every picture is a real frame from the running game. None is a mock-up. `tools/shots.sh` retakes them.

- Stage 1 (Foundation): 22 December 2026.
- Stage 2 (Editing): 22 December 2026. Files whose name starts with `editor`, `editing`, `preset` or `change-keys`, the title, pause and review screens, and three of the four pictures in `08-final`.

Frames in `08-final` come from the browser build, the others from the desktop build at the Quality setting. The photos were taken by a script that walks to each subject, so some are framed badly.

| Folder | Stage 1 shows | Stage 2 adds | Known visual problems |
| --- | --- | --- | --- |
| 01-initial-state | The first frame ever drawn: no sky, black shade, HUD in the corner | The editor's first run: clock off centre, small logo, icons touching text | All fixed since |
| 02-layout | The park from nine places | The editor, with the slider values of target picture 14 | Dark shade on wood and stone; oily ripples close to water |
| 03-components | Viewfinder | Presets, crop and rotation, all photos, preset editor, key settings, pause, review, title | None known |
| 04-interactions | Tracking animals, objective complete, photo roll, last seconds | Zoomed in, a missed photo, the last five seconds, submitted | None known |
| 05-animations | Raising the camera, then the shutter, frame by frame | `editing.gif`: preset, next photo, preset, contrast, before and after | The GIF has fewer colours than the game and runs at 20 frames per second |
| 06-responsive | Viewfinder at three more screen sizes | Editor and review at the same sizes | At 1024 × 768 there is empty space above and below the photo |
| 07-performance | The developer overlay in the park | The overlay while a slider moves | Numbers are from an Apple M2, not a Chromebook |
| 08-final | A round in the browser build | Title, editor and review in the browser build | Only tested in one Chromium browser |

Compared with the target pictures: [picture 13](../DESIGN.md#compared-with-target-picture-13), [picture 14](../DESIGN.md#compared-with-target-picture-14). The target pictures are other people's work, so they are not in this repository.
