# Ranked play

Built in 0.11.0. Step 6 of [ECOSYSTEM_PLAN.md](ECOSYSTEM_PLAN.md). All numbers are in `data/ranked.json`.

The server offers ranked play only when it has the database key. Without it the game never mentions it.

## Who a player is

The browser makes up a random code the first time somebody plays ranked. The server turns it into a fingerprint (SHA-256), and only that reaches the database: no name, no address, no email. It is another code than the one for judged photos, so the two can never be matched. Whoever clears the browser loses the rank. The settings can delete everything about it.

Decided by the owner on 25 December 2026, against accounts.

## Rank

Bronze, Silver, Gold, Platinum, Diamond and Elite have the divisions III, II and I with 100 RR each. Apex has none and counts on. The database stores one number, 0 for Bronze III with 0 RR, 1800 for the first step of Apex.

- **Placement**: the first five matches show no RR. The fifth gives the rank, Platinum I at most.
- **Promotion**: RR above 100 carry over into the next division.
- **Demotion**: a loss stops at 0 RR once. Whoever loses again at 0 goes down a division.
- **Season**: twelve weeks. The first ranked match of a new season starts two divisions lower. Peak and final rank of the old season are kept.

## What a match changes

| Part | RR | From |
| --- | --- | --- |
| Result | -20 to +20 | Share of the opponents who came behind you |
| Opponents | -12 to +12 | How strong they were, compared with your rank |
| Photos | -4 to +4 | Average points of the photos you took, against 80 |
| Objectives | -3 to +2 | How many of the five you met |
| Consistency | 0 to +2 | Your last five totals lie close together and the match went well |

First place gains at least 8 unless everybody is level, last place never gains, and nobody loses more than 30. Time counts only through the points of the match, at most 10 of 510. The game shows every part.

**Hidden rating (MMR).** It starts at 1500 and moves with the result against the MMR of the others, quickly at first. During placement the points of the photos count a little, too. It decides who meets whom. It never leaves the server.

## Finding a match

Nobody chooses a room. Every two seconds a server copy tells the database who is waiting with it and sees who waits everywhere, so players on different copies of the server find each other.

- **Skill**: MMR at most 100 apart, 4 more for every second of waiting, never more than 500. Both sides have to accept the distance. Visible ranks are at most two tiers apart.
- **Size**: eight players at once, six after 15 s, four after 30 s, three after 60 s. Never two: with two, nobody can say which device miscounted.
- **Connection**: round trips more than 150 ms apart meet only after 30 s. All servers stand in one place, so there is no choice of region.
- **Parties** do not exist in the game, so everybody comes alone.
- The screen says how many people are looking and whether any of them is close enough. It never guesses a time.

Whoever loses the connection or closes the page is led back to the running match.

## The match

Everybody has the same five objectives, theme, light, clock and rules. The times come from the tier of the average rating. No bots, no Time Fragment, no chosen theme.

**Points.** Every device counts every player. A result stands when at least two devices agree and they are the majority. If one result stays open, nobody's rank changes. Whoever presses Leave during a match is last in any case.

**Saving.** One call to the database stores the match and all new ranks together, or nothing. The same match can never count twice. The game shows a new rank only after the database has confirmed it.

## Checked

- 39 tests of the rating, the queue, the rooms and the connection, the last with real sockets (`cd web && npm test`).
- 300 simulated players with a fixed skill and random luck end up in the order of their skill (rank correlation 0.99). That is arithmetic. No person has played a ranked match yet.
- `node tools/ranked_net_test.mjs 4`: four real copies of the game, from the queue to the saved result.
- `supabase/tests/ranked.sql` together with the migration, in the real database and undone again: rules, access rights, and that no part of a match can be saved alone.

Not done yet: the migration `20261225120000_ranked.sql` is not applied to the real database. It waits for the owner's confirmation.

Not checked: a ranked match on the live site. It needs the tables and the database key.

## Known limits

- Two of three devices that cheat together can decide a match.
- One person with several browsers can play against themselves. Blocking a shared address would lock out whole schools.
- A changed client could send a nicer small copy of a photo than its camera took, as in casual matches.
