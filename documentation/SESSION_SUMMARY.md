# Session summary

Last updated 23 December 2026. Entries for judging, version 0.9.0.

## State

Playable at https://play-snapshot.vercel.app, alone or with up to eight players. Every round has a theme, shown before the clock starts. After an online match a player can enter one photo for judging; this is built and closed, because the site has no database key yet. A round is 90 seconds of photography and 120 seconds of editing, then results and one ranking for everyone. All timings and difficulties are in `data/match_modes.json`, which the game and the match server both read.

Repository: https://github.com/kavinz0/snapshot-game (public). `main` holds finished milestones and is what the website shows. `development` and `feature/*` are for work in progress. The tested browser build lives on the branch `web-build`.

## Checked

- `tools/test.sh`: all parts pass, the full 3:30 match among them. Match server: 43 of 43. The fifteen situations of the brief: [GAMEPLAY_SYSTEMS.md](GAMEPLAY_SYSTEMS.md).
- `node tools/net_test.mjs 1`: five copies of the game play a real 3:30 match. Same objective sets, animals, captures, phases and ranking everywhere. Late, dropped, quitting and too-late players are handled, and a second match starts clean. Two of them enter a photo into a stand-in database, and one deletes it again.
- The rules and access rights of the real table, with `supabase/tests/entries.sql`.
- In the browser build: a match joined by invite, a photo entered, the page loaded again and the entry deleted from the main menu, with a stand-in database.
- A whole online round in the browser build with three simulated players, on this computer. Joining and starting a match on the live site.
- The whole way in the browser build with the keyboard: startup, menu, loading, first seconds of a round.
- Menu and loading at 1920 x 1080, 1280 x 720, 1024 x 768 and 844 x 390. The menu test steers it with keys and controller events.
- Speed in the browser, 0.7.0 against 0.8.0 on the same Mac: no difference (PERFORMANCE.md).
- Lag on the live site (MULTIPLAYER.md) and speed with eight players (PERFORMANCE.md).

## Not checked

- An entry from the live site into the real database. It needs the secret key, which only the owner can set.
- A controller in real hands. A round itself still needs mouse and keyboard.
- Loading time on a slow connection or a slow computer.
- A real Chromebook, or any Intel or ARM graphics chip. Whether a photo drawn again looks the same there: open `/?redraw` on one.
- Eight people at eight computers. The most so far is five real copies of the game, or 16 simulated players.
- School networks. Some block WebSockets; solo rounds work without them.
- Mouse capture in normal Chrome. The test pane refuses it, so only the fallback was seen working.
- Sound. The files play without errors, but nobody has listened to them.
- Whether players agree with the scores, whether 12 seconds feels right, and whether being disrupted is fun.

## Known problems

- Players can take several seconds to find each other when many matches run at once, and two people pressing Quick match may wait in different places. The fix needs a small shared store on Vercel, which is the owner's decision.
- A changed client could send a nicer small copy of a photo than its camera took. Recipes solve this for judged photos; the points of a match still use the small copy.
- Good photos score close together, 82 to 94 without an edit.
- Water seen from close above shows oily-looking ripples. Wood and stone facing away from the sun are dark.
- Wildlife does not react to players. Squirrels and birds are missing (Stage 5).
- Test windows drawn exactly on top of each other run very slowly on macOS. Give parallel runs different positions.

## Not built yet, on purpose

- Ranked play. The tiers are in the configuration, closed until the owner approves.
- The power-ups Wildlife Whisperer and Lucky Moment. Both need the animals of Stage 5.
- Choosing a map. There is only one.
- The theme Life in Motion. It needs birds or running animals.
- Judging and ranking of photos: steps 4 to 7 of [COMPETITION_SYSTEM.md](COMPETITION_SYSTEM.md).

## Decisions

- A photo that misses its objective gets no objective points and counts half. Confirmed by the owner.
- Every browser recounts everyone's points and the server takes the majority, because the server cannot see the park.
- Other players and power-ups are in the park but never in a photo, so nobody can block a shot.
- One photo per player and match goes to the judges, chosen by the player and final. Children under 13 may play, so the database gets no name, only the fingerprint of a random code.
- A photo is stored as its recipe, never as a picture. Tested on two graphics systems, see COMPETITION_SYSTEM.md, step 1.
- Everything in the park is baked. An edit is a list of numbers; the picture is never changed.
- Crouch is C in browsers, because Ctrl+W closes the tab.
- Licence is all rights reserved until the owner chooses otherwise.

## Next

1. Themed competition with community judging: steps 1 to 3 of [COMPETITION_SYSTEM.md](COMPETITION_SYSTEM.md) are built. The owner sets the database key, first for preview deployments only. Opening entries to everybody needs advice on children's data first. Step 4, judging, needs a yes.
2. [PLAN_COMPETITION.md](PLAN_COMPETITION.md) part B, the FIELDLINK wrist device. Part C, the home screen, became the main menu.
3. Stage 5: wildlife, weather, sound.
