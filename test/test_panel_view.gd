extends GutTest
## Drawing the control panel (Phase 4 step 1a, design §6.1, art/SPEC.md §9):
## the text fits the card, and the bars and buttons show the right thing. How
## it looks was compared with the approved mockups outside the tests.

const LEFT := 9  # first and last text column on the card
const RIGHT := 114

var farm: Farm
var actions: FarmActions
var view: PanelView


func before_each() -> void:
	farm = Farm.new(5, TuningValues.new())
	actions = FarmActions.new()
	view = PanelView.new()
	view.actions = actions
	view.buttons = PanelButtons.new()
	add_child_autofree(view)
	view.show_farm(farm)


## Every text must be on the card and clear of its neighbours in its row.
func _check_fits(f: PanelFacts) -> void:
	var rows := {}
	for t in PanelView.texts(f):
		var x0: int = t.x
		var x1 := x0 + PanelView.text_width(t.text) - 1
		assert_true(x0 >= LEFT and x1 <= RIGHT, "%s is on the card (%d to %d)" % [t.text, x0, x1])
		for o: Vector2i in rows.get(t.y, []):
			assert_true(x0 > o.y + 1 or x1 < o.x - 1, "%s is clear of its neighbours" % t.text)
		rows.get_or_add(t.y, []).append(Vector2i(x0, x1))
	for y in [51, 61]:
		for o: Vector2i in rows[y]:
			assert_true(o.y < 34 or o.x > 95, "clear of the bar")


func test_the_art_matches_the_layout() -> void:
	assert_eq(PanelView.PANEL_ART.get_size(), Vector2(PanelView.SIZE.x * 2, PanelView.SIZE.y))
	assert_eq(PanelView.BUTTONS_ART.get_size(), Vector2(224, 66))
	assert_eq(PanelView.FONT_ART.get_size(), Vector2(PanelView.LETTERS.length() * 5, 7))


func test_letter_widths_match_the_font() -> void:
	var img := PanelView.FONT_ART.get_image()
	for i in PanelView.LETTERS.length():
		var used := img.get_region(Rect2i(i * 5, 0, 5, 7)).get_used_rect()
		assert_eq(PanelView.text_width(PanelView.LETTERS[i]), used.end.x, PanelView.LETTERS[i])
	assert_eq(PanelView.text_width("1 A"), 3 + 1 + 2 + 1 + 4)


func test_every_status_fits() -> void:
	var f := PanelFacts.of(farm)
	for s in ["HUNGRY AND DIRTY", "HUNGRY", "DIRTY", "HUNGRY IN 120 MIN", "NEEDS FEED AND CLEAN",
			"NEEDS FEEDING", "NEEDS CLEANING", "ALL IS WELL"]:
		f.status = s
		_check_fits(f)


func test_big_numbers_fit() -> void:
	var f := PanelFacts.of(farm)
	f.age = "9999H 59M"
	f.colony = 200
	f.colony_max = 200
	for k in ["workers", "drones", "eggs", "larvae", "piled", "bodies"]:
		f.set(k, 200)
	f.jobs = [99, 99, 99, 99, 200, 200]
	_check_fits(f)


func test_only_known_letters_are_used() -> void:
	for t in PanelView.texts(PanelFacts.of(farm)):
		for ch in t.text:
			assert_true(ch == " " or PanelView.LETTERS.contains(ch), "%s in %s" % [ch, t.text])


func test_labels_turn_red_with_their_lamp() -> void:
	var f := PanelFacts.of(farm)
	var red := func() -> Array:
		return PanelView.texts(f).filter(func(t: Dictionary) -> bool: return t.red) \
				.map(func(t: Dictionary) -> String: return t.text)
	assert_eq(red.call(), [])
	f.needs_feed = true
	assert_eq(red.call(), ["FOOD"])
	f.needs_clean = true
	f.alert = true
	assert_eq(red.call(), ["FOOD", "DEAD", f.status])


func test_bar_lengths() -> void:
	assert_eq(PanelView.bar_px(0, 120), 0)
	assert_eq(PanelView.bar_px(60, 120), 29)
	assert_eq(PanelView.bar_px(120, 120), 58)
	assert_eq(PanelView.bar_px(300, 120), 58, "never past the end")
	assert_eq(PanelView.bar_px(3, 0), 58, "a full mark of 0 in tuning.cfg doesn't crash")


func test_it_reads_the_farm_again_every_quarter_second() -> void:
	assert_eq(view.facts.workers, 5)
	farm.add_worker()
	view._process(0.1)
	assert_eq(view.facts.workers, 5)
	view._process(0.2)
	assert_eq(view.facts.workers, 6)


func test_a_new_farm_shows_at_once() -> void:
	var other := Farm.new(6, TuningValues.new())
	other.add_worker()
	view.show_farm(other)
	assert_eq(view.facts.workers, 6)


func test_the_chosen_speed_looks_pressed() -> void:
	actions.set_speed(5)
	assert_eq(view.button_src(&"speed_1"), Rect2i(0, 0, 25, 11))
	assert_eq(view.button_src(&"speed_5"), Rect2i(51, 11, 26, 11))
	actions.set_speed(50)
	for name: StringName in PanelButtons.SPEED:
		assert_eq(view.button_src(name).position.y, 0, "a debug speed: none chosen")


func test_feed_and_clean_show_their_lamp_and_press() -> void:
	assert_eq(view.button_src(&"feed"), Rect2i(0, 22, 55, 11))
	view.facts.needs_feed = true
	assert_eq(view.button_src(&"feed"), Rect2i(55, 22, 55, 11), "lit")
	view.buttons.pressed = &"feed"
	assert_eq(view.button_src(&"feed"), Rect2i(165, 22, 55, 11), "lit, held")
	assert_eq(view.button_src(&"clean"), Rect2i(0, 33, 55, 11))


func test_auto_care_looks() -> void:
	assert_eq(view.button_src(&"auto_care"), Rect2i(0, 44, 112, 11), "off")
	view.buttons.pressed = &"auto_care"
	assert_eq(view.button_src(&"auto_care"), Rect2i(0, 55, 112, 11), "off, held")
	actions.set_auto_care(true)
	assert_eq(view.button_src(&"auto_care"), Rect2i(112, 44, 112, 11), "on")


func test_the_left_version() -> void:
	assert_eq(view._body.region_rect.position.x, 0.0)
	view.set_left(true)
	assert_eq(view._body.region_rect.position.x, 124.0)
