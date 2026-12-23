# Changelog

## 0.1.0 (22 December 2026): Stage 1, Foundation

Added
- Evergreen Park: seven landmarks, four zones, lake and river, 900 trees, baked light and reflections, golden-hour sky
- Player movement: walk, sprint, jump, slide, crouch, vault, climb out of water
- Hand-held camera: raise, zoom, autofocus, manual focus, flash, grid, focus blur
- Five random but fair objectives, ten camera uses, 30-second clock, countdown, review screen
- 30 animals: ducks, deer, butterflies
- Title screen, pause and settings, photo roll, sound effects
- Three graphics profiles, dynamic resolution, performance overlay, stress test
- Browser build
- Unit tests, movement tests, and a bot that plays full rounds

Fixed during the stage
- Zoom could complete a whole round from the start line. Subjects now have a photo range
- Half a butterfly, or a far sliver of lilies, counted as a photo
- The lookout stair started 1.1 m above the ground
- Falling off the dock left no way back up
- Photo blur was drawn over the live game on every frame
- A bug in the light bake left all shade black
- Browsers that refuse mouse capture left the player unable to look around
