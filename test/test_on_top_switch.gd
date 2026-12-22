extends GutTest
## Keeping the farm on top, regular or behind a full-screen app, as the user's
## choice and FullScreenWatch say (Phase 4 steps 1 and 4, design §7).

const PretendWindows := preload("res://test/pretend_windows.gd")

var windows: PretendWindows
var sw: OnTopSwitch


func before_each() -> void:
	windows = PretendWindows.new()
	sw = OnTopSwitch.new(windows)


func test_nothing_to_do_at_the_start() -> void:
	sw.update(7, true)
	assert_eq(windows.calls, [], "Godot opens the farm on top")


func test_each_change_is_one_call() -> void:
	for i in 3:
		sw.update(7, false)
	for i in 3:
		sw.update(7, true)
	for i in 3:
		sw.update(7, true, 50)
	for i in 3:
		sw.update(7, true)
	assert_eq(windows.calls, ["regular", "on top", "behind 50", "on top"])


func test_from_one_app_to_another() -> void:
	sw.update(7, true, 50)
	sw.update(7, true, 51)
	assert_eq(windows.calls, ["behind 50", "behind 51"])


func test_a_regular_farm_is_never_put_behind() -> void:
	sw.update(7, false, 50)
	assert_eq(windows.calls, ["regular"])


func test_switched_off_while_behind() -> void:
	sw.update(7, true, 50)
	sw.update(7, false, 50)
	assert_eq(windows.calls, ["behind 50", "regular"])


func test_the_choice_is_put_back_after_godot_puts_it_on_top() -> void:
	sw.update(7, false)
	sw.godot_put_it_on_top()  # shown again (a new window) or restored
	sw.update(8, false)
	sw.update(8, true, 50)
	sw.godot_put_it_on_top()  # the control panel opened
	sw.update(8, true, 50)
	assert_eq(windows.calls, ["regular", "regular", "behind 50", "behind 50"])


func test_on_needs_nothing_after_godot_puts_it_on_top() -> void:
	sw.godot_put_it_on_top()
	sw.update(8, true)
	assert_eq(windows.calls, [])
