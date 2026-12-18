class_name JobEat
extends JobKind
## Eating (design §5.5): a worker or drone whose meal is due walks to the
## nearest food chamber with crumbs (or a pile if the stores are empty) and
## eats one. With no food anywhere it just waits; no ant starves (plan Phase 2
## decisions). The queen is fed by JobFeedQueen instead.


func _init() -> void:
	name = &"eat"
	priority = 5  # before every other job
	pool = &"self"
	for_drones = true


func find(a: Ant) -> Variant:
	if a.kind == &"queen" or farm.steps < a.next_meal:
		return null
	return farm.food_source(a.pos)


func start(a: Ant, task: Variant) -> void:
	a.task = task
	a.task.reserved += 1
	if not go(a, farm.food_spot(a.task), &"to_food"):
		jobs.drop(a)


func release(a: Ant) -> void:
	if a.task != null:
		a.task.reserved -= 1  # never got to eat it
		a.task = null


func arrived(a: Ant) -> void:
	if a.stage == &"to_food":
		a.stage = &"eating"
		a.wait = farm.tuning.eat_seconds
	else:
		farm.rest(a)


func next(a: Ant) -> void:
	if a.stage == &"eating":
		farm.take_crumb(a.task)
		a.task = null
		farm.ate(a)
	jobs.drop(a)
