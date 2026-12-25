# Session summary

Last updated 25 December 2026. Ranked play, version 0.11.0.

## State

Playable at https://play-snapshot.vercel.app, alone or with up to eight players. When nobody else is looking for a quick match, bots take the free places; they are labeled everywhere and play by the rules of a player ([BOTS.md](BOTS.md)). Every round has a theme, shown before the clock starts. Ranked matches ([RANKED.md](RANKED.md)) and entering a photo for judging are built, but the site does not offer them, because it has no database key yet. A round is 90 seconds of photography and 120 seconds of editing, then results and one ranking for everyone. All timings and difficulties are in `data/match_modes.json`, which the game and the match server both read.

Repository: https://github.com/kavinz0/snapshot-game (public). `main` holds finished milestones and is what the website shows. `development` and `feature/*` are for work in progress. The tested browser build lives on the branch `web-build`.

## Checked

- `tools/test.sh`: all parts pass, the full 3:30 match among them. Match server: 97 of 97. The fifteen situations of the brief: [GAMEPLAY_SYSTEMS.md](GAMEPLAY_SYSTEMS.md).
- `node tools/net_test.mjs 1`: five copies of the game play a real 3:30 match. Same objective sets, animals, captures, phases and ranking everywhere. Late, dropped, quitting and too-late players are handled, and a second match starts clean. Two of them enter a photo into a stand-in database, and one deletes it again.
- `node tools/bot_net_test.mjs 4`: three people and five bots in one match, one person leaves and their bots go on elsewhere, both others count the same points. One person alone gets three labeled bots after 15 seconds.
- `node tools/ranked_net_test.mjs 4`: four copies of the game find each other in the queue and play a ranked match. The one who leaves comes last and is kept out of the next match until this one is over. The new ranks are saved once, and a player can delete theirs.
- Bots: ten rounds a tier with a referee for pace, places and camera; what they cannot see; real pictures and points of every tier.
- The rules and access rights in the real database, with `supabase/tests/entries.sql` and `ranked.sql`. The ranked tables were created for that check only and undone again; the owner still has to confirm the migration.
- In the browser build: a match joined by invite, a photo entered, the page loaded again and the entry deleted from the main menu, with a stand-in database.
- A whole online round in the browser build with three simulated players, on this computer. Joining and starting a match on the live site.
- A whole ranked match in the browser build against three scripted players, with a stand-in database: search, room, round, ranking, "Placement match 1 of 5", still there after loading the page again. Without a database key the same build offers no ranked play.
- The whole way in the browser build with the keyboard: startup, menu, loading, first seconds of a round.
- Menu and loading at 1920 x 1080, 1280 x 720, 1024 x 768 and 844 x 390. The menu test steers it with keys and controller events.
- Speed in the browser, 0.7.0 against 0.8.0 on the same Mac: no difference (PERFORMANCE.md).
- Lag on the live site (MULTIPLAYER.md) and speed with eight players (PERFORMANCE.md).

## Not checked

- An entry or a ranked match from the live site into the real database. Both need the secret key, which only the owner can set, and ranked play also its tables (migration `20261225120000_ranked.sql`).
- Whether ranks feel fair. The rating was checked with simulated players, never with people.
- A controller in real hands. A round itself still needs mouse and keyboard.
- Loading time on a slow connection or a slow computer.
- A real Chromebook, or any Intel or ARM graphics chip. Whether a photo drawn again looks the same there: open `/?redraw` on one.
- Whether bots are fun to play against. No person has played a whole match with them yet.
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
- One run in six of the redraw test found one pixel in one of eleven pictures off by 7 of 255. Four runs after it were exact. The cause is unknown.
- On a computer busy with other work, `net_test` at four times speed misses its limit for the positions of others (61 to 65 cm instead of 55; 40 to 43 on a quiet one).
- A device runs the bots it was given. In a hidden browser tab they stand still with it.
- Test windows drawn exactly on top of each other run very slowly on macOS. Give parallel runs different positions.

## Not built yet, on purpose

- Rank card in the menu, profile and leaderboard, community rounds, voting, gallery and rewards: steps 7 to 12 of [ECOSYSTEM_PLAN.md](ECOSYSTEM_PLAN.md).
- The power-ups Wildlife Whisperer and Lucky Moment. Both need the animals of Stage 5.
- Choosing a map. There is only one.
- The theme Life in Motion. It needs birds or running animals.
- Judging and ranking of photos: steps 4 to 7 of [COMPETITION_SYSTEM.md](COMPETITION_SYSTEM.md).

## Decisions

- A player in ranked play is a random code in the browser, not an account. Decided by the owner on 25 December 2026. Clearing the browser loses the rank.
- A photo that misses its objective gets no objective points and counts half. Confirmed by the owner.
- Every browser recounts everyone's points and the server takes the majority, because the server cannot see the park.
- Other players and power-ups are in the park but never in a photo, so nobody can block a shot.
- One photo per player and match goes to the judges, chosen by the player and final. Children under 13 may play, so the database gets no name, only the fingerprint of a random code.
- A photo is stored as its recipe, never as a picture. Tested on two graphics systems, see COMPETITION_SYSTEM.md, step 1.
- Everything in the park is baked. An edit is a list of numbers; the picture is never changed.
- Crouch is C in browsers, because Ctrl+W closes the tab.
- Licence is all rights reserved until the owner chooses otherwise.

## Next

1. Step 7 of [ECOSYSTEM_PLAN.md](ECOSYSTEM_PLAN.md), ranks on every screen.
2. Themed competition with community judging: steps 1 to 3 of [COMPETITION_SYSTEM.md](COMPETITION_SYSTEM.md) are built. The owner sets the database key, first for preview deployments only. Opening entries to everybody needs advice on children's data first. Step 4, judging, needs a yes.
3. [PLAN_COMPETITION.md](PLAN_COMPETITION.md) part B, the FIELDLINK wrist device. Part C, the home screen, became the main menu.
4. Stage 5: wildlife, weather, sound.
