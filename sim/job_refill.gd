class_name JobRefill
extends JobKind
## Refilling (design §5.1 "Never finished"): take a pellet from the mound by
## the nearest entrance, pack it into the tunnel being refilled from the tip
## back, repeat. One refiller at a time. Which tunnel, and when, is the
## colony's choice (Farm.refill_section). Moved from farm.gd without changes
## (plan Phase 2 round 1).

var refiller: Ant = null


func _init() -> void:
	name = &"refill"
	priority = 40  # job 4 (design §5.4), before digging
	pool = &"soil"


func find(_a: Ant) -> Variant:
	if farm.refill_section >= 0 and refiller == null:
		return farm.refill_section
	return null


func start(a: Ant, _task: Variant) -> void:
	refiller = a
	_go_to_mound(a)


func resume(a: Ant) -> void:
	refiller = a


func release(_a: Ant) -> void:
	refiller = null


func arrived(a: Ant) -> void:
	match a.stage:
		&"to_mound":
			a.stage = &"taking"
			a.wait = farm.tuning.pellet_seconds
		&"to_fill":
			a.stage = &"filling"
			a.wait = farm.tuning.fill_seconds
		_:
			farm.rest(a)


func next(a: Ant) -> void:
	match a.stage:
		&"taking":
			_take(a)
		&"filling":
			_fill(a)
		&"to_fill":  # there was no way to the fill face; try again
			_go_to_fill(a)
		_:
			_go_to_mound(a)


## Walk to the surface by the entrance the pellets come from.
func _go_to_mound(a: Ant) -> void:
	a.stage = &"to_mound"
	var path := farm.tunnels.route(a.pos, Vector2(farm.refill_x + 0.5, -0.5))
	if path.is_empty():
		farm.rest(a)  # stays "to_mound" and tries again after a rest
		return
	a.walk(path)
	if path.size() <= 1:
		arrived(a)


## Pick up a pellet (4 cells), or give the refill up if the mounds are empty.
func _take(a: Ant) -> void:
	if not farm.soil.take_pellet(farm.refill_x):
		_end(a, true)
		return
	a.carrying = 4
	_go_to_fill(a)


## Walk to a spot beside the next fill bite (not in it).
func _go_to_fill(a: Ant) -> void:
	var bite := farm.tunnels.next_fill_cells(farm.refill_section)
	if bite.is_empty():
		_finish(a)
		return
	a.stage = &"to_fill"
	for spot in farm.standing_spots(bite):
		if bite.has(Vector2i(floori(spot.x), floori(spot.y))):
			continue
		var path := farm.tunnels.route(a.pos, spot)
		if not path.is_empty():
			a.bite = bite
			a.walk(path)
			if path.size() <= 1:
				arrived(a)
			return
	farm.rest(a)  # stays "to_fill" and tries again after a rest


## Pack the pellet into the bite. Waits while another ant stands in it, or a
## body, scrap or young lies in it (someone will carry it off). Ants whose
## route crosses the packed cells get a new one (Farm.reroute_across).
func _fill(a: Ant) -> void:
	var bite := farm.tunnels.next_fill_cells(farm.refill_section)
	if bite.is_empty():
		_finish(a)
		return
	for c in farm.lying_cells():
		if bite.has(c):
			a.wait = 1.0
			return
	for other in farm.ants:
		var c := Vector2i(floori(other.pos.x), floori(other.pos.y))
		if bite.has(c):
			if other == a:
				_go_to_fill(a)  # step out of the way first
			else:
				a.wait = 1.0
			return
	var packed := bite.slice(0, a.carrying)
	var n := farm.soil.fill(packed)
	# Ants walking across the packed cells go around them (plan Phase 2 round 8).
	farm.reroute_across(packed)
	a.carrying -= n
	farm.loose_cells += a.carrying  # what didn't fit stays on the surface
	a.carrying = 0
	a.bite = []
	if farm.tunnels.next_fill_cells(farm.refill_section).is_empty():
		_finish(a)
	else:
		_go_to_mound(a)


func _finish(a: Ant) -> void:
	farm.loose_cells += a.carrying
	a.carrying = 0
	farm.tunnels.mark_filled(farm.refill_section)
	_end(a, false)


## Off the job; the Farm restarts its refill clock. `gave_up` = the mounds ran
## out, so the next refill finishes this tunnel first.
func _end(a: Ant, gave_up: bool) -> void:
	var section := farm.refill_section
	jobs.drop(a)
	farm.refill_ended(section, gave_up)
