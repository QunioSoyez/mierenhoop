extends GutTest
## Slow Farm tests, run on demand (plan Task 1.3 round 3):
## Godot --headless --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://test/slow -gexit
## These run hours of farm time. The normal run (-gdir=res://test) skips this
## folder, because GUT doesn't look in subfolders unless asked.

const MINUTE := 600  # steps
const HOUR := 36000  # steps


## Ants here never die of old age (Phase 2 round 4): these are digging and
## refilling tests, so the colony stays the size it starts at. Aging with a
## real colony is the long run's job (round 7).
func _farm(seed_value: int = 1, workers: int = 5) -> Farm:
	var t := TuningValues.new()
	t.start_workers = workers
	t.worker_hours = 1.0e6
	return Farm.new(seed_value, t)


func _unfinished_tunnels(f: Farm) -> int:
	var n := 0
	for id in f.tunnels.section_ids():
		if f.tunnels.kind_of(id) == &"tunnel" and not f.tunnels.is_retired(id) \
				and f.tunnels.remaining(id) > 0:
			n += 1
	return n


func test_open_space_follows_target() -> void:
	var f := _farm(8, 20)
	var most := 0.0  # furthest open space went past the target, as a share
	var most_waiting := 0
	for i in 6 * HOUR:
		f.step()
		if i % MINUTE == 0:
			# The target grows when another food or brood chamber is planned.
			most = maxf(most, float(f.soil.open_count()) / f.open_target())
			most_waiting = maxi(most_waiting, _unfinished_tunnels(f))
	var open := f.soil.open_count()
	var target := f.open_target()
	assert_true(absf(open - target) <= target * 0.1,
			"open %d is within 10%% of the target %d after 6 hours" % [open, target])
	assert_true(most <= 1.1, "open space never went far past the target (most %.2f x)" % most)
	# Planning keeps at most one unfinished tunnel per digger (plus the start connectors).
	assert_true(most_waiting <= f.max_diggers() + 3,
			"unfinished tunnels never pile up (most %d, diggers %d)" % [most_waiting, f.max_diggers()])

func test_every_farm_reaches_its_target() -> void:
	# These seeds ran out of room before new entrances were allowed.
	for seed_value in [9, 103, 113, 120]:
		var f := _farm(seed_value, 20)
		for i in 3 * HOUR:
			f.step()
		assert_gte(f.soil.open_count(), int(f.open_target() * 0.9),
				"seed %d: open %d after 3 hours, target %d" % [seed_value, f.soil.open_count(), f.open_target()])


const Checks := preload("res://test/farm_checks.gd")


func test_refill_keeps_everyone_free_full_colony() -> void:
	# 24 hours, 60 workers and the queen: reaches target, then keeps refilling.
	var f := _farm(21, 60)
	var r: Dictionary = Checks.run(f, 24 * HOUR)
	assert_eq(r.problems, [] as Array[String], "problems: %s" % [r.problems])
	assert_gte(Checks.retired_count(f), 6, "several side tunnels refilled (starts %s)" % [r.starts])
	var open := f.soil.open_count()
	var target := f.open_target()
	assert_true(absf(open - target) <= target * 0.1,
			"open %d is within 10%% of the target %d after 24 hours" % [open, target])
