class_name SaveFile
extends RefCounted
## Keeps the farm in a file (design §7). Only reads and writes: main.gd says
## when. Two lines of text: a short header (format, soil size, checksum of the
## second line), then Farm.to_dict() as JSON. The save before is kept as .bak.
## A file that can't be used is renamed to ...-kept-<date>-<time>.json, never
## overwritten or deleted.

## Goes up when an older app couldn't read the new files.
const FORMAT := 1

## Why read() gave no farm: &"damaged", &"size" (another soil size), &"newer"
## (made by a newer version), or &"" (nothing was saved yet).
var problem: StringName = &""
## False once an unusable file couldn't be moved aside: saving would lose it.
var can_save := true
var _path: String
var _warned := false


func _init(path: String) -> void:
	_path = path


## The saved farm, or the one from .bak, or null (see `problem`).
func read(t: TuningValues) -> Farm:
	problem = &""
	for path: String in [_path, _path + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var data: Variant = _data_in(path, t)
		if data is Dictionary:
			if problem != &"":
				print("%s couldn't be used (%s); loaded the backup." % [_path, problem])
				problem = &""
			return Farm.from_dict(data, t)
		if problem == &"":
			problem = data
		_keep(path)
	return null


## Writes a .tmp first, so a shutdown at any point leaves a whole save.
func write(farm: Farm) -> bool:
	if not can_save:
		return false
	var err := _write_text(_path + ".tmp", farm)
	if err == OK and FileAccess.file_exists(_path):
		err = _rename(_path, _path + ".bak")
	if err == OK:
		err = _rename(_path + ".tmp", _path)
	return _worked(err, _path)


## New farm: saves `new` right away and keeps `old`, as it is now, as
## previous-farm.json (previous-farm-dev.json beside save-dev.json). The .bak
## goes, or a damaged save would bring the old farm back.
func start_over(old: Farm, new: Farm) -> bool:
	if not can_save:
		return false
	var previous := _path.get_base_dir().path_join(_path.get_file().replace("save", "previous-farm"))
	var err := _write_text(previous + ".tmp", old)
	if err == OK:
		err = _rename(previous + ".tmp", previous)
	_worked(err, previous)
	if not write(new):
		return false
	if FileAccess.file_exists(_path + ".bak"):
		DirAccess.remove_absolute(_path + ".bak")
	return true


func _write_text(path: String, farm: Farm) -> Error:
	var text := JSON.stringify(farm.to_dict(), "", false, true)
	var header := {app = "Mierenhoop", format = FORMAT,
			soil = [farm.soil.width, farm.soil.height], sha256 = text.sha256_text()}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(header, "", false) + "\n" + text)
	file.flush()
	var err := file.get_error()
	file.close()
	return err


## What Farm.from_dict() needs, or why not (as in `problem`).
func _data_in(path: String, t: TuningValues) -> Variant:
	var bytes := FileAccess.get_file_as_bytes(path)
	var end := bytes.find(10)
	if end < 0:
		return &"damaged"
	var header: Variant = _parse(bytes.slice(0, end))
	if not (header is Dictionary and header.get("format") is float and header.get("soil") is Array
			and header.get("sha256") is String):
		return &"damaged"
	if header.format > FORMAT:
		return &"newer"
	var text := bytes.slice(end + 1)
	if text.is_empty() or _sha256(text) != header.sha256:
		return &"damaged"
	if header.soil != [float(t.soil_width), float(t.soil_height)]:
		return &"size"
	var data: Variant = _parse(text)
	return data if data is Dictionary else &"damaged"


## Null for anything that isn't JSON. Everything saved is plain ASCII, and
## Godot complains about other bytes, so those are turned away first.
static func _parse(bytes: PackedByteArray) -> Variant:
	for b in bytes:
		if b < 32 or b > 126:
			return null
	var json := JSON.new()
	return json.data if json.parse(bytes.get_string_from_ascii()) == OK else null


static func _sha256(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()


## Moves a file that can't be used out of the way, under a name that's free.
func _keep(path: String) -> void:
	var when := Time.get_datetime_string_from_system().replace("T", "-").replace(":", "")
	var stem := "%s-kept-%s" % [_path.get_basename(), when]
	var to := stem + ".json"
	var n := 2
	while FileAccess.file_exists(to):
		to = "%s-%d.json" % [stem, n]
		n += 1
	if _rename(path, to) == OK:
		print("%s couldn't be used; kept as %s." % [path, to.get_file()])
	else:
		can_save = false
		push_warning("%s couldn't be used or moved aside, so nothing is saved this time." % path)


## Warns the first time only.
func _worked(err: Error, path: String) -> bool:
	if err != OK and not _warned:
		_warned = true
		push_warning("Couldn't save %s: %s." % [path, error_string(err)])
	return err == OK


func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(from, to)
