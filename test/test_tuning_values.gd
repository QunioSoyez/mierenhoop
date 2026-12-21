extends GutTest
## Tuning values (plan Task 1.3): built-in defaults, overridden by tuning.cfg.
## Tests elsewhere use the defaults only, so editing tuning.cfg can't break them.

const FIXTURE := "res://test/fixtures/tuning_test.cfg"


func test_defaults_match_design() -> void:
	var t := TuningValues.new()
	assert_eq(t.soil_width, 232)
	assert_eq(t.soil_height, 96)
	assert_eq(t.max_mound, 15)
	assert_eq(t.tunnel_width, 4)
	assert_eq(t.chamber_width, 20)
	assert_eq(t.chamber_height, 9)
	assert_eq(t.start_workers, 5)
	assert_eq(t.open_base, 600)
	assert_eq(t.open_per_ant, 80)
	assert_almost_eq(t.open_max_share, 0.25, 0.0001)
	assert_almost_eq(t.worker_speed, 5.0, 0.0001)
	assert_almost_eq(t.queen_speed, 2.5, 0.0001)
	assert_almost_eq(t.wall_cost, 2.5, 0.0001)
	assert_eq(t.max_connector_points, 25)
	assert_almost_eq(t.dig_seconds, 2.0, 0.0001)
	assert_almost_eq(t.pellet_seconds, 1.0, 0.0001)
	assert_almost_eq(t.fill_seconds, 2.0, 0.0001)
	assert_almost_eq(t.refill_minutes, 30.0, 0.0001)
	assert_almost_eq(t.refill_jitter, 0.2, 0.0001)
	assert_almost_eq(t.refill_at_share, 0.9, 0.0001)
	assert_almost_eq(t.use_half_life_minutes, 120.0, 0.0001)


func test_reads_values_from_file() -> void:
	var t := TuningValues.from_file(FIXTURE)
	assert_eq(t.start_workers, 12)
	assert_almost_eq(t.wall_cost, 3.5, 0.0001)
	assert_eq(typeof(t.worker_speed), TYPE_FLOAT, "a whole number in the file still loads as a float")
	assert_almost_eq(t.worker_speed, 7.0, 0.0001)
	assert_eq(t.tunnel_width, 4, "keys not in the file keep their defaults")


func test_missing_file_gives_defaults() -> void:
	var t := TuningValues.from_file("res://test/fixtures/no_such_file.cfg")
	assert_eq(t.start_workers, 5)
	assert_almost_eq(t.worker_speed, 5.0, 0.0001)


func test_real_tuning_cfg_loads() -> void:
	var t := TuningValues.from_file("res://tuning.cfg")
	assert_eq(t.tunnel_width, 4)
	assert_eq(t.worker_width, 6)
	assert_eq(t.art_width, 256)
	assert_eq(t.max_connector_points, 25)
	assert_eq(t.drop_max_cells, 12)
	assert_almost_eq(t.digger_share, 1.0 / 3.0, 0.001)
	assert_eq(t.min_diggers, 3)
	assert_almost_eq(t.fill_seconds, 2.0, 0.0001)
	assert_almost_eq(t.refill_minutes, 30.0, 0.0001)
	assert_almost_eq(t.refill_jitter, 0.2, 0.0001)
	assert_almost_eq(t.refill_at_share, 0.9, 0.0001)
	assert_almost_eq(t.use_half_life_minutes, 120.0, 0.0001)


func test_every_key_is_in_tuning_cfg_with_its_default() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://tuning.cfg"), OK)
	var t := TuningValues.new()
	for section: String in TuningValues.KEYS:
		for key: String in TuningValues.KEYS[section]:
			assert_true(cfg.has_section_key(section, key), "[%s] %s is in tuning.cfg" % [section, key])
			if cfg.has_section_key(section, key) and key not in ["digger_share", "food_share"]:
				var v = type_convert(cfg.get_value(section, key), typeof(t.get(key)))
				assert_eq(v, t.get(key), "[%s] %s matches the built-in default" % [section, key])


func test_view_values() -> void:
	var t := TuningValues.new()
	assert_almost_eq(t.turn_seconds, 0.3, 0.0001)
	assert_almost_eq(t.turn_smooth_seconds, 0.15, 0.0001)
	var real := TuningValues.from_file("res://tuning.cfg")
	assert_almost_eq(real.turn_seconds, 0.3, 0.0001, "tuning.cfg [view] is read")
	assert_almost_eq(real.turn_smooth_seconds, 0.15, 0.0001)
