# Session summary

Last updated 22 December 2026. Stage 2 (Editing), version 0.2.0.

## State

A full solo round of 60 seconds works on the desktop and in a browser: title, countdown, 30 seconds of photography, 30 seconds of editing, review of five photos before and after. There is also a preset editor, and every key can be changed.

Repository: https://github.com/kavinz0/snapshot-game (public). `main` holds finished milestones, `development` is for daily work.

## Checked

- `tools/test.sh`: all pass in about 25 seconds. 4,923 unit checks, and 240 checks of movement, bot rounds, editor controls, layout, shader and the whole 60-second round.
- The bot finishes the photography in 15 to 21 seconds and runs 62 to 119 m. It never aims badly or gets lost, so a person needs longer.
- Browser build played by hand input in the Claude desktop app's Chromium pane at 1366 × 641: photos, presets, sliders, copy, paste, undo, all photos, submit at zero, review. No script errors.
- Editor and review layout at six window sizes with the longest possible texts, by test. Also looked at in 1024 × 768, 1280 × 800, 1366 × 641, 1366 × 768 and 1920 × 1080.

## Not checked

- A real Chromebook, or any Intel or ARM graphics chip.
- Mouse capture in normal Chrome. The test pane refuses it and logs an error each time; only the fallback was seen working.
- Sound. The files exist and play without errors; nobody has listened to them. That includes the editing music.
- Whether 30 seconds is enough for a person to edit five photos.

## Known problems

- Water seen from close above shows large, oily-looking ripples.
- Wood and stone facing away from the sun are still quite dark.
- Wildlife does not react to players. Birds and squirrels are missing. Planned for Stage 5.
- E (interact), Q (ping) and M (map) do nothing in the park yet, so they are not shown in the controls.
- Godot prints a small leak warning when development tools quit. It does not affect play.

## Not built yet, on purpose

- Curves, colour ranges, radial masks, split toning and colour grading wheels. The brief asks for room to add them; ARCHITECTURE.md says where they go.
- Scores. The review states facts only, because nothing is judged yet.

## Decisions

- Everything in the park is baked. No real-time lighting.
- Photos are judged by geometry, so a server can repeat the check.
- An edit is a list of numbers. The picture itself is never changed.
- Presets and paste leave crop and rotation alone.
- Preset keys are 6, 7 and 8, because 1 to 5 pick photos. Shift applies to all five.
- Preset names have at most 12 characters, the most that fits on a card.
- Submitting early asks once more if a photo was never opened.
- Crouch is C in browsers, because Ctrl+W closes the tab.
- Licence is all rights reserved until the owner chooses otherwise.

## Next

1. Try the browser build on a real Chromebook (steps in PERFORMANCE.md).
2. Stage 3, scoring and results.
3. Before Stage 4: choose where the match server runs.
