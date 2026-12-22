extends GutTest
## The farm's save file (Phase 4 step 3b, design §7): safe to write, falls back
## to the save before, and never throws away a file it can't use.

const DIR := "user://test_saves"
const PATH := DIR + "/save-dev.json"
const BAK := PATH + ".bak"
const PREVIOUS := DIR + "/previous-farm-dev.json"

var t := TuningValues.new()


## Its renames stop working after `left` of them, like a shutdown at that point
## or a file Windows won't let go of.
class Failing:
	extends SaveFile
	var left := 0

	func _rename(from: String, to: String) -> Error:
		if left <= 0:
			return ERR_FILE_NO_PERMISSION
		left -= 1
		return super(from, to)


func before_each() -> void:
	_clear()
	DirAccess.make_dir_absolute(DIR)


func after_all() -> void:
	_clear()


func _clear() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for f in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR + "/" + f)
		DirAccess.remove_absolute(DIR)


func _files() -> Array:
	return Array(DirAccess.get_files_at(DIR))


func _kept() -> Array:
	return _files().filter(func(f: String) -> bool: return "-kept-" in f)


func _farm(steps: int, seed_value: int = 5) -> Farm:
	var f := Farm.new(seed_value, t)
	for i in steps:
		f.step()
	return f


func _spoil(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


## Two saves, 10 and 20 steps in: the save and its .bak.
func _two_saves() -> void:
	var s := SaveFile.new(PATH)
	assert_true(s.write(_farm(10)))
	assert_true(s.write(_farm(20)))


func test_there_and_back() -> void:
	var f := _farm(300)
	assert_true(SaveFile.new(PATH).write(f))
	var s := SaveFile.new(PATH)
	assert_eq(s.read(t).to_dict(), f.to_dict())
	assert_eq(s.problem, &"")
	assert_true(s.can_save)
	assert_eq(_files(), ["save-dev.json"], "no .tmp left, no .bak yet")


func test_the_bak_is_the_save_before() -> void:
	_two_saves()
	DirAccess.remove_absolute(PATH)
	assert_eq(SaveFile.new(PATH).read(t).steps, 10)


func test_no_save_is_no_problem() -> void:
	var s := SaveFile.new(PATH)
	assert_null(s.read(t))
	assert_eq(s.problem, &"")
	assert_true(s.can_save)


func test_a_damaged_save_falls_back_and_is_kept() -> void:
	_two_saves()
	var good := FileAccess.get_file_as_bytes(PATH)
	var changed := good.duplicate()
	changed[good.size() / 2] = 49 if changed[good.size() / 2] != 49 else 50
	var bad_header := good.duplicate()
	bad_header[0] = 0
	var damaged := {
		"cut off": good.slice(0, good.size() / 2), "one letter changed": changed,
		"empty": PackedByteArray(), "zeros": good.duplicate(), "bad header": bad_header,
		"garbage": PackedByteArray([255, 254, 10, 200, 0, 7]),
		"other text": "hello\nthere".to_ascii_buffer(), "other JSON": "[1]\n{}".to_ascii_buffer(),
		"an empty header": "{}\n{}".to_ascii_buffer()}
	damaged["zeros"].fill(0)
	var n := 0
	for what: String in damaged:
		_spoil(PATH, damaged[what])
		var s := SaveFile.new(PATH)
		var f := s.read(t)
		n += 1
		if f == null:
			fail_test(what + ": the backup wasn't used")
			continue
		assert_eq(f.steps, 10, what)
		assert_eq(s.problem, &"", what)
		assert_eq(_kept().size(), n, what + ": kept beside the earlier ones")
		assert_true(s.write(f), what)
		assert_eq(SaveFile.new(PATH).read(t).steps, 10, what + ": saved again")
		assert_true(FileAccess.file_exists(BAK), what + ": the good backup is still there")


func test_both_damaged_keeps_both() -> void:
	_two_saves()
	_spoil(PATH, "one".to_ascii_buffer())
	_spoil(BAK, "two".to_ascii_buffer())
	var s := SaveFile.new(PATH)
	assert_null(s.read(t))
	assert_eq(s.problem, &"damaged")
	assert_true(s.can_save, "a new farm can be saved")
	assert_eq(_files().size(), 2)
	var texts := _kept().map(func(f: String) -> String: return FileAccess.get_file_as_string(DIR + "/" + f))
	texts.sort()
	assert_eq(texts, ["one", "two"])


func test_another_soil_size_is_refused_and_kept() -> void:
	SaveFile.new(PATH).write(_farm(10))
	var other := TuningValues.new()
	other.soil_width = 200
	var s := SaveFile.new(PATH)
	assert_null(s.read(other))
	assert_eq(s.problem, &"size")
	assert_eq(_kept().size(), 1)
	DirAccess.rename_absolute(DIR + "/" + _kept()[0], PATH)
	assert_eq(SaveFile.new(PATH).read(t).steps, 10, "still good for the old size")


func test_a_newer_format_is_refused_and_kept() -> void:
	SaveFile.new(PATH).write(_farm(10))
	var text := FileAccess.get_file_as_string(PATH)
	var newer := text.replace('"format":%d' % SaveFile.FORMAT, '"format":%d' % (SaveFile.FORMAT + 1))
	assert_ne(newer, text)
	_spoil(PATH, newer.to_ascii_buffer())
	var s := SaveFile.new(PATH)
	assert_null(s.read(t))
	assert_eq(s.problem, &"newer")
	assert_eq(_kept().size(), 1)


func test_a_shutdown_while_saving_leaves_a_farm() -> void:
	for renames in 2:
		_clear()
		DirAccess.make_dir_absolute(DIR)
		_two_saves()
		var cut := Failing.new(PATH)
		cut.left = renames
		assert_false(cut.write(_farm(30)))
		var s := SaveFile.new(PATH)
		assert_eq(s.read(t).steps, 20, "after %d renames" % renames)
		assert_eq(s.problem, &"")
		assert_eq(_kept(), [])
		assert_true(s.write(_farm(40)))
		assert_eq(SaveFile.new(PATH).read(t).steps, 40, "and it saves again")


func test_a_half_written_tmp_is_ignored() -> void:
	_two_saves()
	_spoil(PATH + ".tmp", "half".to_ascii_buffer())
	assert_eq(SaveFile.new(PATH).read(t).steps, 20)


## Else the next save would wipe out the file, or push it over a good backup.
func test_a_bad_file_that_cannot_be_moved_stops_saving() -> void:
	_two_saves()
	_spoil(PATH, "bad".to_ascii_buffer())
	var s := Failing.new(PATH)
	assert_eq(s.read(t).steps, 10, "the backup still loads")
	assert_false(s.can_save)
	s.left = 99
	assert_false(s.write(_farm(30)))
	s.start_over(_farm(30), _farm(0))
	assert_eq(FileAccess.get_file_as_string(PATH), "bad")
	assert_eq(_files().size(), 2)


func test_a_failed_save_warns_once_and_later_ones_work() -> void:
	var s := SaveFile.new(DIR + "/missing/save.json")
	assert_false(s.write(_farm(1)))
	assert_false(s.write(_farm(2)))
	assert_push_warning_count(1)
	DirAccess.make_dir_absolute(DIR + "/missing")
	assert_true(s.write(_farm(3)))
	DirAccess.remove_absolute(DIR + "/missing/save.json")
	DirAccess.remove_absolute(DIR + "/missing/save.json.bak")
	DirAccess.remove_absolute(DIR + "/missing")


func test_start_over_keeps_the_old_farm_as_it_is_now() -> void:
	_two_saves()
	var old := _farm(35)
	assert_true(SaveFile.new(PATH).start_over(old, _farm(0, 9)))
	assert_eq(_files(), ["previous-farm-dev.json", "save-dev.json"], "and no .bak of the old one")
	assert_eq(SaveFile.new(PATH).read(t).to_dict(), _farm(0, 9).to_dict())
	assert_eq(SaveFile.new(PREVIOUS).read(t).to_dict(), old.to_dict(), "it can be put back")


func test_only_the_last_old_farm_is_kept() -> void:
	var s := SaveFile.new(PATH)
	s.start_over(_farm(5), _farm(0))
	s.start_over(_farm(6), _farm(0))
	assert_eq(_files(), ["previous-farm-dev.json", "save-dev.json"])
	assert_eq(SaveFile.new(PREVIOUS).read(t).steps, 6)


func test_the_release_names() -> void:
	SaveFile.new(DIR + "/save.json").start_over(_farm(5), _farm(0))
	assert_eq(_files(), ["previous-farm.json", "save.json"])
