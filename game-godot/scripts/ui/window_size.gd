extends Node
## Switches the game window between window sizes with F11 (the "toggle_window_size" action).
## Registered as the autoload "WindowSize", so it works in every scene.
##
## Only the window changes size. The game is still laid out for 1920x1080 (Project Settings →
## Display → Window → Viewport Width/Height), and the "canvas_items" stretch mode scales it to fit,
## so at 1600x900 everything looks the same, just smaller.

## The sizes F11 cycles through. Add more (e.g. Vector2i(1280, 720)) and F11 cycles through them all.
const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1600, 900)]

## Which entry of SIZES the window uses now. The game starts at the first one (the viewport size).
var current := 1


## Called for input that no UI control used, e.g. F11 while no text field is typing.
func _unhandled_input(event: InputEvent) -> void:
	# The action and its key (F11) are set in Project Settings → Input Map.
	if event.is_action_pressed("toggle_window_size"):
		current = (current + 1) % SIZES.size()
		apply_size(SIZES[current])
		get_viewport().set_input_as_handled()  # nothing else should react to this F11 press


## Resize the window and put it back in the middle of the screen.
func apply_size(window_size: Vector2i) -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED  # leave maximized or fullscreen, or the new size would be ignored
	window.size = window_size
	window.move_to_center()
