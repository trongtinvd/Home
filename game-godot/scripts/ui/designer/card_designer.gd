class_name CardDesigner
extends Node
## The card designer (phase 9; JS: designer.js). Owns the card being built and drives the
## designer panel of Main.tscn:
##   - the frame dropdown (2026-12-03): Spell or Unit (see CardFrames)
##   - one section per node graph of the frame, each edited by a GraphEditor (the old chain):
##       spell  Spell HP, Effect
##       unit   Power, HP, Types (species search), Triggers / Activated / Passives (each a
##              collapsible box with its header fields and its HP, condition, effect graphs)
##   - the palette: click a node to add it to the active graph (the last one clicked; the
##     effect at first), or drag it onto any graph
##   - Add to hand / Add to deck, disabled while the card is illegal
##
## It changes no game state itself: Add to hand / deck emit `add_requested`, and main.gd
## turns that into a queued Game action like every other player action.
##
## Like EventPlayer, it's a plain Node added by main.gd, and main.gd hands it the
## controls it uses (setup()).

## Add to hand (where = "hand") or Add to deck (where = "deck") pressed on a legal card.
## frame = the card's frame fields (CardFrames.fields).
signal add_requested(where: String, card_name: String, glyphs: Array, frame: Dictionary)

const PaletteEntryScene := preload("res://scenes/designer/palette_entry.tscn")
const CATEGORY_VARIATIONS := {"effect": &"PaletteCategoryEffect", "logic": &"PaletteCategoryEffect", "passive": &"PaletteCategoryEffect", "target": &"PaletteCategoryTarget", "value": &"PaletteCategoryValue"}
const FRAMES := [[CardFrames.SPELL, "FRAME_SIMPLE_SPELL"], [CardFrames.UNIT, "FRAME_UNIT"]]

## The card being designed, one per frame (switching frames and back keeps each):
## spell {frame, hp, glyphs}, unit {frame, power, hp, types, triggers, activate, passive}.
var _cards := {}
var _frame := CardFrames.SPELL
## The spell's effect: [{id, p}, ...], top to bottom (the old single chain; tests use it).
var design: Array:
	get:
		return _cards[CardFrames.SPELL].glyphs

var _name_edit: LineEdit
var _chain: Container
var _error_label: Label
var _add_hand: Button
var _add_deck: Button
var _frame_select: OptionButton
## The sections, rebuilt when the frame or the list of abilities changes.
var _sections: VBoxContainer
var _editors: Array[GraphEditor] = []
var _active: GraphEditor = null
var _titles := {}  # editor id -> its title Label
## Ability boxes folded shut: "triggers/0" -> true.
var _collapsed := {}
var _species_edit: LineEdit
var _species_list: VBoxContainer


## Get the designer's controls from main.gd and wire them up.
func setup(name_edit: LineEdit, chain: Container, error_label: Label, add_hand: Button,
		add_deck: Button, clear_button: Button, palette: Container, frame_select: OptionButton = null) -> void:
	_name_edit = name_edit
	_chain = chain
	_chain.get_node("ChainEmpty").visible = false  # each graph has its own hint now
	_sections = VBoxContainer.new()
	_sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections.add_theme_constant_override(&"separation", 6)
	_chain.add_child(_sections)
	_error_label = error_label
	_add_hand = add_hand
	_add_deck = add_deck
	_add_hand.pressed.connect(_on_add_pressed.bind("hand"))
	_add_deck.pressed.connect(_on_add_pressed.bind("deck"))
	clear_button.pressed.connect(clear)
	# The name matters for capsules (a card may not capsule itself): check again while typing.
	_name_edit.text_changed.connect(func(_text: String): _recheck(true))
	_frame_select = frame_select
	if _frame_select:
		_frame_select.clear()
		for f in FRAMES:
			_frame_select.add_item(f[1])
		_frame_select.disabled = false
		_frame_select.item_selected.connect(func(i: int): set_frame(FRAMES[i][0]))
	_build_palette(palette)
	set_process(false)  # only during drags, see _notification
	_reset_cards()
	render()


func _reset_cards() -> void:
	_cards = {CardFrames.SPELL: CardFrames.spell("", []), CardFrames.UNIT: CardFrames.unit("", 1, 1)}
	_collapsed = {}


func frame() -> String:
	return _frame


func set_frame(f: String) -> void:
	_frame = f
	if _frame_select:
		_frame_select.select(FRAMES.map(func(x): return x[0]).find(f))
	_active = null
	render()


## The card being designed (the live one: the editors change it).
func card() -> Dictionary:
	return _cards[_frame]


## ✎ on a hand card, Edit on a saved card: edit a copy of it.  (JS: the ed button in cardEl)
func load_card(c: Dictionary) -> void:
	_reset_cards()
	var f := CardFrames.frame(c)
	var copy: Dictionary = _cards[f]
	copy.glyphs = Glyphs.clone(c.get("glyphs", []))
	for k in CardFrames.FIELDS:
		if k != "frame":
			if c.has(k):
				copy[k] = c[k].duplicate(true)
			elif k == "hp" and f == CardFrames.SPELL:
				copy.hp = []  # an old card without HP: the designer shows it needs one
	_name_edit.text = c.name
	set_frame(f)


## The card being designed as {name, glyphs, frame fields} (a copy), or {} while a spell's
## effect is empty. An empty name stays "" here; callers pick a default.  (JS: currentCard)
func current_card() -> Dictionary:
	var c := card()
	if not CardFrames.is_unit(c) and c.glyphs.is_empty():
		return {}
	var out := {"name": _name_edit.text.strip_edges(), "glyphs": Glyphs.clone(c.glyphs)}
	out.merge(CardFrames.fields(c))
	return out


## Clear button.  (JS: #clearChain) Back to a new card of the current frame.
func clear() -> void:
	_cards[_frame] = CardFrames.spell("", []) if _frame == CardFrames.SPELL else CardFrames.unit("", 1, 1)
	_name_edit.text = ""
	_active = null
	render()


## Add a node of type `id` to the active graph at `at` (-1 = at the end).
func add_node(id: String, at := -1) -> void:
	_active_editor().add_node(id, at)


func move_node(from: int, at: int) -> void:
	_active_editor().move_node(from, at)


func remove_node(i: int) -> void:
	_active_editor().remove_node(i)


func _active_editor() -> GraphEditor:
	if _active == null or not _editors.has(_active):
		_activate(_editors.back() if _frame == CardFrames.SPELL else _editors[0])
	return _active


func _activate(e: GraphEditor) -> void:
	_active = e
	for eid in _titles:
		var t: Label = _titles[eid]
		var base: String = t.get_meta("text")
		t.text = ("▶ " + base) if _active and eid == _active.id else base


# ---------- drawing ----------

## Rebuild every section of the frame.
func render() -> void:
	var keep_key := ""
	for e in _editors:
		if e == _active:
			keep_key = e.get_meta("key")
		e.queue_free()
	_editors.clear()
	_titles.clear()
	_active = null
	for child in _sections.get_children():
		_sections.remove_child(child)
		child.queue_free()
	_species_edit = null
	var c := card()
	if _frame == CardFrames.SPELL:
		_add_graph(_sections, c, "hp", "SECTION_SPELL_HP", {}, "value", true)
		_add_graph(_sections, c, "glyphs", "SECTION_EFFECT", {}, "effect", true)
	else:
		_add_graph(_sections, c, "power", "SECTION_POWER", {}, "value", true)
		_add_graph(_sections, c, "hp", "SECTION_UNIT_HP", {}, "value", true)
		_add_types(c)
		_add_ability_list(c, "triggers", "SECTION_TRIGGERS", "SECTION_TRIGGER")
		_add_ability_list(c, "activate", "SECTION_ACTIVATE", "SECTION_ACTIVATED")
		_add_ability_list(c, "passive", "SECTION_PASSIVES", "SECTION_PASSIVE")
	for e in _editors:
		if e.get_meta("key") == keep_key:
			_active = e
	_activate(_active if _active else (_editors.back() if _frame == CardFrames.SPELL else _editors[0]))
	_recheck(false)


## Check the whole card again: the error line and the Add buttons (and the rows, when
## `rows`: the name changed, which capsule checks depend on).
func _recheck(rows: bool) -> void:
	if rows:
		for e in _editors:
			e.render()
	var c := current_card()
	var errors: Array = [] if c.is_empty() else CardFrames.errors(c)
	var warnings: Array = [] if c.is_empty() else CardFrames.warnings(c)
	_error_label.visible = not errors.is_empty()
	_error_label.text = tr("DESIGN_ILLEGAL_ONE" if errors.size() == 1 else "DESIGN_ILLEGAL_MANY").format({"n": errors.size()})
	_error_label.tooltip_text = "\n".join(errors + warnings)
	_add_hand.disabled = c.is_empty() or not errors.is_empty()
	_add_deck.disabled = _add_hand.disabled


## A titled graph editor for c[key] (or ability[key]) inside `parent`.
func _add_graph(parent: Container, owner: Dictionary, key: String, title_key: String, args: Dictionary,
		mode: String, required: bool, path := "") -> GraphEditor:
	if not owner.get(key) is Array:
		owner[key] = []
	var title := Label.new()
	var text := tr(title_key).format(args) if args else tr(title_key)
	title.set_meta("text", text)
	title.text = text
	title.theme_type_variation = &"SmallDimLabel"
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(title)
	var e := GraphEditor.new(owner[key], mode, required)
	e.set_meta("key", path + key)
	e.card_name = func() -> String: return _name_edit.text.strip_edges()
	add_child(e)
	parent.add_child(e.box)
	e.changed.connect(func(): _recheck(false))
	e.activated.connect(_activate)
	title.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			_activate(e))
	_titles[e.id] = title
	_editors.append(e)
	e.render()
	return e


## Unit types: a text field with the closest species below it (names and aliases, ranked by
## string distance), and the chosen ones as removable chips. Unknown species just warn.
func _add_types(c: Dictionary) -> void:
	var title := Label.new()
	title.text = "SECTION_TYPES"
	title.theme_type_variation = &"SmallDimLabel"
	_sections.add_child(title)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override(&"h_separation", 4)
	chips.add_theme_constant_override(&"v_separation", 4)
	_sections.add_child(chips)
	for i in c.types.size():
		var t: String = c.types[i]
		var chip := Button.new()
		var known := Species.exists(t)
		chip.text = ("%s ✕" % t) if known else ("⚠ %s ✕" % t)
		chip.tooltip_text = tr("TYPE_REMOVE_TOOLTIP") if known else tr("CHECK_UNKNOWN_SPECIES").format({"type": t})
		chip.theme_type_variation = &"SmallButton"
		chip.focus_mode = Control.FOCUS_NONE
		chip.pressed.connect(func():
			c.types.remove_at(i)
			render.call_deferred())
		chips.add_child(chip)
	_species_edit = LineEdit.new()
	_species_edit.placeholder_text = "TYPE_PLACEHOLDER"
	_species_edit.theme_type_variation = &"ChainLineEdit"
	_sections.add_child(_species_edit)
	_species_list = VBoxContainer.new()
	_species_list.add_theme_constant_override(&"separation", 2)
	_sections.add_child(_species_list)
	_species_edit.text_changed.connect(_show_species)
	_species_edit.text_submitted.connect(func(text: String):
		var hits := Species.search(text, 1)
		var pick: String = text.strip_edges()
		if not hits.is_empty() and Species.normalize(hits[0].text) == Species.normalize(text):
			pick = hits[0].name  # exactly a known name or alias: store the canonical name
		add_type(pick))


## The matches for what is typed, as buttons under the field.
func _show_species(text: String) -> void:
	for child in _species_list.get_children():
		_species_list.remove_child(child)
		child.queue_free()
	for hit in Species.search(text, 6):
		var b := Button.new()
		b.text = hit.name if hit.text == hit.name else "%s (%s)" % [hit.name, hit.text]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.theme_type_variation = &"SmallButton"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(add_type.bind(hit.name))
		_species_list.add_child(b)


## Add a species to the unit being designed (unknown names are kept, with a warning).
func add_type(t: String) -> void:
	t = t.strip_edges()
	var c := card()
	if t == "" or not CardFrames.is_unit(c) or c.types.has(t):
		return
	c.types.append(t)
	render.call_deferred()


## Species matches shown for `text` right now (tests use it).
func species_suggestions() -> Array:
	return [] if _species_list == null else _species_list.get_children().map(func(b): return b.text)


## Triggers / Activated / Passives: a title with a + button, then one box per ability.
func _add_ability_list(c: Dictionary, kind: String, list_title: String, item_title: String) -> void:
	var head := HBoxContainer.new()
	var title := Label.new()
	title.text = list_title
	title.theme_type_variation = &"PanelTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var add := Button.new()
	add.text = "BTN_ADD_ABILITY"
	add.theme_type_variation = &"SmallButton"
	add.focus_mode = Control.FOCUS_NONE
	add.pressed.connect(func(): add_ability(kind))
	head.add_child(add)
	_sections.add_child(head)
	var items: Array = c[kind]
	for i in items.size():
		_add_ability_box(items, i, kind, item_title)


## Add a new trigger / activated / passive ability to the unit being designed.
func add_ability(kind: String) -> void:
	var c := card()
	if not CardFrames.is_unit(c):
		return
	match kind:
		"triggers": c.triggers.append(CardFrames.new_trigger())
		"activate": c.activate.append(CardFrames.new_activated())
		_: c.passive.append(CardFrames.new_passive())
	_collapsed.erase("%s/%d" % [kind, c[kind].size() - 1])
	render()
	for e in _editors:  # the palette now adds to the new ability's effect
		if e.get_meta("key") == "%s/%d/effect" % [kind, c[kind].size() - 1]:
			_activate(e)


func _add_ability_box(items: Array, i: int, kind: String, item_title: String) -> void:
	var a: Dictionary = items[i]
	var path := "%s/%d" % [kind, i]
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"SavedRow"
	_sections.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	panel.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 4)
	margin.add_child(body)
	var head := HFlowContainer.new()
	head.add_theme_constant_override(&"h_separation", 6)
	body.add_child(head)
	var fold := Button.new()
	var shut: bool = _collapsed.get(path, false)
	fold.text = ("▸ " if shut else "▾ ") + tr(item_title).format({"n": i + 1})
	fold.theme_type_variation = &"SmallButton"
	fold.focus_mode = Control.FOCUS_NONE
	fold.pressed.connect(func():
		_collapsed[path] = not shut
		render())
	head.add_child(fold)
	match kind:
		"triggers":
			head.add_child(_select(CardFrames.WHEN_OPTIONS, a, "when", "TRIGGER_WHEN_TOOLTIP"))
			head.add_child(_select(CardFrames.SCOPE_OPTIONS, a, "scope", "TRIGGER_SCOPE_TOOLTIP"))
		"activate":
			var name_edit := LineEdit.new()
			name_edit.placeholder_text = "ABILITY_NAME_PLACEHOLDER"
			name_edit.theme_type_variation = &"ChainLineEdit"
			name_edit.custom_minimum_size = Vector2(110, 0)
			name_edit.text = a.get("name", "")
			name_edit.text_changed.connect(func(text: String): a.name = text)
			head.add_child(name_edit)
	var remove := Button.new()
	remove.text = "✕"
	remove.tooltip_text = "ABILITY_REMOVE_TOOLTIP"
	remove.theme_type_variation = &"SmallButton"
	remove.focus_mode = Control.FOCUS_NONE
	remove.pressed.connect(func():
		items.remove_at(i)
		_collapsed.clear()
		render.call_deferred())
	head.add_child(remove)
	if shut:
		return
	var args := {"n": i + 1}
	if kind != "passive":
		_add_graph(body, a, "hp", item_title + "_HP", args, "value", true, path + "/")
	_add_graph(body, a, "condition", item_title + "_CONDITION", args, "value", false, path + "/")
	_add_graph(body, a, "effect", item_title + "_EFFECT", args, "passive" if kind == "passive" else "effect", kind != "passive", path + "/")


## A dropdown for a frame field (When / Scope of a trigger).
func _select(options: Array, owner: Dictionary, key: String, tooltip: String) -> OptionButton:
	var select := OptionButton.new()
	select.theme_type_variation = &"ChainOption"
	select.focus_mode = Control.FOCUS_NONE
	select.tooltip_text = tooltip
	for o in options:
		select.add_item(tr(o[1]))
		if o[0] == owner.get(key):
			select.select(select.item_count - 1)
	select.item_selected.connect(func(item: int):
		owner[key] = options[item][0]
		_recheck(false))
	return select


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
			entry.pressed.connect(add_node)  # click = add to the active graph


func _on_add_pressed(where: String) -> void:
	var c := current_card()
	if c.is_empty() or not CardFrames.errors(c).is_empty():
		return  # the buttons are disabled then anyway
	add_requested.emit(where, c.name, c.glyphs, CardFrames.fields(c))


# ---------- drag & drop ----------
# Drops are handled by each GraphEditor (on a row: before / after it; on its empty space: at
# the end). Here only the drop markers: Godot tells a row when a drag is over it, but not
# when it leaves, so during a drag every editor checks each frame what is under the mouse.

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		set_process(true)
	elif what == NOTIFICATION_DRAG_END:
		set_process(false)
		for e in _editors:
			e.clear_drop_marks()


func _process(_delta: float) -> void:
	var viewport := _chain.get_viewport()
	var hovered := viewport.gui_get_hovered_control()
	var ok := ChainNodeView.accepts(viewport.gui_get_drag_data())
	for e in _editors:
		e.update_drop_marks(hovered, ok)
