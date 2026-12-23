# Multiplayer plan

Nothing here is built yet. Stage 4 builds it. This file records the choices Stage 1 already makes for it.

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

Pictures are not needed for this. They are sent only for the results screen.

## Decision needed before Stage 4

Where the server runs, and what it may cost. A small always-on machine is usually a few dollars a month. A home computer is free but is only online when it is on.
