class_name JobMoveYoung
extends JobKind
## Moving young (design §5.3-§5.4): pick up an egg or larva lying outside a
## brood chamber (laid in the queen's chamber, or put down on the way) and
## carry it to the dug brood chamber with the fewest young, then the next.
## One per trip. Shares the "nurse" pool with JobFeedLarva.

## Re-route this many times to reach the brood chamber, then put it down.
const TRIES := 10


func _init() -> void:
	name = &"move_young"
	priority = 16
	pool = &"nurse"


## [young, brood chamber]: the nearest young outside a brood chamber that
## nobody is fetching, if a brood chamber is dug.
func find(a: Ant) -> Variant:
	var best: Colony.Young = null
	var best_d := INF
	for y in farm.colony.young:
		if y.taken or y.carried or farm.chambers[&"brood"].has(y.chamber):
			continue
		var d := a.pos.distance_squared_to(y.pos)
		if d < best_d:
			best = y
			best_d = d
	if best == null:
		return null
	var to := farm.brood_for(best.pos)
	if to < 0:
		return null
	return [best, to]


func start(a: Ant, task: Variant) -> void:
	a.task = task[0]
	a.dest = task[1]
	a.task.taken = true
	a.tries = 0
	if not go(a, a.task.pos, &"to_young"):
		jobs.drop(a)


## Puts down anything carried right where the ant is (nothing is lost).
func release(a: Ant) -> void:
	var y: Colony.Young = a.task
	if y != null:
		if y.carried:
			y.carried = false
			y.pos = a.pos
			y.chamber = farm.chamber_at(&"brood", Vector2i(floori(a.pos.x), floori(a.pos.y)))
		y.taken = false
	a.task = null
	a.dest = null
	a.load = &""


func arrived(a: Ant) -> void:
	match a.stage:
		&"to_young":
			a.stage = &"picking"
			a.wait = farm.tuning.crumb_seconds
		&"to_brood":
			a.stage = &"putting"
			a.wait = farm.tuning.crumb_seconds
		_:
			farm.rest(a)


func next(a: Ant) -> void:
	var y: Colony.Young = a.task
	match a.stage:
		&"picking":
			y.carried = true
			y.chamber = -1
			a.load = y.stage
			_go_to_brood(a)
		&"to_brood":  # no way there last time
			_go_to_brood(a)
		&"putting":
			y.carried = false
			y.taken = false
			y.pos = a.pos
			y.chamber = a.dest
			a.task = null
			a.dest = null
			a.load = &""
			var more: Variant = find(a)
			if more != null:
				start(a, more)
			else:
				jobs.drop(a)
		_:
			jobs.drop(a)


func _go_to_brood(a: Ant) -> void:
	a.tries += 1
	if a.tries > TRIES or farm.tunnels.remaining(a.dest) > 0:
		jobs.drop(a)
		return
	if not go(a, farm.chamber_spot(a.dest), &"to_brood"):
		a.stage = &"to_brood"
		a.wait = 1.0  # try again in a moment
