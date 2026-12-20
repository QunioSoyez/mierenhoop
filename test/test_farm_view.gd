extends GutTest
## FarmView's ant drawing (art/SPEC.md §4): picks frames that exist on the sheets.


func test_ant_frames_are_on_the_sheet() -> void:
	var farm := Farm.new(5, TuningValues.new())
	var view := FarmView.new()
	add_child_autofree(view)
	view.show_farm(farm)
	for i in 300:
		farm.step()
		view._update_looks()  # what each frame draw does before drawing
		for a in farm.ants:
			var look = view._looks[a]
			assert_true(look.phase >= 0.0, "the start offset is never negative")
			var m: Dictionary = view._ant_meta[a.kind]
			var anim: StringName = view._anim_of(a, m)
			var count: int = m["anims"][String(anim)][0]
			var fr: int = view._frame_of(a, look, m, anim)
			if fr < 0 or fr >= count:
				fail_test("%s %s frame %d not in 0..%d" % [a.kind, anim, fr, count - 1])
				return
	pass_test("every frame is on its sheet")


func test_a_greeting_ant_shows_greet_even_with_a_route_left() -> void:
	var farm := Farm.new(5, TuningValues.new())
	var view := FarmView.new()
	add_child_autofree(view)
	view.show_farm(farm)
	for a in farm.ants:
		if a.kind == &"worker":
			a.walk(PackedVector2Array([a.pos + Vector2(5, 0)]))
			a.act = &"greeting"
			assert_eq(view._anim_of(a, view._ant_meta[a.kind]), &"greet")
			a.act = &""
			assert_eq(view._anim_of(a, view._ant_meta[a.kind]), &"walk")
			return
	fail_test("no worker")
