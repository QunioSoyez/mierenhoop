class_name JobFeedQueen
extends JobKind
## Feeding the queen (design §5.5): she never leaves her chamber, so once her
## meal is due (every hour) one worker fetches a crumb from the nearest food
## chamber (or a pile) and brings it to her. Top job after eating.

## Within this many cells of the queen, she can be fed.
const REACH := 3.0
## Re-route this many times to catch up with her, then give up.
const TRIES := 10


func _init() -> void:
	name = &"feed_queen"
	priority = 10
	pool = &"queen"


func find(a: Ant) -> Variant:
	var q := farm.queen
	if q == null or farm.steps < q.next_meal:
		return null
	return farm.food_source(a.pos)


func start(a: Ant, task: Variant) -> void:
	a.task = task
	a.task.reserved += 1
	a.tries = 0
	if not go(a, farm.food_spot(a.task), &"to_food"):
		jobs.drop(a)


func release(a: Ant) -> void:
	if a.task != null:
		a.task.reserved -= 1
		a.task = null
	if a.load == &"crumb":
		farm.ate(a)  # couldn't deliver it, so it eats it
		a.load = &""


func arrived(a: Ant) -> void:
	match a.stage:
		&"to_food":
			a.stage = &"taking"
			a.wait = farm.tuning.crumb_seconds
		&"to_queen":
			_reach_queen(a)
		_:
			farm.rest(a)


func next(a: Ant) -> void:
	match a.stage:
		&"taking":
			farm.take_crumb(a.task)
			a.task = null
			a.load = &"crumb"
			_go_to_queen(a)
		&"feeding":
			a.load = &""
			farm.colony.eaten += 1
			var q := farm.queen
			q.meals += 1
			q.next_meal = farm.steps + farm.queen_meal_steps()
			jobs.drop(a)
		&"to_queen":  # no way to her last time
			_go_to_queen(a)
		_:
			jobs.drop(a)


func _go_to_queen(a: Ant) -> void:
	a.tries += 1
	if a.tries > TRIES:
		jobs.drop(a)
		return
	if not go(a, farm.queen.pos, &"to_queen"):
		a.stage = &"to_queen"
		a.wait = 1.0  # try again in a moment


func _reach_queen(a: Ant) -> void:
	if a.pos.distance_to(farm.queen.pos) <= REACH:
		a.stage = &"feeding"
		a.wait = farm.tuning.eat_seconds
	else:
		_go_to_queen(a)  # she moved
