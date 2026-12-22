extends RefCounted
## Compares two farms variable by variable, for the save tests. Not a test file
## itself. It walks through every script variable it can reach, so one added
## later is compared too, unless it's listed here.

## "Class.variable" -> why it may differ after loading.
const SKIP := {
	"Farm.greeted_now": "only for the current step",
	"Farm._trouble_now": "worked out at the start of each step",
	"Farm._met": "keyed by Godot's object numbers; see _met()",
	"Farm.tuning": "given when loading",
	"Jobs._farm": "the farm itself", "Jobs.farm": "the farm itself",
	"Jobs.pool_limits": "made by Farm._add_jobs()",
	"Jobs._count": "see _counts()",
	"JobKind._farm": "the farm itself", "JobKind.farm": "the farm itself",
	"JobKind.jobs": "the farm's own",
	"JobDig.digger_of": "see _diggers()",
	"Tunnels._walk": "see _walk()",
	"Tunnels._points": "see _sections()", "Tunnels._cells": "see _sections()",
	"Tunnels._use": "see _sections()", "Tunnels._links": "see _links()",
	"Tunnels._buckets": "see _lists()", "Tunnels._owner": "see _lists()",
}

var problems: Array[String] = []
var _twin := {}  # object of a -> its counterpart in b


## Every difference between farms `a` and `b` (empty = the same farm).
static func diff(a: Farm, b: Farm) -> Array[String]:
	var c := new()
	c._object(a, b, "farm")
	c._met(a, b)
	c._counts(a, b)
	c._diggers(a, b)
	c._sections(a.tunnels, b.tunnels)
	c._links(a.tunnels, b.tunnels)
	c._lists(a.tunnels._buckets, b.tunnels._buckets, "buckets")
	c._lists(a.tunnels._owner, b.tunnels._owner, "owner")
	c._walk(a.tunnels, b.tunnels)
	return c.problems


func _differs(where: String, a: Variant, b: Variant) -> void:
	if problems.size() < 20:
		problems.append("%s: %s / %s" % [where, str(a).left(80), str(b).left(80)])


func _value(a: Variant, b: Variant, where: String) -> void:
	if typeof(a) != typeof(b):
		_differs(where, a, b)
	elif a is Object:
		_object(a, b, where)
	elif a is Array:
		if a.size() != b.size() or a.get_typed_builtin() != b.get_typed_builtin():
			_differs(where + " (size or type)", a, b)
			return
		for i in a.size():
			_value(a[i], b[i], "%s[%d]" % [where, i])
	elif a is Dictionary:
		if a.keys() != b.keys():
			_differs(where + " (keys)", a.keys(), b.keys())
			return
		for k in a:
			_value(a[k], b[k], "%s[%s]" % [where, k])
	elif a != b:
		_differs(where, a, b)


func _object(a: Object, b: Object, where: String) -> void:
	if a == null or b == null:
		if a != b:
			_differs(where, a, b)
		return
	if _twin.has(a):
		if _twin[a] != b:
			_differs(where + " (points at another one)", a, b)
		return
	_twin[a] = b
	if a == b:
		_differs(where + " (shared by both farms)", a, b)
		return
	if a is RandomNumberGenerator:
		_value([a.seed, a.state], [b.seed, b.state], where)
		return
	var names: Array[String] = []
	var s: Script = a.get_script()
	while s != null:
		names.append(s.get_global_name())
		s = s.get_base_script()
	for p in a.get_property_list():
		if not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		if names.any(func(n: String) -> bool: return SKIP.has("%s.%s" % [n, p.name])):
			continue
		_value(a.get(p.name), b.get(p.name), "%s.%s" % [where, p.name])


## Pairs of living ants that met, as places in the ant list.
func _met(a: Farm, b: Farm) -> void:
	var out := []
	for f: Farm in [a, b]:
		var place := {}
		for i in f.ants.size():
			place[f.ants[i].get_instance_id()] = i
		var pairs := {}
		for key in f._met:
			if place.has(key[0]) and place.has(key[1]):
				var pair := [place[key[0]], place[key[1]]]
				pair.sort()
				pairs[pair] = f._met[key]
		out.append(pairs)
	if out[0] != out[1]:
		_differs("met", out[0], out[1])


func _counts(a: Farm, b: Farm) -> void:
	for k in a.jobs.kinds():
		if a.jobs.count(k.pool) != b.jobs.count(k.pool):
			_differs("count " + k.pool, a.jobs.count(k.pool), b.jobs.count(k.pool))


func _diggers(a: Farm, b: Farm) -> void:
	var out := []
	for f: Farm in [a, b]:
		var d := {}
		var of: Dictionary = (f.jobs.kind_named(&"dig") as JobDig).digger_of
		for id in of:
			var places := []
			for ant in of[id]:
				places.append(f.ants.find(ant))
			places.sort()
			d[id] = places
		out.append(d)
	if out[0] != out[1]:
		_differs("diggers", out[0], out[1])


## Refilled sections only have to be known as refilled.
func _sections(a: Tunnels, b: Tunnels) -> void:
	for id in a.section_ids():
		if not a.is_retired(id):
			_value(a._points[id], b._points[id], "points %d" % id)
			_value(a._cells[id], b._cells[id], "cells %d" % id)
			_value(a._use[id], b._use[id], "use %d" % id)


func _links(a: Tunnels, b: Tunnels) -> void:
	var out := []
	for t: Tunnels in [a, b]:
		out.append(t.links().filter(func(l: Dictionary) -> bool:
			return not (t.is_retired(l.a) and t.is_retired(l.b))))
	_value(out[0], out[1], "links")
	for l in a.links():
		if l.kind == &"branch" and a.is_retired(l.a) and not a.is_retired(l.b):
			_differs("section %d hangs off a refilled one" % l.b, l, "")


## Lookup tables of lists: an empty list is as good as none.
func _lists(a: Dictionary, b: Dictionary, where: String) -> void:
	for keys in [a.keys(), b.keys()]:
		for k in keys:
			if a.get(k, []) != b.get(k, []):
				_differs("%s %s" % [where, k], a.get(k), b.get(k))


func _walk(a: Tunnels, b: Tunnels) -> void:
	for y in range(-1, a.soil.height):
		for x in a.soil.width:
			var c := Vector2i(x, y)
			if a._walk.is_point_solid(c) != b._walk.is_point_solid(c) \
					or a._walk.get_point_weight_scale(c) != b._walk.get_point_weight_scale(c):
				_differs("walking grid at %s" % c, "", "")
