# Themed competition: audit and proposal

Written on 23 December 2026 for version 0.6.0. **Steps 1 and 2 are live (0.8.0). Step 3 is built (0.9.0) and stays closed until its key is set. Steps 4 to 7 wait for the owner.** Parts A to F describe the game before step 1.

## The five findings that matter

1. **There is one map, not six.** Only Evergreen Park exists. 30 of the 36 themes have no place to happen yet.
2. **Four of the six Evergreen themes work with today's park.** "Life in Motion" needs birds or running animals. "The Quiet Moments" works only partly.
3. **Judging all five photos of everybody does not work.** One match of eight would need 240 votes. With one photo each it needs 48, six per player.
4. **Photos do not have to be stored as pictures.** The game can take a photo again from its recipe: where, when, which lens, which edit. A picture that nobody can upload also cannot be offensive or faked.
5. **A shared database is needed.** Today everything is forgotten when a match ends. This is the owner's decision, see [Decisions](#decisions-for-the-owner).

## A. How the game is built today

| Part | Today |
| --- | --- |
| Rules | `data/match_modes.json`, `data/objectives.json`, read by the game and the server |
| Match | A server on Vercel (`web/match/room.mjs`) keeps the clock, the camera uses and contested animals. In memory only |
| Points | Every browser recounts all photos, the server takes the majority |
| Photos | 128 × 72 copies travel between players. The full pictures never leave the player's device |
| Players | A name per match. No accounts, no profiles |
| Storage | Settings and the best score, on each player's own device |
| Finding a match | Quick match looks for an open room. Vercel may run several copies of the server that do not know each other |

## B. What can be used again

- **Two shared and three own objectives.** `ObjectiveGenerator.sets()` already draws equally hard sets. A theme only narrows the list it draws from.
- **Contested animals, disruption, clock, editor.** Unchanged.
- **Measurements behind the points:** placement, clipping, light, focus and the objective are measured one by one, so new weights need no new measuring.
- **The recount.** It already puts the animals back to the moment of a photo. Drawing the photo again is the same step with a camera.
- **Interface parts** in `ui_kit.gd`, ranking and results screens.

## C. What has to change

| Part | Change |
| --- | --- |
| `data/themes.json` | New. All fields of section 4.4 of the brief |
| `objectives.json` | Tags for composition, light and perspective, and five new checks (section E) |
| Server | Draws the theme, stores entries, hands out comparisons, accepts votes |
| Results | Two parts: the technical points at once, the community's part later, with its state |
| New screens | Theme before the match, choosing the entry, judging, gallery |

## D. What is missing

The lightest setup that meets the brief:

- **One Postgres database** (Neon or Supabase, both have a free plan; the limits have to be checked when choosing). Five small tables: entries, comparisons, votes, results, players.
- **No picture storage**, if finding 4 holds. An entry is about 300 bytes. 100,000 of them are 30 MB.
- **A random secret per browser instead of an account.** Enough for casual play. Whoever clears the browser starts again, and one person can be several players. Ranked play needs real accounts.

**Photos from recipes.** The judge's browser draws both photos from their recipes with the park it has loaded anyway.

| | Recipes | Uploaded pictures |
| --- | --- | --- |
| Offensive content | Impossible: only the park can appear | Needs people who moderate |
| Faked photos | Impossible | Need detection |
| Storage and cost | Almost none | Grows with every match |
| Without the game, for example on a web page | Not possible | Possible |
| After the park changes | The old photo changes too | Stays |

The last point is solved by a park version in every recipe: when the park changes, open rounds finish first and their best photos are saved as pictures by us. Moving water and leaves were the open question. [Step 1](#step-1-one-photo-on-two-graphics-systems) answered it.

**Anonymity.** Judges receive a comparison number and two recipes, nothing else. Names live in a separate table that the judging part never reads. A recipe has no name in it, but it does have the time and place. A player who saw a rival stand there could guess, so nobody judges photos from their own match.

## E. Themes and maps

**Evergreen Park** has ducks, deer, butterflies, a bridge, gazebo, dock, fountain, tower, playground, standing stones, benches, water lilies and four kinds of flowers, always at golden hour. It has no birds, squirrels or insects other than butterflies.

| Theme | Now? | Objectives that work today | Needs |
| --- | --- | --- | --- |
| Little Discoveries | Yes | Butterfly, close-ups of flowers, lilies, ducks | Nothing |
| Golden Hour | Yes | Reflections, landmarks | Checks: against the light, silhouette |
| The Other Side | Yes | Reflections, landmarks | Checks: low angle, from above |
| Between the Trees | Yes | Animals, bridge | Check: something close in front |
| The Quiet Moments | Partly | Reflections, resting ducks, close-ups | "Peaceful" and "unexpected" cannot be measured. The judges decide that |
| Life in Motion | No | Fountain | Birds, or animals that run (Stage 5) |

The five new checks are geometry or light that is already measured.

| Map | State |
| --- | --- |
| Coastal Bay, Autumn Valley, Sakura Gardens, Alpine Reserve, Glasshouse | Do not exist. Their themes read as possible, but cannot be verified |
| Metropolis | Does not exist, and the brief has no themes for it |

## F. Points

- **Casual play stays as it is** (25/20/20/15/10/10 and half for a missed objective).
- **Competition uses the brief's 40 technical points:** composition 15, light 10, clarity 10, objective 5, taken from the same measurements. Colour and creative editing give no points there; the judges see them anyway.
- The current placement check already accepts the centre and the thirds. In competition it should only punish cut-off subjects.
- **Ranking method: Bradley-Terry.** It turns "A beat B" into strengths, counts strong opponents, handles ties as half a win each, and says how uncertain it is. Elo depends on the order of the votes, which is wrong for photos that do not change.
- **Compare only within one theme on one map, collected over a week**, not within one match.

How many comparisons does a photo need? A calculation with invented photos and noisy judges, not player data:

| Comparisons per photo | Two photos in the right order | The best of 200 lands in the top 20 |
| --- | --- | --- |
| 4 | 71% | 67% |
| 8 | 78% | 83% |
| 12 | 81% | 92% |
| 20 | 85% | about all |

So: under 8 comparisons "not enough votes yet" and no number, from 8 provisional, from 20 final. The remaining error is why a rank should be shown as a range, such as "top 10%", and not as a place.

## G. Order of work

| Step | Content | Size and state |
| --- | --- | --- |
| 1 | Draw one photo on two devices from its recipe and compare | **Done.** It works, so recipes are stored and not pictures |
| 2 | Themes for Evergreen Park, new checks, theme screen before the match | **Done** in 0.8.0. Five of the six themes can be played |
| 3 | Database, entries, one entry per player and match | **Built** in 0.9.0, closed for the public. See [below](#step-3-entries) |
| 4 | Judging: handing out, voting, anonymity tests | Large |
| 5 | Ranking, results with their state, gallery | Medium |
| 6 | Weekly challenges, rewards | Medium |
| 7 | A second map | Large, apart from the rest |

Step 2 is useful by itself.

### Step 1: one photo on two graphics systems

Eleven real photos, among them flash, strong zoom, blur, animals and heavy edits, were drawn again from their recipes and compared with the first picture. The limits were set before measuring: 2 of 255 on average for the whole picture, 8 for the worst of 576 small parts, one point of the score.

| Drawn by | Average difference | Worst part | Pixels a person could see | Same points |
| --- | --- | --- | --- | --- |
| Chrome, on the Mac's graphics chip | 0.08 to 0.56 | 1.0 | 0.01% at most | 11 of 11 |
| Chrome, drawn by the processor alone | 0.36 to 0.89, once 2.17 | 1.3 | 0.56% at most, once 3.22% | 11 of 11 |

The one exception is the photo with the strongest film grain, 2.17 instead of 2. Grain is noise by nature, and its points are the same.

**What this does not show:** both ran on one Mac. No second physical device was tested, and no Chromebook. Opening https://play-snapshot.vercel.app/?redraw on one repeats the test there and shows the answer on the page.

Four things had to change first, because they made a photo depend on more than its recipe: grass and leaves followed the graphics setting, leaves and water ran on their own clock, the sky moved with the player, and the animals had walked on before the picture was drawn.

A recipe is 224 bytes. A compressed picture of the same photo needs 50,000 or more.

### Step 3: entries

One table, `entries`, in a Supabase project of its own. The five tables proposed in D shrink to one for now; votes and results get theirs with their steps.

| Stored | Why |
| --- | --- |
| Identifier and time | Judges will see the identifier and nothing about the player |
| Match and seat | One photo per seat, and nobody judges a photo from their own match |
| Fingerprint of a random code | One photo per player and match, and the player can delete it |
| Map, theme, objective | What the photo is compared with |
| Recipe | Draws the photo again |

Not stored by the game: name, email, IP address, points. Vercel and Supabase keep technical logs of their own, which have not been examined for this.

- Nobody can read the table with the public key of the project. The server's key may add, read and delete, but not change an entry.
- The server fills in everything about the photo itself. The browser names only the photo, its objective and its code, and the objective must belong to the theme that was played.
- Points are not stored, because the server does not count them itself. Technical points for judging have to be counted from the recipe.

**Open before entries open to everybody:**

1. Advice from somebody who knows the law on children's data. The code is random, but it stays the same for a browser until the player deletes their entries.
2. How long entries are kept. Nothing deletes them by itself today.
3. The free plan pauses the project after about a week without use. Entering then fails with a clear message; the match itself is not affected.

## H. Risks for speed

- Drawing two photos per comparison takes a moment on a slow Chromebook. They can be drawn one after the other while the judge still looks at the last pair. Not measured yet.
- Judging needs the park loaded, but not drawn all the time.
- Frosted glass as in the reference picture means blurring the screen, one of the slowest things for these graphics chips. A dark panel with some transparency looks close and costs almost nothing.

## I. Skills

Brainstorming and test-driven development for each step, `ui-ux-pro-max` for the judging screen, `break-ui` for long names and missing data, `vercel-storage` or Supabase's guide for the database, `security-review` before votes go live. No additional agents.

## J. Effort and doubts

The hardest part is not code. **Without enough players there are not enough votes.** 200 entries in a week need 800 votes for provisional and 2,000 for final results. Until then the honest display is "not enough votes yet".

## Conflicts in the brief

| Conflict | Proposal |
| --- | --- |
| Themes per map, but the voting part speaks of universal themes that work on every map | Per map. "Golden Hour" could exist on several |
| The gallery shows the photographer, the anonymity rules forbid it | Nameless. A name only when its owner switches it on |
| 40 technical points against today's 100 | Each in its own mode (F) |
| "Same objectives" in ranked play against three own ones | Equally hard sets, as today |
| Upload and compress pictures, against recipes | Recipes. Step 1 succeeded |

## Decisions for the owner

1. **One photo per player and match for judging, chosen by the player?** Yes.
2. **Which database, and whose account?** Supabase on the free plan, in the owner's account.
3. **Who is the game for?** Children under 13 may play, so no name and no personal detail is stored. That does not replace advice from somebody who knows the law, which is needed before entries open to everybody.
4. Start with step 1 and 2? **Yes, done.**
