class_name JobFly
extends JobKind
## Flying (design §5.3, plan Phase 2 round 6): a free drone flies with
## fly_chance. One underground first walks up to a surface spot. From the
## surface it flies straight up to an oval sky_low-sky_high cells above the
## soil, laps it fly_loops_min to fly_loops_max times, then flies straight to a
## random surface spot outside the waste corner and rests. No routing in the
## air. A meal that comes due mid-flight, with food somewhere, brings it
## straight down, then it eats. Flying uses fly_speed x Farm.walk_factor().
## All its randomness comes from Farm.drone_rng, so flights never shift the
## farm's main random sequence.
##
## Stages: &"to_surface" (walking up), &"climbing", &"looping", &"landing".
## While flying, Ant.flying is set and Ant.task holds the laps still to fly.

## Points on one lap of the oval (straight pieces between them).
const LAP_POINTS := 24


func _init() -> void:
	name = &"fly"
	priority = 100  # after every other job
	pool = &"self"
	for_drones = true


func find(a: Ant) -> Variant:
	if a.kind != &"drone":
		return null
	if farm.drone_rng.randf() >= farm.tuning.fly_chance:
		return null
	return true


func start(a: Ant, _task: Variant) -> void:
	if a.pos.y < 0.0:
		_take_off(a)
	elif not go(a, farm.drone_spot(), &"to_surface"):
		jobs.drop(a)


func arrived(a: Ant) -> void:
	match a.stage:
		&"to_surface":
			_take_off(a)
		&"climbing":
			a.stage = &"looping"
			a.walk(a.task)
		&"looping":
			a.stage = &"landing"
			a.walk(PackedVector2Array([farm.drone_spot()]))
		&"landing":
			var meal_due := farm.steps >= a.next_meal
			jobs.drop(a)
			if meal_due:
				a.wait = 0.0  # straight to eating, no rest first
		_:
			jobs.drop(a)


func next(a: Ant) -> void:
	jobs.drop(a)


## Back to the ground: a drone taken off the job in the air drops straight
## down (only dying does that today, and its body falls anyway).
func release(a: Ant) -> void:
	a.task = null
	if a.flying:
		a.flying = false
		if a.pos.y < -0.5:
			a.walk(PackedVector2Array([Vector2(a.pos.x, -0.5)]))


## Called by Jobs each step while `a` flies: a meal due (with food somewhere)
## ends the flight at once, straight down.
func check(a: Ant) -> void:
	if a.stage == &"landing" or farm.steps < a.next_meal:
		return
	if farm.food_source(a.pos) == null:
		return  # nothing to eat: keep flying
	a.stage = &"landing"
	var x := clampi(floori(a.pos.x), 1, farm.soil.width - 2) + 0.5
	a.walk(PackedVector2Array([Vector2(x, -0.5)]))


## Plans the oval and climbs to it. The loop is placed so the take-off column
## crosses it where possible, so the climb is straight up; near the glass the
## climb ends with a short hop sideways onto the loop.
func _take_off(a: Ant) -> void:
	var t := farm.tuning
	var r := farm.drone_rng
	var w := float(farm.soil.width)
	var rx := r.randi_range(t.loop_min_width, t.loop_max_width) / 2.0
	rx = minf(rx, (w - 2.0 * t.sky_margin) / 2.0)
	var ry := mini(r.randi_range(t.loop_min_height, t.loop_max_height), t.sky_high - t.sky_low) / 2.0
	var tx := a.pos.x
	var lo := maxf(t.sky_margin + rx, tx - rx)
	var hi := minf(w - t.sky_margin - rx, tx + rx)
	var cx := r.randf_range(lo, hi) if lo <= hi else clampf(tx, t.sky_margin + rx, w - t.sky_margin - rx)
	var cy := -r.randf_range(t.sky_low + ry, t.sky_high - ry)
	# Enter on the lower half of the oval, above the take-off spot if it can.
	var ex := clampf(tx, cx - rx, cx + rx)
	var angle := acos(clampf((ex - cx) / rx, -1.0, 1.0))  # sin >= 0: lower half
	var entry := _on_oval(cx, cy, rx, ry, angle)
	var dir := 1.0 if r.randf() < 0.5 else -1.0
	var laps := r.randi_range(t.fly_loops_min, t.fly_loops_max)
	var loop := PackedVector2Array()
	for k in range(1, laps * LAP_POINTS + 1):
		loop.append(_on_oval(cx, cy, rx, ry, angle + dir * TAU * k / LAP_POINTS))
	loop[loop.size() - 1] = entry  # end exactly where it came in
	var climb := PackedVector2Array([Vector2(tx, entry.y)])
	if absf(entry.x - tx) > 0.001:
		climb.append(entry)
	a.task = loop
	a.flying = true
	a.stage = &"climbing"
	a.walk(climb)


static func _on_oval(cx: float, cy: float, rx: float, ry: float, angle: float) -> Vector2:
	return Vector2(cx + rx * cos(angle), cy + ry * sin(angle))
