class_name JobDig
extends JobKind
## Digging (design §5.1): walk to the dig face, bite out up to 4 cells, carry
## them up and drop them beside the nearest open entrance, repeat. A tunnel
## has one digger (lead_diggers if it leads to a chamber still to dig); a
## chamber up to chamber_diggers, each with its own bite
## (Ant.bite, reserved until dug) so no two take the same cell. Which section
## is the colony's choice (Farm.next_dig_section).

## section -> Array of the ants digging it (no entry when nobody is)
var digger_of := {}


func _init() -> void:
	name = &"dig"
	priority = 41  # job 4 (design §5.4), after refilling
	pool = &"soil"


func find(_a: Ant) -> Variant:
	var id := farm.next_dig_section(digger_of)
	return id if id >= 0 else null


func start(a: Ant, task: Variant) -> void:
	var id: int = task
	a.section = id
	resume(a)
	_go_to_face(a)


func resume(a: Ant) -> void:
	if not digger_of.has(a.section):
		digger_of[a.section] = []
	digger_of[a.section].append(a)


func release(a: Ant) -> void:
	var list: Array = digger_of.get(a.section, [])
	list.erase(a)
	if list.is_empty():
		digger_of.erase(a.section)


func arrived(a: Ant) -> void:
	match a.stage:
		&"to_face":
			a.stage = &"biting"
			a.wait = farm.tuning.dig_seconds
		&"to_drop":
			a.stage = &"dropping"
			a.wait = farm.tuning.pellet_seconds
		_:
			farm.rest(a)


func next(a: Ant) -> void:
	match a.stage:
		&"biting":
			_bite(a)
		&"dropping":
			_drop(a)
		&"to_drop":  # there was no way up last time; try again
			_go_drop(a)
		_:
			_go_to_face(a)


## Walk to a spot beside the section's next bite, or give the section up.
func _go_to_face(a: Ant) -> void:
	var id := a.section
	if not farm.may_dig(id):
		jobs.drop(a)
		return
	a.bite = []
	var bite := farm.tunnels.next_cells(id, Farm.bites_of(digger_of.get(id, [])))
	if bite.is_empty():
		jobs.drop(a)
		return
	for spot in farm.standing_spots(bite):
		var path := farm.tunnels.route(a.pos, spot)
		if not path.is_empty():
			a.bite = bite
			a.stage = &"to_face"
			a.walk(path)
			if path.size() <= 1:
				arrived(a)
			return
	jobs.drop(a)


func _bite(a: Ant) -> void:
	a.carrying += farm.soil.dig(a.bite)
	a.bite = []
	if farm.tunnels.remaining(a.section) == 0:
		farm.section_done(a.section)
	if a.carrying > 0:
		_go_drop(a)
	else:
		_go_to_face(a)


func _go_drop(a: Ant) -> void:
	a.stage = &"to_drop"
	var t := farm.tuning
	var side := 1 if farm.rng.randf() < 0.5 else -1
	var half := t.tunnel_width / 2
	var x := farm.nearest_entrance(a.pos.x) + side * (half + farm.rng.randi_range(t.drop_min_cells, t.drop_max_cells))
	x = clampi(x, 1, farm.soil.width - 2)
	var path := farm.tunnels.route(a.pos, Vector2(x + 0.5, -0.5))
	if path.is_empty():
		farm.rest(a)  # stays "to_drop" and tries again after a rest
		return
	a.walk(path)
	if path.size() <= 1:
		arrived(a)


func _drop(a: Ant) -> void:
	farm.loose_cells += a.carrying
	a.carrying = 0
	var x := floori(a.pos.x)
	while farm.loose_cells >= 4:
		farm.soil.add_pellet(x)
		farm.loose_cells -= 4
	_go_to_face(a)
