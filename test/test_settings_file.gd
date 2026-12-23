extends GutTest
## Remembering the user's choices (Phase 4 step 2, design §7). Every test uses
## its own file, never the real settings.cfg.

const PATH := "user://test_settings_file.cfg"

var actions: FarmActions


func before_each() -> void:
	_clear()
	actions = FarmActions.new()


func after_all() -> void:
	_clear()


func _clear() -> void:
	for end: String in ["", ".tmp", ".bad"]:
		if FileAccess.file_exists(PATH + end):
			DirAccess.remove_absolute(PATH + end)


func _write(text: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _text(end := "") -> String:
	return FileAccess.get_file_as_string(PATH + end)


## Loads the file into fresh actions.
func _load() -> SettingsFile:
	actions = FarmActions.new()
	var s := SettingsFile.new(PATH)
	s.load_into(actions)
	return s


func _choices() -> Array:
	return [actions.px, actions.speed, actions.frame_color, actions.on_top,
			actions.auto_care, actions.panel_open, actions.ant_color]


const DEFAULTS := [4, 1, &"green", true, false, false, &"reddish_brown"]


func test_everything_comes_back() -> void:
	var s := SettingsFile.new(PATH)
	s.note(&"px", 2)
	s.note(&"speed", 5)
	s.note(&"frame_color", &"purple")
	s.note(&"ant_color", &"gold")
	s.note(&"on_top", false)
	s.note(&"auto_care", true)
	s.note(&"panel_open", true)
	s.note_position(Vector2i(-1500, 40))
	s.save_now()
	var again := _load()
	assert_eq(_choices(), [2, 5, &"purple", false, true, true, &"gold"])
	assert_true(again.has_position)
	assert_eq(again.position, Vector2i(-1500, 40))
	assert_false(FileAccess.file_exists(PATH + ".tmp"), "nothing left behind")


func test_what_was_loaded_is_kept_when_something_else_changes() -> void:
	var s := SettingsFile.new(PATH)
	s.note(&"px", 3)
	s.note_position(Vector2i(10, 20))
	s.save_now()
	s = _load()
	s.note(&"speed", 10)
	s.save_now()
	s = _load()
	assert_eq([actions.px, actions.speed, s.position], [3, 10, Vector2i(10, 20)])


func test_a_custom_frame_color_comes_back() -> void:
	var s := SettingsFile.new(PATH)
	s.note(&"frame_color", &"#ff69b4")
	s.save_now()
	_load()
	assert_eq(actions.frame_color, &"#ff69b4")


func test_no_file_gives_the_defaults_and_writes_nothing() -> void:
	var s := _load()
	assert_eq(_choices(), DEFAULTS)
	assert_false(s.has_position)
	s.update(10.0)
	s.save_now()
	assert_false(FileAccess.file_exists(PATH))


func test_the_starting_size_stays_until_one_is_picked() -> void:
	var s := SettingsFile.new(PATH)
	s.note(&"speed", 2)
	s.save_now()
	assert_false(_text().contains("size"))
	actions = FarmActions.new()
	actions.px = 3  # scale in tuning.cfg
	SettingsFile.new(PATH).load_into(actions)
	assert_eq([actions.px, actions.speed], [3, 2])


func test_a_bad_value_gets_its_default_and_the_rest_is_kept() -> void:
	var good := {"size": "2", "speed": "5", "frame_color": "\"red\"", "on_top": "false",
			"auto_care": "true", "panel_open": "true", "ant_color": "\"blue\"",
			"position": "Vector2i(5, 6)"}
	var bad := {
		"size": ["5", "0", "2.0", "\"2\"", "[2]"],
		"speed": ["0", "-1", "50", "3", "5.0", "\"fast\""],
		"frame_color": ["\"plaid\"", "7", "\"\"", "\"#fff\"", "\"#ff69bz\""],
		"on_top": ["0", "\"no\""],
		"auto_care": ["1", "\"yes\""],
		"panel_open": ["1", "\"yes\""],
		"ant_color": ["\"green\"", "7", "\"\""],
		"position": ["\"left\"", "Vector2(5, 6)", "12"],
	}
	var keys := good.keys()
	for key: String in bad:
		for value: String in bad[key]:
			var lines := good.duplicate()
			lines[key] = value
			_write("[window]\n" + "".join(lines.keys().map(
					func(k: String) -> String: return "%s=%s\n" % [k, lines[k]])))
			var s := _load()
			var want := [2, 5, &"red", false, true, true, &"blue"]
			var i := keys.find(key)
			if i < want.size():
				want[i] = DEFAULTS[i]
			assert_eq(_choices(), want, "%s=%s" % [key, value])
			assert_eq(s.has_position, key != "position", "%s=%s" % [key, value])
	assert_false(FileAccess.file_exists(PATH + ".bad"), "a bad value isn't a damaged file")


func test_an_unreadable_file_is_set_aside() -> void:
	var text := "[window]\nspeed=5\nsize=oops\n"
	_write(text)
	_load()
	assert_engine_error("Unexpected identifier")
	assert_eq(_choices(), DEFAULTS)
	assert_false(FileAccess.file_exists(PATH))
	assert_eq(_text(".bad"), text)


func test_garbage_is_set_aside_over_an_older_one() -> void:
	_write("first garbage")
	_load()
	_write("second garbage")
	var s := _load()
	assert_eq(_choices(), DEFAULTS)
	assert_eq(_text(".bad"), "second garbage")
	s.note(&"speed", 2)
	s.save_now()
	_load()
	assert_eq(actions.speed, 2, "and saving works again")


func test_an_empty_file_is_just_the_defaults() -> void:
	_write("")
	_load()
	assert_eq(_choices(), DEFAULTS)
	assert_false(FileAccess.file_exists(PATH + ".bad"))


func test_a_debug_speed_keeps_the_last_normal_one() -> void:
	var s := SettingsFile.new(PATH)
	s.note(&"speed", 5)
	s.note(&"speed", 50)
	s.save_now()
	_load()
	assert_eq(actions.speed, 5)


func test_hidden_is_not_saved() -> void:
	var s := SettingsFile.new(PATH)
	s.note(&"shown", false)
	s.save_now()
	assert_false(FileAccess.file_exists(PATH))


func test_start_with_windows_is_not_saved() -> void:
	var s := SettingsFile.new(PATH)
	s.note(&"autostart", true)
	s.save_now()
	assert_false(FileAccess.file_exists(PATH), "Windows keeps that one itself")


func test_quick_changes_make_one_write_half_a_second_later() -> void:
	var s := SettingsFile.new(PATH)
	for speed: int in [2, 5, 10]:
		s.note(&"speed", speed)
		s.update(0.3)
	assert_false(FileAccess.file_exists(PATH), "each change starts the wait again")
	s.update(0.3)
	assert_true(FileAccess.file_exists(PATH))
	DirAccess.remove_absolute(PATH)
	s.update(1.0)
	s.save_now()
	assert_false(FileAccess.file_exists(PATH), "nothing new to write")


func test_the_same_again_is_no_change() -> void:
	var s := SettingsFile.new(PATH)
	s.note(&"speed", 5)
	s.note_position(Vector2i(1, 2))
	s.save_now()
	DirAccess.remove_absolute(PATH)
	s.note(&"speed", 5)
	s.note_position(Vector2i(1, 2))
	s.save_now()
	assert_false(FileAccess.file_exists(PATH))


func test_a_place_in_the_top_left_corner_counts() -> void:
	var s := SettingsFile.new(PATH)
	s.note_position(Vector2i.ZERO)
	s.save_now()
	assert_true(_load().has_position)


func test_a_failed_write_warns_once_and_carries_on() -> void:
	var s := SettingsFile.new("user://no_such_folder/settings.cfg")
	s.note(&"speed", 5)
	s.save_now()
	s.note(&"speed", 2)
	s.save_now()
	assert_push_warning_count(1)
