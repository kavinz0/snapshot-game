# Bots

Computer players for casual matches. They play by the rules of a player, they always say that they are bots, and they can be beaten.

## Where you meet them

- **Quick match.** The game looks for people first. After 15 seconds bots take the free places, up to four players in all, and the match starts 10 seconds later. When somebody joins, a bot makes room. If two people are there, one or two bots join them.
- **Private match.** No bots unless the host adds them, one at a time, as Casual, Skilled or Expert. The host can send each one away again.
- **Never** in ranked play, on a leaderboard, or among the photos for judging. A bot has no vote on anybody's points.

They are called "Pixel (bot)" in the lobby, above their heads, in every message and in the results. The seconds and the number of places are in `data/match_modes.json`.

## What makes it fair

| A bot has | It does not have |
| --- | --- |
| The body of a player: the same speed, jump, slide and walls | Any speed or shortcut of its own |
| The camera of a player: raising, zooming and focusing take as long | A view through walls or behind its back |
| Eyes that see what is in front and not hidden, and a memory of it | The place of an animal it has not seen |
| Ten camera uses, the same clock, the same contested animals | The points of a photo, before or after |
| The editor, with its sliders, one after another | A score that anybody gave it |

It can be disrupted like a player. It disrupts nobody and leaves the power-ups to people.

Its photos are drawn from the place where it stood and counted by every player's device, like all others. The server checks its photos as strictly: time, number, pace, distance, claims.

## Three tiers

| | Casual | Skilled | Expert |
| --- | --- | --- | --- |
| Objectives done, of 5 | 2.0 to 3.6 | 3.2 to 4.7 | 4.0 to 5.0 |
| Way | To whatever looks near | Counts seconds | Plans the whole round |
| Framing | In the middle, rather small | Often on a third | Tries many places, looks at the light |
| Mistakes | Presses too early, focuses beside the subject | A few | Rare |
| Editing | Quick, often too much | Careful | Three rounds over all five photos |

The tests hold them to these ranges. Points with real pictures, four rounds each: 277, 388 and 440 of 510.

Each bot also has a style: explorer, wildlife photographer, composition-focused, efficient, creative or competitive. A style changes what it likes to do first, not how good it is. All numbers are in `data/bots.json`.

## Parts

| File in `scripts/bots/` | Job |
| --- | --- |
| `bot_personality.gd` | Tier and style become one set of numbers |
| `bot_perception.gd` | What it sees and remembers |
| `bot_navigation.gd` | Ways through the park, around trees and water |
| `bot_objective_planner.gd` | Which objective next, and which subject for it |
| `bot_photography_brain.gd` | Where to stand and how to frame |
| `bot_camera_controller.gd` | Hands: turning, zooming, focusing, shaking |
| `bot_decision_system.gd` | What to do now |
| `bot_editing_brain.gd` | Edits by looking at the picture. Never asks for points |
| `bot_controller.gd` | One bot, with its body |
| `bot_crew.gd` | All bots on one device. Develops their photos during editing |

The server cannot see the park, so a connected browser runs each bot. The server spreads them evenly and hands a bot over when that browser goes. The new one knows the bot's photos and place, but not what it had seen. Messages: [MULTIPLAYER.md](MULTIPLAYER.md#bots).

## What it costs

Seven bots on one device, the most there can be, need 1.4 ms of each 16.7 ms step on average, in a browser on an Apple M2. The slowest 1% of frames fall from 56 to 50 a second, the average stays at 60. In a quick match it is three bots at most, and only one decides in the same step. Not measured on a Chromebook. Numbers: [PERFORMANCE.md](PERFORMANCE.md).

## Known limits

- A browser stops a tab that is hidden, and the bots it runs stand still until it is shown again or the server gives them away after 15 seconds of silence.
- A changed browser could play badly for the bots it runs. It gains nothing beyond a casual match.
- Bots know one park. A second one needs its own map of ways: `tools/gd.sh 60 --headless res://tools/bake/bake_park.tscn -- ways`.

## Testing

| Command | What it does |
| --- | --- |
| `tools/gd.sh 60 --headless --fixed-fps 60 res://tests/bot_test.tscn -- senses` | What a bot can and cannot know, how fast its hands are |
| `… bot_test.tscn -- rounds casual 1 6` | Whole rounds with a referee: pace, places, objectives |
| `tools/gd.sh 100 --fixed-fps 30 --disable-vsync res://tests/bot_test.tscn -- points casual 1 3` | The same with real pictures, edits and points |
| `node tools/bot_net_test.mjs 4` | Four real copies of the game: a match of three people and five bots in which one person leaves, and one person alone. About a minute |
| `tools/shots_bots.sh out` | A real quick match with bots, photographed |
