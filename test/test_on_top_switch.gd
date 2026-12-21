extends GutTest
## Keeping Windows' "on top" in step with the user's choice (Phase 4 step 1,
## design §7). The Windows call itself is replaced by a list of what was asked.

var sw: OnTopSwitch
var calls: Array
var busy: bool


func before_each() -> void:
	calls = []
	busy = false
	sw = OnTopSwitch.new(func(hwnd: int, on: bool) -> void: calls.append([hwnd, on]),
			func() -> bool: return busy)


func test_nothing_to_do_at_the_start() -> void:
	sw.update(7, true)
	assert_eq(calls, [], "Godot opens the farm on top")


func test_each_change_is_one_call() -> void:
	for i in 3:
		sw.update(7, false)
	for i in 3:
		sw.update(7, true)
	assert_eq(calls, [[7, false], [7, true]])


func test_waits_for_the_last_call_to_finish() -> void:
	sw.update(7, false)
	busy = true
	sw.update(7, true)
	assert_eq(calls.size(), 1, "two at once could finish in the wrong order")
	busy = false
	sw.update(7, true)
	assert_eq(calls, [[7, false], [7, true]])


func test_flipping_back_while_busy_does_nothing_more() -> void:
	sw.update(7, false)
	busy = true
	sw.update(7, true)
	sw.update(7, false)
	busy = false
	sw.update(7, false)
	assert_eq(calls.size(), 1)


func test_off_is_done_again_after_godot_puts_it_on_top() -> void:
	sw.update(7, false)
	sw.godot_put_it_on_top()  # shown again (a new window) or restored
	sw.update(8, false)
	assert_eq(calls, [[7, false], [8, false]])


func test_on_needs_nothing_after_godot_puts_it_on_top() -> void:
	sw.godot_put_it_on_top()
	sw.update(8, true)
	assert_eq(calls, [])
