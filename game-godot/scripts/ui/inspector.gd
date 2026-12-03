class_name Inspector
extends Node
## The Inspector face of the right panel: shows the card or board object the mouse last
## rested on, laid out like a card frame (name plate, art, type line, stats, card text).
## Like CardDesigner and SavedPanel it is a controller Node: main.gd hands it the
## Controls once (setup) and calls show_card / show_object on hover.
##
## Frames (2026-12-03): spell cards show their HP and glyphs, unit cards their stats, species
## and abilities (as text: abilities don't run yet). Units on the board show their species,
## abilities and the damage they took, grouped by source ("Fire Ball 3 · Double Fire Ball 3×2").

var _name: Label
var _type: Label
var _stats: Label
var _chips: HFlowContainer
var _lines: VBoxContainer
var _hint: Label
## The board object shown (its object_id), so a redraw can show its new state; -1 = none.
var shown_object := -1


func setup(name_label: Label, type_label: Label, stats_label: Label, chips: HFlowContainer,
		lines: VBoxContainer, hint: Label) -> void:
	_name = name_label
	_type = type_label
	_stats = stats_label
	_chips = chips
	_lines = lines
	_hint = hint
	clear()


func clear() -> void:
	shown_object = -1
	_name.text = "INSPECT_NOTHING"
	_type.text = ""
	_stats.text = ""
	_stats.visible = false
	_hint.visible = true
	_clear(_chips)
	_clear(_lines)


## A card {name, glyphs, frame fields}: its chips, and one line per glyph with what the
## glyph does (a unit card: its stats, species and abilities).
func show_card(card: Dictionary) -> void:
	shown_object = -1
	_hint.visible = false
	_name.text = card.name
	_clear(_chips)
	_clear(_lines)
	for chip in CardView.frame_chips(card):
		_chips.add_child(chip)
	if CardFrames.is_unit(card):
		_type.text = tr("INSPECT_TYPE_UNIT_CARD").format({"types": ", ".join(PackedStringArray(card.get("types", [])))})
		_stats.visible = true
		_stats.text = CardView.summary_text(card)
		for kind in [["triggers", "trigger"], ["activate", "activate"], ["passive", "passive"]]:
			for a in card.get(kind[0], []):
				_add_line(CardFrames.ability_text(kind[1], a))
		if card.has("damage") and not card.damage.is_empty():
			_add_line(tr("INSPECT_DAMAGE").format({"text": Ledger.text(card.damage)}))
		return
	var n: int = card.glyphs.size()
	_type.text = tr("INSPECT_TYPE_SPELL").format({"n": n})
	_stats.visible = card.has("hp")
	_stats.text = CardView.summary_text(card) if card.has("max_hp") else tr("INSPECT_SPELL_HP").format(
			{"hp": " → ".join(PackedStringArray(card.get("hp", []).map(Glyphs.label)))})
	if card.has("damage") and not card.damage.is_empty():
		_add_line(tr("INSPECT_DAMAGE").format({"text": Ledger.text(card.damage)}))
	for g in card.glyphs:  # the chips came from frame_chips above: one line per glyph here
		var line := Label.new()
		line.text = tr("INSPECT_GLYPH_LINE").format({"label": Glyphs.label(g), "text": tr(Glyphs.description(g.id))})
		line.theme_type_variation = &"InspectLine"
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # already translated above
		_lines.add_child(line)


## A board object snapshot (a unit, or anything else on a zone).
func show_object(d: Dictionary) -> void:
	shown_object = d.object_id
	_hint.visible = false
	_name.text = d.name
	_clear(_chips)
	_clear(_lines)
	if d.kind == &"unit":
		var types: Array = d.get("types", [])
		_type.text = tr("INSPECT_TYPE_UNIT_OF").format({"types": ", ".join(PackedStringArray(types))}) if types else tr("INSPECT_TYPE_UNIT")
		_stats.visible = true
		_stats.text = tr("INSPECT_UNIT_STATS").format({
				"power": Glyphs.num_text(d.power), "hp": Glyphs.num_text(d.hp),
				"max": Glyphs.num_text(d.max_hp), "shield": Glyphs.num_text(d.shield)})
		for a in d.get("abilities", []):
			_add_line(CardFrames.ability_text(a.kind, a.def))
		var bonus: Dictionary = d.get("bonus", {})
		if float(bonus.get("power", 0.0)) != 0.0 or float(bonus.get("maxhp", 0.0)) != 0.0:  # phase 4
			_add_line(tr("INSPECT_PASSIVE_BONUS").format({
					"power": _signed(bonus.get("power", 0.0)), "base_power": Glyphs.num_text(d.get("base_power", 0.0)),
					"hp": _signed(bonus.get("maxhp", 0.0)), "base_hp": Glyphs.num_text(d.get("base_max_hp", 0.0))}))
		if not d.get("damage", []).is_empty():
			_add_line(tr("INSPECT_DAMAGE").format({"text": Ledger.text(d.damage)}))
	else:
		_type.text = tr("INSPECT_TYPE_OBJECT").format({"kind": String(d.kind)})
		_stats.visible = false
	for a in d.attachments:
		var line := Label.new()
		line.text = tr("ATTACHMENT").format({"name": a.name})
		line.theme_type_variation = &"InspectLine"
		_lines.add_child(line)


## "+1", "−2", "+0" for a passive bonus.
func _signed(x: Variant) -> String:
	var v := float(x)
	return ("+" if v >= 0 else "−") + Glyphs.num_text(absf(v))


func _add_line(text: String) -> void:
	var line := Label.new()
	line.text = text
	line.theme_type_variation = &"InspectLine"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_lines.add_child(line)


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
