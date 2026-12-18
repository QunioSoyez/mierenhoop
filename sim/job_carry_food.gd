class_name JobCarryFood
extends JobKind
## Carrying food (design §5.5): take one crumb from a pile on the surface to a
## dug food chamber with room, then the next, until there's no pile or no room.
## Each trip reserves its crumb and its place in the chamber, so carriers never
## overfill a chamber or chase the same last crumb.


func _init() -> void:
	name = &"carry_food"
	priority = 20
	pool = &"food"


## [pile, store], nearest pile to the ant and nearest store to the pile.
func find(a: Ant) -> Variant:
	var pile: Colony.Pile = null
	for p in farm.colony.piles:
		if p.free_crumbs() > 0 and (pile == null or absf(p.x - a.pos.x) < absf(pile.x - a.pos.x)):
			pile = p
	if pile == null:
		return null
	var store := farm.store_with_room(Vector2(pile.x + 0.5, -0.5))
	if store == null:
		return null
	return [pile, store]


func start(a: Ant, task: Variant) -> void:
	a.task = task[0]
	a.dest = task[1]
	a.task.reserved += 1
	a.dest.incoming += 1
	if not go(a, farm.food_spot(a.task), &"to_pile"):
		jobs.drop(a)


func release(a: Ant) -> void:
	if a.task != null:
		a.task.reserved -= 1
		a.task = null
	if a.dest != null:
		a.dest.incoming -= 1
		a.dest = null
	if a.load == &"crumb":
		farm.ate(a)  # couldn't deliver it, so it eats it
		a.load = &""


func arrived(a: Ant) -> void:
	match a.stage:
		&"to_pile":
			a.stage = &"taking"
			a.wait = farm.tuning.crumb_seconds
		&"to_store":
			a.stage = &"storing"
			a.wait = farm.tuning.crumb_seconds
		_:
			farm.rest(a)


func next(a: Ant) -> void:
	match a.stage:
		&"taking":
			farm.take_crumb(a.task)
			a.task = null
			a.load = &"crumb"
			_go_to_store(a)
		&"to_store":  # no way there last time
			_go_to_store(a)
		&"storing":
			a.dest.crumbs += 1
			a.dest.incoming -= 1
			a.dest = null
			a.load = &""
			var more: Variant = find(a)
			if more != null:
				start(a, more)
			else:
				jobs.drop(a)
		_:
			jobs.drop(a)


func _go_to_store(a: Ant) -> void:
	if not go(a, farm.food_spot(a.dest), &"to_store"):
		a.stage = &"to_store"
		a.wait = 1.0  # try again in a moment
