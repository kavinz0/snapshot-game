# Game brief (condensed)

Condensed from the original brief on 22 December 2026, with the timing update of the same day. The brief wins if the two disagree.

**The game.** Competitive multiplayer photography speedrun for browsers, low-end Chromebooks first. 2 to 8 players. 90 seconds of photography, then a separate 120 seconds of editing: 3:30 in all. At zero everything is submitted and locked. Five required photos, ten camera uses, no refills. An incomplete objective scores zero for that objective. First person; other players are seen in third person.

**Movement.** WASD, Shift sprint, Space jump or vault, Ctrl crouch, Ctrl while sprinting slides, E interact, Q ping, Tab photo inventory, Esc pause, M map. Arcade feel, no stamina bar, mild head bob, shortcuts.

**Camera.** Right mouse raise, left mouse shoot, wheel zoom, R autofocus, hold R manual focus, F flash, G grid, X reset. The display shows zoom, focus, uses left, objective, detected subject, grid and capture confirmation without covering the centre.

**Disruption.** Separate targeting mode. Costs one use. Five seconds of overexposure on the target, whose rough location is revealed. Immunity afterwards, visible to others. The target can still move. A softer option for accessibility.

**Editing.** Recreate target picture 14 as closely as practical: dark cinematic layout, "PHOTO 2 OF 5", large centred timer with blue bar, "TIME RUNNING", large preview with Before/After, tabs for Adjustments, Presets and Tools, filmstrip of five, Copy settings, Reset, Submit. Sliders: Exposure, Contrast, Highlights, Shadows, Saturation, Temperature, Tint, Sharpness, Vignette, Grain, plus crop and rotation. Quick presets: Golden Hour, Cool Tone, Vibrant, and three custom. Undo, redo, copy, paste. Keys: 1 to 5 select, arrows adjust, Shift+arrows fine, Ctrl+C/V, Ctrl+Z, Ctrl+Shift+Z, Space shows the original; all can be rebound. At zero, lock and submit. Leave room for HSL, curves, radial mask, split toning and grading.

**Scoring.** Deterministic and decided by the server. Per photo, 100 points: composition 25, lighting 20, colour grading 20, technical 15, creative editing 10, objective 10. Small capped time bonus. Explain the score. Extreme sliders must not win; light edits can score high. AI is secondary at most.

**Power-ups.** Golden Lens, Wildlife Whisperer, Speed Burst, Prism Filter, Subject Compass, Focus Battery, Lucky Moment, Time Fragment (casual only). Carry two at most, fixed spawn points, never direct points.

**Ranked (later, needs separate approval).** Same rules, harder rounds, identical timers for everyone in a match, no advantage for a higher rank. Proposed times, never treated as balanced: Bronze 90/120, Silver 80/110, Gold 70/100, Platinum 60/90, Diamond 50/80, Elite 40/70. Difficulty may change subject distance, movement, objective complexity, composition, surroundings and how predictable animals are, and has to reward skill, not luck. All numbers live in `data/match_modes.json`.

**World.** Evergreen Park, about 250 m, 5 to 7 landmarks, 3 to 4 zones. Weather: sunny, overcast, rain, fog, sunset, wind. Ducks, squirrels, birds, butterflies, deer. Later maps: Coastal Bay, Autumn Valley, Sakura Gardens, Alpine Reserve, Glasshouse.

**Progression.** Portfolio, cosmetics without advantage, daily challenge, Photo of the Week, leaderboards, history. Modes: Quick Match, Ranked, Free Roam.

**Performance.** 60 FPS on low-end Chromebooks. Start at 960 × 540 or lower for 3D. Three profiles, dynamic resolution, developer overlay, repeatable stress test. Never claim more than was tested.

**Quality.** Nothing fake, no dead buttons, no silent placeholders. Real screenshots at every milestone.

## Stages

1. Foundation: controller, camera, park blockout, shutter, five objectives, timer
2. Editing screen
3. Scoring
4. Multiplayer, disruption, power-ups
5. Full park: weather, events, wildlife behaviour
6. Progression
7. Chromebook testing, optimisation, deployment
