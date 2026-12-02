class_name ZoneView
extends PanelContainer
## One zone of the board (scenes/board/zone_view.tscn). Main.gd makes 20 of these.
## The zone itself draws nothing but its background: for every object on the zone it
## instantiates a view scene (unit_view.tscn, ...) into %Objects.
##
## A zone view doesn't know about Game: Main.gd hands it the Zone to show (show_zone),
## and the view only reports clicks (the pressed signal).

## Emitted on left click. Phase 8 (manual targeting) uses it.  (JS: cell.onclick = choose(...))
signal pressed(row: int, col: int)

## Which scene draws which kind of object (BoardObject.kind()). Add a line per new kind,
## e.g. &"item": preload("res://scenes/board/item_view.tscn"). Kinds not listed here use
## FALLBACK_VIEW, so a new object type shows up on the board before it has its own look.
const VIEW_SCENES := {
	&"unit": preload("res://scenes/board/unit_view.tscn"),
}
const FALLBACK_VIEW := preload("res://scenes/board/object_view.tscn")

## Where this zone sits on the board. Set by Main.gd before add_child().
var row := 0
var col := 0

var _zone: Zone


func _ready() -> void:
	# Theme type variations work like CSS classes: the look of "ZoneOpp" / "ZoneMine"
	# is defined in themes/main_theme.tres.
	theme_type_variation = &"ZoneOpp" if row < 2 else &"ZoneMine"


## Show what is on the zone. A view is made for each new object, kept for objects that
## are still here, and removed for objects that left. Stat changes (hp, power...) are not
## handled here: each view redraws itself when its object changes (BoardObjectView.bind).
func show_zone(zone: Zone) -> void:
	_zone = zone
	var old_views := {}  # object -> its view
	for v in %Objects.get_children():
		old_views[v.obj] = v
	for i in zone.objects.size():
		var o: BoardObject = zone.objects[i]
		var view: BoardObjectView = old_views.get(o)
		if view:
			old_views.erase(o)
		else:
			view = VIEW_SCENES.get(o.kind(), FALLBACK_VIEW).instantiate()
			%Objects.add_child(view)
			view.bind(o)
		%Objects.move_child(view, i)  # same order as zone.objects
	for v in old_views.values():  # objects that left the zone
		%Objects.remove_child(v)
		v.queue_free()


## Hover text, built when the mouse rests on the zone (so it always shows current stats).
## Overriding _get_tooltip() replaces the fixed tooltip_text property.
func _get_tooltip(_at_position: Vector2) -> String:
	var row_name := tr(Game.NAMES[row])
	if _zone == null or _zone.is_empty():
		return tr("ZONE_EMPTY_TOOLTIP").format({"row": row_name})
	var lines := [row_name]
	for v in %Objects.get_children():
		lines.append(v.tooltip())
	return "\n".join(lines)


## Mouse/touch input that lands on this control (the object views ignore the mouse).
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(row, col)
		accept_event()  # handled: don't pass the click on to the parents
