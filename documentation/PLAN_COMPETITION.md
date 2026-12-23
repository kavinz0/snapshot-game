# Plan: competition, FIELDLINK and the home screen

**Status, 23 December 2026: part A is done (0.6.0). Part B waits. Part C is replaced by a newer brief for the main menu.**

Written 22 December 2026 against version 0.5.0. **Status: waiting for the owner's approval. Nothing in here is built yet.**

The owner's full brief and the ten reference pictures are kept outside the repository, because the pictures are other people's work. This file is what we build from.

## The idea

Today every player has the same five objectives and nobody can get in anyone's way, so an online match is eight solo rounds side by side. After this, players want the same duck at the same moment and have to choose: shoot now, wait for a better picture, find another duck, or spend a camera use to slow a rival down. The better photograph still wins.

Three parts, each finished, tested, photographed and published before the next one starts:

| Part | Version | Why in this order |
| --- | --- | --- |
| A. Shared objectives, exhausted subjects, disruption | 0.6.0 | The rules of the game. The wrist device displays them |
| B. FIELDLINK wrist device | 0.7.0 | Needs exhausted subjects and shared objectives to show |
| C. Home screen | 0.8.0 | Browsing lobbies and leaderboards need a decision about storage first |

## What exists and is reused

| System | Today | Change |
| --- | --- | --- |
| Objectives (`objective_generator.gd`) | Five per match from a seed, the same for everyone | Two shared and three individual |
| Photo rules (`photo_round.gd`, `objective.gd`, `subject_finder.gd`) | Check visibility, size, distance and kind; name the exact subject | Also ask "is it exhausted?" |
| Subjects (`photo_subject.gd`) | 80 in the park, each already with its own id | None |
| Match server (`room.mjs`) | Owns clock, phases, camera uses and flashes | Also owns exhausted subjects, pings and attacker cooldown |
| Player flash (T, then click) | Costs a camera use; white screen fading for 5 s; safe for 12 s; the shutter still works | Becomes the disruption, with the brief's numbers |
| Scoring | 25/20/20/15/10/10, half for a missed objective | None |
| Timing, five photos, ten uses | `match_modes.json` | None |
| Ping (Q) | Does not exist, so there is nothing to remove | New, on the middle mouse button |

Before pictures: `screenshots/competitive-photography/00-before-*.jpg`.

## What the audit found

1. **A single landmark cannot be shared and exhausted.** There is one stone bridge. At 12 s for each photo, eight players would need 96 s of a 90 s phase, even in a perfect queue. So only subjects that exist several times are exhausted: animals, flowers, lilies and benches. Landmarks stay available. A match shares one animal, which is contested, and one landmark, which everyone can finish.
2. **Today's 19 objectives are too few for eight fair, different sets.** Tried with the real generator on 60 matches: no two sets were identical, but up to six players got the same individual animal, and the unluckiest player had to walk up to 80 m more than the luckiest (in 95% of matches). The park has only three kinds of animals. Part A therefore adds about eight objectives from things that are already there, such as two ducks in one photo, a duck with its reflection, or a close-up of a butterfly.
3. **The brief's examples include things the park does not have**: squirrel, bird, waterfall, weather. They belong to Stage 5. "Photograph a player" conflicts with an earlier choice that players never appear in photos, so that nobody can block a shot. It stays out for now.
4. **The hands and the camera are one model.** The left arm has to become its own model before it can lift a watch.
5. **Chromebook touchpads have no middle button.** The ping also gets a key, V, which can be changed in Settings.
6. **Rooms live in the memory of one server copy.** Four matches opened at once landed on four copies, and one player needed 6.3 s to find their friends. Browse Lobbies, Online Players and Leaderboards cannot be honest without a small shared store.

## Part A: competition

**Settings**, all in `data/match_modes.json`: shared objectives 2 · exhaustion 12 s · recovering look for the last 1.5 s · kinds that can be exhausted · disruption 2 s · safe for 6 s afterwards · 8 s before the same player can disrupt again.

**Objectives.** The server draws the two shared objectives. The three individual ones follow from the match seed and the player's place, so every browser works out all eight sets the same way and can recount everyone's points, as it does now. Every set has the same difficulty sum. Targets: at most 25 m difference in walking distance, and at most two players on the same individual objective.

**Exhausted subjects.** The server keeps one list: subject and the time it is free again.

- Only a photo that would complete a shared objective exhausts its subject. A bare shutter press never does.
- The subject is then closed to everybody, including the player who took the photo.
- States: available, captured, exhausted, recovering, available. All but the capture itself follow from the server's one timestamp, so clocks cannot drift, nothing can stay locked, and a disconnect changes nothing.
- Two photos at nearly the same moment: the server waits 0.12 s and takes the earlier shutter time. An exact tie goes to the lower place number. The loser reads "Just taken by Lily", gets the camera use back, and the photo does not count.
- Pressing the shutter at an exhausted subject takes no photo and costs nothing. It says how many seconds are left. If another subject for an open objective is in the frame, the photo is taken as usual.
- The server cannot see the park. It checks that the subject exists, is of the right kind and is near enough. The other browsers check the rest when they recount, as they do for every photo today.
- Solo rounds stay as they are, with nobody to compete against.

**How it looks.** A thin ring and slightly greyed ground, about 2.5 m around the subject. A small dial with the seconds above it, only within about 25 m. A soft pulse when it is free again. No full-screen effects. Both are cheap flat shapes, never shown in photos. The objective list gets a second heading: a star for shared, a dot for individual.

**Disruption.** The same T and click as today. The target's viewfinder shows interference for 2 s and the shutter is locked. Walking, looking and the clock go on. New: the attacker's cooldown, and a small recovery dial for the target. The setting "Softer player flashes" stays and covers this too.

**Steps:** A1 objectives and list · A2 exhausted subjects on the server and in the photo rules · A3 rings, dials, messages, sounds · A4 disruption · A5 whole matches, balance, release.

**Tests:** the 15 situations of the brief become automatic tests, 11 on the server and in the photo rules and four with real copies of the game. Balance numbers come from recorded test matches. Bots can show how often subjects are exhausted. They cannot show frustration, so that needs real people and will be reported as open until then.

## Part B: FIELDLINK

**What the pictures show.** Two versions of one product. Picture 1: angular graphite case, thin light bars at both ends, a menu on the left, one topic at a time. Picture 3: everything on one screen. Measured colours: screen `#131b23` to `#111e29`, raised `#28313c`, text `#e2eff6`, accent `#2f75c1`, warnings `#edb240`. They sit close to the game's own panels, so FIELDLINK extends the existing `UiKit` and adds no second design system.

**Choices**

- Body, light bars and menu from picture 1. At 1366 × 768 the single screen of picture 3 would need text of about 8 pixels. Its match status column and its player and ping markers are used.
- Mechanism from picture 1, panel 2, and the hinge sketch: the case unlocks, two side wings slide out and swing flat, then the screen lights up. These are separate moving parts, not a stretched rectangle.
- One value from 0 to 1 drives arm, case and screen. Pressing Q again turns it around from where it is, so it cannot jump, start twice or get stuck. Opening about 0.75 s, closing 0.65 s, 0.2 s with reduced motion.
- With the device open the camera is down, so no photos. Walking and looking continue. It closes when photography ends.
- The map is a picture of the real park, rendered once from above by a tool and shipped as one small file. No second 3D camera runs during play.
- The screen is redrawn only when something changed, at most ten times a second, and not at all when closed.
- Animals appear only after the player has seen them, as an area and not as a live position. Exhausted ones show the server's remaining time.
- Other players appear roughly: an area of about 10 m, updated every three seconds. Exact positions would turn the map into a hunting tool. This is a setting.
- Pings last 6 s, at most one every 2 s, checked by the server.

**Steps:** B1 arm, watch, mechanism, tested on their own · B2 map picture and screen · B3 objectives, captures, status · B4 other players, pings, exhausted subjects · B5 accessibility, speed before, during and after opening, release.

## Part C: home screen

Layout, panels and blue-white selection from the reference. The background and the featured map are the real Evergreen Park, moving, in the game's own style. The city skyline and the photographic look of the reference are not in the game and will not be faked.

| Item | What will be real |
| --- | --- |
| Find Match, Create Lobby, Casual, invitations, ready states | Exist, get the new look |
| Free Roam | New: the park alone, without a clock |
| Ranked | Shown with a lock, as in the reference, until ranked play is approved |
| Customize | New: clothes, cap and backpack colours, seen by others |
| Collection | New: the player's best photos, kept on their device |
| Profile | New: name and statistics, kept on their device. No accounts |
| Browse Lobbies, Online Players, Leaderboards | Need the shared store. Leaderboards count online matches only, because solo scores can be faked |
| Region | There is one server region. The screen shows it with the real delay. A choice appears once there is a second one |
| Map selection | One map, shown as one |
| Lobby chat | Free text in private lobbies, ready-made phrases among strangers, because the game is made for school computers |

**Steps:** C1 store and lobby list · C2 home screen and transitions · C3 Free Roam, Customize · C4 Collection, Profile, Leaderboards · C5 chat · C6 every button, every size, speed, release.

## Rules for all parts

- Budgets on the Performance profile: at most 350 draw calls, 200,000 triangles and 120 MB of video memory. Today: 327, 179,000 and 72 MB (115 MB in a browser on a high-resolution screen). There is little room, so the arm replaces part of the current hand model and rings are drawn only nearby.
- After each step: tests, real pictures in `screenshots/competitive-photography/` or `screenshots/fieldlink/`, SESSION_SUMMARY, one commit or more. After each part: a published version.
- `GAMEPLAY_SYSTEMS.md` is started in A1 and holds the rules, so this plan can be deleted at the end.

## Skills and helpers

Checked against what is installed. There is no skill for Godot, game balance or 3D modelling, and Blender is not installed. Models are built by the project's own scripts in `tools/bake`, as before.

| Used for | Skill |
| --- | --- |
| Rules on the server, written test first | `superpowers:test-driven-development` |
| Q pressed halfway, arm and case moving together | `interrupt-ui`, `choreograph`, `apple-design` |
| Screens | `ui-ux-pro-max`, `impeccable`, `break-ui` |
| Colours from the references | `design-dna` (done above) |
| The shared store | `vercel:vercel-storage`, `vercel:marketplace` |
| Before each release | `code-review` |

Work that could go to a helper without touching the same files: the arm and watch model (B1), the map picture (B2), a code review of each part. Everything else touches the same few files and stays in one place. No helper is started unless the owner asks.

## Decisions for the owner

1. **Now:** approve part A, including landmarks that are never exhausted.
2. **Before part C, useful earlier:** a small shared store (Redis) on Vercel. It also makes friends and quick matches find each other every time. It adds a service to the Vercel account; the free plan's limits will be checked and shown first.
3. **Before part C:** free chat only in private lobbies, as proposed, or everywhere.
