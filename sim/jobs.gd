class_name Jobs
extends RefCounted
## Picks and runs jobs (design §5.4). Each step, every ant is updated: it
## waits, walks, or (when both are done) asks its job what's next. A free
## worker takes the first job kind, in priority order, whose pool has room and
## that has something to do; a kind with a skip_chance is sometimes passed
## over. With nothing to do, it wanders. No drawing, no clock.
##
## Pools and their limits: "soil" (dig + refill) = Farm.max_diggers(); the
## others are set by Farm. Drones only take kinds marked for_drones (eating,
## flying); a flying drone moves at fly_speed and is checked each step for a
## meal coming due (JobFly.check). An ant greeting (Ant.act, started by
## Farm) stands still with its job paused until the greeting ends; cleaning
## just counts down alongside the rest it's part of.

## The farm, held weakly: the farm owns its Jobs, so a strong reference back
## would keep both alive forever (RefCounted can't break loops).
var farm: Farm:
	get:
		return _farm.get_ref()
## Pool name -> Callable returning that pool's limit. A pool with no entry has
## no room.
var pool_limits := {}

var _kinds: Array[JobKind] = []  # in priority order
var _by_name := {}  # name -> JobKind
var _count := {}  # pool -> ants in it
var _farm: WeakRef


## Pool limits must be method references (farm.max_diggers), not lambdas that
## use the farm: a lambda would keep the farm alive.
func _init(f: Farm) -> void:
	_farm = weakref(f)
	pool_limits[&"soil"] = f.max_diggers


## Adds a kind, after any kinds with the same or a lower priority number.
func add_kind(k: JobKind) -> void:
	k._farm = _farm
	var i := 0
	while i < _kinds.size() and _kinds[i].priority <= k.priority:
		i += 1
	_kinds.insert(i, k)
	_by_name[k.name] = k


func kinds() -> Array[JobKind]:
	return _kinds


func kind_named(n: StringName) -> JobKind:
	return _by_name.get(n)


func count(pool: StringName) -> int:
	return _count.get(pool, 0)


func limit(pool: StringName) -> int:
	var f = pool_limits.get(pool)
	return f.call() if f != null else 0


## One step for one ant.
func update(a: Ant) -> void:
	if a.act != &"":
		var paused := a.act == &"greeting"
		a.act_steps -= 1
		if a.act_steps <= 0:
			a.act = &""
		if paused:
			return
	if a.wait > 0.0:
		a.wait -= Farm.STEP_SECONDS
		return
	if a.is_walking():
		var speed := a.speed
		if a.flying:
			(_by_name[&"fly"] as JobFly).check(a)
			speed = farm.tuning.fly_speed
		if a.move(speed * farm.walk_factor() * Farm.STEP_SECONDS):
			arrived(a)
		return
	var k: JobKind = _by_name.get(a.job)
	if k != null:
		k.next(a)
	elif a.kind == &"queen":
		farm.queen_next(a)
	elif not choose(a):
		farm.wander(a, farm.idle_spot(a))


## The ant reached the end of a route.
func arrived(a: Ant) -> void:
	var k: JobKind = _by_name.get(a.job)
	if k != null:
		k.arrived(a)
	else:
		farm.rest(a)


## Gives a free worker the first job that has room and something to do.
## Returns false if there's none.
func choose(a: Ant) -> bool:
	for k in _kinds:
		if a.kind == &"drone" and not k.for_drones:
			continue
		if count(k.pool) >= limit(k.pool):
			continue
		if k.skip_chance > 0.0 and farm.rng.randf() < k.skip_chance:
			continue
		var task: Variant = k.find(a)
		if task == null:
			continue
		a.job = k.name
		_count[k.pool] = count(k.pool) + 1
		k.start(a, task)
		return true
	return false


## Takes the ant off its job (done, or no longer possible): it goes back to
## idle and rests before picking again.
func drop(a: Ant) -> void:
	var k: JobKind = _by_name.get(a.job)
	if k != null:
		k.release(a)
		_count[k.pool] = count(k.pool) - 1
	a.job = &"idle"
	a.stage = &""
	a.section = -1
	a.bite = []
	farm.rest(a)


## Puts a loaded farm's ants back on the jobs they were doing.
func resume() -> void:
	for a in farm.ants:
		var k: JobKind = _by_name.get(a.job)
		if k != null:
			_count[k.pool] = count(k.pool) + 1
			k.resume(a)
