# Session summary

Last updated 22 December 2026. Stage 1 (Foundation).

## State

A full solo round works on the desktop and in a browser: title, countdown, 30 seconds of photography, review of five photos.

Repository: https://github.com/kavinz0/snapshot-game (public). `main` holds finished milestones, `development` is for daily work.

## Checked

- `tools/test.sh`: all pass. 757 unit checks, 23 movement checks, 10 of 10 bot rounds.
- The bot finishes a round in 15 to 21 seconds and runs 62 to 119 m. It never aims badly or gets lost, so a person needs longer.
- Browser build played by hand input in the Claude desktop app's Chromium pane: title, round, zoom, focus, shutter, pause, resume, review. No script errors.
- Layout looked at in 1024 × 768, 1280 × 800, 1366 × 768 and 1920 × 1080.

## Not checked

- A real Chromebook, or any Intel or ARM graphics chip.
- Mouse capture in normal Chrome. The test pane refuses it, so only the fallback was seen working.
- Sound. The files exist and play without errors; nobody has listened to them.
- Whether 30 seconds feels right to a person.

## Known problems

- Water seen from close above shows large, oily-looking ripples.
- Wood and stone facing away from the sun are still quite dark.
- Wildlife does not react to players. Birds and squirrels are missing. Planned for Stage 5.
- E (interact), Q (ping) and M (map) do nothing yet, so they are not shown in the controls.
- Keys cannot be rebound yet.
- Godot prints a small leak warning when development tools quit. It does not affect play.

## Decisions

- Everything in the park is baked. No real-time lighting.
- Photos are judged by geometry, so a server can repeat the check.
- Crouch is C in browsers, because Ctrl+W closes the tab.
- Exposure and ISO readouts are left out until they control something.
- Licence is all rights reserved until the owner chooses otherwise.

## Next

1. Try the browser build on a real Chromebook (steps in PERFORMANCE.md).
2. Stage 2, the editing screen from target picture 14.
3. Before Stage 4: choose where the match server runs.
