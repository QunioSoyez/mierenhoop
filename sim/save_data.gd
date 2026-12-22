class_name SaveData
extends RefCounted
## Turns values into what a save holds, and back exactly (design §7). Godot's
## JSON gives every number back as a decimal and can change the last digit of a
## 64-bit one, so those go in as text. Vector2 parts are 32-bit and come
## through as plain numbers. No files here.


static func from_float(x: float) -> String:
	return PackedFloat64Array([x]).to_byte_array().hex_encode()


static func to_float(s: String) -> float:
	return s.hex_decode().to_float64_array()[0]


## A generator goes on exactly where it was.
static func from_rng(r: RandomNumberGenerator) -> Array:
	return [str(r.seed), str(r.state)]


static func set_rng(r: RandomNumberGenerator, saved: Array) -> void:
	r.seed = String(saved[0]).to_int()
	r.state = String(saved[1]).to_int()


static func to_ints(list: Array) -> Array[int]:
	var out: Array[int] = []
	for n in list:
		out.append(int(n))
	return out


static func to_names(list: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for n in list:
		out.append(StringName(n))
	return out


## Cells as [x, y, x, y, ...].
static func from_cells(cells: Array[Vector2i]) -> Array:
	var out := []
	for c in cells:
		out.append(c.x)
		out.append(c.y)
	return out


static func to_cells(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in range(0, list.size(), 2):
		out.append(Vector2i(int(list[i]), int(list[i + 1])))
	return out


## A route as [x, y, x, y, ...].
static func from_path(path: PackedVector2Array) -> Array:
	var out := []
	for p in path:
		out.append(p.x)
		out.append(p.y)
	return out


static func to_path(list: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, list.size(), 2):
		out.append(Vector2(list[i], list[i + 1]))
	return out
