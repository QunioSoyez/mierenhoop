extends GutTest
## Slow colony test, run on demand with the other slow tests (plan Phase 2
## round 7, design §9): 5 new farms, each 24 hours of farm time with care
## (Feed and Clean pressed when they light up, once a farm minute), with the
## long-run checks in farm_checks.gd (ColonyWatch). The 6-hour version is in
## the normal run (test\test_colony.gd); two weeks is tools\long_run.gd.

const Checks := preload("res://test/farm_checks.gd")
const HOUR := 36000  # steps
const SEEDS := [51, 52, 53, 54, 55]


func test_cared_for_colonies_run_24_hours() -> void:
	for seed_value in SEEDS:
		var f := Farm.new(seed_value, TuningValues.new())
		var full := -1  # first hour with 50 or more
		var w: Checks.ColonyWatch = Checks.colony(f, 24 * HOUR)
		for k in w.log.size():
			if full < 0 and w.log[k].contains(" in colony") and _size_of(w.log[k]) >= 50:
				full = k + 1
		gut.p("seed %d: 50+ by hour %d, most %d, fewest workers %d, worst open %.0f%% off target; %s" % [
				seed_value, full, w.most_size, w.fewest_workers, w.worst_open * 100.0,
				w.log[w.log.size() - 1] if not w.log.is_empty() else "no log"])
		assert_eq(w.problems, [] as Array[String], "seed %d problems: %s" % [seed_value, w.problems])
		assert_true(full > 0 and full <= 8, "seed %d: 50 or more within 8 hours (hour %d)" % [seed_value, full])
		assert_eq(w.log.size(), 24, "seed %d: ran the whole 24 hours" % seed_value)


## The colony size from a ColonyWatch hour line ("hour 5: 59 in colony ...").
static func _size_of(line: String) -> int:
	return line.get_slice(": ", 1).get_slice(" ", 0).to_int()
