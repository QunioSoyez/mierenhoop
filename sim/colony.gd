class_name Colony
extends RefCounted
## The colony's things that aren't soil or ants (design §5.3-§5.6): food piles
## on the surface, crumbs stored in food chambers, scraps, the waste corner,
## and the young (eggs and larvae). From later rounds: bodies, trouble. Just
## data and counts; the jobs move things between them. No drawing, no clock.
##
## Crumbs are never lost or made: fed = on piles + carried + stored + eaten.
## Young are never lost: laid = young (lying or carried) + grown.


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


## An egg or a larva (design §5.3). It lies in a chamber or anywhere it was put
## down, or is carried by a nurse (then pos is where it was picked up).
class Young:
	extends RefCounted
	var stage: StringName = &"egg"  # &"egg" or &"larva"
	var laid_at: int  # step it was laid
	var fed := false  # a larva has had its one crumb
	var chamber := -1  # section id it lies in, or -1 (carried, or put down elsewhere)
	var pos: Vector2  # cell centre it lies at
	var taken := false  # a nurse is on its way to move or feed it
	var carried := false

	func _init(at_step: int, p: Vector2, in_chamber: int) -> void:
		laid_at = at_step
		pos = p
		chamber = in_chamber


var piles: Array[Pile] = []
## Food chamber section id -> Store.
var stores := {}
## Scraps lying on the surface, waiting to be carried to the waste corner.
var scraps: Array[Item] = []
## What's been put in the waste corner.
var waste: Array[Item] = []
var fed := 0  # crumbs ever given
var eaten := 0  # crumbs ever eaten
## Eggs and larvae, lying or carried, oldest first.
var young: Array[Young] = []
var laid := 0  # eggs ever laid
var grown := 0  # young that became adults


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


## Young lying in chamber `id` (not carried).
func young_in(id: int) -> int:
	var n := 0
	for y in young:
		if y.chamber == id and not y.carried:
			n += 1
	return n
