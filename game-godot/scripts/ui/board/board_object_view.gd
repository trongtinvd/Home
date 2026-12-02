class_name BoardObjectView
extends PanelContainer
## Base script for everything that draws one board object. Subclasses (UnitView...)
## override _redraw().
##
## Since phase 7 a view draws a SNAPSHOT of the object (a Dictionary made by
## BoardObject.snapshot(), see Game.snapshot), not the live object: the screen may show
## an older moment than the rules (animations), so it can't just read the object.
##
## scenes/board/object_view.tscn uses this script directly: it is the fallback look for
## object kinds that don't have their own scene yet (just the name, kind and attachments).

## Left click on this object. ZoneView passes it on; main.gd uses it for target picks.
signal pressed(view: BoardObjectView)
## The mouse moved onto this object (main.gd opens the attachment menu while picking).
signal hovered(view: BoardObjectView)

## The snapshot shown: {object_id, kind, name, side, attachments: [snapshots], ...stats}.
var data: Dictionary
var _base_variation: StringName


func _ready() -> void:
	_base_variation = theme_type_variation
	mouse_entered.connect(func(): hovered.emit(self))


## Show this snapshot. Call after the view is in the tree (add_child first).
func show_object(d: Dictionary) -> void:
	data = d
	_redraw()


func _redraw() -> void:
	%ObjectName.text = data.name
	%Kind.text = String(data.kind)
	_show_attachments()


## Fill the %Attachments row with one small label per attached object ("+ Sword").
## Every view scene that has an %Attachments node can call this.
func _show_attachments() -> void:
	var row: Control = %Attachments
	for child in row.get_children():
		child.queue_free()
	for a in data.attachments:
		var label := Label.new()
		label.theme_type_variation = &"AttachmentLabel"
		label.text = tr("ATTACHMENT").format({"name": a.name})
		row.add_child(label)
	row.visible = not data.attachments.is_empty()


## Yellow border while it can be picked as a target: the variation with "Target" added,
## e.g. UnitPanel -> UnitPanelTarget (themes/main_theme.tres).
func set_targetable(on: bool) -> void:
	theme_type_variation = StringName(String(_base_variation) + "Target") if on else _base_variation


## Hover text for this object (the zone shows the texts of all its views together).
func tooltip() -> String:
	return "%s (%s)" % [data.name, data.kind]


## mouse_filter is PASS (see the .tscn): the click reaches this view first. accept_event()
## stops it there, so the zone underneath doesn't ALSO get it. The tooltip still comes from
## the zone: this view has no tooltip text, and with PASS Godot then asks the parent.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(self)
		accept_event()
