extends GutTest
## The Custom hex box (Phase 5, design §6): only a good code changes the color.

const FARM := Rect2i(100, 100, 512, 352)  # Small

var box: HexBox


func before_each() -> void:
	box = HexBox.new()
	add_child_autofree(box)
	watch_signals(box)
	box.ask(&"green", FARM)


func _key(key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	box.window_input.emit(e)


func test_opens_with_the_current_color_ready_to_type_over() -> void:
	assert_true(box.visible)
	assert_true(box.field.has_focus())
	assert_eq(box.field.text, "#2f9a4e", "a preset shows its own code")
	assert_eq(box.field.get_selected_text(), "#2f9a4e")
	assert_true(FARM.encloses(Rect2i(box.position, box.size)))
	box.ask(&"#ff69b4", FARM)
	assert_eq(box.field.text, "#ff69b4")


func test_ok_and_enter_pick_the_color() -> void:
	box.field.text = " FF69B4 "
	box.ok_button.pressed.emit()
	assert_false(box.visible)
	assert_signal_emitted_with_parameters(box, "picked", [&"#ff69b4"])
	box.ask(&"green", FARM)
	box.field.text = "#00ffff"
	box.field.text_submitted.emit(box.field.text)
	assert_false(box.visible)
	assert_signal_emitted_with_parameters(box, "picked", [&"#00ffff"])
	assert_signal_emit_count(box, "picked", 2)


func test_cancel_and_escape_change_nothing() -> void:
	box.field.text = "#ff69b4"
	box.cancel_button.pressed.emit()
	assert_false(box.visible)
	box.ask(&"green", FARM)
	box.field.text = "#ff69b4"
	_key(KEY_ESCAPE)
	assert_false(box.visible)
	assert_signal_not_emitted(box, "picked")


func test_a_bad_code_is_explained_and_the_box_stays() -> void:
	assert_eq(box.problem.text, "")
	var size := box.size
	box.field.text = "pink"
	box.ok_button.pressed.emit()
	assert_true(box.visible)
	assert_eq(box.problem.text, "Use 6 digits, like #2f9a4e")
	assert_eq(box.field.text, "pink", "what was typed can be fixed")
	assert_signal_not_emitted(box, "picked")
	assert_eq(Vector2i(box.get_contents_minimum_size().ceil()), size, "the message has room")
	box.ask(&"green", FARM)
	assert_eq(box.problem.text, "", "gone the next time")
