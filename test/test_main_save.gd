extends GutTest
## Quitting and starting again (Phase 4 step 3c, design §7): the farm comes back
## as it was. Runs the real main.gd with its own save and settings files.

const Main := preload("res://test/main_for_tests.gd")
const BAK := Main.SAVE + ".bak"

var main: Main
var _fps := Engine.max_fps


func before_each() -> void:
	Main.clear()
	main = _start()


func after_each() -> void:
	Engine.max_fps = _fps


func after_all() -> void:
	Main.clear()


func _start() -> Main:
	var m := Main.new()
	add_child_autofree(m)
	m.set_process(false)
	return m


## A new start, after quitting or (`quit` = false) being ended by Windows.
func _restart(quit: bool = true) -> void:
	if quit:
		main._save_on_quit()
	main.free()
	main = _start()


func _steps(n: int) -> void:
	for i in n:
		main.farm.step()


func _spoil(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("damaged")
	f.close()


func test_the_same_farm_comes_back() -> void:
	_steps(3000)
	var before := main.farm.to_dict()
	var seed_value := main.farm.rng.seed
	_restart()
	assert_eq(main.farm.to_dict(), before, "and no time was caught up")
	assert_eq(main.view.farm, main.farm)
	assert_eq(main.control_panel.view.farm, main.farm)
	assert_eq(main.panel.seed_value, seed_value)
	assert_false(main.notice.visible)


func test_saved_every_minute() -> void:
	for i in 59:
		main._process(1.0)
	assert_false(FileAccess.file_exists(Main.SAVE))
	main._process(1.0)
	assert_true(FileAccess.file_exists(Main.SAVE))
	var saved := main.farm.to_dict()
	for i in 30:
		main._process(1.0)
	assert_false(FileAccess.file_exists(BAK), "not again yet")
	_restart(false)
	assert_eq(main.farm.to_dict(), saved)


func test_a_hidden_farm_is_saved_too() -> void:
	main.actions.set_shown(false)
	await wait_process_frames(2)  # it's deferred
	assert_false(main.win.visible)
	main._process(61.0)
	assert_true(FileAccess.file_exists(Main.SAVE))


func test_new_farm_is_saved_at_once_and_keeps_the_old_one() -> void:
	_steps(50)
	var old := main.farm.to_dict()
	main.new_farm_box.confirmed.emit()
	var new_one := main.farm.to_dict()
	assert_ne(new_one.rngs, old.rngs)
	_restart(false)
	assert_eq(main.farm.to_dict(), new_one)
	assert_eq(SaveFile.new(Main.PREVIOUS).read(main.tuning).to_dict(), old)


func test_the_backup_is_used_without_a_word() -> void:
	main._save_farm()
	_steps(50)
	main._save_farm()
	_spoil(Main.SAVE)
	_restart(false)
	assert_eq(main.farm.steps, 0)
	assert_false(main.notice.visible)


func test_both_files_bad_starts_a_new_farm_and_says_so() -> void:
	_steps(50)
	_spoil(Main.SAVE)
	_spoil(BAK)
	_restart(false)
	await wait_process_frames(2)  # the box opens once the farm is there
	assert_eq(main.farm.steps, 0)
	assert_true(main.notice.visible)
	assert_string_contains(main.notice.text_label.text, "couldn't be loaded")
	main._process(61.0)
	assert_true(FileAccess.file_exists(Main.SAVE), "the new one is saved")


func test_the_first_start_says_nothing() -> void:
	await wait_process_frames(2)
	assert_false(main.notice.visible)


func test_dev_runs_have_their_own_save() -> void:
	var real: Node = autofree(preload("res://main/main.gd").new())
	assert_eq(real._save_path(), "user://save-dev.json", "tests are dev runs")
