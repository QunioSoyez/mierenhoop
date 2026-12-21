extends GutTest
## The "Start a new farm?" box: only its New farm button says yes.

var box: NewFarmBox


func before_each() -> void:
	box = NewFarmBox.new()
	add_child_autofree(box)
	watch_signals(box)
	box.open(Rect2i(100, 100, 1024, 704))


func test_opens_over_the_farm_with_cancel_chosen() -> void:
	assert_true(box.visible)
	assert_true(box.cancel_button.has_focus(), "Enter cancels")
	assert_true(Rect2i(100, 100, 1024, 704).encloses(Rect2i(box.position, box.size)))


func test_cancel_keeps_the_farm() -> void:
	box.cancel_button.pressed.emit()
	assert_false(box.visible)
	assert_signal_not_emitted(box, "confirmed")


func test_escape_keeps_the_farm() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.pressed = true
	box.window_input.emit(e)
	assert_false(box.visible)
	assert_signal_not_emitted(box, "confirmed")


func test_new_farm_says_yes_once() -> void:
	box.new_button.pressed.emit()
	assert_false(box.visible)
	assert_signal_emit_count(box, "confirmed", 1)
