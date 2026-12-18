class_name Farm
extends RefCounted
## Owns the soil, the tunnel plan and the ants, and runs the simulation in
## fixed steps of 0.1 s of farm time (design §5.8). No drawing, no clock: the
## caller passes real time to advance(). All randomness comes from one
## generator seeded at the start, so a farm can be repeated exactly.
##
## Digging (design §5.1-§5.2): the queen chamber comes first. Once it's dug,
## one food and one brood chamber are planned (with short connectors, retried
## until they fit), and tunnels are dug alongside until open space reaches
## open_target(). The start chambers are dug even past the target. A half-dug
## tunnel waits and is finished before new ones are planned. One digger per
## section. A digger walks to the dig face, bites out up to 4 cells, carries
## them up and drops them beside the nearest open entrance. Every 4 dropped
## cells make one pellet on the mound, so
## pellets x 4 + loose_cells + carried = open cells.

const STEP_SECONDS := 0.1
## A longer gap than this (sleep, a stall) is not caught up (design §7).
const MAX_GAP_SECONDS := 1.0
## If no new tunnel fits, don't try planning again for this many steps.
const PLAN_RETRY_STEPS := 600

var tuning: TuningValues
var soil: Soil
var tunnels: Tunnels
var rng := RandomNumberGenerator.new()
var ants: Array[Ant] = []
var steps := 0  # steps run so far
## Soil cells dropped on the surface that haven't made a whole pellet yet.
var loose_cells := 0
var queen_chamber := -1
## Surface column in the middle of the first entrance (the queen chamber's
## connector), or -1 if there is none. Later entrances: tunnels.entrance_xs().
var entrance_x := -1

var _owed := 0.0  # part of a step carried over between advance() calls
var _work: Array[int] = []  # sections still to dig, oldest first
var _start: Array[int] = []  # start-chamber sections (and their connectors)
var _digger_of := {}  # section -> Ant digging it
var _pending: Array[StringName] = []  # start chambers still to plan
var _plan_wait := 0  # step before which plan_tunnel isn't tried again


func _init(seed_value: int = 1, t: TuningValues = null) -> void:
	tuning = t if t != null else TuningValues.new()
	rng.seed = seed_value
	soil = Soil.new(tuning.soil_width, tuning.soil_height, tuning.max_mound)
	tunnels = Tunnels.new(soil, tuning.tunnel_width,
			Vector2i(tuning.chamber_width, tuning.chamber_height),
			tuning.tunnel_gap, tuning.join_chance)
	tunnels.wall_cost = tuning.wall_cost
	_add_ant(&"queen", Vector2(soil.width / 2.0, -0.5), tuning.queen_speed)
	for i in tuning.start_workers:
		var x := rng.randi_range(1, soil.width - 2) + 0.5
		_add_ant(&"worker", Vector2(x, -0.5), tuning.worker_speed)
	queen_chamber = _plan_start_chamber(&"queen")
	if queen_chamber < 0:
		push_warning("Farm: no room for the queen chamber")
	if queen_chamber >= 0:
		var conn := _connector_of(queen_chamber)
		entrance_x = tunnels.points_of(conn)[0].x + tuning.tunnel_width / 2


## Runs the steps owed for `real_seconds` of real time at `speed` (1, 2, 5,
## 10...). Gaps over MAX_GAP_SECONDS count as MAX_GAP_SECONDS. Returns how
## many steps ran.
func advance(real_seconds: float, speed: int) -> int:
	_owed += minf(maxf(real_seconds, 0.0), MAX_GAP_SECONDS) * speed / STEP_SECONDS
	# The small allowance stops 3 x (1/30 s) adding up to 0.99999 of a step.
	var n := floori(_owed + 1e-6)
	_owed -= n
	for i in n:
		step()
	return n


## One step: 0.1 s of farm time.
func step() -> void:
	for a in ants:
		_update(a)
	steps += 1


## Open space the colony aims for: open_base + open_per_ant per adult,
## capped at open_max_share of the soil.
func open_target() -> int:
	var cap := int(soil.width * soil.height * tuning.open_max_share)
	return mini(tuning.open_base + tuning.open_per_ant * ants.size(), cap)


## How many workers may dig at once.
func max_diggers() -> int:
	return maxi(1, floori(_worker_count() * tuning.digger_share))


# --- ants ------------------------------------------------------------------

func _add_ant(kind: StringName, p: Vector2, speed: float) -> Ant:
	var a := Ant.new(kind, p, speed)
	ants.append(a)
	return a


func _update(a: Ant) -> void:
	if a.wait > 0.0:
		a.wait -= STEP_SECONDS
		return
	if a.is_walking():
		if a.move(a.speed * STEP_SECONDS):
			_arrived(a)
		return
	_next(a)


## Reached the end of a route.
func _arrived(a: Ant) -> void:
	match a.stage:
		&"to_face":
			a.stage = &"biting"
			a.wait = tuning.dig_seconds
		&"to_drop":
			a.stage = &"dropping"
			a.wait = tuning.pellet_seconds
		_:
			_rest(a)


## Done walking and waiting: decide what comes next.
func _next(a: Ant) -> void:
	if a.job == &"dig":
		match a.stage:
			&"biting":
				_bite(a)
				return
			&"dropping":
				_drop(a)
				return
			&"to_drop":  # there was no way up last time; try again
				_go_drop(a)
				return
		_go_to_face(a)
		return
	if a.kind == &"queen":
		_queen_next(a)
		return
	if _worker_dig_slots() > 0:
		var id := _find_section()
		if id >= 0:
			_start_digging(a, id)
			return
	_wander(a, _random_spot())


func _rest(a: Ant) -> void:
	a.wait = rng.randf_range(tuning.rest_min_seconds, tuning.rest_max_seconds)


func _wander(a: Ant, to: Vector2) -> void:
	var path := tunnels.route(a.pos, to)
	if path.size() > 1:
		a.walk(path)
	else:
		_rest(a)


## The queen stays on the surface until her chamber is dug, then moves in.
func _queen_next(a: Ant) -> void:
	if queen_chamber >= 0 and tunnels.remaining(queen_chamber) == 0:
		var cells := tunnels.cells_of(queen_chamber)
		var c: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
		_wander(a, Vector2(c) + Vector2(0.5, 0.5))
	else:
		_wander(a, _surface_spot())


## A random walkable spot: a dug cell of some section, or the surface row.
func _random_spot() -> Vector2:
	var ids := tunnels.section_ids()
	if not ids.is_empty() and rng.randf() < 0.5:
		for attempt in 4:
			var id: int = ids[rng.randi_range(0, ids.size() - 1)]
			var cells := tunnels.cells_of(id)
			var c: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
			if soil.is_open(c):
				return Vector2(c) + Vector2(0.5, 0.5)
	return _surface_spot()


func _surface_spot() -> Vector2:
	return Vector2(rng.randi_range(1, soil.width - 2) + 0.5, -0.5)


func _worker_count() -> int:
	var n := 0
	for a in ants:
		if a.kind == &"worker":
			n += 1
	return n


# --- digging ---------------------------------------------------------------

func _worker_dig_slots() -> int:
	return max_diggers() - _digger_of.size()


func _start_digging(a: Ant, id: int) -> void:
	a.job = &"dig"
	a.section = id
	_digger_of[id] = a
	_go_to_face(a)


func _stop_digging(a: Ant) -> void:
	_digger_of.erase(a.section)
	a.job = &"idle"
	a.stage = &""
	a.section = -1
	_rest(a)


## Walk to a spot beside the section's next bite, or give the section up.
func _go_to_face(a: Ant) -> void:
	var id := a.section
	if not _may_dig(id):
		_stop_digging(a)
		return
	var bite := tunnels.next_cells(id)
	if bite.is_empty():
		_stop_digging(a)
		return
	for spot in _standing_spots(bite):
		var path := tunnels.route(a.pos, spot)
		if not path.is_empty():
			a.bite = bite
			a.stage = &"to_face"
			a.walk(path)
			if path.size() <= 1:
				_arrived(a)
			return
	_stop_digging(a)


func _bite(a: Ant) -> void:
	a.carrying += soil.dig(a.bite)
	a.bite = []
	if tunnels.remaining(a.section) == 0:
		_section_done(a.section)
	if a.carrying > 0:
		_go_drop(a)
	else:
		_go_to_face(a)


func _go_drop(a: Ant) -> void:
	a.stage = &"to_drop"
	var side := 1 if rng.randf() < 0.5 else -1
	var half := tuning.tunnel_width / 2
	var x := _nearest_entrance(a.pos.x) + side * (half + rng.randi_range(tuning.drop_min_cells, tuning.drop_max_cells))
	x = clampi(x, 1, soil.width - 2)
	var path := tunnels.route(a.pos, Vector2(x + 0.5, -0.5))
	if path.is_empty():
		_rest(a)  # stays "to_drop" and tries again after a rest
		return
	a.walk(path)
	if path.size() <= 1:
		_arrived(a)


## Centre column of the open entrance nearest to x (the first one if none).
func _nearest_entrance(x: float) -> int:
	var best := entrance_x
	for e in tunnels.entrance_xs():
		if soil.is_open(Vector2i(e, 0)) and absf(e - x) < absf(best - x):
			best = e
	return best


func _drop(a: Ant) -> void:
	loose_cells += a.carrying
	a.carrying = 0
	var x := floori(a.pos.x)
	while loose_cells >= 4:
		soil.add_pellet(x)
		loose_cells -= 4
	_go_to_face(a)


## Open cells (or the surface) beside the bite, to stand on while biting.
func _standing_spots(bite: Array[Vector2i]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for c in bite:
		for d in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
			var n: Vector2i = c + d
			var ok := soil.is_open(n) or (n.y == -1 and n.x >= 1 and n.x <= soil.width - 2)
			var v := Vector2(n) + Vector2(0.5, 0.5)
			if ok and not out.has(v):
				out.append(v)
	return out


## True if `id` may get another bite now. Start chambers always may; other
## sections only while open space is under the target.
func _may_dig(id: int) -> bool:
	if tunnels.remaining(id) == 0:
		return false
	return _start.has(id) or soil.open_count() < open_target()


## The first section an idle worker can start on, planning more if needed.
func _find_section() -> int:
	for id in _work:
		if not _digger_of.has(id) and _may_dig(id) and not tunnels.next_cells(id).is_empty():
			return id
	if not _queen_done() or steps < _plan_wait:
		return -1
	var id := _plan_pending()
	if id >= 0:
		return id
	if soil.open_count() >= open_target():
		return -1
	# Keep at most one unfinished tunnel per digger, so plans don't pile up
	# while branches wait for their parents to be dug.
	if _work.size() - _start_left() >= max_diggers():
		return -1
	id = tunnels.plan_tunnel(rng)
	if id < 0:
		_plan_wait = steps + PLAN_RETRY_STEPS
		return -1
	_work.append(id)
	return id if not tunnels.next_cells(id).is_empty() else -1


func _section_done(id: int) -> void:
	_work.erase(id)
	if id == queen_chamber:
		_pending = [&"food", &"brood"]


func _queen_done() -> bool:
	return queen_chamber >= 0 and tunnels.remaining(queen_chamber) == 0


## Plans the start chambers still waiting for room. Returns the connector of
## one that's ready to dig, or -1. Failures wait PLAN_RETRY_STEPS.
func _plan_pending() -> int:
	var ready := -1
	for kind in _pending.duplicate():
		var id := _plan_start_chamber(kind, tuning.max_connector_points)
		if id < 0:
			_plan_wait = steps + PLAN_RETRY_STEPS
			continue
		_pending.erase(kind)
		var conn := _connector_of(id)
		if ready < 0 and not tunnels.next_cells(conn).is_empty():
			ready = conn
	return ready


## Start-chamber sections still queued for digging.
func _start_left() -> int:
	var n := 0
	for id in _work:
		if _start.has(id):
			n += 1
	return n


## Plans a start chamber and queues it and its connector. Returns its id or -1.
func _plan_start_chamber(kind: StringName, max_connector: int = 0) -> int:
	var id := tunnels.plan_chamber(kind, rng, max_connector)
	if id < 0:
		return -1
	var conn := _connector_of(id)
	for s in [conn, id]:
		_start.append(s)
		_work.append(s)
	return id


## The tunnel a chamber branches from.
func _connector_of(chamber: int) -> int:
	for l in tunnels.links():
		if l.b == chamber and l.kind == &"branch":
			return l.a
	return -1
