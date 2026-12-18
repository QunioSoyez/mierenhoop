class_name JobCarryWaste
extends JobKind
## Carrying waste (design §5.5-§5.6): pick up a scrap lying on the surface
## (from round 4 also bodies) and carry it to the waste corner, then the next.


func _init() -> void:
	name = &"carry_waste"
	priority = 30
	pool = &"waste"


## The nearest item nobody is fetching yet.
func find(a: Ant) -> Variant:
	var best: Colony.Item = null
	for it in farm.colony.scraps:
		if not it.taken and (best == null or absf(it.x - a.pos.x) < absf(best.x - a.pos.x)):
			best = it
	return best


func start(a: Ant, task: Variant) -> void:
	a.task = task
	a.task.taken = true
	if not go(a, Vector2(a.task.x + 0.5, -0.5), &"to_item"):
		jobs.drop(a)


func release(a: Ant) -> void:
	if a.task == null:
		return
	if a.load != &"":
		# Put it back down on the surface right here (or right above).
		a.task.x = clampi(floori(a.pos.x), 1, farm.soil.width - 2)
		farm.colony.scraps.append(a.task)
		a.load = &""
	a.task.taken = false
	a.task = null


func arrived(a: Ant) -> void:
	match a.stage:
		&"to_item":
			a.stage = &"picking"
			a.wait = farm.tuning.crumb_seconds
		&"to_waste":
			a.stage = &"dropping"
			a.wait = farm.tuning.crumb_seconds
		_:
			farm.rest(a)


func next(a: Ant) -> void:
	match a.stage:
		&"picking":
			farm.colony.scraps.erase(a.task)
			a.load = a.task.kind
			_go_to_waste(a)
		&"to_waste":
			_go_to_waste(a)
		&"dropping":
			a.task.x = floori(a.pos.x)
			a.task.taken = false
			farm.colony.waste.append(a.task)
			a.task = null
			a.load = &""
			var more: Variant = find(a)
			if more != null:
				start(a, more)
			else:
				jobs.drop(a)
		_:
			jobs.drop(a)


func _go_to_waste(a: Ant) -> void:
	var x := farm.rng.randi_range(farm.waste_from(), farm.soil.width - 2)
	if not go(a, Vector2(x + 0.5, -0.5), &"to_waste"):
		a.stage = &"to_waste"
		a.wait = 1.0  # try again in a moment
