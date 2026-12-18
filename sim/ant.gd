class_name Ant
extends RefCounted
## One ant (design §4, §5.3). Positions are in cell units: cell (x, y) covers
## x..x+1, y..y+1, and the surface row is y = -1. No drawing, no clock.

var kind: StringName  # &"worker" or &"queen" (drones come in Phase 2)
var pos: Vector2
## Where it was when the last step began, so the view can blend between steps.
var prev_pos: Vector2
var speed: float  # cells per second of farm time
var age := 0.0  # seconds of farm time (used from Phase 2)
var job: StringName = &"idle"  # &"idle" or &"dig"
## Where it is in its job, e.g. &"to_face", &"biting", &"to_drop", &"dropping".
var stage: StringName = &""
var section := -1  # section it's digging, or -1
var bite: Array[Vector2i] = []  # cells it's about to bite out
var carrying := 0  # soil cells carried
## Route being walked: cell centres, and the index of the next one.
var path := PackedVector2Array()
var path_i := 0
## Seconds left to stand still (resting, digging, dropping).
var wait := 0.0


func _init(k: StringName, p: Vector2, s: float) -> void:
	kind = k
	pos = p
	prev_pos = p
	speed = s


func is_walking() -> bool:
	return path_i < path.size()


func walk(new_path: PackedVector2Array) -> void:
	path = new_path
	path_i = 0


## Moves along the path by `dist` cells. Returns true once it has arrived.
func move(dist: float) -> bool:
	while dist > 0.0 and path_i < path.size():
		var to := path[path_i]
		var d := pos.distance_to(to)
		if d <= dist:
			pos = to
			dist -= d
			path_i += 1
		else:
			pos += (to - pos) / d * dist
			dist = 0.0
	return path_i >= path.size()
