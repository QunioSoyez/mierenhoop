class_name Tunnels
extends RefCounted
## Plans tunnels and chambers (design §5.1-§5.2). Planning only decides which
## cells each section will open; digging them is the Farm's job. No drawing.
##
## Every section is a chain of points. A point is the top-left corner of a
## tunnel_width x tunnel_width block of cells, and points are 2 cells apart.
## Two blocks keep `gap` solid cells between them when their points are at
## least gap + tunnel_width apart, so all spacing checks work on points.
## Chambers are covered by blocks too, so the same checks apply to them.
##
## Sections link where they meet: a "branch" where one starts from another,
## a "join" where a wandering tunnel breaks into another part-way. Close to a
## link point the gap rule is relaxed so the two can actually connect.

const STEP := 2
const BUCKET := 10
## A tunnel may turn 90 degrees within this many points, so skip them in the
## check against its own path.
const OWN_SKIP := 10
## Wandering tunnels only go down and sideways, left to right.
const WANDER_DIRS: Array[Vector2i] = [
	Vector2i(-2, 0), Vector2i(-2, 2), Vector2i(0, 2), Vector2i(2, 2), Vector2i(2, 0)]
## Connectors steering to a chamber may go any way.
const ALL_DIRS: Array[Vector2i] = [
	Vector2i(-2, 0), Vector2i(-2, 2), Vector2i(0, 2), Vector2i(2, 2),
	Vector2i(2, 0), Vector2i(2, -2), Vector2i(0, -2), Vector2i(-2, -2)]

var soil: Soil
var tunnel_width: int
var chamber_size: Vector2i
var gap: int
var join_chance: float
## Cells in one bite: a digger removes this many as one pellet (design §5.1).
var bite_cells := 4
## Walking cost of an open cell that touches soil, so ants keep to the middle.
var wall_cost := 2.5

var _sep: int  # smallest allowed distance between points of unrelated sections
var _zone: int  # how close to a link point (in points) the gap rule is relaxed
var _kinds: Array[StringName] = []
var _points: Array = []  # per section: Array[Vector2i]
var _cells: Array = []  # per section: Array[Vector2i], in dig order
var _links: Array[Dictionary] = []  # {a, b, at, kind}
var _retired: Array[bool] = []  # refilled sections, left out of planning
var _use: Array[float] = []  # how often routes pass through each section
var _owner := {}  # Vector2i cell -> Array of active sections that own it
var _buckets := {}  # Vector2i bucket -> Array of [section, point]
var _walk := AStarGrid2D.new()  # row -1 is the surface, the rest is the soil
var _NO_PTS: Array[Vector2i] = []
var _NO_LINKS: Array[Dictionary] = []


func _init(s: Soil, width: int = 4, chamber: Vector2i = Vector2i(20, 9),
		min_gap: int = 6, join: float = 0.25, near_wall: float = 2.5) -> void:
	soil = s
	tunnel_width = width
	chamber_size = chamber
	gap = min_gap
	join_chance = join
	wall_cost = near_wall
	_sep = gap + tunnel_width
	# Cells of a block reach tunnel_width - 1 past its point; keep every cell
	# within gap + 2 widths of the link point.
	_zone = gap + 2 * tunnel_width - (tunnel_width - 1)
	_build_walk()
	soil.changed.connect(_on_soil_changed)


func section_ids() -> Array[int]:
	var out: Array[int] = []
	for i in _kinds.size():
		out.append(i)
	return out


func kind_of(section: int) -> StringName:
	return _kinds[section]


func cells_of(section: int) -> Array[Vector2i]:
	return _cells[section]


func points_of(section: int) -> Array[Vector2i]:
	return _points[section]


func links() -> Array[Dictionary]:
	return _links


## The next bite for `section`: up to bite_cells solid cells of it, connected
## to each other, at least one touching open space or the surface, taken in
## dig order. Digs nothing. Empty if the section is fully dug or can't be
## reached yet (use remaining() to tell which). Cells in `reserved` (other
## diggers' bites) are left out, so several diggers never take the same cell.
func next_cells(section: int, reserved: Array[Vector2i] = []) -> Array[Vector2i]:
	var cells: Array[Vector2i] = _cells[section]
	var bite: Array[Vector2i] = []
	var solid: Array[Vector2i] = []
	for c in cells:
		if soil.is_open(c) or reserved.has(c):
			continue
		solid.append(c)
		if bite.is_empty() and _touches_open(c):
			bite.append(c)
	if bite.is_empty():
		return bite
	# Grow the bite through the section's solid cells, in dig order.
	var grew := true
	while grew and bite.size() < bite_cells:
		grew = false
		for c in solid:
			if not bite.has(c) and _next_to_any(c, bite):
				bite.append(c)
				grew = true
				break
	return bite


## A walking route from one position to another, in cell units (cell (x, y)
## covers x..x+1, y..y+1; the surface row is y = -1). Returns the centres of
## the cells to walk through, start and goal cells included. Empty if either
## end is in soil or there's no way through.
func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := Vector2i(floori(from.x), floori(from.y))
	var b := Vector2i(floori(to.x), floori(to.y))
	if not _walk.is_in_boundsv(a) or not _walk.is_in_boundsv(b) \
			or _walk.is_point_solid(a) or _walk.is_point_solid(b):
		return PackedVector2Array()
	var path := _walk.get_point_path(a, b)
	_count_use(path)
	return path


# --- refilling -------------------------------------------------------------

func is_retired(section: int) -> bool:
	return _retired[section]


## How much routes have used this section lately (see decay_use).
func use_of(section: int) -> float:
	return _use[section]


## Fades every section's use, e.g. 0.5 halves it. The Farm calls this on a timer.
func decay_use(factor: float) -> void:
	for i in _use.size():
		_use[i] *= factor


## True if `section` may be refilled now: a fully dug side tunnel with nothing
## else open hanging off it (no branch, join or chamber), and none of the
## `occupied` cells (ants, food, young) in it.
func can_fill(section: int, occupied: Array[Vector2i]) -> bool:
	if not _is_dead_end(section):
		return false
	var own := _own_cells(section)
	for c in own:
		if not soil.is_open(c):
			return false
	for c in occupied:
		if own.has(c):
			return false
	return true


## The fillable section that routes have used least (lowest id on a tie), or
## -1. Sections in `skip` are never offered.
func least_used_fillable(occupied: Array[Vector2i], skip: Array[int] = []) -> int:
	var best := -1
	for id in _kinds.size():
		if not skip.has(id) and can_fill(id, occupied) and (best < 0 or _use[id] < _use[best]):
			best = id
	return best


## The next refill bite: up to bite_cells open cells of the section's own
## (cells shared with other sections stay open), connected, from the tip back
## toward its parent. Fills nothing. Empty when it's all soil again.
func next_fill_cells(section: int) -> Array[Vector2i]:
	var own := _own_cells(section)
	var bite: Array[Vector2i] = []
	var open: Array[Vector2i] = []
	for i in range(own.size() - 1, -1, -1):
		if soil.is_open(own[i]):
			open.append(own[i])
	if open.is_empty():
		return bite
	bite.append(open[0])
	var grew := true
	while grew and bite.size() < bite_cells:
		grew = false
		for c in open:
			if not bite.has(c) and _next_to_any(c, bite):
				bite.append(c)
				grew = true
				break
	return bite


## Retires a section once all its own cells are soil again, so new tunnels can
## be planned through that space. Returns false (and changes nothing) if any
## of its cells are still open.
func mark_filled(section: int) -> bool:
	if _retired[section] or _kinds[section] != &"tunnel":
		return false
	for c in _own_cells(section):
		if soil.is_open(c):
			return false
	_retired[section] = true
	for p: Vector2i in _points[section]:
		var key := _bucket_of(p)
		var list: Array = _buckets[key]
		for i in range(list.size() - 1, -1, -1):
			if list[i][0] == section:
				list.remove_at(i)
	for c: Vector2i in _cells[section]:
		var owners: Array = _owner[c]
		owners.erase(section)
		if owners.is_empty():
			_owner.erase(c)
	return true


## How many tunnels must still be dug before `section` is fully open: it and
## each tunnel it branches from, back to the surface, that isn't fully dug.
func undug_on_the_way(section: int) -> int:
	var parent := {}
	for l in _links:
		if l.kind == &"branch":
			parent[l.b] = l.a
	var n := 0
	var s := section
	while s >= 0:
		if remaining(s) > 0:
			n += 1
		s = parent.get(s, -1)
	return n


## True if any of the section's own cells (not shared with another active
## section) has been dug.
func is_started(section: int) -> bool:
	for c in _own_cells(section):
		if soil.is_open(c):
			return true
	return false


## How many of the section's cells are still soil.
func remaining(section: int) -> int:
	var n := 0
	for c: Vector2i in _cells[section]:
		if not soil.is_open(c):
			n += 1
	return n


## Plans one new tunnel: an entrance from the surface if there is no network
## yet, otherwise a branch from an existing tunnel. If no branch fits anywhere,
## a new entrance from the surface, anywhere it keeps the gap. No branch starts
## on, and no join goes into, a section in `exclude` (one being refilled).
## Returns its id, or -1.
func plan_tunnel(rng: RandomNumberGenerator, exclude: Array[int] = []) -> int:
	var tunnel_ids := _tunnel_ids()
	if tunnel_ids.is_empty():
		for attempt in 30:
			var x := rng.randi_range(soil.width / 4, soil.width * 3 / 4 - tunnel_width)
			var id := _wander(Vector2i(x, 0), -1, rng, exclude)
			if id >= 0:
				return id
		return -1
	var branch := _plan_branch(tunnel_ids, rng, exclude)
	if branch >= 0:
		return branch
	# Every surface column, in random order, so no gap is missed.
	var xs := []
	for x in range(2, soil.width - 1 - tunnel_width, STEP):
		xs.append(x)
	while not xs.is_empty():
		var x: int = xs.pop_at(rng.randi_range(0, xs.size() - 1))
		var id := _wander(Vector2i(x, 0), -1, rng, exclude)
		if id >= 0:
			return id
	return -1


## Centre columns of the entrances: tunnels that start at the surface without
## branching off another section.
func entrance_xs() -> Array[int]:
	var out: Array[int] = []
	for id in _tunnel_ids():
		var p: Vector2i = _points[id][0]
		if p.y != 0:
			continue
		var has_parent := false
		for l: Dictionary in _links:
			if l.b == id and l.kind == &"branch":
				has_parent = true
				break
		if not has_parent:
			out.append(p.x + tunnel_width / 2)
	return out


## A branch from any clear point of the network (not on an excluded
## section), or -1.
func _plan_branch(tunnel_ids: Array[int], rng: RandomNumberGenerator,
		exclude: Array[int]) -> int:
	# Only points that are clear of every other section can start a branch.
	var me := _kinds.size()
	var starts := []  # [parent, point index]
	for parent in tunnel_ids:
		if exclude.has(parent):
			continue
		var pts: Array[Vector2i] = _points[parent]
		for i in pts.size():
			var link: Array[Dictionary] = [{a = parent, b = me, at = pts[i], kind = &"branch"}]
			if _check(pts[i], me, _NO_PTS, [], link) == -1:
				starts.append([parent, i])
	for attempt in starts.size():
		var pick: Array = starts.pop_at(rng.randi_range(0, starts.size() - 1))
		var pts: Array[Vector2i] = _points[pick[0]]
		var i: int = pick[1]
		var id := _wander(pts[i], pick[0], rng, exclude)
		if id >= 0:
			return id
	return -1


## Plans a chamber (&"queen", &"food" or &"brood") plus the tunnel leading to
## it. The queen chamber sits about halfway down. If max_connector > 0, spots
## whose connector would be longer than that many points are skipped. With
## `max_undug` >= 0, the connector only branches from a tunnel with at most
## that many undug tunnels on its way back to the surface, itself included
## (undug_on_the_way); 0 = only from tunnels already fully dug, so the chamber
## can be dug at once. -1 = any tunnel. None allowed = -1. The connector
## never branches from a section in `exclude` (e.g. the tunnel being
## refilled). Returns the chamber's id, or -1.
func plan_chamber(kind: StringName, rng: RandomNumberGenerator, max_connector: int = 0,
		max_undug: int = -1, exclude: Array[int] = []) -> int:
	var from_ids := _tunnel_ids()
	if not exclude.is_empty() and not from_ids.is_empty():
		var allowed: Array[int] = []
		for id in from_ids:
			if not exclude.has(id):
				allowed.append(id)
		if allowed.is_empty():
			return -1
		from_ids = allowed
	if max_undug >= 0:
		var near: Array[int] = []
		for id in from_ids:
			if undug_on_the_way(id) <= max_undug:
				near.append(id)
		from_ids = near
		if from_ids.is_empty():
			return -1
	var cw := chamber_size.x
	var ch := chamber_size.y
	for attempt in 40:
		var x0 := rng.randi_range(2, soil.width - 2 - cw)
		var y0: int
		if kind == &"queen":
			y0 = int(soil.height * rng.randf_range(0.46, 0.54)) - ch / 2
		else:
			y0 = rng.randi_range(_sep + 4, soil.height - 2 - ch)
		# With a length limit, try spots near the network so the connector fits.
		var near_ids := from_ids
		if max_connector > 0 and not near_ids.is_empty():
			var nid: int = near_ids[rng.randi_range(0, near_ids.size() - 1)]
			var npts: Array[Vector2i] = _points[nid]
			var np: Vector2i = npts[rng.randi_range(0, npts.size() - 1)]
			var reach := maxi(STEP * (max_connector - 8), 4)
			x0 = clampi(np.x + rng.randi_range(-reach, reach) - cw / 2, 2, soil.width - 2 - cw)
			if kind != &"queen":
				y0 = clampi(np.y + rng.randi_range(-reach, reach), _sep + 4, soil.height - 2 - ch)
		var id := _chamber_at(kind, Vector2i(x0, y0), from_ids, max_connector, rng)
		if id >= 0:
			return id
	return -1


## Tunnels a chamber's connector may branch from: not in `exclude`, and with
## at most `max_undug` undug tunnels on the way to the surface (-1 = any).
func chamber_sources(max_undug: int, exclude: Array[int] = []) -> Array[int]:
	var out: Array[int] = []
	for id in _tunnel_ids():
		if not exclude.has(id) and (max_undug < 0 or undug_on_the_way(id) <= max_undug):
			out.append(id)
	return out


## Plans an extra chamber (food or brood) whose connector branches from one of
## `from_ids` (fully or nearly dug tunnels) within max_connector points. Unlike
## plan_chamber's random tries, it checks every spot on a grid whose waypoint
## keeps the gap and is in reach, nearest to those tunnels first (with some
## jitter, so farms differ), and steers a connector to at most `tries` of the
## spots that fit, from up to `starts` start points each (_chamber_at).
## Returns the chamber's id, or -1.
func plan_chamber_near(kind: StringName, rng: RandomNumberGenerator, max_connector: int,
		from_ids: Array[int], tries: int = 30, starts: int = 12) -> int:
	if from_ids.is_empty():
		return -1
	var cw := chamber_size.x
	var ch := chamber_size.y
	# Points a connector of max_connector points can cover after the drop from
	# its waypoint into the chamber.
	var reach := STEP * (max_connector - (_sep + 2) / STEP)
	var far := _distance_map(from_ids, reach)
	# Distance to every active section: a quick first check of the gap rule.
	# The map can be off by up to STEP - 1 cells, so only squares at most
	# _sep - STEP away are surely too close; the rest get the exact check.
	var active: Array[int] = []
	for id in _kinds.size():
		if not _retired[id]:
			active.append(id)
	var crowd := _distance_map(active, _sep)
	var gw := soil.width / STEP + 1
	var spots := []  # [score, origin]
	for y0 in range(_sep + 4, soil.height - 1 - ch, STEP):
		for x0 in range(2, soil.width - 1 - cw, STEP):
			var w := Vector2i(x0 + cw / 2 - tunnel_width / 2, y0 - _sep - 2)
			if w.y < 0:
				continue
			var wi := (w.y / STEP) * gw + w.x / STEP
			var d: int = far[wi]
			# The waypoint must keep the gap itself, or the connector can't
			# get out of its parent's way.
			if d <= reach and crowd[wi] > _sep - STEP \
					and _check(w, _kinds.size(), _NO_PTS, [], _NO_LINKS) == -1:
				spots.append([d + rng.randf_range(0.0, 8.0), Vector2i(x0, y0)])
	spots.sort_custom(func(a, b): return a[0] < b[0])
	var steered := 0
	for s in spots:
		var origin: Vector2i = s[1]
		var ch_pts := _chamber_points(origin)
		var fits := true
		for q in ch_pts:
			if crowd[(q.y / STEP) * gw + q.x / STEP] <= _sep - STEP:
				fits = false
				break
		if fits:
			for q in ch_pts:
				if _check(q, _kinds.size() + 1, _NO_PTS, [], _NO_LINKS) != -1:
					fits = false
					break
		if not fits:
			continue
		var id := _chamber_at(kind, origin, from_ids, max_connector, rng, starts)
		if id >= 0:
			return id
		steered += 1
		if steered >= tries:
			break
	return -1


## About how far (in cells, Chebyshev) each STEP x STEP square of the soil is
## from the nearest point of `ids`, up to `limit` (further = limit + STEP).
## One breadth-first pass, so it stays cheap however many points there are.
## Index: (y / STEP) * (soil.width / STEP + 1) + x / STEP.
func _distance_map(ids: Array[int], limit: int) -> PackedInt32Array:
	var gw := soil.width / STEP + 1
	var gh := soil.height / STEP + 1
	var out := PackedInt32Array()
	out.resize(gw * gh)
	out.fill(limit + STEP)
	var queue: Array[int] = []
	for id in ids:
		for p: Vector2i in _points[id]:
			var i := (p.y / STEP) * gw + p.x / STEP
			if out[i] != 0:
				out[i] = 0
				queue.append(i)
	var head := 0
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		var nd := out[i] + STEP
		if nd > limit:
			continue
		var x := i % gw
		var y := i / gw
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var nx: int = x + dx
				var ny: int = y + dy
				if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
					continue
				var j := ny * gw + nx
				if out[j] > nd:
					out[j] = nd
					queue.append(j)
	return out


## Plans chamber `kind` with its top-left block at `origin`, plus a connector
## that arrives from straight above through a waypoint. It starts from one of
## the 5 points of `from_ids` nearest the waypoint, picked at random, or with
## `starts` > 0 from the nearest of that many points that steers through. No
## `from_ids` = a new entrance. Returns the chamber's id, or -1 if it doesn't
## fit or the connector can't reach it within max_connector points.
func _chamber_at(kind: StringName, origin: Vector2i, from_ids: Array[int], max_connector: int,
		rng: RandomNumberGenerator, starts: int = 0) -> int:
	var conn_id := _kinds.size()
	var ch_id := conn_id + 1
	var ch_pts := _chamber_points(origin)
	var fits := true
	for q in ch_pts:
		if _check(q, ch_id, _NO_PTS, [], _NO_LINKS) != -1:
			fits = false
			break
	if not fits:
		return -1
	# The connector arrives from straight above, through a waypoint.
	var g := Vector2i(origin.x + chamber_size.x / 2 - tunnel_width / 2, origin.y - 2)
	var w := Vector2i(g.x, origin.y - _sep - 2)
	var extra_pts := []
	for q in ch_pts:
		extra_pts.append([ch_id, q])
	var own_link := {a = conn_id, b = ch_id, at = g, kind = &"branch"}
	var extra_links: Array[Dictionary] = [own_link]
	var path: Array[Vector2i] = []
	if from_ids.is_empty():
		# The first connector makes the entrance: keep it in the middle half.
		var start := Vector2i(clampi(w.x + rng.randi_range(-30, 30), soil.width / 4,
				soil.width * 3 / 4 - tunnel_width), 0)
		path = _steer(start, conn_id, [w, g], extra_pts, extra_links, rng)
	elif starts <= 0:
		var near := _nearest_tunnel_points(w, 5, from_ids)
		var pick: Array = near[rng.randi_range(0, near.size() - 1)]
		extra_links.append({a = pick[0], b = conn_id, at = pick[1], kind = &"branch"})
		path = _steer(pick[1], conn_id, [w, g], extra_pts, extra_links, rng)
	else:
		# Nearest start point first, until one steers through.
		for pick in _nearest_tunnel_points(w, starts, from_ids):
			extra_links = [own_link, {a = pick[0], b = conn_id, at = pick[1], kind = &"branch"}]
			path = _steer(pick[1], conn_id, [w, g], extra_pts, extra_links, rng, max_connector)
			if not path.is_empty() and (max_connector <= 0 or path.size() <= max_connector):
				break
	if path.is_empty() or (max_connector > 0 and path.size() > max_connector):
		return -1
	_commit(&"tunnel", path, _block_cells(path))
	_commit(kind, ch_pts, _chamber_cells(origin, g))
	_links.append_array(extra_links)
	return ch_id


# --- walking ---------------------------------------------------------------

## Adds 1 to every active section the path really goes into. Cells at a
## junction don't count, so cutting across a branch's mouth doesn't "use" it.
func _count_use(path: PackedVector2Array) -> void:
	var hit := {}
	for p in path:
		var c := Vector2i(floori(p.x), floori(p.y))
		var owners = _owner.get(c)
		if owners != null and owners.size() == 1 and not hit.has(owners[0]) \
				and not _at_junction(owners[0], c):
			hit[owners[0]] = true
	for id in hit:
		_use[id] += 1.0


## True if c is within two tunnel widths of a link point of `section`.
func _at_junction(section: int, c: Vector2i) -> bool:
	var half := Vector2i(tunnel_width / 2, tunnel_width / 2)
	for l: Dictionary in _links:
		if (l.a == section or l.b == section) and _cheb(c, l.at + half) <= 2 * tunnel_width:
			return true
	return false


## A side tunnel whose only open link is to its parent.
func _is_dead_end(section: int) -> bool:
	if _retired[section] or _kinds[section] != &"tunnel":
		return false
	var parent := -1
	for l: Dictionary in _links:
		if l.b == section and l.kind == &"branch" and _kinds[l.a] == &"tunnel" \
				and not _retired[l.a]:
			parent = l.a
	if parent < 0:
		return false
	for l: Dictionary in _links:
		var other: int = -1
		if l.a == section:
			other = l.b
		elif l.b == section:
			other = l.a
		if other < 0 or other == parent or _retired[other]:
			continue
		for c: Vector2i in _cells[other]:
			if soil.is_open(c):
				return false
	return true


## The section's cells that no other active section also owns, in dig order.
func _own_cells(section: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in _cells[section]:
		var owners = _owner.get(c)
		if owners == null or (owners.size() == 1 and owners[0] == section):
			out.append(c)
	return out

func _build_walk() -> void:
	_walk.region = Rect2i(0, -1, soil.width, soil.height + 1)
	_walk.cell_size = Vector2.ONE
	_walk.offset = Vector2(0.5, 0.5)
	_walk.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_walk.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_walk.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_walk.update()
	for y in range(-1, soil.height):
		for x in soil.width:
			var c := Vector2i(x, y)
			_walk.set_point_solid(c, not _walkable(c))
	for y in range(-1, soil.height):
		for x in soil.width:
			_set_cost(Vector2i(x, y))


func _on_soil_changed(cells: Array[Vector2i]) -> void:
	var near := {}
	for c in cells:
		_walk.set_point_solid(c, not _walkable(c))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				near[c + Vector2i(dx, dy)] = true
	for c: Vector2i in near:
		if _walk.is_in_boundsv(c):
			_set_cost(c)


## Surface row: inside width only. Soil rows: open cells.
func _walkable(c: Vector2i) -> bool:
	if c.y == -1:
		return c.x >= 1 and c.x <= soil.width - 2
	return soil.is_open(c)


## Open cells with soil among their 8 neighbours cost more to walk through.
func _set_cost(c: Vector2i) -> void:
	if c.y < 0 or not soil.is_open(c):
		_walk.set_point_weight_scale(c, 1.0)
		return
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var n := c + Vector2i(dx, dy)
			if n.y >= 0 and not soil.is_open(n):
				_walk.set_point_weight_scale(c, wall_cost)
				return
	_walk.set_point_weight_scale(c, 1.0)


# --- growing ---------------------------------------------------------------

## A tunnel that wanders mostly down and sideways from start: an entrance
## from the surface (parent -1) or a branch off `parent`. It never joins into
## a section in `exclude`.
func _wander(start: Vector2i, parent: int, rng: RandomNumberGenerator,
		exclude: Array[int] = []) -> int:
	var me := _kinds.size()
	var extra_links: Array[Dictionary] = []
	if parent >= 0:
		extra_links.append({a = parent, b = me, at = start, kind = &"branch"})
	if _check(start, me, _NO_PTS, [], extra_links) != -1:
		return -1
	var pts: Array[Vector2i] = [start]
	var heading := 2
	if parent >= 0:
		heading = rng.randi_range(0, WANDER_DIRS.size() - 1)
	var side := signi(WANDER_DIRS[heading].x)
	var length := rng.randi_range(8, 25)
	var may_join := parent >= 0 and rng.randf() < join_chance
	for step in length:
		var order := _wander_order(heading, side, rng)
		var moved := false
		for k in order.size():
			var p: Vector2i = pts[-1] + WANDER_DIRS[order[k]]
			var hit := _check(p, me, pts, [], extra_links)
			if hit == -1:
				pts.append(p)
				heading = order[k]
				if side == 0:
					side = signi(WANDER_DIRS[heading].x)
				moved = true
				break
			if k == 0 and may_join and hit >= 0 and hit != parent \
					and _kinds[hit] == &"tunnel" and not exclude.has(hit) and pts.size() >= 4:
				var joined := _try_join(me, pts, hit, extra_links)
				if not joined.is_empty():
					pts.append_array(joined["path"])
					extra_links.append(joined["link"])
					return _finish(pts, extra_links)
		if not moved:
			break
	if pts.size() < 5:
		return -1
	return _finish(pts, extra_links)


func _finish(pts: Array[Vector2i], extra_links: Array[Dictionary]) -> int:
	var id := _commit(&"tunnel", pts, _block_cells(pts))
	_links.append_array(extra_links)
	return id


## Preferred direction first (mostly straight on, sometimes a turn), then the
## rest nearest the current heading. `side` is -1 or 1 once the tunnel has
## moved left or right (0 before): it never goes the other way after that, so
## it can't curl back on itself.
func _wander_order(heading: int, side: int, rng: RandomNumberGenerator) -> Array[int]:
	var last := WANDER_DIRS.size() - 1
	var r := rng.randf()
	var first := heading
	if r >= 0.6 and r < 0.8:
		first = maxi(heading - 1, 0)
	elif r >= 0.8:
		first = mini(heading + 1, last)
	var out: Array[int] = []
	for i in [first, heading, heading - 1, heading + 1, heading - 2, heading + 2]:
		if i >= 0 and i <= last and not out.has(i) and WANDER_DIRS[i].x * side >= 0:
			out.append(i)
	return out


## Straight line from the tunnel's end into section `target`.
## Returns {path, link}, or {} if the way in breaks the gap rules.
func _try_join(me: int, pts: Array[Vector2i], target: int, extra_links: Array[Dictionary]) -> Dictionary:
	var p: Vector2i = pts[-1]
	var q: Vector2i = p
	var best := 1 << 30
	for t: Vector2i in _points[target]:
		var d := _cheb(p, t)
		if d < best:
			best = d
			q = t
	var link := {a = me, b = target, at = q, kind = &"join"}
	var links_with: Array[Dictionary] = extra_links.duplicate()
	links_with.append(link)
	var path: Array[Vector2i] = []
	var guard := 0
	while _cheb(p, q) > 2 and guard < 20:
		guard += 1
		p += Vector2i(clampi(q.x - p.x, -STEP, STEP), clampi(q.y - p.y, -STEP, STEP))
		if _check(p, me, pts, [], links_with) != -1:
			return {}
		path.append(p)
	if path.is_empty():
		return {}
	return {path = path, link = link}


## Steers from start through each waypoint in turn. Returns the points, or []
## if it gets stuck (or, with max_pts > 0, gets longer than max_pts points).
func _steer(start: Vector2i, me: int, waypoints: Array, extra_pts: Array,
		extra_links: Array[Dictionary], rng: RandomNumberGenerator,
		max_pts: int = 0) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if _check(start, me, _NO_PTS, extra_pts, extra_links) != -1:
		return none
	var pts: Array[Vector2i] = [start]
	for wp: Vector2i in waypoints:
		var guard := 0
		while pts[-1] != wp:
			guard += 1
			if guard > 150 or (max_pts > 0 and pts.size() >= max_pts):
				return none
			var cur: Vector2i = pts[-1]
			var cands := []
			for d in ALL_DIRS:
				var c := cur + d
				cands.append([_cheb(c, wp) + rng.randf() * 1.5, c])
			var exact := cur + Vector2i(clampi(wp.x - cur.x, -STEP, STEP), clampi(wp.y - cur.y, -STEP, STEP))
			cands.append([_cheb(exact, wp) - 0.5 + rng.randf() * 1.5, exact])
			cands.sort_custom(func(a, b): return a[0] < b[0])
			var moved := false
			for c in cands:
				if _check(c[1], me, pts, extra_pts, extra_links) == -1:
					pts.append(c[1])
					moved = true
					break
			if not moved:
				return none
	return pts


# --- spacing rules ---------------------------------------------------------

## -1 if point p is fine for section `me`; otherwise the section it crowds
## (-2 for the glass or the section's own older points).
func _check(p: Vector2i, me: int, own: Array[Vector2i], extra_pts: Array,
		extra_links: Array[Dictionary]) -> int:
	if p.x < 2 or p.x + tunnel_width - 1 > soil.width - 3 \
			or p.y < 0 or p.y + tunnel_width - 1 > soil.height - 3:
		return -2
	# A section's own last few points are always close; only older ones count.
	for i in own.size() - OWN_SKIP:
		if _cheb(p, own[i]) < _sep:
			return -2
	var b := _bucket_of(p)
	for by in range(b.y - 1, b.y + 2):
		for bx in range(b.x - 1, b.x + 2):
			var list = _buckets.get(Vector2i(bx, by))
			if list == null:
				continue
			for e in list:
				if _cheb(p, e[1]) < _sep and not _exempt(me, e[0], p, e[1], extra_links):
					return e[0]
	for e in extra_pts:
		if _cheb(p, e[1]) < _sep and not _exempt(me, e[0], p, e[1], extra_links):
			return e[0]
	return -1


## Near a link the gap rule is relaxed, but only for points that are moving
## away from the other section: p must be about as far from q as from the
## link point. So a branch peels off its parent instead of running alongside.
func _exempt(a: int, b: int, p: Vector2i, q: Vector2i, extra_links: Array[Dictionary]) -> bool:
	for list in [_links, extra_links]:
		for l: Dictionary in list:
			if ((l.a == a and l.b == b) or (l.a == b and l.b == a)) \
					and _cheb(l.at, p) <= _zone and _cheb(l.at, q) <= _zone \
					and _cheb(p, q) >= mini(_cheb(l.at, p), _cheb(l.at, q)):
				return true
	return false


# --- helpers ---------------------------------------------------------------

func _commit(kind: StringName, pts: Array[Vector2i], cells: Array[Vector2i]) -> int:
	var id := _kinds.size()
	_kinds.append(kind)
	_points.append(pts)
	_cells.append(cells)
	_retired.append(false)
	_use.append(0.0)
	for c in cells:
		if not _owner.has(c):
			_owner[c] = []
		_owner[c].append(id)
	for p in pts:
		var key := _bucket_of(p)
		if not _buckets.has(key):
			_buckets[key] = []
		_buckets[key].append([id, p])
	return id


func _tunnel_ids() -> Array[int]:
	var out: Array[int] = []
	for i in _kinds.size():
		if _kinds[i] == &"tunnel" and not _retired[i]:
			out.append(i)
	return out


## Up to n [section, point] pairs from tunnels (or just `ids`), nearest to
## `to` first.
func _nearest_tunnel_points(to: Vector2i, n: int, ids: Array[int] = []) -> Array:
	var all := []
	for id in (ids if not ids.is_empty() else _tunnel_ids()):
		for p: Vector2i in _points[id]:
			all.append([_cheb(p, to), id, p])
	all.sort_custom(func(a, b): return a[0] < b[0])
	var out := []
	for i in mini(n, all.size()):
		out.append([all[i][1], all[i][2]])
	return out


## Cells of the blocks at each point, without repeats, in point order.
func _block_cells(pts: Array[Vector2i]) -> Array[Vector2i]:
	var seen := {}
	var out: Array[Vector2i] = []
	for p in pts:
		for dy in tunnel_width:
			for dx in tunnel_width:
				var c := p + Vector2i(dx, dy)
				if not seen.has(c):
					seen[c] = true
					out.append(c)
	return out


## Block points covering a chamber whose top-left cell is at origin.
func _chamber_points(origin: Vector2i) -> Array[Vector2i]:
	var xs := _cover(chamber_size.x)
	var ys := _cover(chamber_size.y)
	var out: Array[Vector2i] = []
	for y in ys:
		for x in xs:
			out.append(origin + Vector2i(x, y))
	return out


func _cover(length: int) -> Array[int]:
	var out: Array[int] = []
	var v := 0
	while v + tunnel_width < length:
		out.append(v)
		v += tunnel_width
	out.append(length - tunnel_width)
	return out


## A rounded hollow: full rectangle with the corners cut off. Cells are in dig
## order: nearest the entry block at `entry` first, so it's hollowed outward.
func _chamber_cells(origin: Vector2i, entry: Vector2i) -> Array[Vector2i]:
	var w := chamber_size.x
	var h := chamber_size.y
	var out: Array[Vector2i] = []
	for y in h:
		var edge := mini(y, h - 1 - y)
		var cut := 3 if edge == 0 else (1 if edge == 1 else 0)
		for x in range(cut, w - cut):
			out.append(origin + Vector2i(x, y))
	# Doubled so the entry block's middle is a whole number.
	var mid := entry * 2 + Vector2i(tunnel_width, tunnel_width)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := (a * 2 + Vector2i.ONE - mid).length_squared()
		var db := (b * 2 + Vector2i.ONE - mid).length_squared()
		if da != db:
			return da < db
		return a.y < b.y if a.y != b.y else a.x < b.x)
	return out


## True if c is on the surface row or has an open cell beside it.
func _touches_open(c: Vector2i) -> bool:
	if c.y == 0:
		return true
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if soil.is_open(c + d):
			return true
	return false


static func _next_to_any(c: Vector2i, cells: Array[Vector2i]) -> bool:
	for o in cells:
		if absi(o.x - c.x) + absi(o.y - c.y) == 1:
			return true
	return false


@warning_ignore("integer_division")
func _bucket_of(p: Vector2i) -> Vector2i:
	return Vector2i(p.x / BUCKET, p.y / BUCKET)


static func _cheb(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


# --- saving ----------------------------------------------------------------

## A refilled section is saved as 0: only its number still counts. Links
## between two of them are left out, so an old farm's save stays small.
func to_dict() -> Dictionary:
	var sections := []
	for id in _kinds.size():
		if _retired[id]:
			sections.append(0)
		else:
			sections.append([_kinds[id], SaveData.from_cells(_points[id]),
					SaveData.from_cells(_cells[id]), SaveData.from_float(_use[id])])
	var links := []
	for l in _links:
		if not (_retired[l.a] and _retired[l.b]):
			links.append([l.a, l.b, l.at.x, l.at.y, l.kind])
	return {sections = sections, links = links}


## Fills a planner just made for the saved soil. _commit() makes the lookup
## tables again, in the same order.
func load_dict(d: Dictionary) -> void:
	var none: Array[Vector2i] = []
	for s in d.sections:
		if s is Array:
			var id := _commit(StringName(s[0]), SaveData.to_cells(s[1]), SaveData.to_cells(s[2]))
			_use[id] = SaveData.to_float(s[3])
		else:
			_retired[_commit(&"tunnel", none.duplicate(), none.duplicate())] = true
	for l in d.links:
		_links.append({a = int(l[0]), b = int(l[1]), at = Vector2i(int(l[2]), int(l[3])),
				kind = StringName(l[4])})
