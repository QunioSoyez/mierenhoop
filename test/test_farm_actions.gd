extends GutTest
## The actions shared by the menus, base buttons and (later) the control panel,
## and which menu items are checked (Phase 4 step 1, design §6).

var actions: FarmActions


func before_each() -> void:
	actions = FarmActions.new()
	watch_signals(actions)


## The checked ones among `ids`.
func _checked(ids: Array) -> Array:
	return ids.filter(func(id: int) -> bool: return FarmMenu.is_checked(id, actions))


func test_speed_has_one_check() -> void:
	assert_eq(_checked(FarmMenu.SPEED_IDS.values()), [FarmMenu.Id.SPEED_1], "1x at the start")
	for s: int in FarmMenu.SPEED_IDS:
		actions.set_speed(s)
		assert_eq(_checked(FarmMenu.SPEED_IDS.values()), [FarmMenu.SPEED_IDS[s]], "%dx" % s)


func test_a_debug_speed_checks_nothing() -> void:
	actions.set_speed(50)
	assert_eq(actions.speed, 50, "the debug panel can still go faster")
	assert_eq(_checked(FarmMenu.SPEED_IDS.values()), [])


func test_size_has_one_check() -> void:
	for px: int in FarmMenu.SIZE_IDS:
		actions.set_px(px)
		assert_eq(_checked(FarmMenu.SIZE_IDS.values()), [FarmMenu.SIZE_IDS[px]], "%dx" % px)


func test_frame_color_has_one_check() -> void:
	assert_eq(_checked(FarmMenu.COLOR_IDS.values()), [FarmMenu.Id.COLOR_GREEN], "green at the start")
	for c: StringName in FarmMenu.COLOR_IDS:
		actions.set_frame_color(c)
		assert_eq(_checked(FarmMenu.COLOR_IDS.values()), [FarmMenu.COLOR_IDS[c]], str(c))


func test_every_frame_color_is_in_ramps_json() -> void:
	var ramps: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Shades.RAMPS_PATH))["frame"]
	var names := FarmActions.FRAME_COLORS.map(func(c: StringName) -> String: return String(c))
	assert_eq(names, ["green", "red", "blue", "yellow", "purple", "black", "white"], "design order")
	assert_eq(FarmMenu.COLOR_IDS.keys(), FarmActions.FRAME_COLORS, "each has a menu item")
	for c: String in names:
		assert_true(ramps.has(c), c)


func test_hex_codes() -> void:
	for text in ["#2F9a4E", "2f9a4e", "  #2f9a4e ", "2F9A4E"]:
		assert_eq(FarmActions.hex_color(text), &"#2f9a4e", text)
	for text in ["", "#", "#fff", "2f9a4", "#2f9a4e0", "##2f9a4e", "#2f9a4g", "# 2f9a4e", "+f9a4e",
			"0x2f9a", "green", "2f9 4e"]:
		assert_eq(FarmActions.hex_color(text), &"", text)


func test_a_custom_frame_color() -> void:
	assert_false(FarmMenu.is_checked(FarmMenu.Id.COLOR_CUSTOM, actions))
	FarmMenu.pick(FarmMenu.Id.COLOR_CUSTOM, actions)
	assert_signal_emitted_with_parameters(actions, "asked", [&"custom_color"])
	assert_signal_not_emitted(actions, "changed", "the box asks first")
	actions.set_frame_color(&"#ff69b4")
	assert_eq(actions.frame_color, &"#ff69b4")
	assert_true(FarmMenu.is_checked(FarmMenu.Id.COLOR_CUSTOM, actions))
	assert_eq(_checked(FarmMenu.COLOR_IDS.values()), [], "no preset")
	for bad: StringName in [&"#ff69b", &"ff69b4", &"#FF69B4", &""]:
		actions.set_frame_color(bad)
		assert_eq(actions.frame_color, &"#ff69b4", bad)
	actions.set_ant_color(&"#ff69b4")
	assert_eq(actions.ant_color, &"reddish_brown", "presets only")
	actions.set_frame_color(&"red")
	assert_false(FarmMenu.is_checked(FarmMenu.Id.COLOR_CUSTOM, actions))


func test_ant_color_has_one_check() -> void:
	assert_eq(_checked(FarmMenu.ANT_COLOR_IDS.values()), [FarmMenu.Id.ANT_REDDISH_BROWN], "at the start")
	for c: StringName in FarmMenu.ANT_COLOR_IDS:
		actions.set_ant_color(c)
		assert_eq(_checked(FarmMenu.ANT_COLOR_IDS.values()), [FarmMenu.ANT_COLOR_IDS[c]], str(c))
	assert_eq(_checked(FarmMenu.COLOR_IDS.values()), [FarmMenu.Id.COLOR_GREEN], "not the frame color")


func test_every_ant_color_is_in_ramps_json() -> void:
	var ramps: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Shades.RAMPS_PATH))["ants"]
	var names := FarmActions.ANT_COLORS.map(func(c: StringName) -> String: return String(c))
	assert_eq(names, ["reddish_brown", "black", "red", "gold", "blue", "purple"], "design order")
	assert_eq(FarmMenu.ANT_COLOR_IDS.keys(), FarmActions.ANT_COLORS, "each has a menu item")
	for c: String in names:
		assert_true(ramps.has(c), c)


func test_on_top_check_follows() -> void:
	assert_true(FarmMenu.is_checked(FarmMenu.Id.ON_TOP, actions), "on at the start")
	actions.set_on_top(false)
	assert_false(FarmMenu.is_checked(FarmMenu.Id.ON_TOP, actions))


func test_start_with_windows_starts_off_and_signals_once() -> void:
	assert_false(FarmMenu.is_checked(FarmMenu.Id.AUTOSTART, actions))
	actions.set_autostart(true)
	actions.set_autostart(true)
	assert_signal_emit_count(actions, "changed", 1)
	assert_signal_emitted_with_parameters(actions, "changed", [&"autostart"])
	assert_true(FarmMenu.is_checked(FarmMenu.Id.AUTOSTART, actions))


func test_plain_items_are_never_checked() -> void:
	for id in [FarmMenu.Id.STATUS, FarmMenu.Id.FEED, FarmMenu.Id.CLEAN, FarmMenu.Id.NEW_FARM,
			FarmMenu.Id.SHOW_HIDE, FarmMenu.Id.QUIT]:
		assert_false(FarmMenu.is_checked(id, actions))


func test_menu_ids_are_all_different() -> void:
	var ids := FarmMenu.Id.values()
	for id in ids:
		assert_eq(ids.count(id), 1)


func test_a_change_is_announced_once() -> void:
	actions.set_speed(5)
	actions.set_speed(5)
	assert_signal_emit_count(actions, "changed", 1, "picking the same speed again does nothing")
	actions.set_px(2)
	actions.set_frame_color(&"blue")
	actions.set_on_top(false)
	actions.set_shown(false)
	assert_signal_emit_count(actions, "changed", 5)
	assert_signal_emitted_with_parameters(actions, "changed", [&"shown"])
	actions.set_ant_color(&"gold")
	actions.set_ant_color(&"gold")
	assert_signal_emit_count(actions, "changed", 6)
	assert_signal_emitted_with_parameters(actions, "changed", [&"ant_color"])


func test_bad_choices_are_refused() -> void:
	actions.set_speed(0)
	actions.set_px(5)
	actions.set_frame_color(&"plaid")
	actions.set_ant_color(&"green")  # a frame color, but not an ant color
	assert_eq([actions.speed, actions.px, actions.frame_color, actions.ant_color],
			[1, 4, &"green", &"reddish_brown"])
	assert_signal_not_emitted(actions, "changed")


func test_picking_a_choice_checks_it() -> void:
	for ids: Dictionary in [FarmMenu.SPEED_IDS, FarmMenu.SIZE_IDS, FarmMenu.COLOR_IDS,
			FarmMenu.ANT_COLOR_IDS]:
		for id: int in ids.values():
			FarmMenu.pick(id, actions)
			assert_eq(_checked(ids.values()), [id])


func test_picking_a_switch_flips_it() -> void:
	for want in [false, true]:
		FarmMenu.pick(FarmMenu.Id.ON_TOP, actions)
		FarmMenu.pick(FarmMenu.Id.SHOW_HIDE, actions)
		FarmMenu.pick(FarmMenu.Id.AUTOSTART, actions)
		assert_eq([actions.on_top, actions.shown, actions.autostart], [want, want, not want])


func test_picking_a_one_time_item_asks_for_it() -> void:
	for id: int in FarmMenu.ASKS:
		FarmMenu.pick(id, actions)
		assert_signal_emitted_with_parameters(actions, "asked", [FarmMenu.ASKS[id]])
	assert_signal_emit_count(actions, "asked", 5)
	assert_signal_not_emitted(actions, "changed")


func test_the_status_line_does_nothing() -> void:
	FarmMenu.pick(FarmMenu.Id.STATUS, actions)
	assert_signal_not_emitted(actions, "asked")
	assert_signal_not_emitted(actions, "changed")


func test_auto_care_and_the_panel_start_off_and_signal_once() -> void:
	assert_eq([actions.auto_care, actions.panel_open], [false, false])
	actions.set_auto_care(true)
	actions.set_auto_care(true)
	assert_signal_emit_count(actions, "changed", 1)
	assert_signal_emitted_with_parameters(actions, "changed", [&"auto_care"])
	actions.set_panel_open(true)
	actions.set_panel_open(true)
	assert_signal_emit_count(actions, "changed", 2)
	assert_signal_emitted_with_parameters(actions, "changed", [&"panel_open"])
	assert_eq([actions.auto_care, actions.panel_open], [true, true])


func test_the_debug_panels_auto_care_box_follows_without_asking_again() -> void:
	var debug: DebugPanel = autofree(DebugPanel.new(autofree(FarmView.new())))
	watch_signals(debug)
	debug.show_auto_care(true)
	assert_true(debug.auto_care_box.button_pressed)
	assert_signal_not_emitted(debug, "auto_care_toggled")
	debug.auto_care_box.button_pressed = false
	assert_signal_emitted_with_parameters(debug, "auto_care_toggled", [false])
