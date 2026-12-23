# Session summary

Last updated 22 December 2026. Stage 3 (Scoring), version 0.3.0.

## State

A full solo round works on the desktop and in a browser: title, countdown, 30 seconds of photography, 30 seconds of editing, then the results. Each photo is scored out of 100 in six categories with reasons, and the round out of 500 plus at most 10 for time. The ten best rounds are kept on the device.

Repository: https://github.com/kavinz0/snapshot-game (public). `main` holds finished milestones, `development` is for daily work.

## Checked

- `tools/test.sh`: all pass in about 30 seconds. 4,923 unit checks and 325 others, covering movement, bot rounds, editor, results, layout, scoring, the shader and a whole round.
- The same photo and edit give the same score to the last digit, however the counting is split over frames.
- The scoring's own maths sees the same picture as the shader, for nine edits.
- Cheating with sliders, on 14 good photos: unedited they average 89, with a careful edit 95. All sliders up or down averages 61. One slider at its end averages 89 and never gains more than 6 points. The best of 160 random edits averages 92 and beats the careful edit by at most 1 point.
- Results layout at six window sizes with the longest texts, by test. Also looked at in 1024 × 768, 1280 × 800, 1366 × 641, 1366 × 768 and 1920 × 1080.
- Browser build played by hand input in the Claude desktop app's Chromium pane: rating in the editor, submit, counting, details, new round, own best after a reload. No script errors.

## Not checked

- A real Chromebook, or any Intel or ARM graphics chip.
- Whether players agree with the scores. The limits were set by looking at 27 photos from the park, not by asking people.
- Mouse capture in normal Chrome. The test pane refuses it and logs an error each time; only the fallback was seen working.
- Sound. The files exist and play without errors; nobody has listened to them.
- Whether 30 seconds is enough for a person to edit five photos.

## Known problems

- Good photos score close together: 82 to 94 without an edit when the objective is met. Close matches may be decided by one or two points.
- The scoring cannot tell a beautiful view from a plain one. It judges the subject's place and size, light, colour and technique.
- Solo scores are counted on the player's device, so they can be faked. The server has to do this in Stage 4.
- Water seen from close above shows large, oily-looking ripples.
- Wood and stone facing away from the sun are still quite dark.
- Wildlife does not react to players. Birds and squirrels are missing. Planned for Stage 5.
- E (interact), Q (ping) and M (map) do nothing in the park yet, so they are not shown in the controls.
- Godot prints a small leak warning when development tools quit. It does not affect play.

## Not built yet, on purpose

- Ranking against other players. There is nobody to rank against before Stage 4, so the results rank a round among the player's own.
- Curves, colour ranges, radial masks, split toning and colour grading wheels. The brief asks for room to add them; ARCHITECTURE.md says where they go.

## Decisions

- **A photo that misses its objective gets no objective points and counts half.** The brief only asks for the first part. Without the second, the easiest view taken five times would be a strong round.
- The time bonus shrinks with every missed objective, so sending in an empty round at once earns nothing.
- A photo that already has good light and colour loses only one or two points in Creative editing if it is left alone.
- The rating in the editor shows stars, not points.
- Everything in the park is baked. No real-time lighting.
- An edit is a list of numbers. The picture itself is never changed.
- Presets and paste leave crop and rotation alone.
- Submitting early asks once more if a photo was never opened.
- Crouch is C in browsers, because Ctrl+W closes the tab.
- Licence is all rights reserved until the owner chooses otherwise.

## Next

1. Try the browser build on a real Chromebook (steps in PERFORMANCE.md).
2. Choose where the match server runs and what it may cost (MULTIPLAYER.md).
3. Stage 4, multiplayer, disruption and power-ups.
