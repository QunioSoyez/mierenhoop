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
## tunnel waits and is finished before new ones are planned. A tunnel has one
## digger (lead_diggers if it leads to a chamber), a chamber up to
## chamber_diggers (each with its own bite). The ants' side (walking, biting, dropping, refilling) is in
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
##
## Young (design §5.3): once the queen is in her dug chamber and a brood
## chamber is dug, she lays a clutch at most every clutch_minutes while there's
## a free crumb somewhere and room under max_colony (fewer eggs near the
## limit). Nurses (JobMoveYoung, JobFeedLarva) carry the young to the brood
## chamber with the fewest and feed each larva one crumb. An egg hatches after
## egg_minutes; a fed larva grows up larva_minutes later, where it lies (one
## that's carried or about to be picked up waits). It becomes a worker, or a
## drone by chance once there are enough workers. A second brood chamber is
## planned once the first holds second_brood_at young.
##
## Aging (design §5.3, §5.6): every worker and drone has its own lifespan
## (worker_hours or drone_hours, +-life_jitter) and ages with farm time as an
## adult. Start workers have mixed ages. At its limit an ant dies (die()),
## leaving a body where it was; whatever it carried is put down (young, scraps,
## bodies), dropped on the mound (soil) or counted as eaten (a crumb). The
## queen never dies, and the colony never drops below keep_workers workers: one
## at its limit waits, not aging, until there are more. Lifespans come from
## their own generator (_life_rng, seeded from the farm's seed), so adding
## aging didn't change how farms dig, feed and breed. Workers carry bodies and
## scraps to the waste corner (JobCarryWaste); clean() removes them all.
##
## Trouble (design §5.6): dirty at dirty_at bodies (body_count()), hungry after
## hungry_hours with no food anywhere (every crumb fed has been eaten, so none
## is on a pile, in a store or carried). Either one, or both (never added up):
## every ant walks at trouble_speed (walk_factor()), workers and drones age
## trouble_aging times as fast, the queen doesn't lay (her clutch clock keeps
## running, so a due clutch comes as soon as trouble ends). Clean ends dirty
## and Feed ends hungry at once; the hungry clock starts over each time the
## food runs out. The effects are fixed at the start of each step.
##
## Drones (design §5.3): they eat like workers and otherwise rest on the
## surface (never in the waste corner) and fly short loops in the sky
## (JobFly). Their rests, spots and flights use their own generator
## (drone_rng), so how drones fly doesn't shift the main random sequence; a
## farm that never has a drone runs exactly as before. One that dies in the
## air falls straight down to the surface.
##
## Greeting (design §5.4): two walking ants (workers or drones on the ground,
## never the queen) meeting head-on within greet_distance roll greet_chance
## once per meeting. On a hit both stand still for greet_seconds (at most
## GREET_MAX_SECONDS) with their jobs paused (Ant.act). A pair meets at most
## once per greet_repeat_seconds, and an ant that greeted doesn't greet anyone
## for greet_ant_seconds after. The rolls use their own generator (greet_rng).
## A greeting pauses both ants, so a drone walking the surface can change what
## the workers it meets do: with greeting on, drone_rng isn't fully separate.
##
## Cleaning (design §5.4): an idle ant (worker, drone or the queen) starting a
## rest cleans with clean_chance, for clean_min_seconds to clean_max_seconds,
## cut to fit inside the rest. It's look only: it uses its own generator
## (clean_rng) and changes nothing else, so a farm runs the same without it.

const STEP_SECONDS := 0.1
## A longer gap than this (sleep, a stall) is not caught up (design §7).
const MAX_GAP_SECONDS := 1.0
## Piles are put at least this many columns apart (when there's room).
const PILE_GAP := 12
## If no new tunnel fits, don't try planning again for this many steps.
const PLAN_RETRY_STEPS := 600
## An extra chamber (food 2-3, brood 2) that doesn't fit is tried again every
## EXTRA_RETRY_STEPS (10 min). After EXTRA_LOOSE_AFTER failures it may also
## branch from tunnels with 2 undug tunnels on the way, after twice that from
## any tunnel (_plan_extra). Past that the wait doubles each time, up to
## EXTRA_RETRY_MAX x 10 min (2 hours), and starts over when a refill frees
## room. One try runs up to 4 grid searches of up to about 0.3 s each, too
## slow to repeat often once a farm really has no room.
const EXTRA_RETRY_STEPS := 6000
const EXTRA_LOOSE_AFTER := 3
const EXTRA_RETRY_MAX := 12
const MINUTE_STEPS := 600
## A greeting never blocks a job for longer than this, whatever greet_seconds says.
const GREET_MAX_SECONDS := 2.0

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
## Picks and runs every ant's job.
var jobs: Jobs
## Food piles and stores, scraps, the waste corner (and later young, bodies).
var colony := Colony.new()
var queen: Ant = null
## Chamber section ids by kind (&"queen", &"food", &"brood"), oldest first.
var chambers := {&"queen": [] as Array[int], &"food": [] as Array[int], &"brood": [] as Array[int]}

var _owed := 0.0  # part of a step carried over between advance() calls
var _work: Array[int] = []  # sections still to dig, oldest first
var _start: Array[int] = []  # start-chamber sections (and their connectors)
var _pending: Array[StringName] = []  # start chambers still to plan
var _plan_wait := 0  # step before which plan_tunnel isn't tried again
var _extra_wait := 0  # step before which an extra chamber isn't tried again
var _extra_fails := 0  # extra-chamber plans failed in a row
var _refill_due := -1  # step a refill is due, or -1 until open space is near target
## A refill given up for lack of pellets: the next refill finishes it first.
var _half_filled := -1
## Sections on the dig list that are start chambers or lead to one (set),
## refreshed by next_dig_section.
var _leads := {}
## Step the queen may lay her next clutch.
var _next_clutch := 0
## A refill is due but nothing can be filled: diggers may finish tunnels
## they've started, even past the target, until a refill can be picked.
var _unstick := false
## Lifespans and start ages only (see the top), so they don't shift the
## farm's main random sequence.
var _life_rng := RandomNumberGenerator.new()
## A drone's rests, surface spots and flights (see the top).
var drone_rng := RandomNumberGenerator.new()
## Step the food last ran out (no crumb anywhere), or -1 while there's food.
var _no_food_since := -1
## Trouble at the start of this step (in_trouble()), so every ant in the step
## gets the same effect and body_count() isn't counted once per ant.
var _trouble_now := false
## Greeting rolls (see the top).
var greet_rng := RandomNumberGenerator.new()
## Cleaning rolls (see the top). Look only.
var clean_rng := RandomNumberGenerator.new()
## Pairs [Ant, Ant] that started greeting this step (tests, debug).
var greeted_now := []
## [id, id] (sorted instance ids) -> step the pair may meet again.
var _met := {}


## `start` = false makes an empty shell for from_dict() to fill.
func _init(seed_value: int = 1, t: TuningValues = null, start: bool = true) -> void:
	tuning = t if t != null else TuningValues.new()
	rng.seed = seed_value
	_life_rng.seed = hash([seed_value, "life"])
	drone_rng.seed = hash([seed_value, "drones"])
	greet_rng.seed = hash([seed_value, "greet"])
	clean_rng.seed = hash([seed_value, "clean"])
	if not start:
		return
	soil = Soil.new(tuning.soil_width, tuning.soil_height, tuning.max_mound)
	_make_tunnels()
	_add_jobs()
	queen = _add_ant(&"queen", Vector2(soil.width / 2.0, -0.5), tuning.queen_speed)
	queen.next_meal = queen_meal_steps()
	for i in tuning.start_workers:
		var w := add_worker()
		w.age = _life_rng.randf_range(0.0, tuning.start_age_max * w.lifespan)
	for i in tuning.start_piles:
		feed()
	queen_chamber = _plan_start_chamber(&"queen")
	if queen_chamber < 0:
		push_warning("Farm: no room for the queen chamber")
	if queen_chamber >= 0:
		var conn := _connector_of(queen_chamber)
		entrance_x = tunnels.points_of(conn)[0].x + tuning.tunnel_width / 2


func _make_tunnels() -> void:
	tunnels = Tunnels.new(soil, tuning.tunnel_width,
			Vector2i(tuning.chamber_width, tuning.chamber_height),
			tuning.tunnel_gap, tuning.join_chance, tuning.wall_cost)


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
	_trouble_clock()
	for a in ants:
		a.prev_pos = a.pos
	for a in ants:
		jobs.update(a)
	_greet_check()
	steps += 1
	_age_ants()
	_grow_young()
	_lay_clock()
	if steps % MINUTE_STEPS == 0:
		tunnels.decay_use(pow(0.5, 1.0 / tuning.use_half_life_minutes))
		_check_food_chambers()
		_check_brood_chambers()
		for key in _met.keys():
			if _met[key] <= steps:
				_met.erase(key)
	_refill_clock()


## Open space the colony aims for: open_base + open_per_ant per adult, plus
## the cells of any food or brood chamber beyond the first of each (room the
## colony needs, so it doesn't push the farm over target), capped at
## open_max_share of the soil.
func open_target() -> int:
	var cap := int(soil.width * soil.height * tuning.open_max_share)
	var extra := 0
	for kind in [&"food", &"brood"]:
		var ids: Array[int] = chambers[kind]
		for i in range(1, ids.size()):
			extra += tunnels.cells_of(ids[i]).size()
	return mini(tuning.open_base + tuning.open_per_ant * ants.size() + extra, cap)


## How far (0 to 1) real time has gone into the next step. The view blends
## each ant from prev_pos to pos by this much.
func step_fraction() -> float:
	return _owed


## Adds a worker at a random spot on the surface (debug panel). Its first
## meal is due at a random time within one meal interval, so ants don't all
## eat together.
func add_worker() -> Ant:
	var x := rng.randi_range(1, soil.width - 2) + 0.5
	var a := _add_ant(&"worker", Vector2(x, -0.5), tuning.worker_speed)
	a.next_meal = steps + rng.randi_range(0, meal_steps() - 1)
	return a


## Adds a drone at a random spot on the surface (tests, debug panel), first
## meal a full interval away.
func add_drone() -> Ant:
	var x := rng.randi_range(1, soil.width - 2) + 0.5
	var a := _add_ant(&"drone", Vector2(x, -0.5), tuning.worker_speed)
	a.next_meal = steps + meal_steps()
	return a


## Feed (design §5.5): a pile of pile_crumbs at a random spot on the surface,
## away from the waste corner and other piles. Returns false (and does
## nothing) when there are already max_piles.
func feed() -> bool:
	if colony.piles.size() >= tuning.max_piles:
		return false
	var x := 0
	for attempt in 20:
		x = rng.randi_range(2, waste_from() - 3)
		var clear := true
		for p in colony.piles:
			if absi(p.x - x) < PILE_GAP:
				clear = false
		if clear:
			break
	colony.add_pile(x, tuning.pile_crumbs)
	_no_food_since = -1  # ends hungry at once
	return true


## True when the Feed button should light up.
func needs_feed() -> bool:
	return colony.food() < tuning.feed_below


## First surface column of the waste corner (it runs to the right edge).
func waste_from() -> int:
	return soil.width - 1 - tuning.waste_columns


func meal_steps() -> int:
	return roundi(tuning.meal_hours * 3600.0 / STEP_SECONDS)


func queen_meal_steps() -> int:
	return roundi(tuning.queen_meal_minutes * 60.0 / STEP_SECONDS)


## Step the next refill is due, or -1 before open space first nears the target.
func refill_due() -> int:
	return _refill_due


## How many workers may carry food at once.
func max_food_carriers() -> int:
	return maxi(1, floori(worker_count() * tuning.food_share))


## How many workers may nurse (move young, feed larvae) at once.
func max_nurses() -> int:
	return maxi(1, floori(worker_count() * tuning.nurse_share))


func _max_waste_carriers() -> int:
	return tuning.waste_carriers


func _one() -> int:
	return 1


func _no_limit() -> int:
	return 1 << 30


## How many workers may dig at once.
func max_diggers() -> int:
	return maxi(tuning.min_diggers, floori(worker_count() * tuning.digger_share))


# --- ants ------------------------------------------------------------------

func _add_jobs() -> void:
	jobs = Jobs.new(self)
	jobs.pool_limits[&"self"] = _no_limit
	jobs.pool_limits[&"queen"] = _one
	jobs.pool_limits[&"food"] = max_food_carriers
	jobs.pool_limits[&"waste"] = _max_waste_carriers
	jobs.pool_limits[&"nurse"] = max_nurses
	jobs.add_kind(JobEat.new())
	jobs.add_kind(JobFeedQueen.new())
	for nurse: JobKind in [JobFeedLarva.new(), JobMoveYoung.new()]:
		nurse.skip_chance = tuning.skip_chance
		jobs.add_kind(nurse)
	var carry := JobCarryFood.new()
	carry.skip_chance = tuning.skip_chance
	jobs.add_kind(carry)
	var waste := JobCarryWaste.new()
	waste.skip_chance = tuning.skip_chance
	jobs.add_kind(waste)
	jobs.add_kind(JobRefill.new())
	jobs.add_kind(JobDig.new())
	jobs.add_kind(JobFly.new())


func _add_ant(kind: StringName, p: Vector2, speed: float) -> Ant:
	var a := Ant.new(kind, p, speed)
	a.lifespan = lifespan(kind)
	ants.append(a)
	return a


## A new lifespan for an ant of `kind`, in seconds of farm time: worker_hours
## or drone_hours, +-life_jitter. 0 for the queen (she never dies).
func lifespan(kind: StringName) -> float:
	var hours := 0.0
	match kind:
		&"worker":
			hours = tuning.worker_hours
		&"drone":
			hours = tuning.drone_hours
		_:
			return 0.0
	var j := tuning.life_jitter
	return hours * 3600.0 * _life_rng.randf_range(1.0 - j, 1.0 + j)


## Stand still for a random rest time (the queen's are longer). An idle ant
## may clean during it.
func rest(a: Ant) -> void:
	if a.kind == &"queen":
		a.wait = rng.randf_range(tuning.queen_rest_min_seconds, tuning.queen_rest_max_seconds)
	else:
		var r := drone_rng if a.kind == &"drone" else rng
		a.wait = r.randf_range(tuning.rest_min_seconds, tuning.rest_max_seconds)
	_maybe_clean(a)


## Starts cleaning (see the top) on an idle ant that has just started a rest.
func _maybe_clean(a: Ant) -> void:
	if a.act == &"cleaning":
		a.act = &""
	if a.act != &"" or a.job != &"idle" or tuning.clean_chance <= 0.0:
		return
	if clean_rng.randf() >= tuning.clean_chance:
		return
	var secs := clean_rng.randf_range(tuning.clean_min_seconds, tuning.clean_max_seconds)
	# Steps the rest lasts: wait counts down by STEP_SECONDS while above 0.
	var n := mini(roundi(secs / STEP_SECONDS), floori(a.wait / STEP_SECONDS - 1e-6))
	if n > 0:
		a.act = &"cleaning"
		a.act_steps = n


## Where an ant with nothing to do walks to before resting: a drone to the
## surface (drone_spot), anyone else anywhere (random_spot).
func idle_spot(a: Ant) -> Vector2:
	return drone_spot() if a.kind == &"drone" else random_spot()


## A random surface spot outside the waste corner, from drone_rng.
func drone_spot() -> Vector2:
	return Vector2(drone_rng.randi_range(1, waste_from() - 1) + 0.5, -0.5)


## Walk to `to`, or rest if there's no way there.
func wander(a: Ant, to: Vector2) -> void:
	var path := tunnels.route(a.pos, to)
	if path.size() > 1:
		a.walk(path)
	else:
		rest(a)


## Starts greetings between walking ants meeting head-on (see the top).
func _greet_check() -> void:
	greeted_now.clear()
	if tuning.greet_chance <= 0.0:
		return
	var walkers: Array[Ant] = []
	for a in ants:
		if a.kind != &"queen" and not a.flying and a.act != &"greeting" \
				and a.is_walking() and steps >= a.greet_after:
			walkers.append(a)
	var reach := tuning.greet_distance * tuning.greet_distance
	var n := roundi(minf(tuning.greet_seconds, GREET_MAX_SECONDS) / STEP_SECONDS)
	for i in walkers.size():
		var a := walkers[i]
		for j in range(i + 1, walkers.size()):
			var b := walkers[j]
			if a.act == &"greeting":
				break
			if b.act == &"greeting" or a.pos.distance_squared_to(b.pos) > reach or not _head_on(a, b):
				continue
			var key := [a.get_instance_id(), b.get_instance_id()]
			key.sort()
			if steps < _met.get(key, 0):
				continue
			_met[key] = steps + roundi(tuning.greet_repeat_seconds / STEP_SECONDS)
			if greet_rng.randf() >= tuning.greet_chance or n <= 0:
				continue
			var after := steps + n + roundi(tuning.greet_ant_seconds / STEP_SECONDS)
			for x: Ant in [a, b]:
				x.act = &"greeting"
				x.act_steps = n
				x.greet_after = after
			greeted_now.append([a, b])


## True if `a` and `b` head roughly opposite ways, each toward the other.
static func _head_on(a: Ant, b: Ant) -> bool:
	var da := _heading(a)
	var db := _heading(b)
	if da == Vector2.ZERO or db == Vector2.ZERO or da.dot(db) > -0.5:
		return false
	var ab := b.pos - a.pos
	return da.dot(ab) > 0.0 and db.dot(-ab) > 0.0


## Direction to the next point on an ant's route (zero if it's on it).
static func _heading(a: Ant) -> Vector2:
	var to := a.path[a.path_i] - a.pos
	return to.normalized() if to.length_squared() > 1e-8 else Vector2.ZERO


## The queen stays on the surface until her chamber is dug, then moves in
## (to a random spot in it). After each rest (queen_rest_min_seconds to
## queen_rest_max_seconds) she only shuffles 1 to queen_shuffle_cells cells:
## within her chamber once she's in it, along the surface before. (She used to
## walk anywhere in her chamber after every 5-30 s rest, which made her look
## like she was spinning; decided Dec 19, 2026.)
func queen_next(a: Ant) -> void:
	var here := Vector2i(floori(a.pos.x), floori(a.pos.y))
	var n := tuning.queen_shuffle_cells
	if _queen_done():
		var home := tunnels.cells_of(queen_chamber)
		if not home.has(here):
			var c: Vector2i = home[rng.randi_range(0, home.size() - 1)]
			wander(a, Vector2(c) + Vector2(0.5, 0.5))
			return
		var near: Array[Vector2i] = []
		for c in home:
			var d := maxi(absi(c.x - here.x), absi(c.y - here.y))
			if d >= 1 and d <= n and soil.is_open(c):
				near.append(c)
		if near.is_empty():
			rest(a)
			return
		wander(a, Vector2(near[rng.randi_range(0, near.size() - 1)]) + Vector2(0.5, 0.5))
	else:
		var xs: Array[int] = []
		for dx in range(-n, n + 1):
			if dx != 0 and here.x + dx >= 1 and here.x + dx <= soil.width - 2:
				xs.append(here.x + dx)
		wander(a, Vector2(xs[rng.randi_range(0, xs.size() - 1)] + 0.5, -0.5))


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


func worker_count() -> int:
	return _count_kind(&"worker")


func drone_count() -> int:
	return _count_kind(&"drone")


func _count_kind(kind: StringName) -> int:
	var n := 0
	for a in ants:
		if a.kind == kind:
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


## True if `id` may get another bite now. Start chambers (and the tunnels
## leading to them) always may; other sections only while open space is under
## the target, or (while a refill is stuck) if they're already started.
func may_dig(id: int) -> bool:
	if tunnels.remaining(id) == 0:
		return false
	return _start.has(id) or _leads.has(id) or soil.open_count() < open_target() \
			or (_unstick and tunnels.is_started(id))


## The first section a free worker can start digging, planning more if
## needed. `busy` maps each section that has diggers to the list of them
## (JobDig.digger_of). A section has room while it has fewer than its limit
## (diggers_for) and a bite nobody has reserved. -1 if none.
func next_dig_section(busy: Dictionary) -> int:
	# A section can be opened by its neighbours' digging; then nobody marks it
	# done, so do it here.
	for id in _work.duplicate():
		if tunnels.remaining(id) == 0 and not busy.has(id):
			section_done(id)
	# Chambers, their connectors and the tunnels leading to them first, then
	# other tunnels, oldest first.
	_leads = _leading_to_chambers()
	for chambers_first in [true, false]:
		for id in _work:
			if _leads.has(id) == chambers_first and may_dig(id) and _dig_room(id, busy):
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
	id = tunnels.plan_tunnel(rng, _no_branch())
	if id < 0:
		_plan_wait = steps + PLAN_RETRY_STEPS
		return -1
	_work.append(id)
	return id if not tunnels.next_cells(id).is_empty() else -1


## Most diggers section `id` may have at once: chamber_diggers for a chamber,
## lead_diggers for a tunnel leading to a chamber still to dig (_leads), else 1.
func diggers_for(id: int) -> int:
	if tunnels.kind_of(id) != &"tunnel":
		return tuning.chamber_diggers
	return tuning.lead_diggers if _leads.has(id) else 1


## The cells reserved by these diggers' bites.
static func bites_of(diggers: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for a: Ant in diggers:
		out.append_array(a.bite)
	return out


## True if one more digger can start on `id`: under its limit, with a bite
## left that the others haven't reserved.
func _dig_room(id: int, busy: Dictionary) -> bool:
	var diggers: Array = busy.get(id, [])
	if diggers.size() >= diggers_for(id):
		return false
	return not tunnels.next_cells(id, bites_of(diggers)).is_empty()


## A section is fully dug.
func section_done(id: int) -> void:
	_work.erase(id)
	if id == queen_chamber:
		_pending = [&"food", &"brood"]
		_wake_queen()


## Her chamber is dug: a long rest on the surface is cut to a short one, so
## she moves in soon. A clean during it still ends inside the rest.
func _wake_queen() -> void:
	if queen == null or queen.is_walking() or queen.wait <= tuning.rest_max_seconds:
		return
	queen.wait = tuning.rest_max_seconds
	if queen.act == &"cleaning":
		queen.act_steps = mini(queen.act_steps, floori(queen.wait / STEP_SECONDS - 1e-6))


func _queen_done() -> bool:
	return queen_chamber >= 0 and tunnels.remaining(queen_chamber) == 0


## Plans the start chambers still waiting for room. Returns the connector of
## one that's ready to dig, or -1. A start chamber that fails waits
## PLAN_RETRY_STEPS; an extra one waits EXTRA_RETRY_STEPS or longer (without
## holding up tunnel planning).
func _plan_pending() -> int:
	var ready := -1
	for kind in _pending.duplicate():
		var extra: bool = not chambers[kind].is_empty()
		if extra and steps < _extra_wait:
			continue
		var id := _plan_start_chamber(kind, tuning.max_connector_points)
		if id < 0:
			if extra:
				_extra_fails += 1
				var slow := maxi(0, _extra_fails - 2 * EXTRA_LOOSE_AFTER)
				_extra_wait = steps + EXTRA_RETRY_STEPS * mini(1 << mini(slow, 4), EXTRA_RETRY_MAX)
			else:
				_plan_wait = steps + PLAN_RETRY_STEPS
			continue
		if extra:
			_extra_fails = 0
		_pending.erase(kind)
		var conn := _connector_of(id)
		if ready < 0 and not tunnels.next_cells(conn).is_empty():
			ready = conn
	return ready


## Start-chamber sections on the dig list, and every undug tunnel they
## branch from (as a set).
func _leading_to_chambers() -> Dictionary:
	var out := {}
	var parent := {}
	for l in tunnels.links():
		if l.kind == &"branch":
			parent[l.b] = l.a
	for id in _work:
		if not _start.has(id):
			continue
		var s: int = id
		while s >= 0 and not out.has(s):
			out[s] = true
			s = parent.get(s, -1)
	return out


## Start-chamber sections still queued for digging.
func _start_left() -> int:
	var n := 0
	for id in _work:
		if _start.has(id):
			n += 1
	return n


## Plans a start chamber and queues it and its connector. Returns its id or -1.
## An extra chamber (food 2-3, brood 2) uses the grid search (_plan_extra).
func _plan_start_chamber(kind: StringName, max_connector: int = 0) -> int:
	var id := -1
	if chambers[kind].is_empty():
		id = tunnels.plan_chamber(kind, rng, max_connector, -1, _no_branch())
	else:
		id = _plan_extra(kind)
	if id < 0:
		return -1
	var conn := _connector_of(id)
	for s in [conn, id]:
		_start.append(s)
		_work.append(s)
	chambers[kind].append(id)
	if kind == &"food":
		colony.add_store(id)
	return id


## Plans an extra chamber with the grid search (Tunnels.plan_chamber_near):
## from a tunnel already dug if one fits, so it can be dug at once; otherwise
## from a tunnel with at most one undug tunnel on its way (those are dug
## first, next_dig_section, with up to lead_diggers each). If neither fits it
## waits and is tried again; only after EXTRA_LOOSE_AFTER failures may it
## hang off 2 undug tunnels, and after twice that off any tunnel, so a farm
## whose dug tunnels have no room left still gets the chamber. Returns its id
## or -1.
func _plan_extra(kind: StringName) -> int:
	var levels := [0, 1]
	if _extra_fails >= EXTRA_LOOSE_AFTER:
		levels.append(2)
	if _extra_fails >= 2 * EXTRA_LOOSE_AFTER:
		levels.append(-1)
	for undug in levels:
		var from := tunnels.chamber_sources(undug, _no_branch())
		var id := tunnels.plan_chamber_near(kind, rng, tuning.max_connector_points, from)
		if id >= 0:
			return id
	return -1


## Sections nothing new may branch from or join into: the tunnel being
## refilled (or half-filled, waiting to be finished).
func _no_branch() -> Array[int]:
	var out: Array[int] = []
	for s in [refill_section, _half_filled]:
		if s >= 0:
			out.append(s)
	return out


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
		# Planned tunnels nobody has started can block every dead end (the
		# refill skips tunnels with an unfinished one hanging off). Drop them;
		# they're planned again when there's room to dig.
		_drop_untouched_plans()
		_unstick = true
		_refill_due = steps + MINUTE_STEPS  # look again in a minute
		return
	_unstick = false
	refill_section = id
	var first: Vector2i = tunnels.points_of(id)[0]
	refill_x = nearest_entrance(first.x + tuning.tunnel_width / 2)


## Retires planned tunnels (not start chambers or their connectors) that
## nobody is digging and that have none of their own cells dug yet. Newest
## first: a section that joins into or branches from another is always newer
## than it, so each plan is decided after everything linked into it. A plan
## that a section still active joins into or branches from stays, or that
## section would be left linked to a filled tunnel.
func _drop_untouched_plans() -> void:
	var busy: Dictionary = (jobs.kind_named(&"dig") as JobDig).digger_of
	var drop: Array[int] = []
	for id in _work:
		if not _start.has(id) and not busy.has(id) and not tunnels.is_started(id):
			drop.append(id)
	drop.sort()
	drop.reverse()
	for id in drop:
		if not _linked_into(id) and tunnels.mark_filled(id):
			_work.erase(id)


## True if a section still active joins into `id` or branches from it.
func _linked_into(id: int) -> bool:
	for l in tunnels.links():
		var into: int = l.b if l.kind == &"join" else l.a
		var from: int = l.a if l.kind == &"join" else l.b
		if into == id and not tunnels.is_retired(from):
			return true
	return false


func _refill_interval() -> int:
	var j := tuning.refill_jitter
	return roundi(tuning.refill_minutes * rng.randf_range(1.0 - j, 1.0 + j) * MINUTE_STEPS)


## The half-filled tunnel if it's free, else the least-used fillable one that
## has no unfinished tunnel hanging off it. -1 if none.
func _pick_refill() -> int:
	var occupied := occupied()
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
	else:
		# The refill freed room: a waiting extra chamber may fit now.
		_extra_fails = 0
		_extra_wait = 0
	refill_section = -1
	_refill_due = steps + _refill_interval()


## Cells a refill must leave alone: every ant's cell and walking
## destination, and every lying body, scrap and young (design §5.1).
func occupied() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for a in ants:
		out.append(Vector2i(floori(a.pos.x), floori(a.pos.y)))
		if a.is_walking():
			var end := a.path[a.path.size() - 1]
			out.append(Vector2i(floori(end.x), floori(end.y)))
	out.append_array(lying_cells())
	return out


## True if the rest of `a`'s route (from where it stands) runs through any of
## `cells`, or a diagonal step on it passes one at a corner.
func route_crosses(a: Ant, cells: Array[Vector2i]) -> bool:
	if not a.is_walking():
		return false
	var p := Vector2i(floori(a.pos.x), floori(a.pos.y))
	if cells.has(p):
		return true
	for i in range(a.path_i, a.path.size()):
		var q := Vector2i(floori(a.path[i].x), floori(a.path[i].y))
		if cells.has(q):
			return true
		if q.x != p.x and q.y != p.y and (cells.has(Vector2i(p.x, q.y)) or cells.has(Vector2i(q.x, p.y))):
			return true
		p = q
	return false


## The refiller just packed `cells` (plan Phase 2 round 8): every walking ant
## whose route crosses them gets a new route to the same place. With no way
## there, an idle ant rests where it is and an ant with a job drops it. Drones
## in the air need no open cells.
func reroute_across(cells: Array[Vector2i]) -> void:
	for a in ants:
		if a.flying or not route_crosses(a, cells):
			continue
		var goal := a.path[a.path.size() - 1]
		var path := tunnels.route(a.pos, goal)
		if not path.is_empty():
			a.walk(path)
			continue
		a.walk(PackedVector2Array())
		if a.job == &"idle":
			rest(a)
		else:
			jobs.drop(a)


## Cells where a body, scrap or young lies (not carried).
func lying_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for list: Array[Colony.Item] in [colony.bodies, colony.scraps]:
		for it in list:
			out.append(Vector2i(floori(it.pos.x), floori(it.pos.y)))
	for y in colony.young:
		if not y.carried:
			out.append(Vector2i(floori(y.pos.x), floori(y.pos.y)))
	return out


# --- food ------------------------------------------------------------------

## Where to get a crumb: the nearest dug food chamber with a free crumb, else
## the nearest pile with one, else null.
func food_source(from: Vector2) -> Variant:
	var best: Variant = null
	var best_d := INF
	for id in colony.stores:
		var st: Colony.Store = colony.stores[id]
		if st.free_crumbs() > 0 and tunnels.remaining(id) == 0:
			var d := from.distance_squared_to(_chamber_middle(id))
			if d < best_d:
				best = st
				best_d = d
	if best != null:
		return best
	for p in colony.piles:
		if p.free_crumbs() > 0:
			var d := from.distance_squared_to(Vector2(p.x + 0.5, -0.5))
			if d < best_d:
				best = p
				best_d = d
	return best


## The dug food chamber with room nearest to `from`, or null.
func store_with_room(from: Vector2) -> Colony.Store:
	var best: Colony.Store = null
	var best_d := INF
	for id in colony.stores:
		var st: Colony.Store = colony.stores[id]
		if st.crumbs + st.incoming < tuning.chamber_crumbs and tunnels.remaining(id) == 0:
			var d := from.distance_squared_to(_chamber_middle(id))
			if d < best_d:
				best = st
				best_d = d
	return best


## Where to stand to take from or put into a pile or store: beside the pile,
## or a random spot in the chamber.
func food_spot(source: Variant) -> Vector2:
	if source is Colony.Pile:
		return Vector2(source.x + 0.5, -0.5)
	var cells := tunnels.cells_of(source.id)
	return Vector2(cells[rng.randi_range(0, cells.size() - 1)]) + Vector2(0.5, 0.5)


## Takes a reserved crumb. A pile that runs out is gone, leaving scraps.
func take_crumb(source: Variant) -> void:
	source.crumbs -= 1
	source.reserved -= 1
	if source is Colony.Pile and source.crumbs == 0:
		colony.piles.erase(source)
		for i in tuning.pile_scraps:
			var x := clampi(source.x + rng.randi_range(-2, 2), 1, waste_from() - 1)
			colony.scraps.append(Colony.Item.new(&"scrap", Vector2(x + 0.5, -0.5)))


## Ant `a` has eaten a crumb (already taken from wherever it was).
func ate(a: Ant) -> void:
	colony.eaten += 1
	a.meals += 1
	a.next_meal = steps + meal_steps()


func _chamber_middle(id: int) -> Vector2:
	var cells := tunnels.cells_of(id)
	var sum := Vector2.ZERO
	for c in cells:
		sum += Vector2(c)
	return sum / cells.size() + Vector2(0.5, 0.5)


## Once a minute: plan another food chamber when every dug one is nearly full.
func _check_food_chambers() -> void:
	var ids: Array[int] = chambers[&"food"]
	if ids.is_empty() or ids.size() >= tuning.max_food_chambers or _pending.has(&"food"):
		return
	for id in ids:
		var st: Colony.Store = colony.stores[id]
		if tunnels.remaining(id) > 0 \
				or st.crumbs + st.incoming < tuning.next_food_chamber_at * tuning.chamber_crumbs:
			return
	_pending.append(&"food")


# --- young -----------------------------------------------------------------

## Queen, workers, drones, eggs and larvae.
func colony_size() -> int:
	return ants.size() + colony.young.size()


## Places left under max_colony.
func room() -> int:
	return maxi(0, tuning.max_colony - colony_size())


## True when the queen stands in her dug chamber.
func queen_home() -> bool:
	if not _queen_done():
		return false
	var c := Vector2i(floori(queen.pos.x), floori(queen.pos.y))
	return tunnels.cells_of(queen_chamber).has(c)


## The queen lays up to `n` eggs now (fewer if there's no room), around where
## she is: on cells of her chamber within a few cells of her when she's home,
## else right where she stands. Returns how many she laid. Tests call this to
## lay on demand; the clock calls it for clutches.
func lay(n: int) -> int:
	n = mini(n, room())
	var spots: Array[Vector2i] = []
	var home := queen_home()
	if home:
		for c in tunnels.cells_of(queen_chamber):
			if (Vector2(c) + Vector2(0.5, 0.5)).distance_to(queen.pos) <= 3.0:
				spots.append(c)
	for i in n:
		var p := queen.pos
		if not spots.is_empty():
			p = Vector2(spots[rng.randi_range(0, spots.size() - 1)]) + Vector2(0.5, 0.5)
		colony.young.append(Colony.Young.new(steps, p, queen_chamber if home else -1))
	colony.laid += n
	return n


## The dug brood chamber with the fewest young (lying there or on their way),
## nearest to `from` on a tie, or -1 if none is dug.
func brood_for(from: Vector2) -> int:
	var best := -1
	var best_n := 0
	var best_d := INF
	for id in chambers[&"brood"]:
		if tunnels.remaining(id) > 0:
			continue
		var n := colony.young_in(id)
		for a in ants:
			if a.job == &"move_young" and a.dest is int and a.dest == id:
				n += 1
		var d := from.distance_squared_to(_chamber_middle(id))
		if best < 0 or n < best_n or (n == best_n and d < best_d):
			best = id
			best_n = n
			best_d = d
	return best


## A random spot in chamber `id`.
func chamber_spot(id: int) -> Vector2:
	var cells := tunnels.cells_of(id)
	return Vector2(cells[rng.randi_range(0, cells.size() - 1)]) + Vector2(0.5, 0.5)


## The chamber of `kind` that cell `c` is in, or -1.
func chamber_at(kind: StringName, c: Vector2i) -> int:
	for id in chambers[kind]:
		if tunnels.remaining(id) == 0 and tunnels.cells_of(id).has(c):
			return id
	return -1


func _brood_dug() -> bool:
	for id in chambers[&"brood"]:
		if tunnels.remaining(id) == 0:
			return true
	return false


func _clutch_steps() -> int:
	return roundi(tuning.clutch_minutes * 60.0 / STEP_SECONDS)


## Lays a clutch when one is due and everything's ready (cheap checks first).
func _lay_clock() -> void:
	if steps < _next_clutch or room() == 0 or colony.free_food() <= 0 or _trouble_now:
		return
	if not _brood_dug() or not queen_home():
		return
	lay(rng.randi_range(tuning.clutch_min, tuning.clutch_max))
	_next_clutch = steps + _clutch_steps()


## Eggs hatch; fed larvae that are due and lying still grow up.
func _grow_young() -> void:
	if colony.young.is_empty():
		return
	var egg_steps := roundi(tuning.egg_minutes * 60.0 / STEP_SECONDS)
	var adult_steps := egg_steps + roundi(tuning.larva_minutes * 60.0 / STEP_SECONDS)
	for y: Colony.Young in colony.young.duplicate():
		var age := steps - y.laid_at
		if y.stage == &"egg" and age >= egg_steps:
			y.stage = &"larva"
		if y.stage == &"larva" and y.fed and age >= adult_steps and not y.carried and not y.taken:
			colony.young.erase(y)
			colony.grown += 1
			_grow_up(y.pos)


## A new adult where its larva lay: a drone by chance once there are enough
## workers and room for another drone, else a worker. Its first meal is a full
## interval away (it was just fed as a larva).
func _grow_up(p: Vector2) -> void:
	var kind := &"worker"
	if worker_count() >= tuning.drone_from_workers and drone_count() < tuning.max_drones:
		if rng.randf() < tuning.drone_chance:
			kind = &"drone"
	var a := _add_ant(kind, p, tuning.worker_speed)
	a.next_meal = steps + meal_steps()


## Once a minute: plan a second brood chamber when the first is busy.
func _check_brood_chambers() -> void:
	var ids: Array[int] = chambers[&"brood"]
	if ids.is_empty() or ids.size() >= tuning.max_brood_chambers or _pending.has(&"brood"):
		return
	if tunnels.remaining(ids[0]) == 0 and colony.young_in(ids[0]) >= tuning.second_brood_at:
		_pending.append(&"brood")


# --- aging and bodies ---------------------------------------------------------

## Every worker and drone ages one step. Drones die at their limit; workers
## too, but never below keep_workers: the rest wait at their limit.
func _age_ants() -> void:
	var due: Array[Ant] = []
	var dt := STEP_SECONDS * (tuning.trouble_aging if _trouble_now else 1.0)
	for a in ants:
		if a.lifespan <= 0.0:
			continue  # the queen
		a.age += dt
		if a.age >= a.lifespan:
			due.append(a)
	if due.is_empty():
		return
	var spare := worker_count() - tuning.keep_workers
	for a in due:
		if a.kind != &"worker":
			die(a)
		elif spare > 0:
			die(a)
			spare -= 1
		else:
			a.age = a.lifespan  # protected: stops aging at its limit


## Ant `a` dies now (the aging clock; tests call it too). It leaves a body
## where it is. Its job is dropped, which puts down anything it carried (young,
## a scrap or body) or counts a crumb as eaten; carried soil goes to the mound.
## The queen never dies. A drone that dies in the air falls straight down.
func die(a: Ant) -> void:
	if a == queen or not ants.has(a):
		return
	jobs.drop(a)
	loose_cells += a.carrying
	a.carrying = 0
	ants.erase(a)
	colony.died += 1
	var at := a.pos
	if at.y < -0.5:  # died in the air: falls straight down to the surface
		at = Vector2(clampi(floori(at.x), 1, soil.width - 2) + 0.5, -0.5)
	colony.bodies.append(Colony.Item.new(&"body", at, a.kind))


## Bodies lying, carried, and in the waste corner.
func body_count() -> int:
	var n := colony.bodies.size()
	for a in ants:
		if a.load == &"body":
			n += 1
	for it in colony.waste:
		if it.kind == &"body":
			n += 1
	return n


## True when the Clean button should light up.
func needs_clean() -> bool:
	return body_count() >= tuning.clean_at


## Clean (design §5.6): every body and scrap goes at once, lying, carried or in
## the waste corner. The soil mounds stay (ants refill tunnels from them).
func clean() -> void:
	for a in ants:
		if a.job == &"carry_waste":
			jobs.drop(a)
	colony.bodies.clear()
	colony.scraps.clear()
	colony.waste.clear()


# --- trouble ---------------------------------------------------------------

## Dirty (design §5.6): dirty_at or more bodies, lying, carried or in the
## waste corner. Only Clean ends it.
func dirty() -> bool:
	return body_count() >= tuning.dirty_at


## Hungry (design §5.6): hungry_hours with no food anywhere. Feed ends it.
func hungry() -> bool:
	if _no_food_since < 0 or colony.fed > colony.eaten:
		return false
	return steps - _no_food_since >= roundi(tuning.hungry_hours * 3600.0 / STEP_SECONDS)


## Step the food last ran out (no crumb anywhere), or -1 while there's food
## (the debug panel shows the time left until hungry).
func no_food_since() -> int:
	return _no_food_since


func in_trouble() -> bool:
	return hungry() or dirty()


## Share of its speed every ant walks at this step.
func walk_factor() -> float:
	return tuning.trouble_speed if _trouble_now else 1.0


## Start of each step: start the hungry clock when the food has run out (every
## crumb fed is eaten), stop it while there's any, and fix this step's trouble.
func _trouble_clock() -> void:
	if colony.fed > colony.eaten:
		_no_food_since = -1
	elif _no_food_since < 0:
		_no_food_since = steps
	_trouble_now = in_trouble()


# --- saving ----------------------------------------------------------------

## The whole farm as plain data, ready for JSON (design §7). Changes nothing.
func to_dict() -> Dictionary:
	var ant_list := []
	for a in ants:
		var d := a.to_dict()
		d.task = colony.thing_to_data(a.task)
		d.dest = colony.thing_to_data(a.dest)
		ant_list.append(d)
	return {
		soil = soil.to_dict(), tunnels = tunnels.to_dict(), colony = colony.to_dict(),
		ants = ant_list, met = _met_to_data(),
		rngs = [rng, _life_rng, drone_rng, greet_rng, clean_rng].map(SaveData.from_rng),
		steps = steps, owed = SaveData.from_float(_owed), loose_cells = loose_cells,
		queen_chamber = queen_chamber, entrance_x = entrance_x, chambers = chambers.duplicate(true),
		refill_section = refill_section, refill_x = refill_x, refill_due = _refill_due,
		half_filled = _half_filled, unstick = _unstick,
		work = _work.duplicate(), start = _start.duplicate(), pending = _pending.duplicate(),
		leads = _leads.keys(), plan_wait = _plan_wait, extra_wait = _extra_wait, extra_fails = _extra_fails,
		next_clutch = _next_clutch, no_food_since = _no_food_since}


## The farm to_dict() saved, also after a trip through JSON, going on with the
## numbers in `t`. Living ants keep their lifespan and sections their shape.
## Null if the soil has another size than `t` asks for. Anything else wrong
## with the data is for the caller to catch first (its checksum).
static func from_dict(d: Dictionary, t: TuningValues) -> Farm:
	if int(d.soil.width) != t.soil_width or int(d.soil.height) != t.soil_height:
		return null
	var f := Farm.new(1, t, false)
	f._load(d)
	return f


func _load(d: Dictionary) -> void:
	var rngs := [rng, _life_rng, drone_rng, greet_rng, clean_rng]
	for i in rngs.size():
		SaveData.set_rng(rngs[i], d.rngs[i])
	soil = Soil.from_dict(d.soil, tuning.max_mound)
	_make_tunnels()
	tunnels.load_dict(d.tunnels)
	colony = Colony.from_dict(d.colony)
	steps = int(d.steps)
	_owed = SaveData.to_float(d.owed)
	loose_cells = int(d.loose_cells)
	queen_chamber = int(d.queen_chamber)
	entrance_x = int(d.entrance_x)
	for kind in chambers:
		chambers[kind] = SaveData.to_ints(d.chambers[kind])
	refill_section = int(d.refill_section)
	refill_x = int(d.refill_x)
	_refill_due = int(d.refill_due)
	_half_filled = int(d.half_filled)
	_unstick = d.unstick
	_work = SaveData.to_ints(d.work)
	_start = SaveData.to_ints(d.start)
	_pending = SaveData.to_names(d.pending)
	for id in d.leads:
		_leads[int(id)] = true
	_plan_wait = int(d.plan_wait)
	_extra_wait = int(d.extra_wait)
	_extra_fails = int(d.extra_fails)
	_next_clutch = int(d.next_clutch)
	_no_food_since = int(d.no_food_since)
	for saved in d.ants:
		var is_queen: bool = saved.kind == "queen"
		var a := Ant.from_dict(saved, tuning.queen_speed if is_queen else tuning.worker_speed)
		a.task = colony.thing_from_data(saved.task)
		a.dest = colony.thing_from_data(saved.dest)
		colony.hold(a)
		ants.append(a)
		if is_queen:
			queen = a
	for m in d.met:
		var key := [ants[int(m[0])].get_instance_id(), ants[int(m[1])].get_instance_id()]
		key.sort()
		_met[key] = int(m[2])
	_add_jobs()
	jobs.resume()


## _met with the ants' places in the list, [place, place, step]: instance ids
## are new on every start. Pairs with a dead ant can't meet again.
func _met_to_data() -> Array:
	var place := {}
	for i in ants.size():
		place[ants[i].get_instance_id()] = i
	var out := []
	for key in _met:
		if place.has(key[0]) and place.has(key[1]):
			var pair := [place[key[0]], place[key[1]]]
			pair.sort()
			out.append([pair[0], pair[1], _met[key]])
	out.sort()
	return out


# --- tests -----------------------------------------------------------------

## Tests only: digs the start chambers (queen, food, brood), their
## connectors and any planned tunnels they hang from at once, heaping the soil
## beside the entrance as pellets, so colony tests don't spend hours digging
## first.
func dig_start_now() -> void:
	for attempt in 30:
		var ids: Array = _start.duplicate()
		for id in _leading_to_chambers():
			if not ids.has(id):
				ids.append(id)
		for id in ids:
			if tunnels.remaining(id) > 0:
				loose_cells += soil.dig(tunnels.cells_of(id))
				while loose_cells >= 4:
					var side := 1 if rng.randf() < 0.5 else -1
					soil.add_pellet(clampi(entrance_x + side * rng.randi_range(4, 14), 1, soil.width - 2))
					loose_cells -= 4
			if _work.has(id):
				section_done(id)
		if _pending.is_empty():
			return
		_plan_pending()
	push_warning("Farm.dig_start_now: start chambers didn't all fit")
