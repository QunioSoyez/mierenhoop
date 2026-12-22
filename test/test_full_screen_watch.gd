extends GutTest
## When the farm goes behind a full-screen app and when it comes back (Phase 4
## step 4, design §7). Windows' answers come from a pretend extension.

const FARM := 7
const VIDEO := 50
const GAME := 51


class PretendWindows:
	extends RefCounted
	var front := {"id": 0, "ours": false, "same_monitor": false, "full_screen": false}
	var full: Array[int] = []  # windows that cover the farm's monitor
	var looks := 0

	func use(id: int, same_monitor := true, ours := false) -> void:
		front = {"id": id, "ours": ours, "same_monitor": same_monitor, "full_screen": id in full}

	func front_window(_hwnd: int) -> Dictionary:
		looks += 1
		return front

	func is_full_screen(app: int, _hwnd: int) -> bool:
		return app in full


var windows: PretendWindows
var watch: FullScreenWatch


func before_each() -> void:
	windows = PretendWindows.new()
	watch = FullScreenWatch.new(windows)


func _look() -> int:
	watch.update(FullScreenWatch.EVERY, FARM)
	return watch.app


func _start_video() -> void:
	windows.full = [VIDEO]
	windows.use(VIDEO)
	assert_eq(_look(), VIDEO, "behind the video")


func test_nothing_full_screen() -> void:
	assert_eq(_look(), 0, "no window in use at all")
	windows.use(3)
	assert_eq(_look(), 0, "a normal window")
	windows.use(FARM, true, true)
	assert_eq(_look(), 0, "the farm itself")


func test_behind_a_full_screen_app_and_back_when_it_ends() -> void:
	_start_video()
	assert_eq(_look(), VIDEO, "and it stays there")
	windows.full = []  # left full-screen; still in use
	windows.use(VIDEO)
	assert_eq(_look(), 0)


func test_full_screen_on_another_monitor_changes_nothing() -> void:
	windows.use(VIDEO, false)  # doesn't cover the farm's monitor
	assert_eq(_look(), 0)


func test_stays_behind_while_another_monitor_is_used() -> void:
	_start_video()
	windows.use(3, false)
	assert_eq(_look(), VIDEO)
	windows.front.id = 0  # nothing in use for a moment
	assert_eq(_look(), VIDEO)


func test_back_when_the_app_closes_while_another_monitor_is_used() -> void:
	_start_video()
	windows.use(3, false)
	windows.full = []  # closed, minimized or no longer full-screen
	assert_eq(_look(), 0)


func test_back_when_a_normal_window_is_used_on_the_farms_monitor() -> void:
	_start_video()
	windows.use(3)
	assert_eq(_look(), 0, "over the video, which is still full-screen")
	windows.use(VIDEO)
	assert_eq(_look(), VIDEO, "back to the video")


func test_back_when_the_farm_is_used() -> void:
	_start_video()
	windows.use(FARM, true, true)
	assert_eq(_look(), 0)


func test_a_second_full_screen_app_takes_over() -> void:
	_start_video()
	windows.full = [VIDEO, GAME]
	windows.use(GAME)
	assert_eq(_look(), GAME)


func test_looks_once_a_second() -> void:
	for i in 100:
		watch.update(0.1, FARM)
	assert_between(windows.looks, 9, 11)


func test_stop_forgets_the_app_and_waits_before_looking_again() -> void:
	_start_video()
	windows.looks = 0
	watch.stop()
	assert_eq(watch.app, 0)
	watch.update(0.1, FARM)
	assert_eq(windows.looks, 0, "a farm just called up isn't sent straight back")
	assert_eq(_look(), VIDEO, "but it is once the video is used again")
