extends GutTest
## The message about a save that couldn't be used (Phase 4 step 3c).

var box: NoticeBox


func before_each() -> void:
	box = NoticeBox.new()
	add_child_autofree(box)


func _about(problem: StringName, loaded: bool, can_save: bool) -> String:
	var s := SaveFile.new("user://unused.json")
	s.problem = problem
	s.can_save = can_save
	return NoticeBox.about_save(s, loaded)


func test_nothing_to_tell() -> void:
	assert_eq(_about(&"", false, true), "", "the very first start")
	assert_eq(_about(&"", true, true), "", "loaded, maybe from the backup")


func test_each_problem_has_its_own_text() -> void:
	assert_string_contains(_about(&"damaged", false, true), "couldn't be loaded")
	assert_string_contains(_about(&"damaged", false, true), "damaged files were kept")
	assert_string_contains(_about(&"size", false, true), "different soil size")
	assert_string_contains(_about(&"newer", false, true), "newer version")
	for p: StringName in [&"damaged", &"size", &"newer"]:
		assert_string_contains(_about(p, false, true), "A new one has been started")
		assert_string_contains(_about(p, false, false), "won't be saved")
	assert_string_contains(_about(&"", true, false), "loaded from the backup")
	assert_string_contains(_about(&"", true, false), "won't be saved")


func test_the_longest_text_fits_over_a_small_farm() -> void:
	var farm := Rect2i(100, 100, 512, 352)
	box.say(_about(&"size", false, false), farm)
	assert_true(box.visible)
	assert_true(box.ok_button.has_focus(), "Enter closes it")
	assert_true(farm.encloses(Rect2i(box.position, box.size)), str(box.size))


func test_ok_and_escape_close_it() -> void:
	box.say("Hello", Rect2i(100, 100, 512, 352))
	box.ok_button.pressed.emit()
	assert_false(box.visible)
	box.say("Hello", Rect2i(100, 100, 512, 352))
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.pressed = true
	box.window_input.emit(e)
	assert_false(box.visible)
