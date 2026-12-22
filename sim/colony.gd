class_name Colony
extends RefCounted
## The colony's things that aren't soil or ants (design §5.3-§5.6): food piles
## on the surface, crumbs stored in food chambers, scraps, the waste corner,
## and the young (eggs and larvae). From later rounds: bodies, trouble. Just
## data and counts; the jobs move things between them. No drawing, no clock.
##
## Crumbs are never lost or made: fed = on piles + carried + stored + eaten.
## Young are never lost: laid = young (lying or carried) + grown.
## Bodies are never lost (until Clean): died = bodies lying + carried + in the
## waste corner.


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


## A scrap or a body: lying where it was dropped or died (a body can be
## underground), carried, or in the waste corner.
class Item:
	extends RefCounted
	var kind: StringName  # &"scrap" or &"body"
	var pos: Vector2  # cell centre it lies at (the surface row is y = -0.5)
	var of: StringName  # a body's ant kind (&"worker" or &"drone"), else &""
	var taken := false  # an ant is on its way to pick it up
	## Surface column (or column it lies in).
	var x: int:
		get:
			return floori(pos.x)

	func _init(k: StringName, p: Vector2, ant_kind: StringName = &"") -> void:
		kind = k
		pos = p
		of = ant_kind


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
## Scraps lying around, waiting to be carried to the waste corner.
var scraps: Array[Item] = []
## Bodies lying where their ant died (or where a carrier put them down).
var bodies: Array[Item] = []
## Scraps and bodies put in the waste corner.
var waste: Array[Item] = []
var fed := 0  # crumbs ever given
var eaten := 0  # crumbs ever eaten
## Eggs and larvae, lying or carried, oldest first.
var young: Array[Young] = []
var laid := 0  # eggs ever laid
var grown := 0  # young that became adults
var died := 0  # ants ever died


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


# --- saving ----------------------------------------------------------------

## What's reserved, on its way or taken isn't saved: it follows from what the
## ants are doing (hold()). A carried scrap or body is in no list here;
## thing_to_data() saves it with its ant.
func to_dict() -> Dictionary:
	var pile_list := []
	for p in piles:
		pile_list.append([p.x, p.crumbs])
	var store_list := []
	for id in stores:
		store_list.append([id, stores[id].crumbs])
	var young_list := []
	for y in young:
		young_list.append([y.stage, y.laid_at, y.fed, y.chamber, y.pos.x, y.pos.y, y.carried])
	return {
		piles = pile_list, stores = store_list, young = young_list,
		scraps = scraps.map(_item_to_data), bodies = bodies.map(_item_to_data),
		waste = waste.map(_item_to_data),
		fed = fed, eaten = eaten, laid = laid, grown = grown, died = died}


static func from_dict(d: Dictionary) -> Colony:
	var c := Colony.new()
	for p in d.piles:
		c.piles.append(Pile.new(int(p[0]), int(p[1])))
	for s in d.stores:
		c.add_store(int(s[0])).crumbs = int(s[1])
	for list in d.young:
		var y := Young.new(int(list[1]), Vector2(list[4], list[5]), int(list[3]))
		y.stage = StringName(list[0])
		y.fed = list[2]
		y.carried = list[6]
		c.young.append(y)
	for it in d.scraps:
		c.scraps.append(_item_from_data(it))
	for it in d.bodies:
		c.bodies.append(_item_from_data(it))
	for it in d.waste:
		c.waste.append(_item_from_data(it))
	c.fed = int(d.fed)
	c.eaten = int(d.eaten)
	c.laid = int(d.laid)
	c.grown = int(d.grown)
	c.died = int(d.died)
	return c


## What an ant's `task` or `dest` points at, as [what, which one].
func thing_to_data(thing: Variant) -> Variant:
	if thing == null:
		return null
	if thing is int:
		return ["section", thing]
	if thing is PackedVector2Array:
		return ["path", SaveData.from_path(thing)]
	if thing is Pile:
		return ["pile", piles.find(thing)]
	if thing is Store:
		return ["store", thing.id]
	if thing is Young:
		return ["young", young.find(thing)]
	if scraps.has(thing):
		return ["scrap", scraps.find(thing)]
	if bodies.has(thing):
		return ["body", bodies.find(thing)]
	return ["carried", _item_to_data(thing)]


func thing_from_data(d: Variant) -> Variant:
	if d == null:
		return null
	match d[0]:
		"section":
			return int(d[1])
		"path":
			return SaveData.to_path(d[1])
		"pile":
			return piles[int(d[1])]
		"store":
			return stores[int(d[1])]
		"young":
			return young[int(d[1])]
		"scrap":
			return scraps[int(d[1])]
		"body":
			return bodies[int(d[1])]
	return _item_from_data(d[1])


## A loaded ant's claims on its things: the crumb it's going to take, the place
## in a store for the one it brings, the item or young it's seeing to.
func hold(a: Ant) -> void:
	if a.task is Pile or a.task is Store:
		a.task.reserved += 1
	elif a.task is Item or a.task is Young:
		a.task.taken = true
	if a.dest is Store:
		a.dest.incoming += 1
	elif a.dest is Young:
		a.dest.taken = true


static func _item_to_data(it: Item) -> Array:
	return [it.kind, it.pos.x, it.pos.y, it.of]


static func _item_from_data(d: Array) -> Item:
	return Item.new(StringName(d[0]), Vector2(d[1], d[2]), StringName(d[3]))
