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
## and logs when refills start and end. At the end it checks that nothing is
## left hanging off a filled tunnel. Returns {problems, starts, ends}, where
## starts are [minute, open, target] and ends are minutes.
static func run(f: Farm, steps: int) -> Dictionary:
	var problems: Array[String] = []
	var starts := []
	var ends := []
	var last_pos := {}  # ant index -> [pos, step it got there]
	var stuck_seen := {}
	var refilling := -1
	for i in steps:
		f.step()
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


## A filled (retired) tunnel may only link to its own parent or to other
## filled tunnels. Anything else (an undug branch, a join) was stranded.
static func hanging_off_filled(f: Farm) -> Array[String]:
	var out: Array[String] = []
	for l in f.tunnels.links():
		var a_off: bool = f.tunnels.is_retired(l.a)
		var b_off: bool = f.tunnels.is_retired(l.b)
		if a_off and not b_off:
			out.append("section %d (%s) hangs off filled section %d" % [l.b, l.kind, l.a])
		elif b_off and not a_off and l.kind == &"join":
			out.append("section %d joins into filled section %d" % [l.a, l.b])
	return out


static func retired_count(f: Farm) -> int:
	var n := 0
	for id in f.tunnels.section_ids():
		if f.tunnels.is_retired(id):
			n += 1
	return n


## True if another active section also owns cell c (so filling `id` leaves it open).
static func _shared(f: Farm, id: int, c: Vector2i) -> bool:
	for other in f.tunnels.section_ids():
		if other != id and not f.tunnels.is_retired(other) and f.tunnels.cells_of(other).has(c):
			return true
	return false
