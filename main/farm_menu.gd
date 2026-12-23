class_name FarmMenu
extends RefCounted
## The menu (design §6): its items, which ones are checked, and what picking one
## does. build() makes a new PopupMenu, so the right-click menu and the tray menu
## each get their own copy (Godot hands the tray's menu to Windows). refresh()
## brings a copy up to date.

enum Id { STATUS, FEED, CLEAN, SPEED_1, SPEED_2, SPEED_5, SPEED_10,
	SIZE_SMALL, SIZE_MEDIUM, SIZE_LARGE,
	COLOR_GREEN, COLOR_RED, COLOR_BLUE, COLOR_YELLOW, COLOR_PURPLE, COLOR_BLACK, COLOR_WHITE,
	COLOR_CUSTOM, ANT_REDDISH_BROWN, ANT_BLACK, ANT_RED, ANT_GOLD, ANT_BLUE, ANT_PURPLE,
	ON_TOP, NEW_FARM, AUTOSTART, SHOW_HIDE, QUIT }

const SPEED_IDS := {1: Id.SPEED_1, 2: Id.SPEED_2, 5: Id.SPEED_5, 10: Id.SPEED_10}
const SIZE_IDS := {2: Id.SIZE_SMALL, 3: Id.SIZE_MEDIUM, 4: Id.SIZE_LARGE}
const SIZE_NAMES := {2: "Small", 3: "Medium", 4: "Large"}
const COLOR_IDS := {
	&"green": Id.COLOR_GREEN, &"red": Id.COLOR_RED, &"blue": Id.COLOR_BLUE,
	&"yellow": Id.COLOR_YELLOW, &"purple": Id.COLOR_PURPLE, &"black": Id.COLOR_BLACK,
	&"white": Id.COLOR_WHITE}
const ANT_COLOR_IDS := {
	&"reddish_brown": Id.ANT_REDDISH_BROWN, &"black": Id.ANT_BLACK, &"red": Id.ANT_RED,
	&"gold": Id.ANT_GOLD, &"blue": Id.ANT_BLUE, &"purple": Id.ANT_PURPLE}
const ASKS := {Id.FEED: &"feed", Id.CLEAN: &"clean", Id.COLOR_CUSTOM: &"custom_color",
	Id.NEW_FARM: &"new_farm", Id.QUIT: &"quit"}
const GRAY := Color("a8a8a8")  # Godot's own gray is too dark to read the status line


static func build(actions: FarmActions) -> PopupMenu:
	var m := PopupMenu.new()
	m.add_theme_color_override("font_disabled_color", GRAY)
	m.add_item("", Id.STATUS)
	m.set_item_disabled(-1, true)
	m.add_separator()
	m.add_item("Feed", Id.FEED)
	m.add_item("Clean", Id.CLEAN)
	m.add_separator()
	_add_choices(m, "Speed", SPEED_IDS, actions, func(s: int) -> String: return "%dx" % s)
	_add_choices(m, "Size", SIZE_IDS, actions, func(p: int) -> String: return SIZE_NAMES[p])
	_add_choices(m, "Frame color", COLOR_IDS, actions, _color_label).add_radio_check_item(
			"Custom hex…", Id.COLOR_CUSTOM)
	_add_choices(m, "Ant color", ANT_COLOR_IDS, actions, _color_label)
	m.add_check_item("Always on top", Id.ON_TOP)
	m.add_separator()
	m.add_item("New farm…", Id.NEW_FARM)
	m.add_separator()
	m.add_check_item("Start with Windows", Id.AUTOSTART)
	m.add_item("", Id.SHOW_HIDE)
	m.add_item("Quit", Id.QUIT)
	m.id_pressed.connect(func(id: int) -> void: pick(id, actions))
	return m


## A submenu where one choice is checked. `ids`: choice -> Id.
static func _add_choices(m: PopupMenu, title: String, ids: Dictionary, actions: FarmActions,
		label: Callable) -> PopupMenu:
	var sub := PopupMenu.new()
	for choice: Variant in ids:
		sub.add_radio_check_item(label.call(choice), ids[choice])
	sub.id_pressed.connect(func(id: int) -> void: pick(id, actions))
	m.add_child(sub)  # a submenu must be a child of its menu
	m.add_submenu_node_item(title, sub)
	return sub


## &"reddish_brown" -> "Reddish brown".
static func _color_label(color: StringName) -> String:
	var text := String(color).replace("_", " ")
	return text[0].to_upper() + text.substr(1)


## Brings the status line, check marks, gray items and Hide/Show up to date.
static func refresh(m: PopupMenu, actions: FarmActions, farm: Farm) -> void:
	for i in m.item_count:
		var sub := m.get_item_submenu_node(i)
		if sub != null:
			refresh(sub, actions, farm)
		elif m.is_item_checkable(i):
			m.set_item_checked(i, is_checked(m.get_item_id(i), actions))
			m.set_item_disabled(i, not _can_use(m.get_item_id(i), actions))
		elif m.is_item_separator(i):
			continue
		elif m.get_item_id(i) == Id.STATUS:
			m.set_item_text(i, FarmStatus.text(farm))
		elif m.get_item_id(i) == Id.SHOW_HIDE:
			m.set_item_text(i, "Hide farm" if actions.shown else "Show farm")


## True when item `id` has its check mark. A debug speed over 10x checks none.
static func is_checked(id: int, actions: FarmActions) -> bool:
	return (id == SPEED_IDS.get(actions.speed, -1)
			or id == SIZE_IDS.get(actions.px, -1)
			or id == COLOR_IDS.get(actions.frame_color, -1)
			or (id == Id.COLOR_CUSTOM and FarmActions.is_custom(actions.frame_color))
			or id == ANT_COLOR_IDS.get(actions.ant_color, -1)
			or (id == Id.ON_TOP and actions.on_top)
			or (id == Id.AUTOSTART and actions.autostart))


static func _can_use(id: int, actions: FarmActions) -> bool:
	match id:
		Id.ON_TOP:
			return actions.can_switch_on_top
		Id.AUTOSTART:
			return actions.can_autostart
	return true


## Does what item `id` says. The status line does nothing.
static func pick(id: int, actions: FarmActions) -> void:
	if ASKS.has(id):
		actions.ask(ASKS[id])
	elif id in SPEED_IDS.values():
		actions.set_speed(SPEED_IDS.find_key(id))
	elif id in SIZE_IDS.values():
		actions.set_px(SIZE_IDS.find_key(id))
	elif id in COLOR_IDS.values():
		actions.set_frame_color(COLOR_IDS.find_key(id))
	elif id in ANT_COLOR_IDS.values():
		actions.set_ant_color(ANT_COLOR_IDS.find_key(id))
	elif id == Id.ON_TOP:
		actions.set_on_top(not actions.on_top)
	elif id == Id.AUTOSTART:
		actions.set_autostart(not actions.autostart)
	elif id == Id.SHOW_HIDE:
		actions.set_shown(not actions.shown)
