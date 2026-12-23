# SNAPSHOT

Thirty seconds. Five photographs. One park.

SNAPSHOT is a first-person photography speedrun for browsers and Chromebooks, made with Godot 4.7. You run through a park at golden hour, find five subjects, and photograph each one before the clock ends. You have ten camera uses, and a missed objective earns nothing.

![Lining up a photo of the dock](documentation/screenshots/03-components/camera.jpg)

## Status

Stage 1 of 7 (Foundation) works, solo only. There is no editing screen, scoring, multiplayer or power-ups yet. See [SESSION_SUMMARY.md](documentation/SESSION_SUMMARY.md) for what is finished, what is not, and what comes next.

It has not been tested on a real Chromebook.

Repository: https://github.com/kavinz0/snapshot-game

## Play it

You need [Godot 4.7.2](https://godotengine.org/download) (standard version). Open `project.godot` and press F5, or build for the browser:

```bash
tools/export_web.sh
```

```bash
python3 -m http.server 8061 --bind 127.0.0.1 --directory build/web
```

Then open http://localhost:8061.

## Controls

| Key | Action |
| --- | --- |
| WASD, mouse | Move, look |
| Shift | Sprint |
| Space | Jump, vault, climb out of water |
| C (or Ctrl on desktop) | Crouch; while sprinting, slide |
| Right click | Raise or lower the camera |
| Left click | Take the photo |
| Wheel | Zoom |
| R | Autofocus; hold and move the mouse to focus by hand |
| F, G, X | Flash, grid, reset lens |
| Tab | Photos so far |
| Esc | Pause and settings |

On a trackpad: V raises the camera, Enter takes the photo, and - and = zoom.

Browsers reserve Ctrl+W for closing the tab, so crouch is C there.

## Documentation

- [ARCHITECTURE.md](documentation/ARCHITECTURE.md): how the pieces fit together
- [DEVELOPMENT.md](documentation/DEVELOPMENT.md): commands, tests, how to change the park
- [PERFORMANCE.md](documentation/PERFORMANCE.md): budgets, measurements and what they do not prove
- [MULTIPLAYER.md](documentation/MULTIPLAYER.md): the plan for Stage 4
- [DESIGN.md](documentation/DESIGN.md): colours, type and interface rules
- [SPEC.md](documentation/SPEC.md): the game brief, condensed
- [AUDIT.md](documentation/AUDIT.md): what was checked before the first line of code
- [CHANGELOG.md](documentation/CHANGELOG.md)

## Licence

All rights reserved. The Inter typeface is under the SIL Open Font License. See [LICENSE](LICENSE).
