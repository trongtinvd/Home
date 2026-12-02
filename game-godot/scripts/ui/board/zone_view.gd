class_name ZoneView
extends PanelContainer
## One zone of the board (scenes/board/zone_view.tscn). Main.gd makes 20 of these.
## The zone itself draws nothing but its background: for every object on the zone it
## instantiates a view scene (unit_view.tscn, ...) into %Objects.
##
## A zone view doesn't know about Game: Main.gd hands it the zone snapshot to show
## (show_zone), and the view only reports clicks and hovers (signals).

## Left click on the zone itself (not on an object).  (JS: cell.onclick = choose(...))
signal pressed(row: int, col: int)
## Left click / mouse over on one of its objects.
signal object_pressed(view: BoardObjectView)
signal object_hovered(view: BoardObjectView)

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

var _data := {}
var _base_variation: StringName
var _flash_tween: Tween


func _ready() -> void:
	# Theme type variations work like CSS classes: the look of "ZoneOpp" / "ZoneMine"
	# is defined in themes/main_theme.tres.
	_base_variation = &"ZoneOpp" if row < 2 else &"ZoneMine"
	theme_type_variation = _base_variation


## Show a zone snapshot {row, col, objects: [object snapshots]}. A view is made for each
## new object, kept (and updated) for objects that are still here, and removed for
## objects that left. Objects are matched by object_id.
func show_zone(d: Dictionary) -> void:
	_data = d
	var old_views := {}  # object_id -> its view
	for v in %Objects.get_children():
		old_views[v.data.object_id] = v
	for i in d.objects.size():
		var o: Dictionary = d.objects[i]
		var view: BoardObjectView = old_views.get(o.object_id)
		if view and view.data.kind == o.kind:
			old_views.erase(o.object_id)
		else:
			view = VIEW_SCENES.get(o.kind, FALLBACK_VIEW).instantiate()
			%Objects.add_child(view)
			view.pressed.connect(object_pressed.emit)
			view.hovered.connect(object_hovered.emit)
		view.show_object(o)
		%Objects.move_child(view, i)  # same order as the zone's objects
	for v in old_views.values():  # objects that left the zone
		%Objects.remove_child(v)
		v.queue_free()


## The object views on this zone (attachments are drawn inside their host's view).
func object_views() -> Array[BoardObjectView]:
	var out: Array[BoardObjectView] = []
	for v in %Objects.get_children():
		out.append(v)
	return out


## While a target is being picked: a yellow border if the zone itself can be picked
## (ZoneOppTarget / ZoneMineTarget), faded if nothing on it can be picked.
## `dim` false + `on` false = normal look (also used to switch the marks off).
func set_target_marks(on: bool, dim: bool) -> void:
	theme_type_variation = StringName(String(_base_variation) + "Target") if on else _base_variation
	modulate.a = 0.35 if dim else 1.0


## Flash the zone: brighten it at once, then a Tween fades it back over 0.45 s.
## (JS: flashCell + the CSS "flash" animation)
## A Tween animates a property over time; create_tween() ties it to this node, so it
## stops by itself if the node is freed.
func flash() -> void:
	if _flash_tween:
		_flash_tween.kill()  # restart if it is still running
	self_modulate = Color(1.9, 1.75, 0.8)  # above 1 = brighter (yellowish)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "self_modulate", Color.WHITE, 0.45)


## Hover text, built when the mouse rests on the zone (so it always shows current stats).
## Overriding _get_tooltip() replaces the fixed tooltip_text property.
func _get_tooltip(_at_position: Vector2) -> String:
	var row_name := tr(Game.NAMES[row])
	if _data.is_empty() or _data.objects.is_empty():
		return tr("ZONE_EMPTY_TOOLTIP").format({"row": row_name})
	var lines := [row_name]
	for v in %Objects.get_children():
		lines.append(v.tooltip())
	return "\n".join(lines)


## A click on the zone's own background (clicks on objects are accepted by the object views).
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(row, col)
		accept_event()  # handled: don't pass the click on to the parents
