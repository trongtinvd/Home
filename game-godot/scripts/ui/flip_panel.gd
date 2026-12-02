class_name FlipPanel
extends Control
## A panel with two faces (Spells / Log, Inspector / Builder): flip() turns it over like a
## card. Purely visual: flipping never touches Game, so it can't interrupt a play.
##
## How the flip looks: the panel squeezes to zero width around its centre (scale.x 1 -> 0),
## the other face is shown, and it widens again (0 -> 1). pivot_offset = the centre.

signal flipped(showing_back: bool)

@export var front: Control
@export var back: Control
## Seconds for the whole flip.
@export var duration := 0.25

var showing_back := false
var _tween: Tween


func _ready() -> void:
	front.visible = true
	back.visible = false


func flip() -> void:
	show_face(not showing_back)


## Show the back (true) or the front (false). Does nothing if that face already shows.
func show_face(to_back: bool, animate := true) -> void:
	if to_back == showing_back:
		return
	showing_back = to_back
	if _tween:
		_tween.kill()
	if not animate or not is_inside_tree():
		_swap()
		scale.x = 1.0
		return
	pivot_offset = size / 2
	_tween = create_tween()
	_tween.tween_property(self, "scale:x", 0.0, duration / 2).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(_swap)
	_tween.tween_property(self, "scale:x", 1.0, duration / 2).set_trans(Tween.TRANS_SINE)


func _swap() -> void:
	front.visible = not showing_back
	back.visible = showing_back
	flipped.emit(showing_back)
