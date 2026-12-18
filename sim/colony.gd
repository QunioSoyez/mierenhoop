class_name Colony
extends RefCounted
## The colony's things that aren't soil or ants (design §5.3-§5.6): food piles
## on the surface, crumbs stored in food chambers, scraps, and the waste
## corner. From later rounds: young, bodies, trouble. Just data and counts;
## the jobs move things between them. No drawing, no clock.
##
## Crumbs are never lost or made: fed = on piles + carried + stored + eaten.


## A pile of crumbs on the surface (Farm.feed).
class Pile:
	extends RefCounted
	var x: int  # surface column
	var crumbs: int
	var reserved := 0  # crumbs an ant is on its way to take

	func _init(px: int, n: int) -> void:
		x = px
		crumbs = n

	func free_crumbs() -> int:
		return crumbs - reserved


## The crumbs in one food chamber.
class Store:
	extends RefCounted
	var id: int  # the chamber's section id
	var crumbs := 0
	var reserved := 0  # crumbs an ant is on its way to take
	var incoming := 0  # crumbs on their way in

	func _init(section: int) -> void:
		id = section

	func free_crumbs() -> int:
		return crumbs - reserved


## A scrap or (from round 4) a body: on the surface, carried, or in the waste
## corner.
class Item:
	extends RefCounted
	var kind: StringName  # &"scrap"
	var x: int  # surface column
	var taken := false  # an ant is on its way to pick it up

	func _init(k: StringName, px: int) -> void:
		kind = k
		x = px


var piles: Array[Pile] = []
## Food chamber section id -> Store.
var stores := {}
## Scraps lying on the surface, waiting to be carried to the waste corner.
var scraps: Array[Item] = []
## What's been put in the waste corner.
var waste: Array[Item] = []
var fed := 0  # crumbs ever given
var eaten := 0  # crumbs ever eaten


func add_pile(x: int, crumbs: int) -> Pile:
	var p := Pile.new(x, crumbs)
	piles.append(p)
	fed += crumbs
	return p


func add_store(section: int) -> Store:
	var s := Store.new(section)
	stores[section] = s
	return s


## Crumbs on piles and in stores, not counting reserved ones.
func free_food() -> int:
	var n := 0
	for p in piles:
		n += p.free_crumbs()
	for id in stores:
		n += stores[id].free_crumbs()
	return n


## Crumbs on piles and in stores.
func food() -> int:
	var n := 0
	for p in piles:
		n += p.crumbs
	for id in stores:
		n += stores[id].crumbs
	return n
