class_name CardDesigner
extends Node
## The card designer (phase 9; JS: designer.js). Owns the card being built (`design`, a
## list of nodes) and drives the designer panel of Main.tscn:
##   - the palette: click a node to add it at the end, or drag it onto the card
##   - the chain: one ChainNodeView per node, indented by CardCheck.analyze(), with
##     editors for the node's params and the checker's notes; drag rows to reorder
##   - Add to hand / Add to deck, disabled while the card is empty or illegal
##
## It changes no game state itself: Add to hand / deck emit `add_requested`, and main.gd
## turns that into a queued Game action like every other player action.
##
## Like EventPlayer, it's a plain Node added by main.gd, and main.gd hands it the
## controls it uses (setup()), so Main.tscn needed no changes.

## Add to hand (where = "hand") or Add to deck (where = "deck") pressed on a legal card.
signal add_requested(where: String, card_name: String, glyphs: Array)

const ChainNodeScene := preload("res://scenes/designer/chain_node_view.tscn")
const PaletteEntryScene := preload("res://scenes/designer/palette_entry.tscn")
const CATEGORY_VARIATIONS := {"effect": &"PaletteCategoryEffect", "logic": &"PaletteCategoryEffect", "target": &"PaletteCategoryTarget", "value": &"PaletteCategoryValue"}

## The card being designed: [{id, p}, ...], top to bottom.  (JS: design)
var design: Array = []

var _name_edit: LineEdit
var _chain: Container
var _empty_label: Label
var _error_label: Label
var _add_hand: Button
var _add_deck: Button
var _rows: Array[ChainNodeView] = []


## Get the designer's controls from main.gd and wire them up.
func setup(name_edit: LineEdit, chain: Container, error_label: Label, add_hand: Button,
		add_deck: Button, clear_button: Button, palette: Container) -> void:
	_name_edit = name_edit
	_chain = chain
	_empty_label = chain.get_node("ChainEmpty")
	_empty_label.theme_type_variation = &"ChainEmpty"
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label = error_label
	_add_hand = add_hand
	_add_deck = add_deck
	_add_hand.pressed.connect(_on_add_pressed.bind("hand"))
	_add_deck.pressed.connect(_on_add_pressed.bind("deck"))
	clear_button.pressed.connect(clear)
	# The name matters for capsules (a card may not capsule itself): check again while typing.
	_name_edit.text_changed.connect(func(_text: String):
		if design.any(func(g): return g.id == "capsule"):
			render())
	# A drop on the chain itself (between or below the rows) adds at the end.
	_chain.set_drag_forwarding(Callable(), _can_drop_on_chain, _drop_on_chain)
	_build_palette(palette)
	set_process(false)  # only during drags, see _notification
	render()


## ✎ on a hand card: edit a copy of its nodes.  (JS: the ed button in cardEl)
func load_card(card: Dictionary) -> void:
	design = Glyphs.clone(card.glyphs)
	_name_edit.text = card.name
	render()


## The card being designed as {name, glyphs} (a copy), or {} while the chain is empty.
## An empty name stays "" here; callers pick a default.  (JS: currentCard in saved.js)
func current_card() -> Dictionary:
	if design.is_empty():
		return {}
	return {"name": _name_edit.text.strip_edges(), "glyphs": Glyphs.clone(design)}


## Clear button.  (JS: #clearChain)
func clear() -> void:
	design = []
	_name_edit.text = ""
	render()


## Add a new node of type `id` at position `at` (-1 = at the end).
func add_node(id: String, at := -1) -> void:
	design.insert(design.size() if at < 0 else at, Glyphs.make(id))
	render()


## Move the node at `from` so it lands where `at` pointed BEFORE it was taken out.
## (JS: dropChain: splice out, then splice in at from < at ? at - 1 : at)
func move_node(from: int, at: int) -> void:
	var g: Dictionary = design.pop_at(from)
	design.insert(at - 1 if from < at else at, g)
	render()


func remove_node(i: int) -> void:
	design.remove_at(i)
	render()


# ---------- drawing ----------

## Rebuild every row from `design`. Cheap enough (a card has a handful of nodes) and much
## simpler than syncing, because one change can re-indent everything below it.  (JS: renderDesign)
func render() -> void:
	for row in _rows:
		_chain.remove_child(row)
		row.queue_free()
	_rows.clear()
	var analysis := CardCheck.analyze(design, _name_edit.text.strip_edges())
	for i in design.size():
		var row: ChainNodeView = ChainNodeScene.instantiate()
		_chain.add_child(row)
		row.show_node(design[i], i, analysis[i])
		# Deferred: these handlers rebuild the rows, which frees the row that is still
		# busy sending the signal. Running them at the end of the frame avoids that.
		row.remove_pressed.connect(remove_node, CONNECT_DEFERRED)
		row.changed.connect(func(_i): render(), CONNECT_DEFERRED)
		row.drop_requested.connect(_on_row_drop, CONNECT_DEFERRED)
		_rows.append(row)
	_empty_label.visible = design.is_empty()
	var errors: Array = [] if design.is_empty() else CardCheck.errors(design, _name_edit.text.strip_edges())
	_error_label.visible = not errors.is_empty()
	_error_label.text = tr("DESIGN_ILLEGAL_ONE" if errors.size() == 1 else "DESIGN_ILLEGAL_MANY").format({"n": errors.size()})
	_add_hand.disabled = design.is_empty() or not errors.is_empty()
	_add_deck.disabled = _add_hand.disabled


## One heading + a 2-column grid of entries per category.  (JS: buildPalette)
func _build_palette(palette: Container) -> void:
	for cat in Glyphs.CATS:
		var ids := Glyphs.DEFS.keys().filter(func(id): return Glyphs.DEFS[id].c == cat[0])
		if ids.is_empty():
			continue
		var heading := Label.new()
		heading.text = cat[1]  # a translation key
		heading.uppercase = true
		heading.theme_type_variation = CATEGORY_VARIATIONS[cat[0]]
		palette.add_child(heading)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override(&"h_separation", 6)
		grid.add_theme_constant_override(&"v_separation", 6)
		palette.add_child(grid)
		for id in ids:
			var entry: PaletteEntry = PaletteEntryScene.instantiate()
			grid.add_child(entry)
			entry.setup(id)
			entry.pressed.connect(add_node)  # click = add at the end


func _on_add_pressed(where: String) -> void:
	if design.is_empty() or not CardCheck.errors(design, _name_edit.text.strip_edges()).is_empty():
		return  # the buttons are disabled then anyway
	add_requested.emit(where, _name_edit.text.strip_edges(), Glyphs.clone(design))


# ---------- drag & drop ----------
# Drops on a row are handled by the row (before / after it), drops on the chain's empty
# space here (at the end). Both end in _insert().

func _on_row_drop(data: Dictionary, at: int) -> void:
	_insert(data, at)


func _can_drop_on_chain(_at: Vector2, data: Variant) -> bool:
	return ChainNodeView.accepts(data)


func _drop_on_chain(_at: Vector2, data: Variant) -> void:
	_insert(data, design.size())


func _insert(data: Dictionary, at: int) -> void:
	if data.type == "glyph":
		add_node(data.id, at)
	elif data.type == "chain":
		move_node(data.index, at)


## Drop markers: Godot tells a row when a drag is over it (_can_drop_data), but not when it
## leaves. So during a drag we check every frame which row is under the mouse and clear the
## others' line, like main.gd does for the spell zone highlight.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		set_process(true)
	elif what == NOTIFICATION_DRAG_END:
		set_process(false)
		for row in _rows:
			row.drop_side = ""
		if _empty_label:
			_empty_label.theme_type_variation = &"ChainEmpty"


func _process(_delta: float) -> void:
	var viewport := _chain.get_viewport()
	var hovered := viewport.gui_get_hovered_control()
	var ok := ChainNodeView.accepts(viewport.gui_get_drag_data())
	for row in _rows:
		if not ok or hovered == null or not (hovered == row or row.is_ancestor_of(hovered)):
			row.drop_side = ""
	# Over the chain's empty space: the node would go at the end.
	var over_chain := ok and (hovered == _chain or hovered == _empty_label)
	if over_chain and not _rows.is_empty():
		_rows.back().drop_side = "after"
	_empty_label.theme_type_variation = &"ChainEmptyOver" if over_chain else &"ChainEmpty"
