class_name Wildlife
extends Node3D
## Spawns the animals and places them from the shared clock. Distant animals update less often.

const FAR := 55.0

var critters: Array[Critter] = []
var clock := 0.0
var held := false ## the park stands still while a photo is drawn

var _tick := 0


func populate(park: EvergreenPark) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var data := park.data
	var light: Texture2D = load(EvergreenPark.DIR + "light.res")
	for i in 7:
		var c: Vector2 = [Vector2(4, 14), Vector2(12, 6), Vector2(-6, 8), Vector2(20, 4), Vector2(2, -10), Vector2(-9, 2), Vector2(24, 12)][i]
		_add(Critter.Species.DUCK, i, Vector3(c.x, 0, c.y), data, light)
	for i in 4:
		var c := EVERGREEN_CLEARING + Vector2(cos(i * 1.7), sin(i * 1.7)) * 4.0
		_add(Critter.Species.DEER, i, Vector3(c.x, 0, c.y), data, light)
	var n := 0
	for spot in data.flower_spots: # the garden gets most, the meadows a few
		var garden := Vector2(spot.x - 62.0, spot.z + 6.0).length() < 24.0
		if garden or n % 3 == 0:
			_add(Critter.Species.BUTTERFLY, n, spot, data, light)
		n += 1


const EVERGREEN_CLEARING := Vector2(-56, -40)


func _add(species: Critter.Species, seed_number: int, at: Vector3, data: ParkData, light: Texture2D) -> void:
	var c := Critter.new()
	add_child(c)
	c.setup(species, seed_number, at, data, light)
	c.show_at(0.0)
	critters.append(c)


var speed := 1.0
var predictability := 1.0


## Same config, same clock, same animals for every player.
func use(c: MatchConfig) -> void:
	speed = c.wildlife_speed
	predictability = c.wildlife_predictability


## Each animal's own time. Unpredictable ones rush and dawdle, but never walk backwards.
func moment(i: int, at := clock) -> float:
	return at * speed + (1.0 - predictability) * speed * 0.75 * sin(at * 0.9 + i * 1.7) / 0.9


func _process(delta: float) -> void:
	if held:
		return
	clock += delta
	Atmosphere.clock(clock)
	_tick += 1
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else Vector3.ZERO
	for i in critters.size():
		var c := critters[i]
		if c.position.distance_squared_to(eye) < FAR * FAR or (_tick + i) % 4 == 0:
			c.show_at(moment(i))


## Animals, leaves and water at one moment, until release().
func hold(at: float) -> void:
	held = true
	clock = at
	Atmosphere.clock(at)
	settle()


func release() -> void:
	held = false


## Exact placement at the moment of a photo, whatever the update rate was.
func settle() -> void:
	for i in critters.size():
		critters[i].show_at(moment(i))
