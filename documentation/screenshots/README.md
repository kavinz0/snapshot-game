# Screenshots

Every picture is a real frame from the running game. None is a mock-up. `tools/shots.sh` retakes them.

Taken on 22 December 2026 with version 0.5.0 (Stage 4, Multiplayer), after photography became 90 seconds and editing 120 seconds. Only these are older: `01-initial-state` (first runs of Stages 1 and 2), `preset-editor.jpg` and `review.jpg` (Stage 2).

Frames in `08-final` come from the browser build, the others from the desktop build at the Quality setting. Photos in the solo pictures were taken by a script that jumps to each subject, so some are framed badly and the results say "0 m on foot".

| Folder | Shows | New in Stage 4 and 0.6.0 | Known visual problems |
| --- | --- | --- | --- |
| 01-initial-state | First run of the park, first run of the editor | | All fixed since |
| 02-layout | The park from nine places, the editor, the results | Clocks for the new timing | Dark shade on wood and stone; oily ripples close to water |
| 03-components | Title, viewfinder, pause, keys, editor panels, score details | Play online on the title, new keys, two-column pause menu | `review.jpg` is the Stage 2 screen that the results replaced |
| 04-interactions | Animals, a photo taken, photo roll, last seconds, a missed photo, submitting, counting | Clocks for the new timing | The panel is mostly empty when there is no photo |
| 05-animations | Raising the camera and the shutter; `editing.gif`; `results.gif` | Retaken | The GIFs have fewer colours than the game and run at 20 frames per second |
| 06-responsive | Viewfinder, editor and results at three more sizes | Clocks for the new timing | At 1024 × 768 there is empty space above and below the photo |
| 07-performance | The developer overlay in the park and the editor | Retaken | Numbers are from an Apple M2, not a Chromebook |
| 08-final | The browser build: title, lobby, a round with three simulated players, editor, results, ranking | Lobby, other players, ranking. The title is from the live site | Only tested in one Chromium browser |
| 09-multiplayer | Five copies of the game in one real match: joining, lobby, other players, aiming a flash, being flashed, power-ups, waiting for the others, ranking | All of it | A name tag can overlap the edge of the screen when its player stands very close |
| competitive-photography | `00-before-*`: before the change (0.5.0). `01`, `06`, `07`, `12`: a real match between five copies of the game (0.6.0). The others: one copy of the game in which a script plays the server's messages, to catch each state | All but `00` | The five players are scripts, so the ranking shows missed photos. The reflection of the sky on the water is oily |
| startup | Loading, and the change to the menu (0.7.0) | All of it | On a fast computer it is there for less than a second |
| main_menu | Every page of the menu, the gallery empty and with photos, a small wide screen (0.7.0) | All of it | The four gallery photos were taken by a script |
| loading | The park loading for real, from the start to the first moment of the round, and the message when a map file is missing (0.7.0) | All of it | Saving the pictures slowed the loading down. There is no other map yet, so no picture of one |
| themes | Choosing a theme, the screen before the clock for all five themes, online with the seconds, the lobby with the host's choice, a round and its results, and the page for development (0.8.0) | All of it | The rounds were played by scripts, so the results are poor. Life in Motion has no picture, because nothing in the park moves fast enough |
| entries | After a match of five: the hint under the ranking, the button, the question, the confirmation, and deleting in the settings (0.9.0) | All of it | A stand-in database on the same computer answered, not the real one. All five players are scripts. Taken just before the text of the switched-off button was made brighter |
| bots | A quick match with nobody else around: looking for players, the bots that joined, three of them in the park, the result; a private match with one bot of each tier; every posture side by side (0.10.0) | All of it | "Ana" is played by a script that frames badly. Bots and pictures are real, on a server on the same computer |
| ranked | The way into ranked play, looking for a match, the room, what leaving costs, and the ranking with the change of the rank (0.11.0) | All of it | "Ana" starts at Gold II with 78 RR because a stand-in database says so; the change is worked out by the server. The three others are copies of the game played by a script |

Compared with the target pictures: [picture 13](../DESIGN.md#compared-with-target-picture-13), [picture 14](../DESIGN.md#compared-with-target-picture-14). There is no target picture for the results. The target pictures are other people's work, so they are not in this repository.
