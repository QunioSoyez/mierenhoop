extends RefCounted
## Checks shared by the refill tests in test\ and test\slow\ (plan Task 1.3
## round 3). Not a test file itself: GUT only loads files named test_*.

const MINUTE := 600  # steps


## Runs `f` for `steps` steps. Once a farm minute it checks:
## - soil balance: pellets x 4 + loose + carried = open cells
## - every ant can reach the surface (flood fill, so no route use is added)
## - no digger or refiller stays in one spot over 5 minutes
## - no idle ant is heading into the tunnel being refilled (cells it shares
##   with its parent stay open, so those are fine)
## Every step it checks that no ant stands in a soil cell (in_soil; each ant
## reported once). It logs when refills start and end. At the end it checks that nothing is
## left hanging off a filled tunnel. Returns {problems, starts, ends}, where
## starts are [minute, open, target] and ends are minutes.
static func run(f: Farm, steps: int) -> Dictionary:
	var problems: Array[String] = []
	var starts := []
	var ends := []
	var last_pos := {}  # ant index -> [pos, step it got there]
	var stuck_seen := {}
	var refilling := -1
	var in_soil_seen := {}
	for i in steps:
		f.step()
		for a in f.ants:
			if not in_soil_seen.has(a) and in_soil(f, a):
				in_soil_seen[a] = true
				problems.append("minute %d: %s (%s/%s) walking in soil at %s" %
						[i / MINUTE, a.kind, a.job, a.stage, a.pos])
		if i % MINUTE != 0:
			continue
		var m := i / MINUTE
		if problems.size() > 12:
			break
		var carried := 0
		for a in f.ants:
			carried += a.carrying
		var open := f.soil.open_count()
		if f.soil.pellet_count() * 4 + f.loose_cells + carried != open:
			problems.append("minute %d: soil balance %d x 4 + %d + %d != %d" %
					[m, f.soil.pellet_count(), f.loose_cells, carried, open])
		var reached := reachable(f)
		for k in f.ants.size():
			var a: Ant = f.ants[k]
			var c := Vector2i(floori(a.pos.x), floori(a.pos.y))
			if c.y >= 0 and not reached.has(c):
				problems.append("minute %d: %s ant %d (%s/%s) at %s can't reach the surface" %
						[m, a.kind, k, a.job, a.stage, a.pos])
			if not last_pos.has(k) or last_pos[k][0] != a.pos:
				last_pos[k] = [a.pos, i]
			elif a.job != &"idle" and i - last_pos[k][1] > 5 * MINUTE and not stuck_seen.has(k):
				stuck_seen[k] = true
				problems.append("minute %d: ant %d (%s/%s) stuck at %s" % [m, k, a.job, a.stage, a.pos])
			if f.refill_section >= 0 and a.job == &"idle" and a.is_walking():
				var end := a.path[a.path.size() - 1]
				var e := Vector2i(floori(end.x), floori(end.y))
				if f.tunnels.cells_of(f.refill_section).has(e) and not _shared(f, f.refill_section, e):
					problems.append("minute %d: idle ant %d heading into the refill at %s" % [m, k, end])
		if f.refill_section != refilling:
			if refilling >= 0:
				ends.append(m)
			if f.refill_section >= 0:
				starts.append([m, open, f.open_target()])
			refilling = f.refill_section
	problems.append_array(hanging_off_filled(f))
	return {problems = problems, starts = starts, ends = ends}


## Open cells reachable from the surface, through open cells.
static func reachable(f: Farm) -> Dictionary:
	return ColonyWatch.reachable(f)


## True if the ant stands in a soil cell (plan Phase 2 round 8). The surface
## row and the sky (y < 0) are always open; a drone in the air is skipped.
static func in_soil(f: Farm, a: Ant) -> bool:
	return ColonyWatch.in_soil(f, a)


## Nothing active may hang off a filled (retired) tunnel: no branch from it,
## no tunnel joining into it. A retired tunnel that joined into a live one is
## fine: only dead ends are filled, so it was a plan dropped before any of it
## was dug (Farm._drop_untouched_plans).
static func hanging_off_filled(f: Farm) -> Array[String]:
	return ColonyWatch.hanging_off_filled(f)


static func retired_count(f: Farm) -> int:
	var n := 0
	for id in f.tunnels.section_ids():
		if f.tunnels.is_retired(id):
			n += 1
	return n


## Care as a person gives it (plan Phase 2 round 5, round 7): press Feed and
## Clean when they light up. Callers do this once a farm minute.
static func care(f: Farm) -> void:
	if f.needs_feed():
		f.feed()
	if f.needs_clean():
		f.clean()


## Runs a colony for `steps` steps with the design §9 long-run checks
## (ColonyWatch), caring for it once a farm minute when `with_care`. Returns
## the watch, so callers can read its problems and hourly log.
static func colony(f: Farm, steps: int, with_care: bool = true) -> ColonyWatch:
	var w := ColonyWatch.new(f, with_care)
	for i in steps:
		if with_care and f.steps % MINUTE == 0:
			care(f)
		f.step()
		w.step()
		if w.problems.size() > 12:
			break
	w.finish()
	return w


## The design §9 long-run checks for a whole colony (plan Phase 2 round 7),
## fed one step at a time, so a test and tools\long_run.gd share them:
## - queen alive, never under keep_workers workers (once it has them), never
##   over max_colony (checked every step) or max_drones
## - nobody stuck: an ant with a job doesn't stay in one spot over
##   JOB_STUCK_MINUTES, an idle worker or drone not over IDLE_STUCK_MINUTES
##   (rests are 30 s at most, greetings 2 s), the queen not over
##   QUEEN_STILL_MINUTES (her rests are 3 min at most, then she shuffles)
## - every ant underground can reach the surface, and every dug chamber too
## - every step: no ant stands in a soil cell (drones in the air skipped;
##   each ant reported once)
## - soil, crumbs and young are never lost or made
## - with care: no trouble, and from OPEN_FROM_HOUR on, open space within
##   OPEN_SHARE of the target at every hourly check. The target moves with
##   the colony faster than digging and refilling can follow (a wave of
##   workers dying of old age together), so open space is compared with the
##   highest target of the last OPEN_LAG_HOURS (going over) and the lowest
##   (going under). A neglected colony that shrank may keep its extra space.
## - at the end, nothing hangs off a filled tunnel
## Once a farm hour it adds a line to `log` (see hour_line()).
class ColonyWatch:
	extends RefCounted
	const JOB_STUCK_MINUTES := 5
	const IDLE_STUCK_MINUTES := 10
	const QUEEN_STILL_MINUTES := 6
	const OPEN_FROM_HOUR := 6
	const OPEN_SHARE := 0.15
	const OPEN_LAG_HOURS := 3
	const HOUR := 36000

	var problems: Array[String] = []
	var log: Array[String] = []
	var with_care := true
	## Furthest open space was from the target at an hourly check (as a share),
	## from OPEN_FROM_HOUR on.
	var worst_open := 0.0
	var fewest_workers := 1 << 30
	var most_size := 0
	var _f: WeakRef
	var _start := 0  # farm step the watch began at
	var _last := {}  # Ant -> [pos, step it got there]
	var _stuck_seen := {}  # Ant -> true
	var _soil_seen := {}  # Ant -> true, once reported walking in soil
	var _had_workers := false
	## The target at each of the last OPEN_LAG_HOURS x 60 minutes, oldest first.
	var _targets: Array[int] = []

	func _init(f: Farm, care_on: bool = true) -> void:
		_f = weakref(f)
		with_care = care_on
		_start = f.steps

	## Call after each Farm.step().
	func step() -> void:
		var f: Farm = _f.get_ref()
		var size := f.colony_size()
		most_size = maxi(most_size, size)
		if size > f.tuning.max_colony:
			_problem("colony of %d is over %d" % [size, f.tuning.max_colony])
		for a in f.ants:
			if not _soil_seen.has(a) and in_soil(f, a):
				_soil_seen[a] = true
				_problem("minute %d: %s (%s/%s) walking in soil at %s" %
						[(f.steps - _start) / MINUTE, a.kind, a.job, a.stage, a.pos])
		if (f.steps - _start) % MINUTE == 0:
			_minute(f)

	## Call once at the end.
	func finish() -> void:
		var f: Farm = _f.get_ref()
		problems.append_array(hanging_off_filled(f))

	func _minute(f: Farm) -> void:
		var i := f.steps - _start
		var m := i / MINUTE
		if not f.ants.has(f.queen):
			_problem("minute %d: the queen is gone" % m)
		var workers := f.worker_count()
		if workers >= f.tuning.keep_workers:
			_had_workers = true
		if _had_workers:
			fewest_workers = mini(fewest_workers, workers)
			if workers < f.tuning.keep_workers:
				_problem("minute %d: only %d workers" % [m, workers])
		if f.drone_count() > f.tuning.max_drones:
			_problem("minute %d: %d drones" % [m, f.drone_count()])
		_balances(f, m)
		var reached := reachable(f)
		_reach(f, m, reached)
		_stuck(f, m)
		if with_care and f.in_trouble():
			_problem("minute %d: in trouble with care (dirty %s, hungry %s)" % [m, f.dirty(), f.hungry()])
		_targets.append(f.open_target())
		if _targets.size() > OPEN_LAG_HOURS * 60:
			_targets.pop_front()
		if i > 0 and i % HOUR == 0:
			var h := i / HOUR
			if with_care and h >= OPEN_FROM_HOUR:
				_check_open(f, h)
			log.append(hour_line(f, h))

	## Open space against the highest and lowest target of the last
	## OPEN_LAG_HOURS (see the top).
	func _check_open(f: Farm, h: int) -> void:
		var open := f.soil.open_count()
		var high: int = _targets.max()
		var low: int = _targets.min()
		var share := 0.0
		var against := f.open_target()
		if open > high:
			share = float(open) / high - 1.0
			against = high
		elif open < low:
			share = float(open) / low - 1.0
			against = low
		worst_open = maxf(worst_open, absf(share))
		if absf(share) > OPEN_SHARE:
			_problem("hour %d: open %d is %+.0f%% off the target %d (now %d)" %
					[h, open, share * 100.0, against, f.open_target()])

	## One line about the farm: hour, colony, food, bodies, soil, trouble.
	static func hour_line(f: Farm, h: int) -> String:
		var eggs := 0
		for y in f.colony.young:
			if y.stage == &"egg":
				eggs += 1
		return "hour %d: %d in colony (%d workers, %d drones, %d eggs, %d larvae), food %d, bodies %d, scraps %d, open %d / target %d, %s" % [
				h, f.colony_size(), f.worker_count(), f.drone_count(), eggs,
				f.colony.young.size() - eggs, f.colony.food(), f.body_count(),
				f.colony.scraps.size(), f.soil.open_count(), f.open_target(),
				trouble_word(f)]

	static func trouble_word(f: Farm) -> String:
		if f.dirty() and f.hungry():
			return "dirty and hungry"
		if f.dirty():
			return "dirty"
		if f.hungry():
			return "hungry"
		return "fine"

	func _balances(f: Farm, m: int) -> void:
		var carried := 0
		var crumbs := 0
		for a in f.ants:
			carried += a.carrying
			if a.load == &"crumb":
				crumbs += 1
		var open := f.soil.open_count()
		if f.soil.pellet_count() * 4 + f.loose_cells + carried != open:
			_problem("minute %d: soil balance %d x 4 + %d + %d != %d" %
					[m, f.soil.pellet_count(), f.loose_cells, carried, open])
		var c := f.colony
		if c.fed != c.food() + crumbs + c.eaten:
			_problem("minute %d: crumbs fed %d != food %d + carried %d + eaten %d" %
					[m, c.fed, c.food(), crumbs, c.eaten])
		if c.laid != c.young.size() + c.grown:
			_problem("minute %d: laid %d != young %d + grown %d" % [m, c.laid, c.young.size(), c.grown])

	func _reach(f: Farm, m: int, reached: Dictionary) -> void:
		for a in f.ants:
			var cell := Vector2i(floori(a.pos.x), floori(a.pos.y))
			if cell.y >= 0 and not reached.has(cell):
				_problem("minute %d: %s (%s/%s) at %s can't reach the surface" %
						[m, a.kind, a.job, a.stage, a.pos])
		for kind in f.chambers:
			for id: int in f.chambers[kind]:
				if f.tunnels.is_retired(id) or f.tunnels.remaining(id) > 0:
					continue
				var ok := false
				for cell in f.tunnels.cells_of(id):
					if reached.has(cell):
						ok = true
						break
				if not ok:
					_problem("minute %d: %s chamber %d can't be reached" % [m, kind, id])

	func _stuck(f: Farm, m: int) -> void:
		var now := f.steps
		var alive := {}
		for a in f.ants:
			alive[a] = true
			if not _last.has(a) or _last[a][0] != a.pos:
				_last[a] = [a.pos, now]
				continue
			var limit := IDLE_STUCK_MINUTES if a.job == &"idle" else JOB_STUCK_MINUTES
			if a == f.queen:
				limit = QUEEN_STILL_MINUTES
			if now - _last[a][1] > limit * MINUTE and not _stuck_seen.has(a):
				_stuck_seen[a] = true
				_problem("minute %d: %s (%s/%s) stuck at %s for %d min" %
						[m, a.kind, a.job, a.stage, a.pos, (now - _last[a][1]) / MINUTE])
		for a in _last.keys():
			if not alive.has(a):
				_last.erase(a)

	## True if the ant stands in a soil cell. The surface row and the sky
	## (y < 0) are always open; a drone in the air is skipped.
	static func in_soil(f: Farm, a: Ant) -> bool:
		if a.flying:
			return false
		var c := Vector2i(floori(a.pos.x), floori(a.pos.y))
		return c.y >= 0 and not f.soil.is_open(c)

	## Open cells reachable from the surface, through open cells.
	static func reachable(f: Farm) -> Dictionary:
		var seen := {}
		var todo: Array[Vector2i] = []
		for x in range(1, f.soil.width - 1):
			var c := Vector2i(x, 0)
			if f.soil.is_open(c):
				seen[c] = true
				todo.append(c)
		while not todo.is_empty():
			var c: Vector2i = todo.pop_back()
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = c + d
				if f.soil.is_open(n) and not seen.has(n):
					seen[n] = true
					todo.append(n)
		return seen


	## See hanging_off_filled() above.
	static func hanging_off_filled(f: Farm) -> Array[String]:
		var out: Array[String] = []
		for l in f.tunnels.links():
			var a_off: bool = f.tunnels.is_retired(l.a)
			var b_off: bool = f.tunnels.is_retired(l.b)
			if a_off and not b_off and l.kind == &"branch":
				out.append("section %d (branch) hangs off filled section %d" % [l.b, l.a])
			elif b_off and not a_off and l.kind == &"join":
				out.append("section %d joins into filled section %d" % [l.a, l.b])
		return out

	func _problem(s: String) -> void:
		if problems.size() <= 12:
			problems.append(s)


## True if another active section also owns cell c (so filling `id` leaves it open).
static func _shared(f: Farm, id: int, c: Vector2i) -> bool:
	for other in f.tunnels.section_ids():
		if other != id and not f.tunnels.is_retired(other) and f.tunnels.cells_of(other).has(c):
			return true
	return false
