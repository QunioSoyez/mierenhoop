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
		for c in t.cells_of(id):
			if c.x < 2 or c.x > w - 3 or c.y < 0 or c.y > h - 3:
				problems.append("section %d cell %s touches the glass" % [id, c])
			else:
				owner[c.y * w + c.x] = id
	if not problems.is_empty():
		return problems
	for id in t.section_ids():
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
