# Multiplayer plan

Nothing here is built yet. Stage 4 builds it. This file records the choices the earlier stages already make for it.

## Shape

- Browsers can only be clients, so matches need a hosted server. It runs the same Godot project without graphics and talks over WebSocket (`wss://`).
- 2 to 8 players per match. The server owns the clock, objectives, camera uses, photo checks, disruptions and scores.
- Players send movement 15 times a second. Everyone else is drawn slightly in the past, between two known positions.

## What the server checks for each photo

The client sends position, direction, zoom, focus and match time. The server then:

1. Checks the time is inside the round and the position is reachable from the last one.
2. Takes one camera use.
3. Moves the animals to that moment (their position is a formula of the clock).
4. Runs the same `SubjectFinder` and `Objective` code and answers.

Pictures are not needed for this.

## What the server does for the score

`scripts/scoring/` needs no screen and no graphics card, so the server can run it as it is. For each photo it needs the edit (a short list of numbers) and the 128 × 72 copy, about 27 KB.

One gap is left: that small copy comes from the player's device, so a changed client could send a nicer one. It decides light and colour, not the subject, focus or objective. Stage 4 has to pick an answer: accept it for casual play, compare copies with a render on the server, or limit ranked play to checked clients.

Equal totals are separated by the unrounded score (`RoundScore.exact`).

## Decision needed before Stage 4

Where the server runs, and what it may cost. A small always-on machine is usually a few dollars a month. A home computer is free but is only online when it is on.
