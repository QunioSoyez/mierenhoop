class_name JobFeedLarva
extends JobKind
## Feeding larvae (design §5.3-§5.4): fetch a crumb from the nearest food
## chamber (or a pile) and give it to an unfed larva, wherever it lies. Each
## larva eats one crumb in its life. Shares the "nurse" pool with
## JobMoveYoung; feeding comes first.

## Re-route this many times to reach the larva, then give up.
const TRIES := 10


func _init() -> void:
	name = &"feed_larva"
	priority = 15
	pool = &"nurse"


## [larva, food source]: the nearest unfed larva lying still that nobody is
## seeing to, and the food nearest the ant.
func find(a: Ant) -> Variant:
	var best: Colony.Young = null
	var best_d := INF
	for y in farm.colony.young:
		if y.stage != &"larva" or y.fed or y.taken or y.carried:
			continue
		var d := a.pos.distance_squared_to(y.pos)
		if d < best_d:
			best = y
			best_d = d
	if best == null:
		return null
	var source: Variant = farm.food_source(a.pos)
	if source == null:
		return null
	return [best, source]


func start(a: Ant, task: Variant) -> void:
	a.dest = task[0]
	a.task = task[1]
	a.dest.taken = true
	a.task.reserved += 1
	a.tries = 0
	if not go(a, farm.food_spot(a.task), &"to_food"):
		jobs.drop(a)


func release(a: Ant) -> void:
	if a.task != null:
		a.task.reserved -= 1  # never took it
		a.task = null
	if a.load == &"crumb":
		farm.ate(a)  # couldn't deliver it, so it eats it
		a.load = &""
	if a.dest != null:
		a.dest.taken = false
		a.dest = null


func arrived(a: Ant) -> void:
	match a.stage:
		&"to_food":
			a.stage = &"taking"
			a.wait = farm.tuning.crumb_seconds
		&"to_larva":
			a.stage = &"feeding"
			a.wait = farm.tuning.eat_seconds
		_:
			farm.rest(a)


func next(a: Ant) -> void:
	match a.stage:
		&"taking":
			farm.take_crumb(a.task)
			a.task = null
			a.load = &"crumb"
			_go_to_larva(a)
		&"to_larva":  # no way there last time
			_go_to_larva(a)
		&"feeding":
			var y: Colony.Young = a.dest
			y.fed = true
			y.taken = false
			farm.colony.eaten += 1
			a.dest = null
			a.load = &""
			var more: Variant = find(a)
			if more != null:
				start(a, more)
			else:
				jobs.drop(a)
		_:
			jobs.drop(a)


func _go_to_larva(a: Ant) -> void:
	a.tries += 1
	if a.tries > TRIES:
		jobs.drop(a)
		return
	if not go(a, a.dest.pos, &"to_larva"):
		a.stage = &"to_larva"
		a.wait = 1.0  # try again in a moment
