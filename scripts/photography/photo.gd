class_name Photo
extends RefCounted
## One exposure: the picture plus everything needed to judge it later without the 3D scene.

var number := 0
var image: Image
var texture: ImageTexture
var small: Image ## the copy that scoring measures, see PhotoReader
var pose: Framing.Pose
var taken_at := 0.0 ## seconds into the round
var sightings: Array[Dictionary] = [] ## see SubjectFinder.look
var subject := {} ## the sighting this photo is judged by
var mirror := Vector2(-1, -1) ## where the reflection sits, for objectives that ask for one
var claim := "" ## the contested subject it takes from the others, if any
var waiting := false ## the server has not yet said whether somebody else was faster
var objective := -1 ## index of the objective it completed, or -1
var look := {} ## what the editor starts from when a Prism Filter was on
var edit := PhotoEdit.new() ## what was submitted; untouched until the editing phase ends
