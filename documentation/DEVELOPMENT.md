# Development

Needs Godot 4.7.2 at `/Applications/Godot.app`, or set `GODOT` to its path. Python 3 is needed only to regenerate sounds. The match server and the publishing scripts need Node 24; run `npm ci --prefix web` once.

## Commands

| Command | What it does |
| --- | --- |
| `tools/test.sh` | All tests, six parts at a time, one to two minutes. `JOBS=3` for a busy computer. Add `headless` on a computer with no screen; that skips the shader and full-round tests |
| `tools/bake.sh` | Rebuilds the park, about 12 seconds |
| `tools/export_web.sh` | Builds the browser version into `build/web` |
| `tools/publish_web.sh` | Packs that build and publishes it, see below |
| `node web/serve.mjs 8061` | The packed website and the match server on this computer |
| `node tools/net_test.mjs 4` | Five copies of the game play one online match, about a minute. `1` for real speed. A theme as the second word plays that theme |
| `node tools/bot_net_test.mjs 4` | Three people and five bots in one match, then one person alone, about a minute |
| `npm test --prefix web` | Tests of the match server |
| `node tools/stand_in_database.mjs 8095` | A stand-in for the database that forgets everything. Start the server with `SUPABASE_URL=http://127.0.0.1:8095 SUPABASE_SECRET_KEY=test` to try entries on this computer |
| `tools/perf.sh quality` | Repeatable stress run (`performance`, `balanced`, `quality`) |
| `tools/shots.sh out 1366x768 vista camera` | Real screenshots; names are the `shot_` functions in `scripts/dev/screenshot_driver.gd`. Set `AT=x,y` to run several side by side |
| `tools/shots_online.sh out` | Photographs a real five-player match, about four and a half minutes |
| `tools/shots_bots.sh out` | Photographs a real quick match with bots, about three minutes |
| `node tools/shots_ranked.mjs /full/path/out` | Photographs a real ranked match against a stand-in database, about three minutes |
| `node tools/redraw_test.mjs` | Draws eleven photos from their recipes in the game and in two browsers and compares them |
| `tools/shots.sh assets/themes 960x540 theme_pictures` | Takes the pictures of the themes again |
| `tools/gd.sh 600 res://scenes/dev/themes.tscn` | Every theme and everything known about it |
| `tools/gd.sh 30 <args>` | Runs Godot with a time limit and stops at the first script error |
| `python3 tools/make_audio.py` | Regenerates the sound effects |

In the game, press the key left of 1 (or F3) for the performance overlay. In a browser, add `?perf` or `?perf=performance` to the address to run the stress test; the result is printed to the console. `?redraw` draws the eleven photos on that computer and says whether they are the same.

## Tests

- `tests/run_tests.gd` (`-- only=flowers` runs the tests with that word in their name): framing, focus, objectives, camera uses, clock, objective fairness over many seeds, wildlife.
- `tests/play_test.gd`: a bot that uses the real controller. It walks the dock, bridge, gazebo and lookout, vaults, slides, climbs out of the lake, tries to leave the park, and plays ten full rounds. With `-- loop` it plays the whole 3:30: photography, editing, submit at zero, results. With `-- extras` it collects and uses every power-up.
- `tests/edit_test.gd`: sends real key and mouse events to the editing and results screens, presses every button, and checks that nothing overlaps, is cut off or leaves the screen at six window sizes, with the longest texts the game can produce.
- `tests/menu_test.gd`: startup, every page of the menu with keys and controller, loading with a frame after every step, a missing map file, the album and the daily challenge.
- `tests/net_test.gd`: one player of an online match, started five times by `tools/net_test.mjs`. It compares objectives, animals, phase times, positions and rankings between them.
- `tests/bot_test.gd`: what bots cannot see or do, and rounds of every tier with a referee (`-- senses`, `-- rounds casual 1 6`, `-- points expert 1 4` with real pictures in a window). `tests/bot_net_test.gd` is one person of the online match with bots.
- `web/match/room.test.mjs`: the match server's rules, including attempts to cheat it. `entries.test.mjs`: what may be entered and what reaches the database.
- `tests/ranked_net_test.gd`: one player of a ranked match, started four times by `tools/ranked_net_test.mjs`. `web/match/rating.test.mjs`, `queue.test.mjs`, `ranked.test.mjs`, `hub.test.mjs`: rating, matchmaking, ranked rooms, and all of it over real sockets.
- `supabase/tests/entries.sql` and `ranked.sql`: run them in the SQL editor of the database. They check the rules and access rights of the tables and undo everything they wrote.
- `tests/redraw_test.gd`: a photo drawn again from its recipe is the same picture, whatever the graphics profile and wherever the player stands.
- `tests/shader_test.gd`: reads back pixels. An untouched photo must stay identical, and every slider must do what its name says. The scoring's own maths must see the same picture as the shader.
- `tests/score_test.gd`: `-- rules` checks the scoring on 27 real photos from the park. `-- attack 0 1` tries to cheat on 14 good photos: every slider at each end, all sliders at once, and 160 random edits each.

macOS stops drawing a window that is covered or on another desktop, and the game waits for a drawn frame before it stores a photo. Tests and developer tools therefore add `scripts/dev/hidden_window.gd`, which draws anyway. Only `tools/perf.sh` needs its window in view, or its numbers mean nothing.

The photos in `tests/photos` come from `LIMIT=170 tools/shots.sh <folder> 960x540 samples`. Take them again after a change to the park's light or colours.

Tests and developer tools use their own settings file. They never touch the player's.

## Changing the park

1. Edit `tools/bake/evergreen_layout.gd` (positions, paths, hills), `landmarks.gd` or `flora.gd` (shapes, colours).
2. Run `tools/bake.sh`.
3. Run `tools/test.sh`. The bot finds blocked stairs and unreachable subjects.

Files in `assets/parks` are generated. Never edit them by hand.

To change the time of day, add an entry to `MOODS` in `scripts/environment/atmosphere.gd`. No bake is needed unless the sun moves.

## Publishing

The website is the Vercel project `snapshot-game`, connected to this repository. Every push to `main` publishes `web/`: the page, the match server and the exact game build named in `web/site.json`.

1. `tools/export_web.sh`, then test it with `node web/serve.mjs 8061`.
2. `tools/publish_web.sh` packs the build, stores it on the branch `web-build` and writes its commit into `web/site.json`.
3. Commit `web/site.json`, merge to `main` and push. Vercel needs about a minute.

Building the game itself needs Godot, which Vercel does not have, so the tested build is stored instead of being made there.

To add a theme, give it an entry in `data/themes.json` with enough objectives for eight equal sets (today 18 to 22) and a picture, then run `tools/test.sh`. It checks that eight equal sets can be drawn and that every objective can be photographed. Change `PROTOCOL` in `scripts/net/net_client.gd` and `web/match/hub.mjs` when messages change, so that old tabs reload.

To change ranks, rating or matchmaking, edit `data/ranked.json`, which game and server both read, and run `cd web && npm test`.

To change match times or difficulty, edit `data/match_modes.json`. Game and server both read it, so publish both together.

## Database

A Supabase project on the free plan. `supabase/migrations` holds every change to it, in order. Only the match server reads or writes it.

| Variable in Vercel | What it is |
| --- | --- |
| `SUPABASE_URL` | The address of the project. Not secret |
| `SUPABASE_SECRET_KEY` | A secret key from the project's API settings. Only the owner copies it, straight from Supabase into Vercel. It never belongs in a file, a chat or the game |

Without the key nothing can be entered, ranked play is not offered, and nothing else changes. New values need a new deployment. The free plan pauses a project after about a week without use and offers no backups to download.

## Git

- `main` holds finished milestones. `development` is for daily work. Larger systems get a `feature/...` branch.
- Reference images in `assets/references` stay on this computer. They are other people's work and are ignored by git.
- Never commit keys or tokens. `.env` files are ignored.
