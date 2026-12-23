# Development

Needs Godot 4.7.2 at `/Applications/Godot.app`, or set `GODOT` to its path. Python 3 is needed only to regenerate sounds. There are no other dependencies.

## Commands

| Command | What it does |
| --- | --- |
| `tools/test.sh` | All tests, a few seconds |
| `tools/bake.sh` | Rebuilds the park, about 12 seconds |
| `tools/export_web.sh` | Builds the browser version into `build/web` |
| `tools/perf.sh quality` | Repeatable stress run (`performance`, `balanced`, `quality`) |
| `tools/shots.sh out 1366x768 vista camera` | Real screenshots; names are the `shot_` functions in `scripts/dev/screenshot_driver.gd` |
| `tools/gd.sh 30 <args>` | Runs Godot with a time limit and stops at the first script error |
| `python3 tools/make_audio.py` | Regenerates the sound effects |

In the game, press the key left of 1 (or F3) for the performance overlay. In a browser, add `?perf` or `?perf=performance` to the address to run the stress test; the result is printed to the console.

## Tests

- `tests/run_tests.gd`: framing, focus, objectives, camera uses, clock, objective fairness over many seeds, wildlife.
- `tests/play_test.gd`: a bot that uses the real controller. It walks the dock, bridge, gazebo and lookout, vaults, slides, climbs out of the lake, tries to leave the park, and plays ten full rounds.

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
