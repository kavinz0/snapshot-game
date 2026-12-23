# Development

Needs Godot 4.7.2 at `/Applications/Godot.app`, or set `GODOT` to its path. Python 3 is needed only to regenerate sounds. There are no other dependencies.

## Commands

| Command | What it does |
| --- | --- |
| `tools/test.sh` | All tests at once, about 30 seconds on an idle computer. Add `headless` on a computer with no screen; that skips the shader and full-round tests |
| `tools/bake.sh` | Rebuilds the park, about 12 seconds |
| `tools/export_web.sh` | Builds the browser version into `build/web` |
| `tools/perf.sh quality` | Repeatable stress run (`performance`, `balanced`, `quality`) |
| `tools/shots.sh out 1366x768 vista camera` | Real screenshots; names are the `shot_` functions in `scripts/dev/screenshot_driver.gd`. Set `AT=x,y` to run several side by side |
| `tools/gd.sh 30 <args>` | Runs Godot with a time limit and stops at the first script error |
| `python3 tools/make_audio.py` | Regenerates the sound effects |

In the game, press the key left of 1 (or F3) for the performance overlay. In a browser, add `?perf` or `?perf=performance` to the address to run the stress test; the result is printed to the console.

## Tests

- `tests/run_tests.gd`: framing, focus, objectives, camera uses, clock, objective fairness over many seeds, wildlife.
- `tests/play_test.gd`: a bot that uses the real controller. It walks the dock, bridge, gazebo and lookout, vaults, slides, climbs out of the lake, tries to leave the park, and plays ten full rounds. With `-- loop` it plays one whole 60 seconds: photography, editing, submit at zero, results.
- `tests/edit_test.gd`: sends real key and mouse events to the editing and results screens, presses every button, and checks that nothing overlaps, is cut off or leaves the screen at six window sizes, with the longest texts the game can produce.
- `tests/shader_test.gd`: reads back pixels. An untouched photo must stay identical, and every slider must do what its name says. The scoring's own maths must see the same picture as the shader.
- `tests/score_test.gd`: `-- rules` checks the scoring on 27 real photos from the park. `-- attack 0 1` tries to cheat on 14 good photos: every slider at each end, all sliders at once, and 160 random edits each.

macOS stops drawing a window that is fully covered, and the game waits for a drawn frame before it stores a photo. Tests that open windows therefore each get their own place on the screen. Leave them uncovered while they run.

If a window test prints nothing and runs out of time, its window was covered. Move other windows aside and run it again.

The photos in `tests/photos` come from `LIMIT=170 tools/shots.sh <folder> 960x540 samples`. Take them again after a change to the park's light or colours.

Tests and developer tools use their own settings file. They never touch the player's.

## Changing the park

1. Edit `tools/bake/evergreen_layout.gd` (positions, paths, hills), `landmarks.gd` or `flora.gd` (shapes, colours).
2. Run `tools/bake.sh`.
3. Run `tools/test.sh`. The bot finds blocked stairs and unreachable subjects.

Files in `assets/parks` are generated. Never edit them by hand.

To change the time of day, add an entry to `MOODS` in `scripts/environment/atmosphere.gd`. No bake is needed unless the sun moves.

## Git

- `main` holds finished milestones. `development` is for daily work. Larger systems get a `feature/...` branch.
- Reference images in `assets/references` stay on this computer. They are other people's work and are ignored by git.
- Never commit keys or tokens. `.env` files are ignored.
