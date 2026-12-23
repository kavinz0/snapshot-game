class_name PhotoSubject
extends Node3D
## Something worth photographing. Its box is `half` around the node, in the node's own space.

var id := ""
var kind := ""       ## what objectives ask for: "duck", "bridge", "flower_pink"...
var label := ""      ## shown in the viewfinder
var zone := ""
var half := Vector3.ONE
var moves := false


func _enter_tree() -> void:
	add_to_group("photo_subjects")


func center() -> Vector3:
	return global_position


## How close an objective photo must be taken, in metres. Without this, full zoom from the start
## line completes a whole round standing still.
func photo_range() -> float:
	return 8.0 + 2.5 * half.length()


func size_radius() -> float:
	return half.length()
