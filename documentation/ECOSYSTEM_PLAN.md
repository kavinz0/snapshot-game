# Competitive ecosystem: audit and plan

Written 25 December 2026, before any code of this part. What exists stays; each step has to work before the next one starts.

## What the audit found

| Area | Works today | Missing |
| --- | --- | --- |
| Movement | Run, sprint, crouch, slide, jump, vault, steps, wading, bob, landing dip, two motion switches | A walk, softer starts and stops, movement states, idle motion, footsteps, one source for step length |
| Other players | One draw call each, drawn 0.25 s in the past, 13 bytes ten times a second | Legs follow the way they walk, jump and landing poses, standing still looks alive |
| Photography | Finding, framing, focus, objectives, capture, a recipe that draws a photo again | Nothing |
| Editing and scoring | Ten settings, crop, presets, 100 points with a reason each, no randomness | Nothing |
| Matches | Rooms of eight on the server, shared objectives, contested animals, disruption, reconnect, recount by every browser | Bots, filling free places |
| Ranked | Six closed tiers with times in `data/match_modes.json` | Everything else: identity, RR, hidden MMR, placements, seasons, history, a seventh tier (Apex) |
| Profile | Best ten rounds, album, name on this device | Anything a server can vouch for |
| Community | Themes for matches, entries saved as recipes (built, closed) | Rounds, judging, results, gallery, rewards |
| Weather | One mood, golden hour. `mood` is already a field of the match rules | Other moods |
| Database | One table, private, empty. The server has no key yet | Tables for accounts, ranks, rounds, votes |

## Order

1. Audit (this page). **Done**
2. Natural movement. **Done** in 0.10.0
3. One Casual bot. **Done** in 0.10.0
4. Skilled and Expert bots. **Done** in 0.10.0
5. Bots in casual matches. **Done** in 0.10.0, see [BOTS.md](BOTS.md)
6. Ranked rating and matchmaking. **Done** in 0.11.0, see [RANKED.md](RANKED.md). It appears on the site when the tables are created and the database key is set
7. Ranks on every screen
8. Community rounds and themes
9. Submissions
10. Anonymous voting
11. Results
12. Gallery and rewards
13. Integration, security, performance

Steps 2 to 5 need nothing new. Steps 6 to 12 need the database key, because a rank or a vote that lives only in a browser could be changed by its owner.

## How bots work

- **A bot is a player of the room.** The server gives it a place, a name and the label "Bot". The same rules check its photos: camera uses, pace, distance, contested animals, disruption.
- **A bot runs in the browser of somebody in the match.** The server cannot see the park. It asks one connected player to run each bot, spreads them evenly, and hands them over when that player leaves.
- **A bot has the body and the camera of a player**: the same `PlayerController`, the same lens, the same `SubjectFinder`, `Objective.judge` and `PhotoRound`. Its photos are developed by the same capture and counted by everybody like any other.
- **A bot knows what a person could know.** It sees what is in front of its eyes and not hidden, remembers it, and knows the park as well as its tier allows. It never reads where an animal is, what another player does, or the score of a photo.
- **Tiers differ in judgement, not in rules**: how well they plan a way, aim, wait, focus and edit. None of them is faster than a player.
- **Its pictures are developed after photography**, from the pose it recorded, so that nobody's game stutters while people run.
- **A match with a bot is never ranked**, a bot is never on a leaderboard, never enters a photo and never votes.

## Where the brief meets something that exists

| The brief | Today | Plan |
| --- | --- | --- |
| Replace an entry before the deadline | An entry is final, one per match | Community rounds get their own rule: one per round, replaceable until the deadline. Match entries stay as they are until rounds replace them |
| Weather, equal for all | One mood | Nothing can be unfair today. Every new mood has to pass the test that all objectives are possible |
| 12 themes, some new | 25 themes with objectives | Community themes describe an approach and need no objective list. They get their own data file |
| RR thresholds | None. One picture says 100 a division, one says 300 | 100 a division, as in the text of the brief |
| Ranked needs a player that lasts | No accounts, a random code in the browser | Decided by the owner on 25 December 2026: a random code per browser, no accounts. Whoever clears the browser loses the rank |
| Children may play | No name reaches the database | Kept: the rank tables hold a fingerprint of the code and nothing else about a person. A leaderboard (step 7) can show ranks, but no names |
