class_name BoardObjectView
extends PanelContainer
## Base script for everything that draws one BoardObject. The view only READS the object:
## bind(obj) remembers it and redraws whenever the object emits `changed`.
## Subclasses (UnitView...) override _redraw().
##
## scenes/board/object_view.tscn uses this script directly: it is the fallback look for
## object kinds that don't have their own scene yet (just the name, kind and attachments).

var obj: BoardObject


## Show this object. Call after the view is in the tree (add_child first).
func bind(o: BoardObject) -> void:
	obj = o
	# When this view is freed, Godot removes this connection by itself.
	obj.changed.connect(_redraw)
	_redraw()


func _redraw() -> void:
	%ObjectName.text = obj.name
	%Kind.text = String(obj.kind())
	_show_attachments()


## Fill the %Attachments row with one small label per attached object ("+ Sword").
## Every view scene that has an %Attachments node can call this.
func _show_attachments() -> void:
	var row: Control = %Attachments
	for child in row.get_children():
		child.queue_free()
	for a in obj.attachments:
		var label := Label.new()
		label.theme_type_variation = &"AttachmentLabel"
		label.text = tr("ATTACHMENT").format({"name": a.name})
		row.add_child(label)
	row.visible = not obj.attachments.is_empty()


## Hover text for this object (the zone shows the texts of all its views together).
func tooltip() -> String:
	return "%s (%s)" % [obj.name, obj.kind()]
