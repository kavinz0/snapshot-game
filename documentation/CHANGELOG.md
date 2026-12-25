# Changelog

## 0.11.0 (25 December 2026): Ranked play

Offered only by a server with a database key. The public site has none yet, so nobody sees it there.

Added
- Ranked matches: seven tiers from Bronze to Apex, 100 RR a division, five placement matches, seasons of twelve weeks with a peak
- Matchmaking by a hidden rating that never leaves the server. The search accepts more difference the longer it takes, up to a limit, and never opens a match with fewer than three players or with bots
- While looking, the game says how many people are looking and how many of them are close in skill. It never guesses a time
- The ranking of a ranked match shows the change of your rank and what it is made of: result, opponents, photos, objectives, consistency
- A player is a random code in the browser. No name reaches the database, and the settings can delete everything
- Whoever leaves a ranked match comes last. The button says so before it is pressed

Fixed
- The ranking said "No photo" for good when it arrived before a slow device had counted those photos. Now it says "Counting", and the photos appear once they are counted. This was so in every online match

## 0.10.0 (25 December 2026): Movement and bots

Added
- Bots for casual matches in three tiers and six styles. They have the body, camera and clock of a player, see only what is in front of them, and never learn the points of a photo. They are always labeled as bots
- A quick match looks for people first. After 15 seconds bots take the free places, and they make room when somebody joins
- The host of a private match can add Casual, Skilled or Expert bots
- Walking slowly, starts and stops that take a moment, a view that breathes when you stand still
- Steps that sound like the ground they land on, your own and those of others nearby
- Others jump, land, slide, lean, walk backwards and turn their heads, and move along curves
- "Camera movement" in the settings: full, half or off. It replaces the switch "Head bob" and keeps what you had chosen

Changed
- After a match with bots alone the next one starts when you are ready, not by itself

Fixed
- Others held their arms backwards while photographing
- "Slow connection" appeared when the device itself had stopped for a moment, for example in a hidden tab
- Your own name was cut in the ranking. "You" now stands below it

## 0.9.0 (23 December 2026): Entries for judging

Added
- After an online match you can enter one of your photos for judging. The game asks once more first, because the choice is final. The match server saves the photo's recipe from its own records, so a browser can neither upload a picture nor change what it took
- No name is saved with it, only the fingerprint of a random code that the browser makes up
- Settings can delete everything you entered. The line appears only after you entered something
- Without a database key the server offers none of this, and the game does not mention it. The public site has no key yet

Changed
- The version of the park is in `data/themes.json`, because the match server writes recipes too

Fixed
- Following an invite and pressing Enter started a quick match with strangers instead of joining the friend

## 0.8.0 (23 December 2026): Themes

Added
- Every round has a theme: The Quiet Moments, Golden Hour, Between the Trees, Little Discoveries or The Other Side. It decides which objectives can come up
- A screen before the clock starts, with the theme's picture, its idea, a tip and your five objectives. Alone you decide when to start
- Alone you choose the theme. Online the server draws one that was not played lately, and the host of a private match can ask for one
- Five new kinds of objectives: against the light, silhouette, low angle, from above, something close in front. 78 objectives in all
- The daily challenge has a theme of the day
- A photo can be drawn again from its recipe of 224 bytes and is the same picture, whatever the graphics setting

Changed
- In a match the individual objectives are now equal per theme: the ways differ by 15 m at most
- Old browser tabs are asked to reload before they join a match

Fixed
- Flowers and water lilies did not count for somebody standing in the middle of them
- Quick match in a browser could say "The match server cannot be reached" when nobody else was waiting, and an old tab could miss the request to reload
- The server refused every online photo taken with more than 5x zoom
- Photos showed less grass and fewer leaves at the lower graphics settings

## 0.7.0 (23 December 2026): Startup, main menu and loading

Added
- Startup screen. In the browser the page shows it at once, and its bar counts downloaded bytes, then loaded files
- Main menu over a living picture of the park: Play, Competitions, Gallery, Settings, Quit. Mouse, keys and controller
- Loading screen for maps, filled from `data/maps.json`. The bar counts finished pieces of work
- Gallery: the photos of your finished rounds, kept only on your device
- Today's challenge: five objectives that are the same for everybody on that day, with your own best result
- New mark: a viewfinder

Changed
- The park loads when somebody starts to play, in small pieces, so the screen never freezes for long. The second time nothing is loaded
- "Presets" on the title is now Play, Practice editing


## 0.6.0 (23 December 2026): Shared objectives

Added
- In a match, two objectives are shared by everybody and three are only yours. The three are equally hard for all
- A photo for the shared animal objective puts that animal out of reach for 12 seconds. A thin ring and a small dial show it, and other animals of the same kind stay free
- When two players photograph the same animal at nearly the same moment, the earlier shutter wins and the other gets the camera use back
- Eight new objectives: close-ups and two animals in one photo
- Five new sounds

Changed
- The player flash is now a disruption: it locks the other camera for 2 seconds instead of whitening the screen for 5. The target is then safe for 6 seconds, and the attacker waits 8
- Old browser tabs are asked to reload before they join a match

Fixed
- A photo that the server refuses is given back instead of staying in the list

## 0.5.0 (22 December 2026): Stage 4, Multiplayer

Added
- Online matches for two to eight players: quick match, private match with a four-letter code, invite link
- Lobby with names, a small picture of every player's photographer, ready states, host, map, match mode and countdown
- Everybody runs through the same park with the same objectives and the same animals
- Ranking with all photos of all players, and the way back to the lobby for the next match
- Flash another player: a separate camera mode, costs one use, five seconds, then the target is safe for a while. A softer version in the settings
- Six power-ups, in fixed places and the same for everyone
- Lost connections come back by themselves, and photos taken meanwhile still count
- Every device counts everybody's points, and the server takes the result most agree on
- Tests with five real copies of the game in one match

Changed
- The keys 1 and 2 use power-ups in the park, T aims at a player. All three can be changed
- The settings are arranged in two columns, because the list had outgrown small windows

Not included yet
- Wildlife Whisperer and Lucky Moment. Both change how animals behave for everybody, so they come with wildlife behaviour in Stage 5
- Ranked play. The tiers and their times are in the match configuration, closed

## 0.4.0 (22 December 2026): New match times, website

Changed
- A match is now 90 seconds of photography and 120 seconds of editing
- All times and difficulty values live in one file, `data/match_modes.json`
- The clocks count in minutes, and their colours, sounds and pulses follow the new lengths
- Objectives lie a little further apart, to fit the longer round

Added
- The game is a website: https://play-snapshot.vercel.app
- Compressed downloads with a progress bar, about 16 MB on the first visit

## 0.3.0 (22 December 2026): Stage 3, Scoring

Added
- Every photo is scored out of 100 in six categories, a round out of 500, plus up to 10 points for time left
- Results screen: total, five photos with stars, best photo, a reason for every category, and every line behind it
- The photos are counted one after another. Any key skips it, and reduced effects turn it off
- Your ten best rounds are kept on the device, and each result says where it stands among them
- Star rating with one tip in the editor
- Two sounds, for counting a photo and for the final total
- Tests for scoring rules, for cheating with sliders, and for the results screen. Photos from the park are part of the project for this

Changed
- The results screen replaces the review screen
- A photo that shows its objective fills an empty place before other spare photos do


## 0.2.0 (22 December 2026): Stage 2, Editing

Added
- 30-second editing phase after the photography phase, so a solo round is now the full 60 seconds
- Editing screen after target picture 14: large preview, ten sliders, crop and rotation, before and after, zoom, filmstrip, all-photos view
- Copy and paste, undo and redo, reset, apply to every photo
- Three presets that the player can change, rename and restore, with a preset editor on the title screen
- Photos are submitted by themselves at zero. Submitting early asks once more if a photo was never opened
- The clock changes at 20, 10 and 5 seconds, in colour, words, size and music
- Every key can be changed. Separate volumes for effects and for music
- The review shows the edited photos, with before and after
- New tests: every editor control by real key and mouse events, layout at six window sizes, the shader's pixels, and a whole 60-second round

Fixed
- The park's background sound played once and stopped
- The review panel stayed narrow on wide windows
- A round whose window was hidden when time ran out could not reach the review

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
