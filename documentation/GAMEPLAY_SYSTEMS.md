# Gameplay systems

How a match works beyond walking and photographing. Numbers are in `data/match_modes.json`, objectives in `data/objectives.json`, themes in `data/themes.json`. All are read by the game and by the match server.

## Themes

Every round has a theme. It decides which objectives can come up, and it is shown with its idea, a tip and your five objectives before the clock starts: as long as you like alone, eight seconds in an online match.

| Theme | Played in | Asks for |
| --- | --- | --- |
| The Quiet Moments | Casual | Reflections, resting animals, two animals together |
| Golden Hour | Casual, later ranked | Against the light, silhouettes, reflections |
| Between the Trees | Casual, later ranked | Something close in front |
| Little Discoveries | Casual, later ranked | Close-ups |
| The Other Side | Casual, later ranked | Low angles, from above, reflections |
| Life in Motion | Not yet | Birds or running animals. The park has neither |

- **Alone** you choose: three suggestions, "Show others", or "Surprise me". "Same again" keeps the theme, "New round" draws another.
- **Online** the server draws it. In a private match the host can ask for one. In ranked play nobody will be able to.
- **Variety:** the last three themes come up again only at 10, 25 and 50 percent of their usual chance. Online this counts for the room and for everybody in it.
- **The daily challenge** has the theme of the day, the same for everybody.

The five checks that came with the themes are geometry, like all others:

| Check | A photo counts when |
| --- | --- |
| Against the light | The sun is within 40° behind the subject and the flash is off |
| Silhouette | The same, and only sky is behind its upper part |
| Low angle | You look up at it by at least 6° |
| From above | You look down on it by at least 20° |
| Something close in front | A trunk, a rock, flowers or an animal of another kind stands in the picture in the nearer 60% of the way, 10 m at most |

Whoever stands in a flower bed cannot fit all of it into the picture. There only the part in front of the lens has to be shown.

`tools/gd.sh 600 res://scenes/dev/themes.tscn` shows every theme with everything known about it.

## Objectives in a match

Everybody has two shared objectives and three of their own.

- **Shared:** one animal and one landmark. The server draws them, so they are the same for all.
- **Only yours:** different from player to player, equally hard in total, with ways through the park of about the same length. At most three players get the same one, four where a theme has few.
- Every device works out all eight sets from the match's seed, so nothing has to be sent.
- A solo round has five ordinary objectives, as before.

Code: `ObjectiveGenerator.sets()`, tested over many seeds in `tests/run_tests.gd`.

## Animals out of reach

A photo that completes the shared animal objective takes that one animal from everybody, the photographer included, for 12 seconds. Other animals of the same kind stay free. Landmarks are never taken.

| State | Seconds | What you see |
| --- | --- | --- |
| Free | | Nothing |
| Taken | 0 to 0.6 | A ring grows around it |
| Out of reach | to 10.5 | Thin ring, slightly greyed ground. Within 25 m a small dial counts down |
| Coming back | last 1.5 | The grey fades and the ring turns blue |
| Free again | 1.3 more | A green check and a soft sound, only for those nearby |

- Pressing the shutter at an animal out of reach takes no photo and costs nothing. The game says how long to wait.
- Two photos at nearly the same moment: the server waits 0.12 s and the earlier shutter wins, not the faster connection. An exact tie goes to the lower place in the match. The other player gets the camera use back.
- A claim may be at most 0.4 s older than its arrival, so nobody gains by naming an earlier time.
- A photo from a dead line is judged by when it was taken.
- Rings and dials never appear in photos.

Code: `Room.settle()` decides, `Contest` remembers, `SubjectMarks` draws, `PhotoRound.aim()` says what a photo would count for.

## Disrupting another player

T with the camera raised, aim, click. It costs one camera use.

| | |
| --- | --- |
| Target's camera | Locked for 2 s. Walking and looking go on |
| Afterwards | The target is safe for 6 s |
| Attacker | Ready again after 8 s |
| Reach | 30 m with a clear line |
| Points | None |

Both players see their state: the target a dial until the camera works and then "Safe for 6 s", the attacker a ring that refills. "Softer disruption" and "Reduced motion" replace the static with an even veil.

## Fifteen situations and their tests

| Situation | Test |
| --- | --- |
| Two photograph the same animal at once | server: *the earlier shutter wins*; online match between five copies |
| An animal that is free | server: *takes one animal from everybody* |
| Another player tries it while out of reach | the same; `play_test rivals` |
| Another animal of the same kind | the same |
| The time runs out | the same, and the check sign in `rivals` |
| The photographer disconnects | server: *a player who leaves keeps nothing locked* |
| Disrupting somebody who is safe | server: *cannot disrupt others again and again* |
| Two disrupt each other at once | server: *are both disrupted* |
| No camera uses left | server: *a disruption costs a camera use* |
| Disrupted while holding the camera | server: *takes no photo*; `rivals` |
| Disrupted in the last seconds | server: *ends with photography* |
| Photography ends while an animal is out of reach | server: *the photos go on* |
| One shared objective done, one open | `rivals` |
| The change to editing, with an answer still on its way | `rivals`; server: *decides every waiting photo first* |
| Invalid photos score nothing | `run_tests`: *only the claimed subject counts*; server: *what is not contested* |

## Balance

The numbers follow from distances and test matches, not from people. Whether 12 seconds feels right, and whether being disrupted is fun or annoying, needs real players.

## Movement

| | Speed | Until full speed | Steps a second |
| --- | --- | --- | --- |
| Walk (hold Z) | 2.9 m/s | 0.1 s | 2.6 |
| Jog | 5.4 m/s | 0.2 s | 3.3 |
| Sprint (hold Shift) | 8.8 m/s | 0.4 s | 3.8 |

- **One source.** `scripts/player/gait.gd` holds speeds, starts, stops, turns and step lengths. The player, the camera's movement, the drawing of others and the bots all use it.
- **States.** `PlayerController.state()`: idle, walk, jog, sprint, crouch, jump, fall, land, camera raised, photographing, interacting. None of them locks the legs.
- **Wants.** The body does what its `wants` say. The keyboard fills them in, or a bot. A bot therefore has the speeds, the jumps and the walls of a player.
- **Steps** sound like what is underfoot: grass, dirt, gravel, wood, concrete, stone, sand, wet. The ground is baked into the park, one byte a square metre; what was built on it is known by name. Others are heard up to 16 m away.
- **Others** are drawn on a curve through the positions that arrive, with legs that travel exactly as far as the ground. Walking backwards or sideways, jumping, landing, sliding and turning the head come from the same 13 bytes as before.
- **Comfort.** "Camera movement" can be full, half or off. "Reduced motion" also stops breathing, the widening of the view and most of the tilting. The photo itself is always steady.
