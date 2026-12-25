# SNAPSHOT

Ninety seconds. Five photographs. One park.

**Play it: https://play-snapshot.vercel.app**

SNAPSHOT is a first-person photography speedrun for browsers and Chromebooks, made with Godot 4.7. Every round has a theme, such as Golden Hour or Between the Trees. You run through a park, find five subjects that fit it, and photograph each one before the clock ends. You have ten camera uses. Then you have two minutes to edit all five, and the game scores them. Play alone, or with up to seven others in the same park.

![The main menu](documentation/screenshots/main_menu/01-main.jpg)

![Lining up a photo of the dock](documentation/screenshots/03-components/camera.jpg)

![Editing the photos before the clock runs out](documentation/screenshots/05-animations/editing.gif)

![The five photos are scored one after another](documentation/screenshots/05-animations/results.gif)

## Status

Stages 1 to 4 of 7 and shared objectives work: 90 seconds of photography, 120 seconds of editing, then scores, alone, online for two to eight players, or against labeled bots of three tiers, with themes, a main menu, a gallery of your own photos, a daily challenge, six power-ups, contested animals and a way to disrupt rivals. Ranked play and entering a photo for judging are built but not open yet. Judging, weather and progression do not exist yet. See [SESSION_SUMMARY.md](documentation/SESSION_SUMMARY.md) for what is finished, what is not, and what comes next.

It has not been tested on a real Chromebook.

Repository: https://github.com/kavinz0/snapshot-game

## Play it

In a browser: https://play-snapshot.vercel.app. The first visit loads about 17 MB, later visits almost nothing.

Choose Play, Play online, then Quick match. If nobody else is looking, bots take the free places after 15 seconds.

To play with friends, choose Play, Play online, then New private match, and send them the invite or the four letters.

On your computer you need [Godot 4.7.2](https://godotengine.org/download) (standard version). Open `project.godot` and press F5. [DEVELOPMENT.md](documentation/DEVELOPMENT.md) shows how to build and serve the browser version yourself.

## Controls

| Key | Action |
| --- | --- |
| WASD, mouse | Move, look |
| Shift | Sprint |
| Z | Walk slowly |
| Space | Jump, vault, climb out of water |
| C (or Ctrl on desktop) | Crouch; while sprinting, slide |
| Right click | Raise or lower the camera |
| Left click | Take the photo |
| Wheel | Zoom |
| R | Autofocus; hold and move the mouse to focus by hand |
| F, G, X | Flash, grid, reset lens |
| 1, 2 | Use a power-up you carry |
| T | Aim at another player, then left click to disrupt their camera |
| Tab | Photos so far |
| Esc | Pause and settings |

On a trackpad: V raises the camera, Enter takes the photo, and - and = zoom.

While editing:

| Key | Action |
| --- | --- |
| 1 to 5, Tab | Pick a photo, see all five |
| Up, down, left, right | Choose a setting, change it (Shift: fine steps) |
| 6, 7, 8 | Apply a preset (Shift: to every photo) |
| Space | Before and after |
| Ctrl+C, Ctrl+V | Copy and paste settings (Shift: paste to every photo) |
| Ctrl+Z, Ctrl+Y | Undo, redo |
| R | Reset this photo |
| Q, E | Previous and next tab |
| Enter | This photo is done, go to the next |
| Ctrl+Enter | Submit all five early |

The mouse does all of this too. The wheel zooms into the photo, and a double click puts a slider back to zero.

Change any key in Settings, under "Change keys". Make your own three presets from the title screen, under "Presets".

Browsers reserve Ctrl+W for closing the tab, so crouch is C there.

## Power-ups

Six lie beside the paths, in the same places every round and the same for every player. Walk over one to take it; carry two at most. None gives points, and what is left ends with the photography.

| Power-up | What it does |
| --- | --- |
| Golden Lens | Focus locks three times as fast, 20 s |
| Focus Battery | Quicker zoom, and focus follows your subject, 20 s |
| Speed Burst | Run a third faster, 7 s |
| Prism Filter | Photos start with the Prism look in the editor, 20 s. You can change or reset it |
| Subject Compass | Points to the nearest open objective, 20 s |
| Time Fragment | Three more seconds of photography, taken from your editing |

## How points work

| Per photo | Points | What counts |
| --- | --- | --- |
| Composition | 25 | A strong spot, a good size, nothing cut off or in the way, level horizon |
| Lighting | 20 | Exposure, detail in bright and dark areas, light on the subject |
| Color grading | 20 | Temperature, tint, saturation, one style across the set |
| Technical quality | 15 | Focus, enough pixels after cropping, no heavy grain or sharpening |
| Creative editing | 10 | The edit improves the photo without going too far. No edit is fine too |
| Objective | 10 | The photo shows what was asked for |

- Five photos make 500 points. Every second left when you submit adds one more, up to ten. That bonus shrinks with every objective you miss.
- A photo that does not show its objective gets no objective points, and the rest counts half. An empty place gets nothing.
- The same photo with the same edit always gets the same score. On the results screen, press a category to see every line behind it.
- After a round, 1 to 5 pick a photo, Space compares before and after, and any key skips the counting.

## Documentation

- [ARCHITECTURE.md](documentation/ARCHITECTURE.md): how the pieces fit together
- [DEVELOPMENT.md](documentation/DEVELOPMENT.md): commands, tests, how to change the park
- [PERFORMANCE.md](documentation/PERFORMANCE.md): budgets, measurements and what they do not prove
- [MULTIPLAYER.md](documentation/MULTIPLAYER.md): how matches, lag and disconnects are handled
- [BOTS.md](documentation/BOTS.md): what the computer players can and cannot do
- [RANKED.md](documentation/RANKED.md): ranks, rating and matchmaking
- [ECOSYSTEM_PLAN.md](documentation/ECOSYSTEM_PLAN.md): bots, ranks and community rounds, step by step
- [DESIGN.md](documentation/DESIGN.md): colours, type and interface rules
- [SPEC.md](documentation/SPEC.md): the game brief, condensed
- [AUDIT.md](documentation/AUDIT.md): what was checked before the first line of code
- [CHANGELOG.md](documentation/CHANGELOG.md)

## Licence

All rights reserved. The Inter typeface is under the SIL Open Font License. See [LICENSE](LICENSE).
