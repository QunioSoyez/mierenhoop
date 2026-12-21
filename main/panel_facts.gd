class_name PanelFacts
extends RefCounted
## What the control panel shows (design §6.1), read from the farm in one go, so
## the drawing knows nothing about the sim. of() makes a fresh one.

## Where each job counts on the panel: an index into `jobs`. Anything else (idle
## ants wander, rest or clean themselves) is resting. A test checks that every
## job in the sim is here.
enum Group { DIGGING, NURSING, FORAGING, CLEANING, EATING, RESTING }
const GROUP := {
	&"dig": Group.DIGGING, &"refill": Group.DIGGING,
	&"feed_larva": Group.NURSING, &"move_young": Group.NURSING, &"feed_queen": Group.NURSING,
	&"carry_food": Group.FORAGING, &"carry_waste": Group.CLEANING, &"eat": Group.EATING,
	&"fly": Group.RESTING, &"idle": Group.RESTING}

var age: String  # farm time, "26H 14M"
var colony: int  # everyone who counts toward the limit, the queen and young too
var colony_max: int
var workers: int
var drones: int
var eggs: int
var larvae: int
var stored: int  # crumbs in food chambers
var piled: int  # crumbs on piles; with stored, the Feed lamp's total
var food_mark: int  # the Feed lamp lights below this
var food_full: int  # the bar's right end: every food chamber full
var bodies: int
var dirt_mark: int  # the Clean lamp lights from here
var dirt_full: int  # the bar's right end: dirty from here
var needs_feed: bool
var needs_clean: bool
var dirty: bool
var status: String
var alert: bool  # draw the status in red
var jobs: Array[int]  # ants by Group, the queen left out


static func of(farm: Farm) -> PanelFacts:
	var f := PanelFacts.new()
	var t := farm.tuning
	var minutes := farm.steps / Farm.MINUTE_STEPS
	f.age = "%dH %02dM" % [minutes / 60, minutes % 60]
	f.colony = farm.colony_size()
	f.colony_max = t.max_colony
	f.workers = farm.worker_count()
	f.drones = farm.drone_count()
	for y in farm.colony.young:
		if y.stage == &"egg":
			f.eggs += 1
	f.larvae = farm.colony.young.size() - f.eggs
	for p in farm.colony.piles:
		f.piled += p.crumbs
	f.stored = farm.colony.food() - f.piled
	f.food_mark = t.feed_below
	f.food_full = t.chamber_crumbs * t.max_food_chambers
	f.bodies = farm.body_count()
	f.dirt_mark = t.clean_at
	f.dirt_full = t.dirty_at
	f.needs_feed = farm.needs_feed()
	f.needs_clean = farm.needs_clean()
	f.dirty = farm.dirty()
	f.status = _status(farm)
	f.alert = f.needs_feed or f.needs_clean or farm.in_trouble()
	f.jobs.resize(Group.size())
	f.jobs.fill(0)
	for a in farm.ants:
		if a.kind != &"queen":
			f.jobs[GROUP.get(a.job, Group.RESTING)] += 1
	return f


## The first that fits: trouble now, trouble coming, care due, all well.
static func _status(farm: Farm) -> String:
	if farm.hungry():
		return "HUNGRY AND DIRTY" if farm.dirty() else "HUNGRY"
	if farm.dirty():
		return "DIRTY"
	if farm.no_food_since() >= 0:
		var left := farm.tuning.hungry_hours * 60.0 \
				- (farm.steps - farm.no_food_since()) / float(Farm.MINUTE_STEPS)
		return "HUNGRY IN %d MIN" % maxi(1, ceili(left))
	if farm.needs_feed():
		return "NEEDS FEED AND CLEAN" if farm.needs_clean() else "NEEDS FEEDING"
	return "NEEDS CLEANING" if farm.needs_clean() else "ALL IS WELL"
