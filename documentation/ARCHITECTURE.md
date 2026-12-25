# Architecture

## The main idea

Low-end Chromebooks cannot light a park in real time, so nothing is lit in real time. A bake step on the developer's computer works out the terrain, plants, shadows and reflections once and saves them. The game only loads the result.

```
tools/bake  ->  assets/parks/evergreen/*.res  ->  EvergreenPark  ->  the running game
```

## From the start to the park

1. `web/shell.html` (browser only) shows the startup picture and counts downloaded bytes for the first 85% of the bar.
2. `StartupScreen` looks the same and fills the rest while icons, fonts, menu sounds and the menu picture load. No map is touched.
3. `TitleScreen` draws `assets/maps/evergreen.webp` with one shader (`shaders/backdrop.gdshader`): water ripples, leaves sway, near things drift. 3D is off. `scenes/dev/backdrop_shot.tscn` retakes the picture from the real park.
4. `Main.enter_map(then)` is the only way into a map. It gives a list of steps to `StepLoader`, shows `LoadingScreen`, then calls `then`. A loaded map is kept.

- `StepLoader` works for about 11 ms, then lets a frame be drawn. The bar is finished steps divided by all steps. Never add a step that only waits.
- Frames pass between steps, so nothing may run before the step that completes it. `tests/menu_test.gd` forces a frame after every step to catch this.
- A new map needs an entry in `data/maps.json`, its folder, its scene and a picture with its `_parts` twin (red water, green nearness, blue leaves).
- Finished photos go into `Album` (40 at most, on this device), the unedited picture and the edit apart. `Challenge` uses the date as seed.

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
| Timing | `data/match_modes.json`, `match/match_config.gd` | The only place for match times, tiers and difficulty |
| Clock | `match/match_director.gd` | Phases end at a time, not after a number of frames. Online it follows the server's clock |
| Contested animals | `match/contest.gd`, `ui/subject_marks.gd` | What is out of reach until when; ring and dial |
| Themes | `data/themes.json`, `match/match_theme.gd` | What a theme is called, says and allows; which one comes next |
| Round | `match/photo_round.gd`, `round_rules.gd` | Camera uses, which photo fills which objective |
| Player | `player/player_controller.gd` | Run, slide, vault, climb out of water |
| Camera | `photography/handheld_camera.gd` | Raise, zoom, focus, flash, grid |
| Seeing | `photography/framing.gd`, `subject_finder.gd` | What is in the photo, how big, how sharp, hidden or not |
| Objectives | `photography/objective.gd`, `objective_generator.gd` | Whether a photo counts; picks five fair ones, or eight equal sets for a match |
| Photos | `photography/photo_capture.gd` | Draws one 960 × 540 frame when the shutter fires |
| Recipes | `photography/photo_recipe.gd`, `Main.redraw()` | Everything needed to draw a photo again: 224 bytes |
| Entries for judging | `ui/results/entry_question.gd`, `net/online_match.gd`, `net/entries.gd`, `web/match/entries.mjs` | One photo per player and match. The server saves its own record of it. `entries.gd` deletes, and works without a park or a match |
| Power-ups | `powerups/power_ups.gd` | Where they lie, what is carried, what each changes |
| Ranked | `match/rank.gd`, `net/ranks.gd`, `ui/rank_badge.gd`, `data/ranked.json`, `web/match/rating.mjs`, `ranks.mjs`, `queue.mjs` | See [RANKED.md](RANKED.md). The server works ranks out, the game only names and shows them |
| Bots | `scripts/bots/`, `data/bots.json` | A player without a person, see [BOTS.md](BOTS.md) |
| Online | `scripts/net/`, `web/match/` | See [MULTIPLAYER.md](MULTIPLAYER.md) |
| Animals | `scripts/wildlife/` | Position is a formula of the match clock |
| Screens | `scripts/ui/` | Built from `ui_kit.gd` |

## Editing

```
Photo (picture + facts)  +  PhotoEdit (numbers)  ->  develop.gdshader  ->  preview, filmstrip, preset cards, results
```

| Part | File | Job |
| --- | --- | --- |
| Edit | `editing/photo_edit.gd` | One photo's settings: ten adjustments, crop, rotation. Knows the limits |
| Session | `editing/edit_session.gd` | The five edits, history, copy and paste, submit. No screen code |
| Presets | `editing/presets.gd` | The three looks and the checks on what is loaded from disk |
| Look | `shaders/develop.gdshader` | Draws an edited photo at any size in one pass |
| Screen | `ui/editor/edit_screen.gd` | Layout, keys, messages. Also the preset editor |
| Parts | `ui/editor/` | Preview, slider, clock, photo card, side panel, all-photos view |

- **The picture is never changed.** An edit is a short list of numbers beside it. Undo, before and after, copy and paste all follow from that, and online play only has to send the numbers.
- **One shader draws every version of a photo**, so a preset card always matches what the preset does.
- **A new adjustment** needs one line in `PhotoEdit.ADJUSTMENTS`, one uniform in the shader and one icon. The slider, undo, presets, copy and paste, and the results pick it up. `PhotoReader` needs the same line of maths, or the shader test fails. Curves, colour ranges and masks hold more than one number, so they also need their own control.
- **Presets and paste carry the ten adjustments, not crop or rotation.** A crop fits one photo.
- **Only what changed is redrawn.** The session lists which photos the last step touched. A slider step costs about 0.05 ms on the development Mac.
- **The park is switched off while editing.** Neither its drawing nor its animals run.

## Scoring

```
small copy (128 x 72) + PhotoEdit  ->  PhotoReader  ->  PhotoScore  ->  RoundScore  ->  ResultsScreen
```

| Part | File | Job |
| --- | --- | --- |
| Measuring | `scoring/photo_reader.gd` | Repeats the shader's maths on the processor for 2,880 points of the finished picture: light, colour, clipping, detail |
| Judging | `scoring/photo_score.gd` | Turns measurements and capture facts into 24 named lines, each with points and a reason |
| Round | `scoring/round_score.gd` | Five photos, how well the set fits together, time bonus |
| Results | `ui/results/results_screen.gd`, `category_row.gd` | Shows it. Contains no rules |
| Preview | `ui/editor/score_preview.gd` | Stars and one tip while editing |

- **No screen code and no graphics card.** In solo play the player's own device does the counting, so solo scores can be faked. Online, every device counts everybody's points and the server takes the result most agree on.
- **Two kinds of evidence.** Where the subject is, how sharp and how covered comes from the capture's geometry. Light and colour come from the picture. Neither guesses what is in the image.
- **The shader and the reader must agree.** `tests/shader_test.gd` compares them for nine edits. The largest gap is 0.009 on a scale of 0 to 1.
- **Counting is split over frames.** It runs while the "Submitted" message is up, at most 8 ms per frame.
- **Many good places, not one rule.** Centered, on a third, or anywhere between is a strong spot.
- **Extremes cost more than they give.** Each slider is free up to a comfortable range, then costs more and more. All sliders together have a shared limit.
- **The reveal is a function of time**, so skipping it can never leave a wrong number on screen.
- **A photo that misses its objective counts half.** Otherwise the easiest good view, taken five times, would be a strong round. Now that gives 264 points, against 446 for five objectives.

## Decisions that later stages rely on

- **Whether a photo meets its objective is judged by geometry, not by looking at pixels.** The same position, zoom and clock always give the same answer. Every other device repeats the check, even while its park is switched off.
- **Photos are the same on every device.** They are always drawn at 960 × 540 with the same blur and the same leaves and grass, whatever the graphics setting. Leaves, water, sky and animals follow the clock in the recipe, so a photo can be drawn again anywhere, later. Measured in [COMPETITION_SYSTEM.md](COMPETITION_SYSTEM.md#step-1-one-photo-on-two-graphics-systems).
- **Animals need no network traffic.** Every player works out the same position from the same clock.
- **Subjects have a photo range** (`PhotoSubject.photo_range()`: 8 m plus 2.5 × size). Before this rule, a test bot finished whole rounds from the start line using zoom.
- **The server decides who got an animal, the browsers check whether the photo shows it.** The server knows times and distances but never draws the park.
- **Only the match server reaches the database.** The game has no key and never talks to it. Everything stored about a photo comes from the server's record of the match, and a player is only the fingerprint of a random code.
- **Objectives are fair by construction.** Each set covers at least two zones, repeats nothing, and has a shortest route between 80 m and 200 m. Both come from `match_modes.json`.
