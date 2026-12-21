class_name FarmStatus
extends RefCounted
## The gray status line at the top of the menu (design §6), for example
## "42 ants · 3 eggs · needs cleaning". Ants are the queen, workers and drones;
## zeros are left out. A need shows when its lamp on the base lights up, and
## turns into a stronger word once it's trouble ("hungry", "dirty").

const DOT := " · "


static func text(farm: Farm) -> String:
	var eggs := 0
	for y in farm.colony.young:
		if y.stage == &"egg":
			eggs += 1
	var larvae := farm.colony.young.size() - eggs
	var parts: Array[String] = [_count(farm.ants.size(), "ant", "ants")]
	if eggs > 0:
		parts.append(_count(eggs, "egg", "eggs"))
	if larvae > 0:
		parts.append(_count(larvae, "larva", "larvae"))
	if farm.hungry():
		parts.append("hungry")
	elif farm.needs_feed():
		parts.append("needs feeding")
	if farm.dirty():
		parts.append("dirty")
	elif farm.needs_clean():
		parts.append("needs cleaning")
	return DOT.join(parts)


static func _count(n: int, one: String, many: String) -> String:
	return "%d %s" % [n, one if n == 1 else many]
