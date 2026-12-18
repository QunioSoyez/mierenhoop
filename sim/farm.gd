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
## section. The ants' side (walking, biting, dropping, refilling) is in
## JobDig and JobRefill, run by Jobs. A digger walks to the dig face, bites out up to 4 cells, carries
## them up and drops them beside the nearest open entrance. Every 4 dropped
## cells make one pellet on the mound, so
## pellets x 4 + loose_cells + carried = open cells.
##
## Refilling (design §5.1 "Never finished"): once open space reaches
## refill_at_share of the target, a refill is due every refill_minutes
## (+-jitter), counted from the end of the last one. The least-used dead-end
## side tunnel is filled by one refiller (counted as a digger): take a pellet
## from the mound by the nearest entrance, pack it into the tunnel from the tip
## back, repeat. The space it frees lets diggers dig a new tunnel. Routes' use
## of each section fades with a half-life of use_half_life_minutes.

const STEP_SECONDS := 0.1
## A longer gap than this (sleep, a stall) is not caught up (design §7).
const MAX_GAP_SECONDS := 1.0
## If no new tunnel fits, don't try planning again for this many steps.
const PLAN_RETRY_STEPS := 600
const MINUTE_STEPS := 600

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
## The side tunnel being refilled, or -1.
var refill_section := -1
## Surface column the refiller fetches pellets from.
var refill_x := -1
## Picks and runs every ant's job (dig, refill, and from Phase 2 the rest).
var jobs: Jobs

var _owed := 0.0  # part of a step carried over between advance() calls
var _work: Array[int] = []  # sections still to dig, oldest first
var _start: Array[int] = []  # start-chamber sections (and their connectors)
var _pending: Array[StringName] = []  # start chambers still to plan
var _plan_wait := 0  # step before which plan_tunnel isn't tried again
var _refill_due := -1  # step a refill is due, or -1 until open space is near target
## A refill given up for lack of pellets: the next refill finishes it first.
var _half_filled := -1


func _init(seed_value: int = 1, t: TuningValues = null) -> void:
	tuning = t if t != null else TuningValues.new()
	rng.seed = seed_value
	soil = Soil.new(tuning.soil_width, tuning.soil_height, tuning.max_mound)
	tunnels = Tunnels.new(soil, tuning.tunnel_width,
			Vector2i(tuning.chamber_width, tuning.chamber_height),
			tuning.tunnel_gap, tuning.join_chance)
	tunnels.wall_cost = tuning.wall_cost
	jobs = Jobs.new(self)
	jobs.add_kind(JobRefill.new())
	jobs.add_kind(JobDig.new())
	_add_ant(&"queen", Vector2(soil.width / 2.0, -0.5), tuning.queen_speed)
	for i in tuning.start_workers:
		add_worker()
	queen_chamber = _plan_start_chamber(&"queen")
	if queen_chamber < 0:
		push_warning("Farm: no room for the queen chamber")
	if queen_chamber >= 0:
		var conn := _connector_of(queen_chamber)
		entrance_x = tunnels.points_of(conn)[0].x + tuning.tunnel_width / 2


## Runs the steps owed for `real_seconds` of real time at `speed` (1, 2, 5,
## 10...). Gaps over MAX_GAP_SECONDS count as MAX_GAP_SECONDS. At most
## `max_steps` run (-1 = no limit); whole steps over the limit are dropped, not
## owed, so a slow PC runs the farm slower instead of falling behind. Returns
## how many steps ran.
func advance(real_seconds: float, speed: int, max_steps: int = -1) -> int:
	_owed += minf(maxf(real_seconds, 0.0), MAX_GAP_SECONDS) * speed / STEP_SECONDS
	# The small allowance stops 3 x (1/30 s) adding up to 0.99999 of a step.
	var n := floori(_owed + 1e-6)
	_owed -= n
	if max_steps >= 0 and n > max_steps:
		n = max_steps
	for i in n:
		step()
	return n


## One step: 0.1 s of farm time.
func step() -> void:
	for a in ants:
		a.prev_pos = a.pos
	for a in ants:
		jobs.update(a)
	steps += 1
	if steps % MINUTE_STEPS == 0:
		tunnels.decay_use(pow(0.5, 1.0 / tuning.use_half_life_minutes))
	_refill_clock()


## Open space the colony aims for: open_base + open_per_ant per adult,
## capped at open_max_share of the soil.
func open_target() -> int:
	var cap := int(soil.width * soil.height * tuning.open_max_share)
	return mini(tuning.open_base + tuning.open_per_ant * ants.size(), cap)


## How far (0 to 1) real time has gone into the next step. The view blends
## each ant from prev_pos to pos by this much.
func step_fraction() -> float:
	return _owed


## Adds a worker at a random spot on the surface (debug panel).
func add_worker() -> Ant:
	var x := rng.randi_range(1, soil.width - 2) + 0.5
	return _add_ant(&"worker", Vector2(x, -0.5), tuning.worker_speed)


## Step the next refill is due, or -1 before open space first nears the target.
func refill_due() -> int:
	return _refill_due


## How many workers may dig at once.
func max_diggers() -> int:
	return maxi(1, floori(_worker_count() * tuning.digger_share))


# --- ants ------------------------------------------------------------------

func _add_ant(kind: StringName, p: Vector2, speed: float) -> Ant:
	var a := Ant.new(kind, p, speed)
	ants.append(a)
	return a


## Stand still for a random rest time.
func rest(a: Ant) -> void:
	a.wait = rng.randf_range(tuning.rest_min_seconds, tuning.rest_max_seconds)


## Walk to `to`, or rest if there's no way there.
func wander(a: Ant, to: Vector2) -> void:
	var path := tunnels.route(a.pos, to)
	if path.size() > 1:
		a.walk(path)
	else:
		rest(a)


## The queen stays on the surface until her chamber is dug, then moves in.
func queen_next(a: Ant) -> void:
	if queen_chamber >= 0 and tunnels.remaining(queen_chamber) == 0:
		var cells := tunnels.cells_of(queen_chamber)
		var c: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
		wander(a, Vector2(c) + Vector2(0.5, 0.5))
	else:
		wander(a, surface_spot())


## A random walkable spot: a dug cell of some active section, or the surface
## row. Never a cell of the tunnel being refilled: sections overlap, so the
## same cell can also be listed by its parent or a retired branch.
func random_spot() -> Vector2:
	var ids := tunnels.section_ids()
	if not ids.is_empty() and rng.randf() < 0.5:
		for attempt in 4:
			var id: int = ids[rng.randi_range(0, ids.size() - 1)]
			if tunnels.is_retired(id):
				continue
			var cells := tunnels.cells_of(id)
			var c: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
			if refill_section >= 0 and tunnels.cells_of(refill_section).has(c):
				continue
			if soil.is_open(c):
				return Vector2(c) + Vector2(0.5, 0.5)
	return surface_spot()


func surface_spot() -> Vector2:
	return Vector2(rng.randi_range(1, soil.width - 2) + 0.5, -0.5)


func _worker_count() -> int:
	var n := 0
	for a in ants:
		if a.kind == &"worker":
			n += 1
	return n


# --- digging ---------------------------------------------------------------

## Centre column of the open entrance nearest to x (the first one if none).
func nearest_entrance(x: float) -> int:
	var best := entrance_x
	for e in tunnels.entrance_xs():
		if soil.is_open(Vector2i(e, 0)) and absf(e - x) < absf(best - x):
			best = e
	return best


## Open cells (or the surface) beside the bite, to stand on while biting.
func standing_spots(bite: Array[Vector2i]) -> Array[Vector2]:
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
func may_dig(id: int) -> bool:
	if tunnels.remaining(id) == 0:
		return false
	return _start.has(id) or soil.open_count() < open_target()


## The first section a free worker can start digging, planning more if
## needed. `busy` holds the sections that already have a digger. -1 if none.
func next_dig_section(busy: Dictionary) -> int:
	for id in _work:
		if not busy.has(id) and may_dig(id) and not tunnels.next_cells(id).is_empty():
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
	var exclude: Array[int] = []
	for s in [refill_section, _half_filled]:
		if s >= 0:
			exclude.append(s)
	id = tunnels.plan_tunnel(rng, exclude)
	if id < 0:
		_plan_wait = steps + PLAN_RETRY_STEPS
		return -1
	_work.append(id)
	return id if not tunnels.next_cells(id).is_empty() else -1


## A section is fully dug.
func section_done(id: int) -> void:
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


# --- refilling -------------------------------------------------------------

## Starts the refill clock once open space is near the target, and picks a
## tunnel to refill when one is due.
func _refill_clock() -> void:
	if refill_section >= 0:
		return
	var near := soil.open_count() >= tuning.refill_at_share * open_target()
	if _refill_due < 0:
		if near:
			_refill_due = steps + _refill_interval()
		return
	if steps < _refill_due or not near:
		return
	var id := _pick_refill()
	if id < 0:
		_refill_due = steps + MINUTE_STEPS  # nothing fits; look again in a minute
		return
	refill_section = id
	var first: Vector2i = tunnels.points_of(id)[0]
	refill_x = nearest_entrance(first.x + tuning.tunnel_width / 2)


func _refill_interval() -> int:
	var j := tuning.refill_jitter
	return roundi(tuning.refill_minutes * rng.randf_range(1.0 - j, 1.0 + j) * MINUTE_STEPS)


## The half-filled tunnel if it's free, else the least-used fillable one that
## has no unfinished tunnel hanging off it. -1 if none.
func _pick_refill() -> int:
	var occupied := _occupied()
	if _half_filled >= 0:
		var cells := tunnels.cells_of(_half_filled)
		for c in occupied:
			if cells.has(c):
				return -1
		var id := _half_filled
		_half_filled = -1
		return id
	var skip: Array[int] = []
	for l in tunnels.links():
		if _work.has(l.b):
			skip.append(l.a)  # its branch (or a tunnel joining in) isn't dug yet
		if l.kind == &"join" and _work.has(l.a):
			skip.append(l.b)
	return tunnels.least_used_fillable(occupied, skip)


## The refiller is off the job: restart the refill clock. `gave_up` = the
## mounds ran out, so the next refill finishes `section` first.
func refill_ended(section: int, gave_up: bool) -> void:
	if gave_up:
		_half_filled = section
	refill_section = -1
	_refill_due = steps + _refill_interval()


## Every ant's cell and walking destination.
func _occupied() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for a in ants:
		out.append(Vector2i(floori(a.pos.x), floori(a.pos.y)))
		if a.is_walking():
			var end := a.path[a.path.size() - 1]
			out.append(Vector2i(floori(end.x), floori(end.y)))
	return out
