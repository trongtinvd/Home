class_name BoardInput
extends Control
## The mouse on the 3D board. A see-through Control that covers the whole screen BEHIND
## the 2D panels (main.gd makes it the first child), so the panels get the mouse first and
## everything else lands here. It asks Board3D.pick() what is under the mouse and turns
## that into signals for main.gd, like the old 2D ZoneView / PlayerFace / pile overlays did.
##
## Why a Control and not physics bodies + _unhandled_input? Being a Control it also takes
## part in the GUI's drag & drop (a hand card can be dropped on the 3D deck pile:
## _can_drop_data / _drop_data) and gives tooltips (_get_tooltip), with the same API as
## any other Control.
##
## Middle mouse drag in the side view tilts the camera (Board3D.tilt).

signal tile_pressed(row: int, col: int)
signal object_pressed(piece: ObjectPiece3D)
## The mouse moved onto another object (main.gd: Inspector, attachment menu).
signal object_hovered(piece: ObjectPiece3D)
signal pile_pressed(id: StringName)
signal plate_pressed(who: String)
signal action_pressed(index: int)
## A hand card was dropped on a pile (only my deck accepts cards for now).
signal card_dropped(pile: StringName, card: Dictionary)

## Degrees of tilt per pixel of middle mouse drag.
const TILT_PER_PIXEL := 0.25

var board: Board3D
var _tilting := false


func _ready() -> void:
	name = "BoardInput"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if board == null:
		return
	if event is InputEventMouseMotion:
		if _tilting:
			board.tilt(event.relative.y * TILT_PER_PIXEL)  # drag down = look more from above
		else:
			hover_at(event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_tilting = event.pressed and board.is_side_view()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			click_at(event.position)
			accept_event()


## What the mouse is over now: highlight it, set the cursor, report a new object.
func hover_at(at: Vector2) -> void:
	var info := board.pick(at)
	var before := board.hovered()
	board.set_hover(info)
	mouse_default_cursor_shape = Control.CURSOR_ARROW if info.is_empty() or info.type == "tile" \
			else Control.CURSOR_POINTING_HAND
	if info.get("type") == "object" and Board3D._key(info) != Board3D._key(before):
		object_hovered.emit(info.piece)


## A left click at a screen point. Public, so tests can click a 3D piece directly.
func click_at(at: Vector2) -> void:
	var info := board.pick(at)
	match info.get("type"):
		"tile": tile_pressed.emit(info.row, info.col)
		"object": object_pressed.emit(info.piece)
		"pile": pile_pressed.emit(info.id)
		"plate": plate_pressed.emit(info.who)
		"action": action_pressed.emit(info.index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and board:
		board.set_hover({})  # the mouse went onto a panel
	elif what == NOTIFICATION_DRAG_END and board:
		board.set_drop_pile(&"")


## Godot asks for the tooltip text when the mouse rests; it depends on what is under it.
func _get_tooltip(at: Vector2) -> String:
	return board.tooltip(board.pick(at)) if board else ""


# ---------- drag & drop: a hand card onto a 3D pile ----------

func _can_drop_data(at: Vector2, data: Variant) -> bool:
	var ok := can_drop_at(at, data)
	board.set_drop_pile(&"my_deck" if ok else &"")
	return ok


func can_drop_at(at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.get("type") == "card" and data.get("from") == "hand"):
		return false
	var info := board.pick(at)
	return info.get("type") == "pile" and info.id == &"my_deck"


func _drop_data(_at: Vector2, data: Variant) -> void:
	board.set_drop_pile(&"")
	card_dropped.emit(&"my_deck", data.card)
