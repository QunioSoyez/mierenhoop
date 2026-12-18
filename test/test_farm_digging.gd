extends GutTest
## The Farm: fixed steps, ants that dig (plan Task 1.3, design §5.1, §5.8).
## Round 1: the clock. step() is 0.1 s of farm time; advance() turns real time
## into steps, never catching up more than 1 s of real time at once.

const STEP := 0.1
const FRAME := 1.0 / 30.0


func _farm(seed_value: int = 1, workers: int = 5) -> Farm:
	var t := TuningValues.new()
	t.start_workers = workers
	return Farm.new(seed_value, t)


## Everything that should be identical between two runs of the same farm.
func _snapshot(f: Farm) -> Dictionary:
	var open := PackedByteArray()
	for y in f.soil.height:
		for x in f.soil.width:
			open.append(1 if f.soil.is_open(Vector2i(x, y)) else 0)
	var ants := []
	for a in f.ants:
		ants.append([a.kind, a.job, a.pos, a.carrying])
	return {steps = f.steps, open = open, pellets = f.soil.pellet_count(), ants = ants}


func _walkable(f: Farm, p: Vector2) -> bool:
	var c := Vector2i(floori(p.x), floori(p.y))
	if c.y == -1:
		return c.x >= 1 and c.x <= f.soil.width - 2
	return f.soil.is_open(c)


func test_new_farm_has_queen_and_workers() -> void:
	var f := _farm(1, 5)
	var queens := 0
	var workers := 0
	for a in f.ants:
		if a.kind == &"queen":
			queens += 1
		elif a.kind == &"worker":
			workers += 1
		assert_true(_walkable(f, a.pos), "ant starts on the surface at %s" % a.pos)
	assert_eq(queens, 1)
	assert_eq(workers, 5)
	assert_eq(f.soil.width, 232)
	assert_eq(f.soil.height, 96)


func test_advance_runs_whole_steps() -> void:
	var f := _farm()
	assert_eq(f.advance(1.0, 1), 10, "1 s at 1x = 10 steps")
	assert_eq(f.advance(0.05, 1), 0, "half a step waits")
	assert_eq(f.advance(0.05, 1), 1, "the leftover half is kept")
	assert_eq(f.advance(0.1, 10), 10, "0.1 s at 10x = 10 steps")
	assert_eq(f.steps, 21)


func test_long_gap_does_not_race() -> void:
	var f := _farm()
	var ran := f.advance(3600.0, 1)
	assert_true(ran <= 10, "an hour-long gap runs at most 1 s of steps (ran %d)" % ran)
	assert_eq(f.steps, ran)


func test_open_target() -> void:
	# 600 + 80 per adult (queen included), up to 25% of the soil.
	assert_eq(_farm(1, 5).open_target(), 600 + 80 * 6)
	assert_eq(_farm(1, 20).open_target(), 600 + 80 * 21)
	assert_eq(_farm(1, 80).open_target(), int(232 * 96 * 0.25))


func test_ants_move_and_stay_walkable() -> void:
	var f := _farm(3, 5)
	var start := []
	for a in f.ants:
		start.append(a.pos)
	var moved := false
	for i in 600:  # 60 s
		f.step()
		for a in f.ants:
			assert_true(_walkable(f, a.pos), "ant at %s is in soil" % a.pos)
	for i in f.ants.size():
		if f.ants[i].pos != start[i]:
			moved = true
	assert_true(moved, "some ant has moved in a minute")


func test_same_seed_same_farm() -> void:
	var a := _farm(7)
	var b := _farm(7)
	for i in 3000:
		a.step()
		b.step()
	assert_eq(_snapshot(a), _snapshot(b))


func test_speed_gives_same_result() -> void:
	# 600 s at 1x and 60 s at 10x, both fed 30 fps frames.
	var slow := _farm(11)
	var fast := _farm(11)
	for i in 18000:
		slow.advance(FRAME, 1)
	for i in 1800:
		fast.advance(FRAME, 10)
	assert_eq(slow.steps, 6000)
	assert_eq(fast.steps, 6000)
	assert_eq(_snapshot(slow), _snapshot(fast))
