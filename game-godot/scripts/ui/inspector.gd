class_name Inspector
extends Node
## The Inspector face of the right panel: shows the card or board object the mouse last
## rested on, laid out like a card frame (name plate, art, type line, stats, card text).
## Like CardDesigner and SavedPanel it is a controller Node: main.gd hands it the
## Controls once (setup) and calls show_card / show_object on hover.
##
## Only one frame exists so far, the simple spell frame; more frames (creature...) will
## each get their own layout here.

var _name: Label
var _type: Label
var _stats: Label
var _chips: HFlowContainer
var _lines: VBoxContainer
var _hint: Label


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
	_name.text = "INSPECT_NOTHING"
	_type.text = ""
	_stats.text = ""
	_stats.visible = false
	_hint.visible = true
	_clear(_chips)
	_clear(_lines)


## A card {name, glyphs}: its chips, and one line per glyph with what the glyph does.
func show_card(card: Dictionary) -> void:
	_hint.visible = false
	_name.text = card.name
	var n: int = card.glyphs.size()
	_type.text = tr("INSPECT_TYPE_SPELL").format({"n": n})
	_stats.visible = false
	_clear(_chips)
	_clear(_lines)
	for g in card.glyphs:
		_chips.add_child(CardView.make_chip(g))
		var line := Label.new()
		line.text = tr("INSPECT_GLYPH_LINE").format({"label": Glyphs.label(g), "text": tr(Glyphs.description(g.id))})
		line.theme_type_variation = &"InspectLine"
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # already translated above
		_lines.add_child(line)


## A board object snapshot (a unit, or anything else on a zone).
func show_object(d: Dictionary) -> void:
	_hint.visible = false
	_name.text = d.name
	_clear(_chips)
	_clear(_lines)
	if d.kind == &"unit":
		_type.text = "INSPECT_TYPE_UNIT"
		_stats.visible = true
		_stats.text = tr("INSPECT_UNIT_STATS").format({
				"power": Glyphs.num_text(d.power), "hp": Glyphs.num_text(d.hp),
				"max": Glyphs.num_text(d.max_hp), "shield": Glyphs.num_text(d.shield)})
	else:
		_type.text = tr("INSPECT_TYPE_OBJECT").format({"kind": String(d.kind)})
		_stats.visible = false
	for a in d.attachments:
		var line := Label.new()
		line.text = tr("ATTACHMENT").format({"name": a.name})
		line.theme_type_variation = &"InspectLine"
		_lines.add_child(line)


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
