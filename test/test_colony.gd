extends GutTest
## A whole colony with care, from a new farm (plan Phase 2 round 7, design §9):
## the long-run checks (farm_checks.gd, ColonyWatch) over 6 hours of farm time.
## The 5 x 24-hour version is in test\slow\test_colony_slow.gd.

const Checks := preload("res://test/farm_checks.gd")
const HOUR := 36000  # steps


func test_a_cared_for_colony_runs_6_hours() -> void:
	var f := Farm.new(41, TuningValues.new())
	var w: Checks.ColonyWatch = Checks.colony(f, 6 * HOUR)
	for line in w.log:
		gut.p(line)
	assert_eq(w.problems, [] as Array[String], "problems: %s" % [w.problems])
	assert_gte(f.colony_size(), 50, "the colony is nearly full after 6 hours")
