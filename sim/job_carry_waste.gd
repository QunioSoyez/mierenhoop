class_name JobCarryWaste
extends JobKind
## Carrying waste (design §5.5-§5.6): pick up the nearest scrap or body (a
## body can lie underground, where its ant died) and carry it to the waste
## corner, then the next. One per trip.


func _init() -> void:
	name = &"carry_waste"
	priority = 30
	pool = &"waste"


## The nearest scrap or body nobody is fetching yet.
func find(a: Ant) -> Variant:
	var best: Colony.Item = null
	var best_d := INF
	for list: Array[Colony.Item] in [farm.colony.scraps, farm.colony.bodies]:
		for it in list:
			if it.taken:
				continue
			var d := a.pos.distance_squared_to(it.pos)
			if d < best_d:
				best = it
				best_d = d
	return best


func start(a: Ant, task: Variant) -> void:
	a.task = task
	a.task.taken = true
	if not go(a, a.task.pos, &"to_item"):
		jobs.drop(a)


## Puts down anything carried right where the ant is (nothing is lost).
func release(a: Ant) -> void:
	if a.task == null:
		return
	if a.load != &"":
		a.task.pos = a.pos
		_lying(a.task).append(a.task)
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
			_lying(a.task).erase(a.task)
			a.load = a.task.kind
			_go_to_waste(a)
		&"to_waste":
			_go_to_waste(a)
		&"dropping":
			a.task.pos = Vector2(floori(a.pos.x) + 0.5, -0.5)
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


## The list an item lies in while it's not carried.
func _lying(it: Colony.Item) -> Array[Colony.Item]:
	return farm.colony.bodies if it.kind == &"body" else farm.colony.scraps


func _go_to_waste(a: Ant) -> void:
	var x := farm.rng.randi_range(farm.waste_from(), farm.soil.width - 2)
	if not go(a, Vector2(x + 0.5, -0.5), &"to_waste"):
		a.stage = &"to_waste"
		a.wait = 1.0  # try again in a moment
