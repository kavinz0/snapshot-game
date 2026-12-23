class_name Photo
extends RefCounted
## One exposure: the picture plus everything needed to judge it later without the 3D scene.

var number := 0
var image: Image
var texture: ImageTexture
var pose: Framing.Pose
var taken_at := 0.0 ## seconds into the round
var sightings: Array[Dictionary] = [] ## see SubjectFinder.look
var objective := -1 ## index of the objective it completed, or -1
var edit := PhotoEdit.new() ## what was submitted; untouched until the editing phase ends
