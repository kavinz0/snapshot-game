# Session summary

Last updated 23 December 2026. Startup, main menu and loading, version 0.7.0.

## State

Playable at https://play-snapshot.vercel.app, alone or with up to eight players. A round is 90 seconds of photography and 120 seconds of editing, then results and one ranking for everyone. All timings and difficulties are in `data/match_modes.json`, which the game and the match server both read.

Repository: https://github.com/kavinz0/snapshot-game (public). `main` holds finished milestones and is what the website shows. `development` and `feature/*` are for work in progress. The tested browser build lives on the branch `web-build`.

## Checked

- `tools/test.sh`: all parts pass, the full 3:30 match among them. Match server: 28 of 28. The fifteen situations of the brief: [GAMEPLAY_SYSTEMS.md](GAMEPLAY_SYSTEMS.md).
- `node tools/net_test.mjs 1`: five copies of the game play a real 3:30 match. Same objective sets, animals, captures, phases and ranking everywhere. Late, dropped, quitting and too-late players are handled, and a second match starts clean.
- A whole online round in the browser build with three simulated players, on this computer. Joining and starting a match on the live site.
- The whole way in the browser build with the keyboard: startup, menu, loading, first seconds of a round.
- Menu and loading at 1920 x 1080, 1280 x 720, 1024 x 768 and 844 x 390. The menu test steers it with keys and controller events.
- Speed of 0.6.0 and 0.7.0 in the browser was not measured.
- Lag on the live site (MULTIPLAYER.md) and speed with eight players (PERFORMANCE.md).

## Not checked

- A controller in real hands. A round itself still needs mouse and keyboard.
- Loading time on a slow connection or a slow computer.

- A real Chromebook, or any Intel or ARM graphics chip.
- Eight people at eight computers. The most so far is five real copies of the game, or 16 simulated players.
- School networks. Some block WebSockets; solo rounds work without them.
- Mouse capture in normal Chrome. The test pane refuses it, so only the fallback was seen working.
- Sound. The files play without errors, but nobody has listened to them.
- Whether players agree with the scores, whether 12 seconds feels right, and whether being disrupted is fun.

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

1. Themed competition with community judging: [COMPETITION_SYSTEM.md](COMPETITION_SYSTEM.md) waits for the owner's review and four decisions. No code exists. Until then Competitions holds only the daily challenge and online matches.
2. [PLAN_COMPETITION.md](PLAN_COMPETITION.md) part B, the FIELDLINK wrist device. Part C, the home screen, became the main menu.
3. Stage 5: wildlife, weather, sound.
