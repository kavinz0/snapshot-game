# Multiplayer

Two to eight players, people or labeled bots, run through the same park at the same time, share two objectives, have three of their own and are ranked together. Play it at https://play-snapshot.vercel.app.

## Parts

| Part | File | Job |
| --- | --- | --- |
| Room | `web/match/room.mjs` | One match: players, clock, phases, camera uses, contested animals, disruptions, ranking. No network code, so tests run whole matches in a moment |
| Connections | `web/match/hub.mjs` | Room codes, joining, message limits |
| Entries | `web/match/entries.mjs` | Photos for judging, and plain requests: delete, ask for a rank |
| Ranked | `web/match/rating.mjs`, `ranks.mjs`, `queue.mjs` | What a match changes, the database behind it, and who meets whom |
| On Vercel | `web/api/play.js` | Puts the two behind `wss://<site>/api/play` |
| On a computer | `web/serve.mjs` | The same server plus the website: `node web/serve.mjs 8061` |
| Client | `scripts/net/net_client.gd` | Keeps the connection and the clock. Knows messages, not the game |
| Match | `scripts/net/online_match.gd` | Starts rounds, sends moves, photos and edits, counts everybody's points |
| Others | `scripts/net/remote_player.gd` | Draws one other player, one draw call each |
| Screens | `scripts/ui/lobby_screen.gd`, `match_board.gd` | Lobby and ranking |

The server is plain JavaScript and never loads the game. It reads the same `data/match_modes.json` and `data/themes.json`, so timing and themes have one source.

## Timing

Every match is 8 s with the theme, 3 s of countdown, 90 s of photography and 120 s of editing. The server picks one start time and sends it to everybody. Each game then works out every phase from its copy of the server's clock, so nothing drifts and no phase can be repeated or skipped:

- The client asks for the time five times when it joins and every 3 s after that. It trusts the quickest answer.
- Phases only move forward. A browser tab that was asleep jumps to the right moment when it wakes.
- At zero the client submits by itself. The server takes the last edits it received 1.5 s after zero, even from someone who is gone.

## A match

1. **Lobby.** Quick match, a new private match, or a friend's four-letter code. An invite link carries the code. It starts when everybody is ready, when the host presses Start now, or in a quick match after 20 s. If nobody comes, bots join a quick match after 15 s. The host of a private match can ask for a theme.
2. **Theme.** The server draws it when the match starts: not one the room or its players had lately, unless the host asked for one. Everybody sees it with their objectives for eight seconds.
3. **Photography.** Ten positions a second, 13 bytes each. Others are drawn a quarter of a second in the past, between two known positions, so uneven arrival does not show.
4. **Each photo** sends its time, position, direction, zoom and focus, and a 128 × 72 copy. The server checks the time, the number of uses, the pace and the distance from the last known position.
5. **Editing.** Edits are short lists of numbers, saved on the server every 2 s. Small copies of the photos go out now, when nobody is running.
6. **Points.** When everybody is done, all games get all photos and edits, put the animals back to the moment of each photo and count everybody's points with the same rules as a solo round. The server takes the result that most of them agree on.

## Late, dropped and gone

| What happens | What the game does |
| --- | --- |
| Joining in the first 15 s of photography | You play, with the time that is left |
| Joining later | You wait in the lobby and see when the next match starts |
| The line drops | You keep playing. The game comes back by itself, and photos taken meanwhile still count |
| You close the game | Your photos and last saved edits still count. Nobody waits for you once the time is up |
| The host leaves | Somebody else becomes host |
| The server never comes back | You finish the round alone and see your own result |

## Shared objectives and disruption

Rules and numbers: [GAMEPLAY_SYSTEMS.md](GAMEPLAY_SYSTEMS.md). The messages:

| Message | From | Says |
| --- | --- | --- |
| `hello` with `recent` | player | The last three themes, so that the room can avoid them |
| `theme` | host of a private match | The theme everybody should play, or none |
| `room` with `theme`, `wish` | server, to all | What is played, and what the host asked for |
| `shot` with `on` | player | This photo claims a contested animal |
| `taken` | server, to all | Who got it, and until when it is out of reach |
| `lost` | server | Somebody was faster. The camera use is back |
| `refused` | server | A photo or disruption that does not count, and why |
| `flash` | player | Disrupt this player |
| `flashed` | server, to all | Who is locked until when, safe until when, and when the other one is ready |

Whoever comes back after a lost connection hears which photos arrived (`kept`), which were lost (`lost`) and what is out of reach (`taken`).

`data/subjects.json` tells the server where each animal lives, so it can refuse a claim from the other end of the park. After moving animals, write it again: `tools/gd.sh 60 --headless res://tests/run_tests.tscn -- write-subjects`.

## Bots

What they are and why they are fair: [BOTS.md](BOTS.md). The messages:

| Message | From | Says |
| --- | --- | --- |
| `room` with `fill`, players with `bot` | server, to all | When bots will come, and who is one, with tier and style |
| `bots` with `of` | host of a private match | The tiers of all bots that should be there |
| `take` | server | Run this bot: its place, name, tier, style and, if it has played already, its photos and where it stood |
| `shot`, `edit`, `submit` with `as` | player | The same as for a player, for the bot in this place |
| `lost`, `refused` with `as` | server | What a player would hear, for this bot |
| Bytes that begin with 5 | player | Where all bots of this device are, ten times a second |
| Bytes that begin with 6 | player | The small copy of a bot's photo |

The server believes messages about a bot only from the browser that runs it. After one person has played alone with bots, the next match waits until that person is ready.

## Entries for judging

| Message | From | Says |
| --- | --- | --- |
| `room` with `entries` | server, to all | Whether photos can be entered at all, true only with a database |
| `enter` | player | Which of their photos, the objective it was for, and their random code |
| `entered` | server, to this player only | Saved, or why not |
| `welcome` with `entered` | server | The number of the photo that was entered before the line dropped |

A player can enter from the moment their photos are submitted until the next match begins. The recipe comes from the server's own record of the photo. The database refuses a second photo for the same seat or the same code in one match, so two server copies or two windows cannot get around it.

Deleting works without a match: a POST with `{"forget": code}` to `/api/play` removes everything entered with that code. The code is the only proof of ownership, so whoever clears their browser data cannot delete their entries any more.

What is stored, and who may read it: [COMPETITION_SYSTEM.md](COMPETITION_SYSTEM.md#step-3-entries).

## Fairness

- Same seed, equally hard objectives, same animals at the same second, same power-ups in the same places.
- Taking a power-up takes it from nobody else, so a faster connection is no advantage.
- Other players never appear in photos or in the photo viewfinder, so nobody can block a shot.
- No client reports its own points alone. A changed client is outvoted from three players on. With two players who disagree, the lower result stands and is marked with a star.

Still open: a changed client could claim animals it never photographed and so block them for others, at one camera use each. The false photo itself scores nothing.

Also open: a changed client could send a nicer small copy than its camera really took. That affects light and colour points. The server never draws the park, so it cannot tell. It is a known limit of ranked play, too.

## Lag, measured

Against the real site, 22 December 2026, from one home connection in the western United States:

| | Eight players in one match, 22 s |
| --- | --- |
| Round trip | median 28 ms, 95% under 86 ms, worst 111 ms |
| Age of a movement when it arrives | median 60 ms, 95% under 126 ms, worst 259 ms |
| Data received by each player | 1.6 kB a second |
| Connections lost | 0 |

What a player sees, from five copies of the game on one computer at real speed: others are drawn 0.5 cm (median) and 11 cm (95%) from where they were, phases start within 7 ms of each other, and no honest photo was refused.

Joining took 0.9 s (median). With four matches opened at once, Vercel put each on a different copy of the server, and the unluckiest player needed 23 tries and 6.3 s to find their friends.

A browser stops a page that is not visible. After 15 s without a sign of life the server marks that player as away. When the page is shown again the game reconnects by itself with the right clock. This was seen twice in one test match.

Not measured: school networks, slow Wi-Fi, players far from San Francisco, and more than 16 players at once.

## One room, several servers

Vercel runs several copies of the server when many people connect, and a room lives in the memory of one copy. A player who reaches a copy without their room knocks again until they reach the right one. That works, but gets slower the more copies there are, and a quick match may miss an open room on another copy.

The lasting fix is a small shared store (Redis) where copies look each other's rooms up. Vercel offers one with a free plan. It needs the owner's yes, because it creates another account.

Two more limits of the free plan: a connection is cut after 300 s, which the game bridges by itself, and heavy use would pause the site until the next month.

## Ranked play

Rules and numbers: [RANKED.md](RANKED.md). The messages:

| Message | From | Says |
| --- | --- | --- |
| `hello` with room `#` and `rank` | player | Looks for a ranked match, with the random code that stands for them. `left` after a refusal, so that they are not sent there again |
| `ping` with `trip` | player who is looking | How long their line takes |
| `queue` | server | How many are looking, how many of them are close enough, how many it takes. Or `busy`: the match they left still runs. Or `away`: the database does not answer |
| `go` | server | The room, on another copy of the server. The client says hello there |
| `room` with `guests`, `over`, players with `points` | server, to all | A ranked room, how many it waits for, and everybody's visible rank |
| `cancelled` | server | Fewer than three arrived in 25 s. Everybody looks again |
| `results` with `rated` | server, to all | Whether the ranking counts |
| `rank` | server, to this player only | Old and new RR and every part of the difference, after the database has it. Or `why` nothing changed |

A ranked room lets in only the players the queue chose, one place each. It starts by itself, ignores everything a host could say, and nobody who pressed Leave gets back in.

Two requests work without a match, as a POST to `/api/play`: `{"rank": code}` answers with the player's own rank, last matches and seasons, never with the hidden rating. `{"forget_rank": code}` deletes all of it, but not during a match.

## Testing

| Command | What it does |
| --- | --- |
| `cd web && npm test` | Whole matches in the room code, on a clock the test moves |
| `node tools/net_test.mjs 4` | Five real copies of the game play one match at four times speed, about a minute. One loses the line, one quits, one is late, one is too late. `1` plays it in real time |
| `node tools/bot_net_test.mjs 4` | Four real copies: people and bots in one match, a bot that is handed over, and one person alone with bots |
| `node tools/ranked_net_test.mjs 4` | Four real copies find each other in the queue and play a ranked match, about a minute. One loses the line, one leaves, one has everything deleted afterwards. The database is a stand-in |
| `node tools/net_load.mjs wss://… 8 20` | Simulated players against any server: lag, loss, data |
| `tools/shots_online.sh out` | Five windows play a real match and it is photographed |
