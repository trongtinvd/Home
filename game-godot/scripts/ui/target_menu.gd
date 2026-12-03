class_name TargetMenu
extends PanelContainer
## The little menu that opens to the right of a unit card while picking a target, when
## the card has attached objects that can be picked (a pilot, a sword...).
## Also (phase 3, 2026-12-04) the activated-ability menu beside my unit when nothing is being
## picked: entries can be greyed out (disabled) and carry a tooltip.
##   only attachments can be picked     -> opens when the mouse moves onto the card (or on click)
##   the card AND attachments can be    -> opens on click, listing all of them
## main.gd builds it in code and decides when to open it; the menu only reports the pick.

signal picked(key: String)

var _list := VBoxContainer.new()


func _ready() -> void:
	# top_level: not placed by the parent's layout; we set global_position ourselves.
	top_level = true
	visible = false
	var margin := MarginContainer.new()
	margin.theme_type_variation = &"PanelMargin"
	margin.add_child(_list)
	add_child(margin)


## entries: [[key, text], ...] or [[key, text, disabled, tooltip], ...].
## at: the menu's top-left corner (global position).
func open(title: String, entries: Array, at: Vector2) -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var heading := Label.new()
	heading.text = title
	heading.theme_type_variation = &"TargetMenuTitle"
	_list.add_child(heading)
	for e in entries:
		var b := Button.new()
		b.text = e[1]
		b.disabled = e.size() > 2 and e[2]
		if e.size() > 3:
			b.tooltip_text = e[3]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_on_pressed.bind(e[0]))
		_list.add_child(b)
	reset_size()  # shrink to the new content
	global_position = at
	show()


func close() -> void:
	hide()


func _on_pressed(key: String) -> void:
	close()
	picked.emit(key)


## _input sees every event before the GUI does. A click outside the menu closes it, and
## is NOT accepted, so it still reaches whatever was clicked (e.g. another card).
## make_input_local turns the event's position into this control's own coordinates.
func _input(event: InputEvent) -> void:
	if visible and event is InputEventMouseButton and event.pressed:
		var local := make_input_local(event) as InputEventMouseButton
		if not Rect2(Vector2.ZERO, size).has_point(local.position):
			close()
