extends GutTest
## The menu itself (Phase 4 step 1, design §6): its items in order, the gray
## ones, check marks, and that picking an item reaches FarmActions.

var farm: Farm
var actions: FarmActions
var menu: PopupMenu


func before_each() -> void:
	farm = Farm.new(5, TuningValues.new())
	actions = FarmActions.new()
	watch_signals(actions)
	menu = FarmMenu.build(actions)
	add_child_autofree(menu)
	FarmMenu.refresh(menu, actions, farm)


func _texts(m: PopupMenu) -> Array:
	var out := []
	for i in m.item_count:
		out.append("-" if m.is_item_separator(i) else m.get_item_text(i))
	return out


func _checked(m: PopupMenu) -> Array:
	return range(m.item_count).filter(func(i: int) -> bool: return m.is_item_checked(i)).map(
			func(i: int) -> String: return m.get_item_text(i))


func _submenu(text: String) -> PopupMenu:
	for i in menu.item_count:
		if menu.get_item_text(i) == text:
			return menu.get_item_submenu_node(i)
	return null


func test_items_in_design_order() -> void:
	assert_eq(_texts(menu), ["6 ants", "-", "Feed", "Clean", "-", "Speed", "Size", "Frame color",
			"Ant color", "Always on top", "-", "New farm…", "-", "Start with Windows", "Hide farm", "Quit"])
	assert_eq(_texts(_submenu("Speed")), ["1x", "2x", "5x", "10x"])
	assert_eq(_texts(_submenu("Size")), ["Small", "Medium", "Large"])
	assert_eq(_texts(_submenu("Frame color")),
			["Green", "Red", "Blue", "Yellow", "Purple", "Black", "White",
			"Custom hex…"])
	assert_eq(_texts(_submenu("Ant color")),
			["Reddish brown", "Black", "Red", "Gold", "Blue", "Purple"])


func _gray() -> Array:
	return range(menu.item_count).filter(func(i: int) -> bool:
		return menu.is_item_disabled(i) and not menu.is_item_separator(i)).map(
				func(i: int) -> String: return menu.get_item_text(i))


func test_only_the_status_line_and_start_with_windows_are_gray() -> void:
	assert_eq(_gray(), ["6 ants", "Start with Windows"])
	assert_eq(_checked(menu), ["Always on top"], "Start with Windows is off")


func test_gray_follows_what_can_be_used() -> void:
	actions.can_autostart = true
	FarmMenu.refresh(menu, actions, farm)
	assert_eq(_gray(), ["6 ants"], "the release")
	actions.can_autostart = false
	actions.can_switch_on_top = false
	FarmMenu.refresh(menu, actions, farm)
	assert_eq(_gray(), ["6 ants", "Always on top", "Start with Windows"], "no extension")


func test_start_with_windows_follows() -> void:
	menu.id_pressed.emit(FarmMenu.Id.AUTOSTART)
	FarmMenu.refresh(menu, actions, farm)
	assert_true(actions.autostart)
	assert_eq(_checked(menu), ["Always on top", "Start with Windows"])
	menu.id_pressed.emit(FarmMenu.Id.AUTOSTART)
	FarmMenu.refresh(menu, actions, farm)
	assert_eq(_checked(menu), ["Always on top"])


func test_checks_follow_the_choices() -> void:
	assert_eq(_checked(_submenu("Speed")), ["1x"])
	assert_eq(_checked(_submenu("Frame color")), ["Green"])
	assert_eq(_checked(_submenu("Ant color")), ["Reddish brown"])
	assert_eq(_checked(_submenu("Size")), ["Large"])
	actions.set_speed(10)
	actions.set_px(2)
	actions.set_frame_color(&"purple")
	actions.set_ant_color(&"red")
	FarmMenu.refresh(menu, actions, farm)
	assert_eq(_checked(_submenu("Speed")), ["10x"])
	assert_eq(_checked(_submenu("Size")), ["Small"])
	assert_eq(_checked(_submenu("Frame color")), ["Purple"])
	assert_eq(_checked(_submenu("Ant color")), ["Red"])
	actions.set_frame_color(&"#ff69b4")
	FarmMenu.refresh(menu, actions, farm)
	assert_eq(_checked(_submenu("Frame color")), ["Custom hex…"])


func test_on_top_and_hide_follow() -> void:
	menu.id_pressed.emit(FarmMenu.Id.ON_TOP)
	menu.id_pressed.emit(FarmMenu.Id.SHOW_HIDE)
	FarmMenu.refresh(menu, actions, farm)
	assert_eq(_checked(menu), [])
	assert_true("Show farm" in _texts(menu) and not "Hide farm" in _texts(menu))
	menu.id_pressed.emit(FarmMenu.Id.SHOW_HIDE)
	FarmMenu.refresh(menu, actions, farm)
	assert_true("Hide farm" in _texts(menu) and not "Show farm" in _texts(menu))


func test_the_status_line_follows_the_farm() -> void:
	farm.add_worker()
	FarmMenu.refresh(menu, actions, farm)
	assert_eq(menu.get_item_text(0), "7 ants")


func test_clicks_reach_the_actions() -> void:
	menu.id_pressed.emit(FarmMenu.Id.FEED)
	assert_signal_emitted_with_parameters(actions, "asked", [&"feed"])
	_submenu("Speed").id_pressed.emit(FarmMenu.Id.SPEED_5)
	_submenu("Frame color").id_pressed.emit(FarmMenu.Id.COLOR_RED)
	_submenu("Ant color").id_pressed.emit(FarmMenu.Id.ANT_BLUE)
	assert_eq([actions.speed, actions.frame_color, actions.ant_color], [5, &"red", &"blue"])
	assert_signal_emit_count(actions, "asked", 1)


func test_two_menus_show_the_same() -> void:
	var tray := FarmMenu.build(actions)
	add_child_autofree(tray)
	menu.id_pressed.emit(FarmMenu.Id.CLEAN)
	assert_signal_emit_count(actions, "asked", 1, "one click, one action")
	FarmMenu.refresh(tray, actions, farm)
	assert_eq(_texts(tray), _texts(menu))
