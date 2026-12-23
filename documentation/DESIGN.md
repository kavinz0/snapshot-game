# Design

Measured from the two target pictures (13: camera view, 14: editing screen). Values live in `scripts/ui/ui_kit.gd`.

| Token | Value | Use |
| --- | --- | --- |
| Background | `#131619` | Results screen, menus |
| Accent | `#3f7df5` (picture 14 measures `#5181e5`; ours is stronger over bright scenery) | Main button, timer bar, selection |
| Text | `#f6f4ea` | Main text |
| Green | done and in focus | Never used for decoration |
| Amber and red | running low, last ten seconds | Never used for decoration |

Typeface: Inter, one variable font file cut down to 122 KB.

## Rules

- The middle of the screen stays empty. While the camera is raised, the objective list folds to icons so it never covers the picture.
- The viewfinder always says why a photo would not count: "Get 4 m closer", "Fit more of it in the frame", "Out of focus, press R".
- A missed objective is shown as missed. A spare photo may fill its place but never counts.
- Colour is never the only signal; icons and words change too.
- While editing, the photo gets the space. Panels take only what a full-height 16:9 photo leaves over.
- The clock never moves and is never covered. Time running out shows as colour, a larger beat, the words "Submitting in 4", and music.
- A score always comes with a reason in plain words. The one shown first is what cost the most.
- Points are blue bars with numbers. Under 60% the bar turns amber.
- Five stars stay rare: 95 points or more.
- The results have one big moment: the photos appear one by one while the total grows. Any key skips it.
- The rating in the editor shows stars and one tip, never points. A precise number would invite nudging sliders instead of looking at the photo.
- A control that cannot be used is dimmed. It does not disappear.
- Reduced motion turns off the screen's movement but keeps every message.

- Menu, startup and loading share one mark, wide capitals and white on near-black. Blue stays for the game itself.
- In the menu exactly one entry is bright: the one that Enter would open. Moving the mouse moves it.
- A theme is a picture, a name, one sentence and one tip. The picture is a real photo from the park, never a drawing.
- The first screen of a round belongs to the theme. Alone the player starts the clock, online the seconds are shown.
- A bar only moves for work that is done. A number that cannot be verified, such as players online, is not shown.
- Online screens use the same panels. A player's colour is a dot beside the name, never the name alone.
- The viewfinder shows exactly what the photo will show. Other players, names and power-ups disappear from it, except when aiming at a player, which has its own amber frame.
- A disruption hides only the picture in the viewfinder. It rises once and fades once, without flicker, and there is a softer version in the settings.
- Something out of reach is shown where it stands: a thin ring, never a large grey area or an effect over the whole screen. The number appears only for whoever is near.
- Shared things are ice blue with two people beside them, your own have one person. The icon carries the meaning, the colour only helps.

## Compared with target picture 13

Same: golden light over a lake, gazebo, dock, arched bridge, pines, flowers; HUD layout, corner frame, focus panel, shutter button, thumbnail.

Different: the park is stylised and flat-shaded, not near-photoreal, because of the Chromebook target. Exposure and ISO readouts are left out, because no such control exists yet and a readout that does nothing would be fake. A countdown timer is added.

## Compared with target picture 14

![Target layout, rebuilt](screenshots/02-layout/editor.jpg)

Same: the arrangement and proportions, dark panels with thin outlines, the clock with its bar, the red "Time running" pill, white Before / After switch, three tabs with a blue underline, ten sliders in the same order, filmstrip, copy and reset, three quick presets, and the blue Submit button.

Different, on purpose:

- **The photos are of our park**, which is stylised. This is the largest visible difference.
- **Undo, redo and Paste are visible.** The picture shows Copy but no way to paste.
- **Cards carry their number key**, so keyboard players do not need a list.
- **The clock bar empties honestly.** The picture shows 24 of 30 seconds with the bar at about a third. Our clock counts from 2:00.
- **Sharpness and Grain start at the left**, because they have no negative side. The picture puts them mid-track.
- **The chosen slider has a highlighted row**, so arrow keys show where they act.
- **The objective's name sits under "Photo 2 of 5".**
- **A star rating with one tip sits beside Before / After** (since Stage 3). The brief asks for a score preview on the right, but all ten sliders already fill that side.
- Filmstrip cards are a little smaller, to make room for Paste.
