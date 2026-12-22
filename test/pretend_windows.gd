extends RefCounted
## Stands in for the Windows extension (MierWin) in tests: answers what a test
## says and only writes down what it's asked, so no test can touch the registry,
## a running farm or a real window. Not a test file itself.

var front := {"id": 0, "ours": false, "same_monitor": false, "full_screen": false}
var full: Array[int] = []  # windows that cover the farm's monitor
var looks := 0
var calls: Array = []  # every change asked for
var first := true  # no other copy is running
var called := false  # a second copy called
var run_values := {}  # pretend registry
var refuses := false  # the registry can't be changed


## `id` is the window in use now.
func use(id: int, same_monitor := true, ours := false) -> void:
	front = {"id": id, "ours": ours, "same_monitor": same_monitor, "full_screen": id in full}


func front_window(_hwnd: int) -> Dictionary:
	looks += 1
	return front


func is_full_screen(app: int, _hwnd: int) -> bool:
	return app in full


func set_on_top(_hwnd: int, on: bool) -> bool:
	calls.append("on top" if on else "regular")
	return true


func put_behind(_hwnd: int, app: int) -> bool:
	calls.append("behind %d" % app)
	return true


func set_tool_window(_hwnd: int) -> bool:
	return true


func claim_single_instance(name: String) -> bool:
	calls.append("claim " + name)
	return first


func call_first_copy() -> bool:
	calls.append("call first copy")
	return true


func take_call() -> bool:
	var was := called
	called = false
	return was


func get_run_value(name: String) -> String:
	return run_values.get(name, "")


func set_run_value(name: String, command: String) -> bool:
	if refuses:
		return false
	if command == "":
		run_values.erase(name)
	else:
		run_values[name] = command
	return true
