class_name HandTray
extends Control
## The 2D side of my hand tray: it holds the hand's CardViews (%HandList) and sits on top
## of the 3D tray in the top-down view (in the side view the 3D tray is hidden and this
## stays at the bottom of the screen). Placed with Board3D.ui_rect, so not by the camera. When the mouse is not over it, the tray sinks toward the bottom edge
## (BoardLayout.HAND_SINK units) so it doesn't cover the board; hovering raises it.
## The 3D tray (Board3D.set_tray_offset) moves along with it.
##
## main.gd calls layout() whenever the window size changes, and fan() when the number of
## cards changes.

var board: Board3D
var side := "me"
## The raised tray, in layout units (BoardLayout.MY_HAND).
var rect := BoardLayout.MY_HAND
## 0 = raised ... HAND_SINK = sunk. Starts sunk.
var offset := BoardLayout.HAND_SINK
## Is the mouse over the raised tray? Updated from mouse motion in _input.
var hovered := false
## Cards are this many layout units (BoardLayout.CARD).
var card_units := BoardLayout.CARD

@onready var _list: HBoxContainer = %HandList


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the cards take the mouse, not the tray


## Place the tray (and its 3D twin) for the current offset.
func layout() -> void:
	if board == null:
		return
	var dir := -1.0 if side == "me" else 1.0
	var r := board.ui_rect(Rect2(rect.position + Vector2(0, dir * offset), rect.size))
	position = r.position
	size = r.size
	board.set_tray_offset(side, offset)
	fan()


## Spread the cards over the tray: side by side while they fit, overlapping when not
## (an HBoxContainer with a negative separation).
func fan() -> void:
	if board == null:
		return
	var ppu := board.pixels_per_unit()
	var card_px := card_units * ppu
	var cards := _list.get_children().filter(func(c): return c is CardView)
	for c: Control in cards:
		c.custom_minimum_size = card_px
		c.size = card_px
	var n := cards.size()
	var pad := 0.05 * ppu
	var step := card_px.x + 0.1 * ppu
	if n > 1:
		step = minf(step, (size.x - 2 * pad - card_px.x) / (n - 1))
	_list.add_theme_constant_override(&"separation", int(step - card_px.x))
	_list.position = Vector2(pad, (size.y - card_px.y) / 2)
	_list.size = Vector2(size.x - 2 * pad, card_px.y)


## Watch the mouse: _input sees every event before the GUI, without taking it. The tray's
## own rect moves while it sinks, so we test against where the RAISED tray would be.
## make_input_local: the event position in this control's coordinates.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and board != null and is_visible_in_tree():
		var local := (make_input_local(event) as InputEventMouseMotion).position
		var raised := board.ui_rect(rect)
		hovered = Rect2(raised.position - position, raised.size).has_point(local)


## Raise while the mouse is over the raised tray area. During a drag the tray keeps its
## height (a tray that moves away under a dragged card would be confusing).
func _process(delta: float) -> void:
	if board == null or not is_visible_in_tree():
		return
	var want := 0.0 if hovered else BoardLayout.HAND_SINK
	if get_viewport().gui_is_dragging():
		want = offset
	if absf(want - offset) > 0.001:
		offset = move_toward(offset, want, delta * BoardLayout.HAND_SINK * 6.0)
		layout()
