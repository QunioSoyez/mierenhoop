class_name JobKind
extends RefCounted
## One kind of job (design §5.4): digging, refilling, and in later rounds
## feeding, nursing, carrying food and bodies. Jobs picks a kind for each free
## worker and calls the hooks below; a kind runs its ants through their stages
## (walk somewhere, wait, act) and calls jobs.drop(a) when it's done or the
## job has become impossible. No drawing, no clock.

## Stored in Ant.job while an ant does this job.
var name: StringName
## Lower is picked first. Kinds with the same priority keep the order they
## were added in.
var priority := 0
## Kinds in the same pool share one limit (Jobs.pool_limits).
var pool: StringName
## Chance a free worker passes this job over for a lower one, so the colony
## doesn't all rush to the top job. 0 = never (no random draw is made).
var skip_chance := 0.0
## Drones only take kinds marked for them (eating); workers take any.
var for_drones := false
## Held weakly (set by Jobs.add_kind), so the farm can be freed.
var farm: Farm:
	get:
		return _farm.get_ref() if _farm != null else null
var jobs: Jobs:
	get:
		return farm.jobs
var _farm: WeakRef


## Something for ant `a` to do in this job (each kind chooses what, nearest
## first), or null if there's nothing.
func find(_a: Ant) -> Variant:
	return null


## Set the ant to work on `task` (what find returned). Ant.job is already set.
func start(_a: Ant, _task: Variant) -> void:
	pass


## The ant reached the end of its route.
func arrived(a: Ant) -> void:
	farm.rest(a)


## The ant is done walking and waiting: what next?
func next(_a: Ant) -> void:
	pass


## The ant was already on this job when the farm was saved: note it again.
func resume(_a: Ant) -> void:
	pass


## Forget the ant (it's leaving the job). Ant fields are reset by Jobs.drop.
func release(_a: Ant) -> void:
	pass


## Sets the stage and walks to `to`. Returns false (changing nothing) if
## there's no way there. Already there = arrived at once.
func go(a: Ant, to: Vector2, stage: StringName) -> bool:
	var path := farm.tunnels.route(a.pos, to)
	if path.is_empty():
		return false
	a.stage = stage
	a.walk(path)
	if path.size() <= 1:
		arrived(a)
	return true
