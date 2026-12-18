extends GutTest
## Job picking (plan Phase 2 round 1, design §5.4): priorities, limits,
## randomness, dropping impossible jobs. (Round 1 also had a fingerprint test
## proving the move changed nothing; it retired in round 2, when food changed
## the farm on purpose.)


## A job that's always on offer (unless `possible` is false) and just waits.
class FakeJob extends JobKind:
	var possible := true
	var started := 0

	func _init(n: StringName, p: int, pl: StringName, skip: float = 0.0) -> void:
		name = n
		priority = p
		pool = pl
		skip_chance = skip

	func find(_a: Ant) -> Variant:
		return 1 if possible else null

	func start(a: Ant, _task: Variant) -> void:
		started += 1
		a.stage = &"working"
		a.wait = 1.0

	func next(a: Ant) -> void:
		if possible:
			a.wait = 1.0
		else:
			jobs.drop(a)


func _farm(workers: int) -> Farm:
	var t := TuningValues.new()
	t.start_workers = workers
	return Farm.new(1, t)


func _count(f: Farm, job: StringName) -> int:
	var n := 0
	for a in f.ants:
		if a.job == job:
			n += 1
	return n


func test_dig_and_refill_share_the_soil_pool() -> void:
	var f := _farm(12)
	assert_eq(f.jobs.kind_named(&"dig").pool, &"soil")
	assert_eq(f.jobs.kind_named(&"refill").pool, &"soil")
	assert_eq(f.jobs.limit(&"soil"), f.max_diggers())


func test_refill_comes_before_dig() -> void:
	var f := _farm(5)
	var order: Array[StringName] = []
	for k in f.jobs.kinds():
		order.append(k.name)
	assert_true(order.find(&"refill") < order.find(&"dig"), "order %s" % [order])


func test_pool_limit_is_never_exceeded() -> void:
	var f := _farm(10)
	f.jobs.pool_limits[&"test"] = func() -> int: return 2
	f.jobs.add_kind(FakeJob.new(&"fake", 1, &"test"))
	var most := 0
	for i in 3000:
		f.step()
		var n := _count(f, &"fake")
		most = maxi(most, n)
		assert_eq(f.jobs.count(&"test"), n, "pool count matches the ants")
		if n > 2:
			break
	assert_eq(most, 2, "the limit is reached but never passed")


func test_higher_priority_wins() -> void:
	var f := _farm(10)
	f.jobs.pool_limits[&"high"] = func() -> int: return 3
	f.jobs.pool_limits[&"low"] = func() -> int: return 100
	var low := FakeJob.new(&"low", 2, &"low")
	var high := FakeJob.new(&"high", 1, &"high")
	f.jobs.add_kind(low)
	f.jobs.add_kind(high)  # added second, still picked first
	for i in 1200:
		f.step()
	assert_eq(_count(f, &"high"), 3, "the high job fills its limit")
	assert_gt(_count(f, &"low"), 0, "the rest go to the low job")
	assert_eq(high.started, 3, "nobody left the high job for the low one")


func test_skip_chance_sometimes_picks_a_lower_job() -> void:
	var f := _farm(20)
	f.jobs.pool_limits[&"test"] = func() -> int: return 100
	var high := FakeJob.new(&"high", 1, &"test", 0.5)
	var low := FakeJob.new(&"low", 2, &"test")
	f.jobs.add_kind(high)
	f.jobs.add_kind(low)
	for i in 1200:
		f.step()
	assert_gt(high.started, 0)
	assert_gt(low.started, 0, "skipping the high job sends some ants to the low one")


func test_impossible_job_is_dropped_and_another_picked() -> void:
	var f := _farm(6)
	f.jobs.pool_limits[&"test"] = func() -> int: return 100
	var first := FakeJob.new(&"first", 1, &"test")
	var second := FakeJob.new(&"second", 2, &"test")
	f.jobs.add_kind(first)
	f.jobs.add_kind(second)
	for i in 600:
		f.step()
	var on_first := _count(f, &"first")
	assert_gt(on_first, 0)
	first.possible = false
	f.step()
	f.step()
	f.step()  # each FakeJob ant waits 1 s between checks
	for i in 20:
		f.step()
	assert_eq(_count(f, &"first"), 0, "everyone dropped the impossible job")
	assert_eq(f.jobs.count(&"test"), _count(f, &"second"), "dropping freed the places")
	for i in 600:
		f.step()  # after a rest, they pick again
	assert_gt(_count(f, &"second"), 0, "the ants picked another job")


func test_dropping_resets_the_ant() -> void:
	var f := _farm(5)
	f.jobs.pool_limits[&"test"] = func() -> int: return 1
	var job := FakeJob.new(&"fake", 1, &"test")
	f.jobs.add_kind(job)
	var a: Ant = null
	for i in 600:
		f.step()
		for b in f.ants:
			if b.job == &"fake":
				a = b
		if a != null:
			break
	assert_not_null(a)
	f.jobs.drop(a)
	assert_eq(a.job, &"idle")
	assert_eq(a.stage, &"")
	assert_eq(a.section, -1)
	assert_true(a.bite.is_empty())
	assert_gt(a.wait, 0.0, "it rests before picking again")
	assert_eq(f.jobs.count(&"test"), 0)



## The farm owns its Jobs and each job refers back to the farm; those links
## are weak, so a farm nobody uses any more is freed (New seed, New farm).
func test_a_dropped_farm_is_freed() -> void:
	var f := _farm(6)
	for i in 600:
		f.step()
	var w: WeakRef = weakref(f)
	f = null
	assert_null(w.get_ref(), "the farm was freed")
