class_name Gait
extends RefCounted
## How a person moves: the speeds, how fast they build up, how long a step is. The player, the bots
## and the drawing of others all ask here, so that feet and ground agree everywhere.

enum State { IDLE, WALK, JOG, SPRINT, CROUCH, JUMP, FALL, LAND, CAMERA_RAISED, PHOTOGRAPHING, INTERACTING }

const WALK := 2.9
const JOG := 5.4
const SPRINT := 8.8
const LEG := 0.88 ## metres from the hip to the ground

const PUSH := 30.0 ## metres a second, every second, from standing; less and less towards a sprint
const TIRES := 0.55
const STOP := 28.0
const TURN := 56.0 ## how fast the old direction gives way to the new one
const CARRY := 0.5 ## the share of the old direction's pace that a corner keeps


## The velocity one moment later, for somebody who wants to move like `goal`.
static func change(v: Vector3, goal: Vector3, delta: float) -> Vector3:
	var top := goal.length()
	if top < 0.01:
		return v.move_toward(Vector3.ZERO, STOP * delta)
	var ahead := goal / top
	var along := v.dot(ahead)
	var aside := v - ahead * along
	var carried := minf(aside.length(), TURN * delta) * CARRY
	aside = aside.move_toward(Vector3.ZERO, TURN * delta)
	if along < 0.0:
		along += TURN * delta
	elif along < top:
		along = minf(along + PUSH * (1.0 - TIRES * minf(along / SPRINT, 1.0)) * delta + carried, top)
	else:
		along = maxf(along - STOP * delta, top)
	return ahead * along + aside


static func pace(speed: float) -> State:
	return State.IDLE if speed < 0.35 else State.WALK if speed < 4.2 else State.JOG if speed < 7.1 else State.SPRINT


## Metres from one foot to the other. Faster means longer steps more than quicker ones.
static func step_length(speed: float) -> float:
	return 0.55 + 0.20 * speed


## How far a leg swings to each side, in radians: exactly as far as the ground passes under it, until
## a run leaves the ground between two steps.
static func swing(speed: float) -> float:
	return minf(asin(minf(step_length(speed) * 0.5 / LEG, 1.0)), 0.62 + 0.018 * speed) * minf(speed / 0.8, 1.0)
