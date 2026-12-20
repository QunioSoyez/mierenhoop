class_name Ant
extends RefCounted
## One ant (design §4, §5.3). Positions are in cell units: cell (x, y) covers
## x..x+1, y..y+1, and the surface row is y = -1. No drawing, no clock.

var kind: StringName  # &"worker", &"queen" or &"drone"
var pos: Vector2
## Where it was when the last step began, so the view can blend between steps.
var prev_pos: Vector2
var speed: float  # cells per second of farm time
var age := 0.0  # seconds of farm time as an adult
## Seconds of farm time it lives (Farm.lifespan). 0 for the queen: she never dies.
var lifespan := 0.0
var job: StringName = &"idle"  # &"idle" or a JobKind's name (&"dig", &"eat"...)
## Where it is in its job, e.g. &"to_face", &"biting", &"to_drop", &"dropping".
var stage: StringName = &""
var section := -1  # section it's digging, or -1
var bite: Array[Vector2i] = []  # cells it's about to bite out
var carrying := 0  # soil cells carried
## Something else carried: &"" (nothing), &"crumb", &"scrap", &"body", &"egg"
## or &"larva".
var load: StringName = &""
## What the job is about: a pile or store to take a crumb from, an item to
## carry. Null when there's none.
var task: Variant = null
## Where a carried crumb is going (a Colony.Store), the brood chamber a young
## is going to (section id), the larva a crumb is for (Colony.Young), or null.
var dest: Variant = null
var tries := 0  # attempts at a step that can fail (catching up with the queen)
## Step its next meal is due (design §5.5). Never starves; it just waits.
var next_meal := 0
var meals := 0  # meals eaten
## A drone in the air (JobFly): it moves at fly_speed and needs no open cells.
var flying := false
## Route being walked: cell centres, and the index of the next one.
var path := PackedVector2Array()
var path_i := 0
## Seconds left to stand still (resting, digging, dropping).
var wait := 0.0
## A small act on top of its job (design §5.4), leaving job and stage alone:
## &"" (none), &"greeting" (stands still, its job paused; Farm greets) or
## &"cleaning" (during a rest only, look only; Farm.rest).
var act: StringName = &""
var act_steps := 0  # steps left of the act
## Step before which it doesn't greet anyone (greet_ant_seconds after its last).
var greet_after := 0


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
