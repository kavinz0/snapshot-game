# Design

Measured from the two target pictures (13: camera view, 14: editing screen). Values live in `scripts/ui/ui_kit.gd`.

| Token | Value | Use |
| --- | --- | --- |
| Background | `#131619` | Review screen, menus |
| Accent | `#3f7df5` (picture 14 measures `#5181e5`; ours is stronger over bright scenery) | Main button, timer bar, selection |
| Text | `#f6f4ea` | Main text |
| Green | done and in focus | Never used for decoration |
| Amber and red | running low, last ten seconds | Never used for decoration |

Typeface: Inter, one variable font file cut down to 122 KB.

## Rules

- The middle of the screen stays empty. While the camera is raised, the objective list folds to icons so it never covers the picture.
- The viewfinder always says why a photo would not count: "Get 4 m closer", "Fit more of it in the frame", "Out of focus, press R".
- A missed objective is shown as missed. A spare photo may fill its place but never counts.
- Colour is never the only signal; icons and words change too.

## Compared with target picture 13

Same: golden light over a lake, gazebo, dock, arched bridge, pines, flowers; HUD layout, corner frame, focus panel, shutter button, thumbnail.

Different: the park is stylised and flat-shaded, not near-photoreal, because of the Chromebook target. Exposure and ISO readouts are left out, because no such control exists yet and a readout that does nothing would be fake. A countdown timer is added.
