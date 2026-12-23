# Session summary

Last updated 22 December 2026. Stage 4 (Multiplayer), version 0.5.0.

## State

Playable at https://play-snapshot.vercel.app, alone or with up to eight players. A round is 90 seconds of photography and 120 seconds of editing, then results and one ranking for everyone. All timings and difficulties are in `data/match_modes.json`, which the game and the match server both read.

Repository: https://github.com/kavinz0/snapshot-game (public). `main` holds finished milestones and is what the website shows. `development` and `feature/*` are for work in progress. The tested browser build lives on the branch `web-build`.

## Checked

- `tools/test.sh`: all 14 parts pass, 9,120 unit checks and the full 3:30 match among them. Match server: 13 of 13.
- `node tools/net_test.mjs 1`: five copies of the game play a real 3:30 match. Same objectives, animals, phases and ranking everywhere. Late, dropped, quitting and too-late players are handled, and a second match starts clean.
- A whole online round in the browser build with three simulated players, on this computer. Joining and starting a match on the live site.
- Lag on the live site (MULTIPLAYER.md) and speed with eight players (PERFORMANCE.md).

## Not checked

- A real Chromebook, or any Intel or ARM graphics chip.
- Eight people at eight computers. The most so far is five real copies of the game, or 16 simulated players.
- School networks. Some block WebSockets; solo rounds work without them.
- Mouse capture in normal Chrome. The test pane refuses it, so only the fallback was seen working.
- Sound. The files play without errors, but nobody has listened to them.
- Whether players agree with the scores.

## Known problems

- Players can take several seconds to find each other when many matches run at once, and two people pressing Quick match may wait in different places. The fix needs a small shared store on Vercel, which is the owner's decision.
- A changed client could send a nicer small copy of a photo than its camera took. To be settled before ranked play.
- Good photos score close together, 82 to 94 without an edit.
- Water seen from close above shows oily-looking ripples. Wood and stone facing away from the sun are dark.
- Wildlife does not react to players. Squirrels and birds are missing (Stage 5).
- Test windows drawn exactly on top of each other run very slowly on macOS. Give parallel runs different positions.

## Not built yet, on purpose

- Ranked play. The tiers are in the configuration, closed until the owner approves.
- The power-ups Wildlife Whisperer and Lucky Moment. Both need the animals of Stage 5.
- Choosing a map. There is only one.

## Decisions

- A photo that misses its objective gets no objective points and counts half. Confirmed by the owner.
- Every browser recounts everyone's points and the server takes the majority, because the server cannot see the park.
- Other players and power-ups are in the park but never in a photo, so nobody can block a shot.
- Everything in the park is baked. An edit is a list of numbers; the picture is never changed.
- Crouch is C in browsers, because Ctrl+W closes the tab.
- Licence is all rights reserved until the owner chooses otherwise.

## Next

[PLAN_COMPETITION.md](PLAN_COMPETITION.md): shared objectives and exhausted subjects, the FIELDLINK wrist device, and the new home screen. It waits for the owner's approval. After that comes Stage 5 (wildlife, weather, sound).
