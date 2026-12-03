class_name ChainNodeView
extends MarginContainer
## One node of the card being designed (scenes/designer/chain_node_view.tscn):
## grip + name + role pill, the editors for its parameters, a ✕ button, and the
## checker's errors / warnings below.  (JS: one .ci row in renderDesign)
##
## The row only SHOWS a node and REPORTS what the player does, through signals. The
## designer (card_designer.gd) owns the list of nodes and rebuilds all rows after a change.
##
## Drag & drop (left out of phase 6, because the designer didn't exist yet):
##   - drag the grip/name area (%Handle) to move this node      (JS: .drag dragstart)
##   - drop a palette node or a moved node on a row: it lands before or after
##     that row, depending on which half the mouse is over     (JS: .ci dragover / drop)

## ✕ pressed.
signal remove_pressed(index: int)
## A dropdown changed. The designer redraws, because the checker's notes, the
## visible fields (e.g. Source = Stat shows the Stat field) and the inputs may change.
signal changed(index: int)
## Something was dropped on this row; it should be inserted at `at_index`.
signal drop_requested(data: Dictionary, at_index: int)

## Category -> theme variations (themes/main_theme.tres).
const PANEL_VARIATIONS := {"effect": &"ChainNodeEffect", "logic": &"ChainNodeEffect", "passive": &"ChainNodeEffect", "target": &"ChainNodeTarget", "value": &"ChainNodeValue"}
const NAME_VARIATIONS := {"effect": &"ChainNameEffect", "logic": &"ChainNameEffect", "passive": &"ChainNameEffect", "target": &"ChainNameTarget", "value": &"ChainNameValue"}

## Position of this node in its graph (0 = first).
var index := -1
## The GraphEditor this row belongs to (a row can be dragged into another graph).
var graph_id := 0
## The node shown: {id, p}. The SAME Dictionary as in the designer's list, so editing p
## here edits the card directly (like the web version's g.p[k] = ...).
var glyph: Dictionary
## "before" / "after" while something is dragged over this row (draws a blue line), else "".
var drop_side := "":
	set(value):
		if drop_side != value:
			drop_side = value
			queue_redraw()  # _draw() runs again next frame


func _ready() -> void:
	%RemoveButton.pressed.connect(func(): remove_pressed.emit(index))
	# Only the handle starts a drag (so text fields and dropdowns still work normally).
	# Forwarding: the handle is a plain HBoxContainer without a script, so it asks THIS
	# script for its drag data. Callable() = it doesn't accept drops itself; since its
	# mouse_filter is PASS, a drop over it goes on up to this row.
	%Handle.set_drag_forwarding(_get_handle_drag_data, Callable(), Callable())
	_forward_drops(%RemoveButton)


## Show one node. `info` is its entry from CardCheck.analyze(): {depth, role, warn, err}.
func show_node(g: Dictionary, i: int, info: Dictionary) -> void:
	glyph = g
	index = i
	var cat := Glyphs.category(g.id)
	var bad: bool = not info.err.is_empty()
	%Panel.theme_type_variation = StringName(String(PANEL_VARIATIONS.get(cat, &"ChainNodeValue")) + ("Bad" if bad else ""))
	%NodeName.theme_type_variation = NAME_VARIATIONS.get(cat, &"ChainNameValue")
	%NodeName.text = Glyphs.name_of(g.id)
	%Handle.tooltip_text = tr("CHAIN_DRAG_TOOLTIP").format({"desc": Glyphs.description(g.id)})
	%Role.visible = info.role != ""
	%Role.text = info.role
	# Inputs are indented (JS: marginLeft = depth * 22px). The step is a theme constant.
	add_theme_constant_override(&"margin_left", info.depth * get_theme_constant(&"indent", &"ChainDrop"))
	_build_params()
	_build_notes(info)


## One editor per visible parameter.  (JS: the P[g.id].forEach loop)
func _build_params() -> void:
	_clear(%Params)
	for spec in Glyphs.visible_params(glyph):
		var box := HBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override(&"separation", 5)
		var editor: Control
		match spec.type:
			"select":
				editor = _make_select(spec)  # no label in front: the options say enough
			"text":
				box.add_child(_make_param_label(spec))
				editor = _make_line_edit(spec, 130, false)
			_:
				box.add_child(_make_param_label(spec))
				editor = _make_line_edit(spec, 64, true)
		editor.tooltip_text = spec.label  # a key: tooltips are translated too
		box.add_child(editor)
		%Params.add_child(box)
		_forward_drops(editor)


func _make_param_label(spec: Dictionary) -> Label:
	var label := Label.new()
	label.text = spec.label
	label.theme_type_variation = &"ChainParamLabel"
	return label


## A dropdown. The item's metadata is the saved value ("enemy"), its text the translated
## option. Changing it redraws the whole card (see the `changed` signal).
func _make_select(spec: Dictionary) -> OptionButton:
	var select := OptionButton.new()
	select.theme_type_variation = &"ChainOption"
	select.focus_mode = Control.FOCUS_NONE
	for o in spec.options:
		select.add_item(tr(o[1]))
		select.set_item_metadata(select.item_count - 1, o[0])
		if o[0] == glyph.p.get(spec.key):
			select.select(select.item_count - 1)
	# A value that is not in the list (a removed source) shows as nothing selected.
	if not spec.options.any(func(o): return o[0] == glyph.p.get(spec.key)):
		select.select(-1)
	select.item_selected.connect(func(item: int):
		glyph.p[spec.key] = select.get_item_metadata(item)
		changed.emit(index))
	return select


## A text field; for numbers, what's typed is read as a number (not a number = 0), like
## the web version. Typing does NOT redraw the card, so the field keeps the keyboard focus.
func _make_line_edit(spec: Dictionary, width: int, number: bool) -> LineEdit:
	var edit := LineEdit.new()
	edit.theme_type_variation = &"ChainLineEdit"
	edit.custom_minimum_size = Vector2(width, 0)
	edit.text = Glyphs.num_text(glyph.p.get(spec.key, 0)) if number else str(glyph.p.get(spec.key, ""))
	edit.select_all_on_focus = number
	edit.text_changed.connect(func(text: String):
		if number:
			glyph.p[spec.key] = text.to_float() if text.is_valid_float() else 0
		else:
			glyph.p[spec.key] = text)
	return edit


## The checker's errors (red) and warnings (yellow) under the row.
func _build_notes(info: Dictionary) -> void:
	_clear(%Notes)
	for text in info.err:
		%Notes.add_child(_make_note(tr("CHAIN_ERROR").format({"text": text}), &"ChainError"))
	for text in info.warn:
		%Notes.add_child(_make_note(tr("CHAIN_WARNING").format({"text": text}), &"ChainWarning"))
	%Notes.visible = %Notes.get_child_count() > 0


func _make_note(text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(80, 0)  # wrapping labels need some width to start from
	return label


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


# ---------- drag & drop ----------

## Start moving this node. The data says which node; the designer moves it on drop.
func _get_handle_drag_data(_at: Vector2) -> Variant:
	set_drag_preview(make_drag_preview(glyph.id))
	return {"type": "chain", "index": index, "graph": graph_id}


## A small colored box with the node's name, following the mouse during a drag.
## Static: the palette uses it too.
static func make_drag_preview(id: String) -> Control:
	var cat := Glyphs.category(id)
	var panel := PanelContainer.new()
	panel.theme_type_variation = PANEL_VARIATIONS.get(cat, &"ChainNodeValue")
	panel.modulate.a = 0.85
	var label := Label.new()
	label.text = Glyphs.name_of(id)
	label.theme_type_variation = NAME_VARIATIONS.get(cat, &"ChainNameValue")
	panel.add_child(label)
	return panel


## What the designer can drop: a palette node or a chain node.
static func accepts(data: Variant) -> bool:
	return data is Dictionary and data.get("type") in ["glyph", "chain"]


## Called over and over while a drag hovers this row: show the line on the near side.
func _can_drop_data(at: Vector2, data: Variant) -> bool:
	if not accepts(data):
		return false
	drop_side = "after" if at.y > size.y / 2 else "before"
	return true


func _drop_data(at: Vector2, data: Variant) -> void:
	drop_side = ""
	drop_requested.emit(data, index + (1 if at.y > size.y / 2 else 0))


## The blue line above or below the row (JS: .ci.before / .ci.after box-shadow).
## _draw() draws on top of the row's own look; the line sits in the gap between rows.
func _draw() -> void:
	if drop_side == "":
		return
	var left := float(get_theme_constant(&"margin_left"))
	var y := -4.5 if drop_side == "before" else size.y + 1.5
	draw_rect(Rect2(left, y, size.x - left, 3), get_theme_color(&"line", &"ChainDrop"))


## Text fields, dropdowns and the ✕ button are STOP controls: a drop over them would
## never reach this row. Forward it, moving `at` from their coordinates into ours.
func _forward_drops(control: Control) -> void:
	control.set_drag_forwarding(Callable(),
			func(at: Vector2, data: Variant) -> bool: return _can_drop_data(at + _offset_of(control), data),
			func(at: Vector2, data: Variant) -> void: _drop_data(at + _offset_of(control), data))


func _offset_of(control: Control) -> Vector2:
	return control.get_global_rect().position - get_global_rect().position
