extends GutTest
## Bringing back a minimized window (main.gd show_again()). Setting its mode
## while it's on screen makes Godot mark a borderless window invisible in
## Windows, which left only a see-through outline (seen Dec 20, 2026). So it
## has to be hidden first, and shown only once its mode is right.

const Main := preload("res://main/main.gd")

var win: Window
var seen: Array  # [visible, mode] at every hide and show


func before_each() -> void:
	win = Window.new()
	win.borderless = true
	win.position = Vector2i(120, 90)
	win.size = Vector2i(200, 100)
	add_child_autofree(win)
	seen = []
	win.visibility_changed.connect(func() -> void: seen.append([win.visible, win.mode]))


func test_a_minimized_window_is_made_again() -> void:
	win.mode = Window.MODE_MINIMIZED
	Main.show_again(win)
	assert_eq(seen.size(), 2, "hidden, then shown")
	assert_eq(seen[0][0], false)
	assert_eq(seen[1], [true, Window.MODE_WINDOWED])
	assert_eq(Rect2i(win.position, win.size), Rect2i(120, 90, 200, 100), "same place and size")


func test_hidden_while_minimized_comes_back_as_a_normal_window() -> void:
	win.mode = Window.MODE_MINIMIZED
	win.hide()
	seen = []
	Main.show_again(win)
	assert_eq(seen, [[true, Window.MODE_WINDOWED]])
