class_name Farm
extends RefCounted
## Owns the soil, the tunnel plan and the ants, and runs the simulation in
## fixed steps of 0.1 s of farm time (design §5.8). No drawing, no clock: the
## caller passes real time to advance(). All randomness comes from one
## generator seeded at the start, so a farm can be repeated exactly.

const STEP_SECONDS := 0.1
## A longer gap than this (sleep, a stall) is not caught up (design §7).
const MAX_GAP_SECONDS := 1.0

var tuning: TuningValues
var soil: Soil
var tunnels: Tunnels
var rng := RandomNumberGenerator.new()
var ants: Array[Ant] = []
var steps := 0  # steps run so far

var _owed := 0.0  # part of a step carried over between advance() calls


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
	_pick_next(a)


func _arrived(a: Ant) -> void:
	# Idle ants rest a while wherever they end up.
	a.wait = rng.randf_range(tuning.rest_min_seconds, tuning.rest_max_seconds)


## Idle: walk to a random spot. Rest a moment if there's no way there.
func _pick_next(a: Ant) -> void:
	var path := tunnels.route(a.pos, _random_spot())
	if path.size() > 1:
		a.walk(path)
	else:
		a.wait = rng.randf_range(tuning.rest_min_seconds, tuning.rest_max_seconds)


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
	return Vector2(rng.randi_range(1, soil.width - 2) + 0.5, -0.5)
