extends GutTest
## Slow trouble test, run on demand with the other slow tests (plan Phase 2
## round 5, design §5.6-§5.7): a real colony, grown with care, is left alone
## until it's down to the queen and the 5 protected workers, then cared for.
## It must be back to 50 or more (adults and young) within 6 hours. Aging is
## on here, unlike test_farm_slow.gd.

const MINUTE := 600  # steps
const HOUR := 36000  # steps


## Care as the long-run test gives it: the buttons' rule, once a farm minute.
static func _care(f: Farm) -> void:
	if f.needs_feed():
		f.feed()
	if f.needs_clean():
		f.clean()


func test_a_neglected_colony_recovers_within_6_hours_of_care() -> void:
	for seed_value in [31, 32, 33]:
		var t := TuningValues.new()
		t.start_workers = 20
		var f := Farm.new(seed_value, t)
		f.dig_start_now()
		# Grow it with care.
		for i in 5 * HOUR:
			if i % MINUTE == 0:
				_care(f)
			f.step()
		var grown := f.colony_size()
		# Neglect: no care until only the queen and 5 workers are left.
		var neglected := -1
		for i in 40 * HOUR:
			f.step()
			if i % MINUTE == 0 and f.ants.size() == 1 + t.keep_workers and f.colony.young.is_empty():
				neglected = i
				break
		assert_gt(neglected, 0, "seed %d: down to the queen and 5 workers within 40 hours" % seed_value)
		if neglected < 0:
			continue
		assert_eq(f.worker_count(), t.keep_workers, "seed %d: 5 workers left" % seed_value)
		var open_left := f.soil.open_count()
		var target_left := f.open_target()
		# Care until it's back.
		var reached := -1
		for i in 6 * HOUR:
			if i % MINUTE == 0:
				_care(f)
			f.step()
			if reached < 0 and f.colony_size() >= 50 and not f.in_trouble():
				reached = i
		gut.p("seed %d: %d after 5 h of care; down to queen + 5 after %.1f h of neglect (open %d, target %d); back to 50 after %.0f min (open %d, target %d)" % [
				seed_value, grown, neglected / float(HOUR), open_left, target_left,
				reached / float(MINUTE), f.soil.open_count(), f.open_target()])
		assert_gt(reached, 0, "seed %d: back to 50 or more within 6 hours of care" % seed_value)
		assert_false(f.in_trouble(), "seed %d: no trouble at the end" % seed_value)
