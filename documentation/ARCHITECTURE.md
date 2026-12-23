# Architecture

## The main idea

Low-end Chromebooks cannot light a park in real time, so nothing is lit in real time. A bake step on the developer's computer works out the terrain, plants, shadows and reflections once and saves them. The game only loads the result.

```
tools/bake  ->  assets/parks/evergreen/*.res  ->  EvergreenPark  ->  the running game
```

## Rendering

- Renderer: Compatibility (WebGL 2), the only one Godot can run in a browser.
- `shaders/atmosphere.gdshaderinc` holds the light, sky and haze functions. Every material uses it, so one mood is one set of global values (`scripts/environment/atmosphere.gd`).
- `light.res` is one 1024 × 1024 picture of the park from above: sun, open sky, ground height and shoreline. Shaders read it instead of casting shadows.
- 35,000 plants and stones are drawn in batches, one per 16 m or 32 m square.
- 3D is drawn at a lower resolution and scaled up. The interface stays sharp. `Graphics` lowers the resolution further when frames run late.
- Two rules that are easy to break:
  - Nothing important may be transparent. The focus blur reads a copy of the screen made before transparent things are drawn.
  - The photo blur sits on its own layer (`PhotoCapture.BLUR_LAYER`). If the player's camera ever draws that layer, frame rate drops by about a third.

## Game code

| Part | File | Job |
| --- | --- | --- |
| Wiring | `scripts/main.gd` | Decides who talks to whom. No rules here |
| Clock | `match/match_director.gd` | Phases end at a time, not after a number of frames |
| Round | `match/photo_round.gd`, `round_rules.gd` | Camera uses, which photo fills which objective |
| Player | `player/player_controller.gd` | Run, slide, vault, climb out of water |
| Camera | `photography/handheld_camera.gd` | Raise, zoom, focus, flash, grid |
| Seeing | `photography/framing.gd`, `subject_finder.gd` | What is in the photo, how big, how sharp, hidden or not |
| Objectives | `photography/objective.gd`, `objective_generator.gd` | Whether a photo counts; picks five fair ones |
| Photos | `photography/photo_capture.gd` | Draws one 960 × 540 frame when the shutter fires |
| Animals | `scripts/wildlife/` | Position is a formula of the match clock |
| Screens | `scripts/ui/` | Built from `ui_kit.gd` |

## Editing

```
Photo (picture + facts)  +  PhotoEdit (numbers)  ->  develop.gdshader  ->  preview, filmstrip, preset cards, review
```

| Part | File | Job |
| --- | --- | --- |
| Edit | `editing/photo_edit.gd` | One photo's settings: ten adjustments, crop, rotation. Knows the limits |
| Session | `editing/edit_session.gd` | The five edits, history, copy and paste, submit. No screen code |
| Presets | `editing/presets.gd` | The three looks and the checks on what is loaded from disk |
| Look | `shaders/develop.gdshader` | Draws an edited photo at any size in one pass |
| Screen | `ui/editor/edit_screen.gd` | Layout, keys, messages. Also the preset editor |
| Parts | `ui/editor/` | Preview, slider, clock, photo card, side panel, all-photos view |

- **The picture is never changed.** An edit is a short list of numbers beside it. Undo, before and after, copy and paste all follow from that, and Stage 4 only has to send the numbers.
- **One shader draws every version of a photo**, so a preset card always matches what the preset does.
- **A new adjustment** needs one line in `PhotoEdit.ADJUSTMENTS`, one uniform in the shader and one icon. The slider, undo, presets, copy and paste, and the review pick it up. Curves, colour ranges and masks hold more than one number, so they also need their own control.
- **Presets and paste carry the ten adjustments, not crop or rotation.** A crop fits one photo.
- **Only what changed is redrawn.** The session lists which photos the last step touched. A slider step costs about 0.05 ms on the development Mac.
- **The park is switched off while editing.** Neither its drawing nor its animals run.

## Decisions that later stages rely on

- **A photo is judged by geometry, not by looking at pixels.** The same position, zoom and clock always give the same answer. A server can repeat the check without a graphics card.
- **Photos are the same on every device.** They are always drawn at 960 × 540 with the same blur, whatever the graphics setting.
- **Animals need no network traffic.** Every player works out the same position from the same clock.
- **Subjects have a photo range** (`PhotoSubject.photo_range()`: 8 m plus 2.5 × size). Before this rule, a test bot finished whole rounds from the start line using zoom.
- **Objectives are fair by construction.** Each set covers at least two zones, repeats nothing, and has a shortest route of 122 m or less.
