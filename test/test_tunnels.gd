extends GutTest
## Tunnel and chamber planning (design §5.1-§5.2, plan Task 1.2).
## Planning only decides which cells each section will open; nothing is dug here.
## Rules checked:
##  - no planned cell touches the glass: x in [2, w-3], y in [0, h-3]
##  - unrelated sections keep at least GAP solid cells between them
##    (cell distance > GAP), except within JOIN_ZONE of a point where they link
##  - tunnels sometimes join another tunnel part-way (not just branch from it)

const GAP := 6
const JOIN_ZONE := 14 # GAP + 2 tunnel widths
const SEEDS := 50
const TUNNELS := 20


func _new_tunnels() -> Tunnels:
	return Tunnels.new(Soil.new())


func _plan(seed_value: int, count: int) -> Tunnels:
	var t := _new_tunnels()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		if t.plan_tunnel(rng) < 0:
			break
	return t


func _cheb(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Returns a list of problems (empty = all rules kept).
func _check_layout(t: Tunnels) -> Array[String]:
	var w := t.soil.width
	var h := t.soil.height
	var problems: Array[String] = []
	var owner := PackedInt32Array()
	owner.resize(w * h)
	owner.fill(-1)
	for id in t.section_ids():
		if t.is_retired(id):
			continue
		for c in t.cells_of(id):
			if c.x < 2 or c.x > w - 3 or c.y < 0 or c.y > h - 3:
				problems.append("section %d cell %s touches the glass" % [id, c])
			else:
				owner[c.y * w + c.x] = id
	if not problems.is_empty():
		return problems
	for id in t.section_ids():
		if t.is_retired(id):
			continue
		for c in t.cells_of(id):
			# Cells deep inside a section can't be the closest to another one.
			if _is_inner(owner, w, h, c, id):
				continue
			for dy in range(-GAP, GAP + 1):
				for dx in range(-GAP, GAP + 1):
					var x := c.x + dx
					var y := c.y + dy
					if x < 0 or x >= w or y < 0 or y >= h:
						continue
					var other := owner[y * w + x]
					if other == -1 or other == id:
						continue
					if not _near_link(t, id, other, c):
						problems.append("sections %d and %d too close at %s" % [id, other, c])
						return problems
	return problems


func _is_inner(owner: PackedInt32Array, w: int, h: int, c: Vector2i, id: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var x := c.x + dx
			var y := c.y + dy
			if x < 0 or x >= w or y < 0 or y >= h or owner[y * w + x] != id:
				return false
	return true


func _near_link(t: Tunnels, a: int, b: int, c: Vector2i) -> bool:
	for link in t.links():
		var pair_matches: bool = (link.a == a and link.b == b) or (link.a == b and link.b == a)
		if pair_matches and _cheb(link.at, c) <= JOIN_ZONE:
			return true
	return false


func _snapshot(t: Tunnels) -> Array:
	var out := []
	for id in t.section_ids():
		out.append([t.kind_of(id), t.cells_of(id)])
	return out


func test_first_tunnel_starts_at_the_surface() -> void:
	var t := _plan(1, 1)
	assert_eq(t.section_ids().size(), 1)
	var touches_top := false
	for c in t.cells_of(t.section_ids()[0]):
		if c.y == 0:
			touches_top = true
	assert_true(touches_top, "first tunnel is an entrance")


func test_later_tunnels_link_to_the_network() -> void:
	var t := _plan(2, 6)
	for id in t.section_ids().slice(1):
		var linked := false
		for link in t.links():
			if link.a == id or link.b == id:
				linked = true
		assert_true(linked, "section %d is linked to another section" % id)


func test_tunnels_stay_inside_and_apart() -> void:
	for s in SEEDS:
		var t := _plan(1000 + s, TUNNELS)
		assert_gt(t.section_ids().size(), 5, "seed %d planned a real network" % s)
		var problems := _check_layout(t)
		assert_eq(problems.size(), 0, "seed %d: %s" % [s, problems])


func test_tunnels_sometimes_join() -> void:
	var joins := 0
	var tunnels := 0
	for s in SEEDS:
		var t := _plan(1000 + s, TUNNELS)
		tunnels += t.section_ids().size()
		for link in t.links():
			if link.kind == &"join":
				joins += 1
	assert_gt(joins, 5, "joins happen across %d seeds" % SEEDS)
	assert_lt(joins, tunnels / 2, "but only sometimes")


func test_same_seed_same_farm() -> void:
	assert_eq(_snapshot(_plan(77, TUNNELS)), _snapshot(_plan(77, TUNNELS)))


func test_different_seed_differs() -> void:
	assert_ne(_snapshot(_plan(77, TUNNELS)), _snapshot(_plan(78, TUNNELS)))


func test_queen_chamber_depth() -> void:
	for s in 20:
		var t := _new_tunnels()
		var rng := RandomNumberGenerator.new()
		rng.seed = 500 + s
		var id := t.plan_chamber(&"queen", rng)
		assert_gte(id, 0, "seed %d placed a queen chamber" % s)
		if id < 0:
			continue
		assert_eq(t.kind_of(id), &"queen")
		var cells := t.cells_of(id)
		var sum_y := 0
		for c in cells:
			sum_y += c.y
		var depth := float(sum_y) / cells.size() / t.soil.height
		assert_between(depth, 0.4, 0.6, "seed %d queen chamber depth" % s)


func test_queen_entrance_is_in_the_middle_half() -> void:
	# The queen chamber is planned first, so its connector makes the entrance.
	for s in 50:
		var t := _new_tunnels()
		var rng := RandomNumberGenerator.new()
		rng.seed = 1500 + s
		var id := t.plan_chamber(&"queen", rng)
		assert_gte(id, 0)
		var start: Vector2i = t.points_of(id - 1)[0]
		assert_eq(start.y, 0, "seed %d connector starts at the surface" % s)
		assert_between(start.x, t.soil.width / 4, t.soil.width * 3 / 4 - t.tunnel_width,
				"seed %d entrance x" % s)


func test_chamber_is_a_20_by_9_hollow() -> void:
	var t := _new_tunnels()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var id := t.plan_chamber(&"food", rng)
	assert_gte(id, 0)
	var lo := Vector2i(9999, 9999)
	var hi := Vector2i(-1, -1)
	for c in t.cells_of(id):
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	assert_eq(hi.x - lo.x + 1, 20, "width")
	assert_eq(hi.y - lo.y + 1, 9, "height")
	assert_lt(t.cells_of(id).size(), 20 * 9, "corners are rounded off")


func test_chambers_keep_the_layout_rules() -> void:
	for s in 10:
		var t := _new_tunnels()
		var rng := RandomNumberGenerator.new()
		rng.seed = 300 + s
		t.plan_chamber(&"queen", rng)
		t.plan_chamber(&"food", rng)
		t.plan_chamber(&"brood", rng)
		for i in 8:
			t.plan_tunnel(rng)
		var problems := _check_layout(t)
		assert_eq(problems.size(), 0, "seed %d: %s" % [s, problems])


func test_chamber_connector_length_limit() -> void:
	# Food and brood planned with only the queen's connector in place, as on a
	# new farm. A limited connector is never longer than the limit.
	var planned := 0
	for s in 30:
		var t := _new_tunnels()
		var rng := RandomNumberGenerator.new()
		rng.seed = 1300 + s
		for kind in [&"queen", &"food", &"brood"]:
			var id := t.plan_chamber(kind, rng, 25)
			if id < 0:
				continue
			planned += 1
			var conn := id - 1
			assert_lte(t.points_of(conn).size(), 25, "seed %d %s connector length" % [s, kind])
		assert_eq(_check_layout(t), [] as Array[String], "seed %d layout" % s)
	assert_gte(planned, 75, "most of the 90 chambers still fit (%d did)" % planned)


func test_new_entrance_when_no_branch_fits() -> void:
	# A full colony aims for 25% of the soil open; branches alone run out of
	# room first, so new entrances from the surface fill the rest.
	var full := int(232 * 96 * 0.25)
	for s in 5:
		var t := _new_tunnels()
		var rng := RandomNumberGenerator.new()
		rng.seed = 1700 + s
		t.plan_chamber(&"queen", rng)
		t.plan_chamber(&"food", rng, 25)
		t.plan_chamber(&"brood", rng, 25)
		var cells := {}
		for i in 100:
			if t.plan_tunnel(rng) < 0:
				break
		for id in t.section_ids():
			for c in t.cells_of(id):
				cells[c] = true
		assert_gte(cells.size(), full, "seed %d plans room for a full colony" % s)
		assert_gte(t.entrance_xs().size(), 2, "seed %d has more than one entrance" % s)
		assert_eq(_check_layout(t), [] as Array[String], "seed %d layout" % s)


func test_branches_come_before_new_entrances() -> void:
	for s in 10:
		var t := _new_tunnels()
		var rng := RandomNumberGenerator.new()
		rng.seed = 1800 + s
		t.plan_chamber(&"queen", rng)
		for i in 5:
			t.plan_tunnel(rng)
		assert_eq(t.entrance_xs().size(), 1, "seed %d: one entrance while branches fit" % s)


func test_entrances_start_at_the_surface() -> void:
	var t := _new_tunnels()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1701
	t.plan_chamber(&"queen", rng)
	for i in 100:
		if t.plan_tunnel(rng) < 0:
			break
	for x in t.entrance_xs():
		assert_true(t.route(Vector2(x + 0.5, -0.5), Vector2(x + 0.5, -0.5)).size() > 0, "on the surface row")
		# The block under the entrance is part of a planned tunnel.
		var planned := false
		for id in t.section_ids():
			if t.cells_of(id).has(Vector2i(x, 0)):
				planned = true
		assert_true(planned, "entrance at x %d opens into the soil" % x)


func test_planning_digs_nothing() -> void:
	var t := _plan(5, TUNNELS)
	assert_eq(t.soil.open_count(), 0)


# --- digging order (round 2) -------------------------------------------------

## Digs every section in id order, one bite at a time, checking each bite.
## Returns a list of problems (empty = every bite was good).
func _dig_all(t: Tunnels) -> Array[String]:
	var problems: Array[String] = []
	for id in t.section_ids():
		var own := {}
		for c in t.cells_of(id):
			own[c] = true
		var guard := 0
		while guard < 2000:
			guard += 1
			var bite := t.next_cells(id)
			if bite.is_empty():
				break
			if bite.size() > 4:
				problems.append("section %d bite of %d cells" % [id, bite.size()])
			var reachable := false
			for c in bite:
				if not own.has(c):
					problems.append("section %d bite has foreign cell %s" % [id, c])
				if t.soil.is_open(c):
					problems.append("section %d bite has open cell %s" % [id, c])
				if c.y == 0:
					reachable = true
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if t.soil.is_open(c + d):
						reachable = true
			if not reachable:
				problems.append("section %d bite %s can't be reached" % [id, bite])
			if not _connected(bite):
				problems.append("section %d bite %s is not connected" % [id, bite])
			t.soil.dig(bite)
			if not problems.is_empty():
				return problems
		if t.remaining(id) != 0:
			problems.append("section %d left %d cells undug" % [id, t.remaining(id)])
			return problems
	return problems


func _connected(cells: Array[Vector2i]) -> bool:
	var seen := {cells[0]: true}
	var todo: Array[Vector2i] = [cells[0]]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if cells.has(n) and not seen.has(n):
				seen[n] = true
				todo.append(n)
	return seen.size() == cells.size()


func test_first_bite_is_at_the_surface() -> void:
	var t := _plan(3, 1)
	var bite := t.next_cells(0)
	assert_eq(bite.size(), 4)
	var top := false
	for c in bite:
		if c.y == 0:
			top = true
	assert_true(top, "the entrance is dug from the surface down")


func test_next_cells_digs_nothing() -> void:
	var t := _plan(3, 4)
	for id in t.section_ids():
		t.next_cells(id)
	assert_eq(t.soil.open_count(), 0)


func test_whole_network_digs_bite_by_bite() -> void:
	for s in 10:
		var t := _new_tunnels()
		var rng := RandomNumberGenerator.new()
		rng.seed = 700 + s
		t.plan_chamber(&"queen", rng)
		t.plan_chamber(&"food", rng)
		t.plan_chamber(&"brood", rng)
		for i in 12:
			t.plan_tunnel(rng)
		var problems := _dig_all(t)
		assert_eq(problems.size(), 0, "seed %d: %s" % [s, problems])


func test_branch_waits_for_its_parent() -> void:
	# Find a branch that doesn't reach the surface on its own.
	for s in 50:
		var t := _plan(900 + s, 4)
		for link in t.links():
			if link.kind != &"branch":
				continue
			var child: int = link.b
			var at_top := false
			for c in t.cells_of(child):
				if c.y == 0:
					at_top = true
			if at_top:
				continue
			assert_eq(t.next_cells(child).size(), 0, "branch can't start before its parent is dug")
			assert_eq(t.remaining(child), t.cells_of(child).size())
			t.soil.dig(t.cells_of(link.a))
			assert_gt(t.next_cells(child).size(), 0, "branch starts once its parent is open")
			return
	fail_test("no inner branch found in 50 seeds")


func test_dug_section_has_nothing_left() -> void:
	var t := _plan(4, 1)
	t.soil.dig(t.cells_of(0))
	assert_eq(t.next_cells(0).size(), 0)
	assert_eq(t.remaining(0), 0)


func test_chamber_is_dug_from_its_entry_outward() -> void:
	var t := _new_tunnels()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var ch := t.plan_chamber(&"queen", rng)
	assert_gte(ch, 0)
	t.soil.dig(t.cells_of(ch - 1))  # the connector
	var lo := Vector2i(9999, 9999)
	var hi := Vector2i(-1, -1)
	for c in t.cells_of(ch):
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	var top_middle := Vector2i((lo.x + hi.x) / 2, lo.y)
	for c in t.next_cells(ch):
		assert_lte(_cheb(c, top_middle), 4, "first bite %s is near the entry" % c)


func test_reserved_cells_are_never_bitten_again() -> void:
	# Up to 3 diggers share a chamber (plan Phase 2 round 3): each asks for its
	# bite with the others' bites reserved, so no two take the same cell.
	var t := _new_tunnels()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var ch := t.plan_chamber(&"queen", rng)
	assert_gte(ch, 0)
	t.soil.dig(t.cells_of(ch - 1))  # the connector
	t.soil.dig(t.next_cells(ch))  # a first bite, so the face is wider
	var reserved: Array[Vector2i] = []
	for k in 3:
		var bite := t.next_cells(ch, reserved)
		assert_eq(bite.size(), 4, "bite %d is full size" % k)
		assert_true(_connected(bite), "bite %d is connected" % k)
		for c in bite:
			assert_false(reserved.has(c), "bite %d doesn't take reserved %s" % [k, c])
			assert_false(t.soil.is_open(c), "bite %d is soil" % k)
			assert_true(t.cells_of(ch).has(c), "bite %d is in the chamber" % k)
		reserved.append_array(bite)
	assert_eq(t.next_cells(ch), t.next_cells(ch, []), "no reserved = the usual bite")
	var open := t.soil.open_count()
	t.next_cells(ch, reserved)
	assert_eq(t.soil.open_count(), open, "reserving digs nothing")


func test_undug_on_the_way_counts_back_to_the_surface() -> void:
	for s in 50:
		var t := _plan(900 + s, 4)
		for link in t.links():
			if link.kind != &"branch" or t.kind_of(link.a) != &"tunnel":
				continue
			var child: int = link.b
			var parent: int = link.a
			if t.undug_on_the_way(parent) != 1:
				continue  # want a parent that starts at the surface
			assert_eq(t.undug_on_the_way(child), 2, "branch and its parent")
			t.soil.dig(t.cells_of(parent))
			assert_eq(t.undug_on_the_way(parent), 0)
			assert_eq(t.undug_on_the_way(child), 1, "only the branch")
			t.soil.dig(t.cells_of(child))
			assert_eq(t.undug_on_the_way(child), 0)
			return
	fail_test("no branch off an entrance found in 50 seeds")


func test_distance_map_is_close_to_the_real_distance() -> void:
	var t := _plan(31, 6)
	var ids := t.chamber_sources(-1)
	var limit := 40
	var m := t._distance_map(ids, limit)
	var gw := t.soil.width / 2 + 1
	var bad := 0
	for gy in range(0, t.soil.height / 2):
		for gx in range(0, t.soil.width / 2):
			var p := Vector2i(gx * 2, gy * 2)
			var real := 1 << 30
			for id in ids:
				for q: Vector2i in t.points_of(id):
					real = mini(real, _cheb(p, q))
			var got: int = m[gy * gw + gx]
			if real <= limit - 2 and absi(got - real) > 2:
				bad += 1
			elif real > limit + 2 and got != limit + 2:
				bad += 1
	assert_eq(bad, 0, "squares where the map is off by more than 2 cells")


func test_chamber_near_keeps_its_connector_short() -> void:
	var found := 0
	for s in 30:
		var t := _plan(950 + s, 5)
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var from := t.chamber_sources(-1)
		var id := t.plan_chamber_near(&"brood", rng, 25, from)
		if id < 0:
			continue
		found += 1
		assert_eq(t.kind_of(id), &"brood")
		var conn := -1
		for l in t.links():
			if l.b == id and l.kind == &"branch":
				conn = l.a
		assert_true(conn >= 0, "seed %d: the chamber has a connector" % s)
		assert_lte(t.points_of(conn).size(), 25, "seed %d: connector length" % s)
		var parent := -1
		for l in t.links():
			if l.b == conn and l.kind == &"branch":
				parent = l.a
		assert_true(from.has(parent), "seed %d: connector branches from a given tunnel" % s)
		assert_eq(_check_layout(t), [] as Array[String], "seed %d layout" % s)
	assert_gte(found, 25, "a spot found on most farms")


func test_chamber_near_needs_a_tunnel_to_start_from() -> void:
	var t := _plan(961, 5)
	var before := t.section_ids().size()
	var rng := RandomNumberGenerator.new()
	var none: Array[int] = []
	assert_eq(t.plan_chamber_near(&"food", rng, 25, none), -1)
	assert_eq(t.section_ids().size(), before, "nothing planned")


func test_failed_chamber_near_changes_nothing() -> void:
	var t := _plan(962, 5)
	var before := t.section_ids().size()
	var links := t.links().size()
	var rng := RandomNumberGenerator.new()
	# 8 points can't get past the 6-cell gap and down into a chamber.
	assert_eq(t.plan_chamber_near(&"food", rng, 8, t.chamber_sources(-1)), -1)
	assert_eq(t.section_ids().size(), before, "no sections added")
	assert_eq(t.links().size(), links, "no links added")


# --- routes (round 2) --------------------------------------------------------

const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


func _walkable(t: Tunnels, c: Vector2i) -> bool:
	if c.y == -1:
		return c.x >= 1 and c.x <= t.soil.width - 2
	return t.soil.is_open(c)


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.y))


## A path's problems: steps onto soil, jumps, or diagonal corner cuts.
func _path_problems(t: Tunnels, path: PackedVector2Array) -> Array[String]:
	var problems: Array[String] = []
	for i in path.size():
		var c := _cell(path[i])
		if not _walkable(t, c):
			problems.append("point %s is in soil" % path[i])
		if i == 0:
			continue
		var d := c - _cell(path[i - 1])
		if absi(d.x) > 1 or absi(d.y) > 1:
			problems.append("jump from %s to %s" % [path[i - 1], path[i]])
		elif d.x != 0 and d.y != 0:
			var prev := _cell(path[i - 1])
			if not _walkable(t, prev + Vector2i(d.x, 0)) or not _walkable(t, prev + Vector2i(0, d.y)):
				problems.append("corner cut at %s" % path[i])
	return problems


func _centre(cells: Array[Vector2i]) -> Vector2:
	var sum := Vector2.ZERO
	for c in cells:
		sum += Vector2(c)
	return sum / cells.size() + Vector2(0.5, 0.5)


func test_route_from_surface_to_every_dug_chamber() -> void:
	for s in 5:
		var t := _new_tunnels()
		var rng := RandomNumberGenerator.new()
		rng.seed = 40 + s
		for kind in [&"queen", &"food", &"brood"]:
			t.plan_chamber(kind, rng)
		for i in 8:
			t.plan_tunnel(rng)
		_dig_all(t)
		var start := Vector2(3.5, -0.5)
		for id in t.section_ids():
			if t.kind_of(id) == &"tunnel":
				continue
			# The chamber's own cell nearest its middle.
			var mid := _centre(t.cells_of(id))
			var goal: Vector2i = t.cells_of(id)[0]
			for c in t.cells_of(id):
				if Vector2(c).distance_to(mid) < Vector2(goal).distance_to(mid):
					goal = c
			var path := t.route(start, Vector2(goal) + Vector2(0.5, 0.5))
			assert_gt(path.size(), 0, "seed %d: way to chamber %d" % [s, id])
			assert_eq(_path_problems(t, path), [] as Array[String], "seed %d chamber %d" % [s, id])
			if path.size() > 0:
				assert_eq(_cell(path[0]), _cell(start), "path starts where the ant is")
				assert_eq(_cell(path[-1]), goal, "path ends at the goal")


func test_route_along_the_surface() -> void:
	var t := _new_tunnels()
	var path := t.route(Vector2(2.5, -0.5), Vector2(220.5, -0.5))
	assert_gt(path.size(), 0)
	for p in path:
		assert_eq(_cell(p).y, -1, "stays on the surface row")


func test_no_route_into_soil_or_off_the_glass() -> void:
	var t := _new_tunnels()
	assert_eq(t.route(Vector2(5.5, -0.5), Vector2(50.5, 40.5)).size(), 0, "goal is soil")
	assert_eq(t.route(Vector2(50.5, 40.5), Vector2(5.5, -0.5)).size(), 0, "start is soil")
	assert_eq(t.route(Vector2(5.5, -0.5), Vector2(0.5, -0.5)).size(), 0, "glass column")


func test_route_follows_digging_and_filling() -> void:
	var t := _new_tunnels()
	var shaft: Array[Vector2i] = []
	for y in 20:
		for x in range(50, 54):
			shaft.append(Vector2i(x, y))
	var bottom := Vector2(51.5, 19.5)
	var top := Vector2(30.5, -0.5)
	assert_eq(t.route(top, bottom).size(), 0, "nothing dug yet")
	t.soil.dig(shaft)
	assert_gt(t.route(top, bottom).size(), 0, "open once dug")
	var plug: Array[Vector2i] = [Vector2i(50, 8), Vector2i(51, 8), Vector2i(52, 8), Vector2i(53, 8)]
	t.soil.fill(plug)
	assert_eq(t.route(top, bottom).size(), 0, "a filled band cuts it off")


func test_closed_pocket_has_no_route() -> void:
	var t := _new_tunnels()
	var pocket: Array[Vector2i] = []
	for y in range(30, 34):
		for x in range(100, 110):
			pocket.append(Vector2i(x, y))
	t.soil.dig(pocket)
	assert_eq(t.route(Vector2(5.5, -0.5), Vector2(105.5, 31.5)).size(), 0)
	assert_gt(t.route(Vector2(100.5, 30.5), Vector2(109.5, 33.5)).size(), 0, "but inside it, yes")


func test_ants_keep_to_the_middle_of_a_tunnel() -> void:
	var t := _new_tunnels()
	var tube: Array[Vector2i] = []
	for y in range(20, 24):
		for x in range(10, 120):
			tube.append(Vector2i(x, y))
	t.soil.dig(tube)
	# Start and end against the walls, so the middle has to be chosen.
	var path := t.route(Vector2(10.5, 20.5), Vector2(119.5, 23.5))
	assert_gt(path.size(), 0)
	var middle := 0
	for p in path:
		var y := _cell(p).y
		if y == 21 or y == 22:
			middle += 1
	assert_gt(float(middle) / path.size(), 0.9, "most of the walk is in the middle rows")


func test_tunnels_made_on_dug_soil_know_the_open_cells() -> void:
	var soil := Soil.new()
	var shaft: Array[Vector2i] = []
	for y in 10:
		for x in range(60, 64):
			shaft.append(Vector2i(x, y))
	soil.dig(shaft)
	var t := Tunnels.new(soil)
	assert_gt(t.route(Vector2(40.5, -0.5), Vector2(61.5, 9.5)).size(), 0)


# --- refilling (round 3) -----------------------------------------------------

## A dug network: 3 chambers and `count` tunnels.
func _dug_farm(seed_value: int, count: int = 12) -> Tunnels:
	var t := _new_tunnels()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for kind in [&"queen", &"food", &"brood"]:
		t.plan_chamber(kind, rng)
	for i in count:
		t.plan_tunnel(rng)
	_dig_all(t)
	return t


func _fillable(t: Tunnels) -> Array[int]:
	var out: Array[int] = []
	for id in t.section_ids():
		if t.can_fill(id, [] as Array[Vector2i]):
			out.append(id)
	return out


## Every open cell can be walked to from the surface.
func _all_reachable(t: Tunnels) -> bool:
	var w := t.soil.width
	var seen := {}
	var todo: Array[Vector2i] = []
	for x in range(1, w - 1):
		if t.soil.is_open(Vector2i(x, 0)):
			todo.append(Vector2i(x, 0))
			seen[Vector2i(x, 0)] = true
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in SIDES:
			var n: Vector2i = c + d
			if t.soil.is_open(n) and not seen.has(n):
				seen[n] = true
				todo.append(n)
	return seen.size() == t.soil.open_count()


## Fills a section bite by bite. Returns the problems found.
func _fill_all(t: Tunnels, id: int) -> Array[String]:
	var problems: Array[String] = []
	var guard := 0
	while guard < 2000:
		guard += 1
		var bite := t.next_fill_cells(id)
		if bite.is_empty():
			break
		if bite.size() > 4:
			problems.append("fill bite of %d cells" % bite.size())
		if not _connected(bite):
			problems.append("fill bite %s not connected" % [bite])
		for c in bite:
			if not t.soil.is_open(c):
				problems.append("fill bite has soil cell %s" % c)
		t.soil.fill(bite)
		if not _all_reachable(t):
			problems.append("filling %s cut something off" % [bite])
		if not problems.is_empty():
			return problems
	return problems


## Fills a section bite by bite without checking anything (for speed).
func _quick_fill(t: Tunnels, id: int) -> void:
	var bite := t.next_fill_cells(id)
	while not bite.is_empty():
		t.soil.fill(bite)
		bite = t.next_fill_cells(id)


func test_entrance_connectors_and_chambers_are_never_filled() -> void:
	for s in 5:
		var t := _dug_farm(60 + s)
		for id in t.section_ids():
			var is_branch := false
			for link in t.links():
				if link.b == id and link.kind == &"branch" and t.kind_of(link.a) == &"tunnel":
					is_branch = true
			var feeds_chamber := false
			for link in t.links():
				if link.a == id and t.kind_of(link.b) != &"tunnel":
					feeds_chamber = true
			if t.kind_of(id) != &"tunnel" or not is_branch or feeds_chamber:
				assert_false(t.can_fill(id, [] as Array[Vector2i]), "seed %d section %d" % [s, id])


func test_some_side_tunnels_can_be_filled() -> void:
	var found := 0
	for s in 5:
		found += _fillable(_dug_farm(60 + s)).size()
	assert_gt(found, 4)


func test_cannot_fill_until_fully_dug() -> void:
	var t := _dug_farm(61)
	var id: int = _fillable(t)[0]
	var tip: Array[Vector2i] = [t.cells_of(id)[-1]]
	t.soil.fill(tip)
	assert_false(t.can_fill(id, [] as Array[Vector2i]), "a half-dug tunnel is still being dug")


func test_cannot_fill_if_occupied() -> void:
	var t := _dug_farm(62)
	var id: int = _fillable(t)[0]
	var ant: Array[Vector2i] = [t.cells_of(id)[-1]]
	assert_false(t.can_fill(id, ant))
	assert_ne(t.least_used_fillable(ant), id, "an occupied tunnel isn't offered")


func test_cannot_fill_a_tunnel_with_an_open_branch() -> void:
	for s in 10:
		var t := _dug_farm(100 + s)
		for link in t.links():
			if link.kind == &"branch" and t.kind_of(link.b) == &"tunnel":
				assert_false(t.can_fill(link.a, [] as Array[Vector2i]),
						"seed %d: %d has branch %d" % [s, link.a, link.b])


func test_cannot_fill_a_joined_tunnel() -> void:
	var checked := 0
	for s in 10:
		var t := _dug_farm(100 + s)
		for link in t.links():
			if link.kind == &"join":
				checked += 1
				assert_false(t.can_fill(link.a, [] as Array[Vector2i]))
				assert_false(t.can_fill(link.b, [] as Array[Vector2i]))
	assert_gt(checked, 0, "found joins to check")


func test_filling_from_the_tip_cuts_nothing_off() -> void:
	for s in 5:
		var t := _dug_farm(60 + s)
		for id in _fillable(t):
			if not t.can_fill(id, [] as Array[Vector2i]):
				continue  # an earlier fill may have changed this one
			var problems := _fill_all(t, id)
			assert_eq(problems, [] as Array[String], "seed %d section %d" % [s, id])
			assert_true(t.mark_filled(id), "seed %d section %d is filled" % [s, id])
			assert_true(t.is_retired(id))
			assert_false(t.can_fill(id, [] as Array[Vector2i]), "retired: nothing to fill")


func test_shared_cells_stay_open() -> void:
	var t := _dug_farm(63)
	var id: int = _fillable(t)[0]
	var parent := -1
	for link in t.links():
		if link.b == id and link.kind == &"branch":
			parent = link.a
	_fill_all(t, id)
	for c in t.cells_of(parent):
		assert_true(t.soil.is_open(c), "parent cell %s still open" % c)


func test_mark_filled_refuses_while_cells_are_open() -> void:
	var t := _dug_farm(64)
	var id: int = _fillable(t)[0]
	assert_false(t.mark_filled(id))
	assert_false(t.is_retired(id))


func test_filled_spot_can_be_dug_again() -> void:
	var reused := false
	for s in 5:
		var t := _dug_farm(200 + s)
		var old := {}
		for id in _fillable(t):
			if t.can_fill(id, [] as Array[Vector2i]):
				_quick_fill(t, id)
				t.mark_filled(id)
				for c in t.cells_of(id):
					if not t.soil.is_open(c):
						old[c] = true
		var first_new := t.section_ids().size()
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		for i in 10:
			t.plan_tunnel(rng)
		assert_eq(_check_layout(t), [] as Array[String], "seed %d layout after refilling" % s)
		for id in t.section_ids().slice(first_new):
			for c in t.cells_of(id):
				if old.has(c):
					reused = true
	assert_true(reused, "new tunnels use refilled soil")


func test_least_used_picks_the_quietest() -> void:
	var t := _dug_farm(65)
	var ids := _fillable(t)
	assert_gte(ids.size(), 2, "need two fillable tunnels")
	var none: Array[Vector2i] = []
	assert_eq(t.least_used_fillable(none), ids[0], "a tie goes to the lowest id")
	# Walk into the first one a few times.
	var inside := Vector2(t.cells_of(ids[0])[-1]) + Vector2(0.5, 0.5)
	for i in 3:
		assert_gt(t.route(Vector2(2.5, -0.5), inside).size(), 0)
	assert_gt(t.use_of(ids[0]), 0.0)
	assert_eq(t.least_used_fillable(none), ids[1], "busy tunnel is left alone")
	t.decay_use(0.0)
	assert_eq(t.use_of(ids[0]), 0.0, "fully faded")
	assert_eq(t.least_used_fillable(none), ids[0])


func test_least_used_when_nothing_can_be_filled() -> void:
	var t := _plan(3, 1)
	assert_eq(t.least_used_fillable([] as Array[Vector2i]), -1)


## New links (from section `first_new` on) that start on or join into `id`.
func _links_onto(t: Tunnels, id: int, first_new: int) -> int:
	var n := 0
	for l in t.links():
		if l.b >= first_new and l.a == id and l.kind == &"branch":
			n += 1
		if l.a >= first_new and l.b == id and l.kind == &"join":
			n += 1
	return n


func test_excluded_section_gets_no_new_branch_or_join() -> void:
	# A section being refilled must not get new tunnels hanging off it.
	var without := 0
	for s in 6:
		var seed_value := 300 + s
		for use_exclude in [false, true]:
			var t := _dug_farm(seed_value)
			var exclude: Array[int] = _fillable(t)
			var first_new := t.section_ids().size()
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			for i in 30:
				if use_exclude:
					t.plan_tunnel(rng, exclude)
				else:
					t.plan_tunnel(rng)
			var onto := 0
			for id in exclude:
				onto += _links_onto(t, id, first_new)
			if use_exclude:
				assert_eq(onto, 0, "seed %d: nothing new links to an excluded section" % seed_value)
				assert_eq(_check_layout(t), [] as Array[String], "seed %d layout" % seed_value)
			else:
				without += onto
	assert_gt(without, 0, "without the exclude list, new tunnels do link to these sections")


func test_least_used_can_skip_sections() -> void:
	var t := _dug_farm(65)
	var ids := _fillable(t)
	assert_gte(ids.size(), 2, "need two fillable tunnels")
	var none: Array[Vector2i] = []
	var skip: Array[int] = [ids[0]]
	assert_eq(t.least_used_fillable(none, skip), ids[1], "a skipped tunnel isn't offered")
	assert_eq(t.least_used_fillable(none, ids), -1, "nothing left when all are skipped")


func test_is_started_counts_own_cells_only() -> void:
	var t := _new_tunnels()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var a := t.plan_tunnel(rng)
	_dig_all(t)
	var b := t.plan_tunnel(rng)
	assert_true(t.is_started(a), "a dug tunnel is started")
	assert_false(t.is_started(b), "a new branch isn't, though it starts on its dug parent")
	t.soil.dig(t.next_cells(b))
	assert_true(t.is_started(b), "one bite starts it")
