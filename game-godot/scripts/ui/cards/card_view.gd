class_name CardView
extends PanelContainer
## One card (scenes/cards/card_view.tscn): name, a colored chip per glyph, "N glyphs",
## and optional extras: a queue number, a ✎ button and a ✕ button.  (JS: cardEl + chipsEl)
## A card can also be dragged (phase 6) when show_card gets a drag_source.
##
## Like the board views, a card view only SHOWS a card and REPORTS clicks through signals.
## It never changes Game itself: main.gd decides what a click means (hand -> spell zone...).

## Double-click on the card (only when `double_click_enabled`).  (JS: dbl -> toQueue)
signal double_clicked(card: Dictionary)
## The ✕ button.  (JS: x)
signal remove_pressed(card: Dictionary)
## The ✎ button.  (JS: edit)
signal edit_pressed(card: Dictionary)

## Glyph category -> chip look (a theme type variation in themes/main_theme.tres).
const CHIP_VARIATIONS := {
	"effect": &"ChipEffect",
	"logic": &"ChipEffect",  # logic nodes look like abilities
	"passive": &"ChipEffect",  # Stat mod (phase 4) too
	"target": &"ChipTarget",
	"value": &"ChipValue",
}

## The card shown: {card_id, name, glyphs}.
var card: Dictionary
var double_click_enabled := false
## Where a drag of this card starts from, e.g. "hand". "" = not draggable.  (JS: c.draggable)
var drag_source := ""
## True while this card's move is still waiting in the action queue (drawn faded).
var pending := false
## Small card (hand): no chips, just the name and the glyph count. The Inspector shows the rest.
var compact := false


func _ready() -> void:
	%RemoveButton.pressed.connect(func(): remove_pressed.emit(card))
	%EditButton.pressed.connect(func(): edit_pressed.emit(card))


## Show a card. Call after add_child (it uses the %Name nodes).
## Options are set every refresh, so the same view can e.g. get a new queue number.
##   number:  0 = no badge, otherwise the badge text   (JS: num)
##   remove / edit: show the ✕ / ✎ button              (JS: x / edit)
##   double_click: emit double_clicked on double-click (JS: dbl)
##   drag_source: "" = can't be dragged, otherwise put in the drag data as "from" (JS: drag)
func show_card(c: Dictionary, number := 0, remove := false, edit := false, double_click := false,
		drag_source_: String = "") -> void:
	var glyphs_changed: bool = card.is_empty() or card.glyphs != c.glyphs
	card = c
	%CardName.text = c.name
	%Number.visible = number > 0
	%Number.text = str(number)
	%RemoveButton.visible = remove
	%EditButton.visible = edit
	double_click_enabled = double_click
	drag_source = drag_source_
	%GlyphCount.text = summary_text(c)
	if glyphs_changed:
		_build_chips()


## Faded while its move waits in the action queue (main.gd, phase 7).
func set_pending(on: bool) -> void:
	pending = on
	modulate.a = 0.5 if on else 1.0


## Small card look for the hand tray (see `compact`). The size is set by HandTray.
func set_compact(on: bool) -> void:
	compact = on
	%Chips.visible = not on
	%CardName.autowrap_mode = TextServer.AUTOWRAP_WORD if on else TextServer.AUTOWRAP_OFF
	%CardName.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if on else TextServer.OVERRUN_TRIM_ELLIPSIS


## Show or hide the glyph chips (the spell zone shows none: a long chip would widen the
## narrow left panel; the Inspector shows them on hover). set_compact hides them too.
func show_chips(on: bool) -> void:
	%Chips.visible = on


## One Label per glyph, colored by its category. The hover text is the glyph's description.
func _build_chips() -> void:
	for chip in %Chips.get_children():
		chip.queue_free()
	for chip in frame_chips(card):
		%Chips.add_child(chip)


## The small line under a card's name: "3 glyphs" for a spell, "Unit · ⚔ 2 ♥ 3" for a unit
## card (numbers when its graphs are single Values), plus "HP 2/3" while it waits on the
## spell zone (its HP for the counter mechanic, 2026-12-03).
static func summary_text(c: Dictionary) -> String:
	var text: String
	if CardFrames.is_unit(c):
		text = TranslationServer.translate("CARD_UNIT_SUMMARY").format(
				{"power": _graph_text(c.get("power", [])), "hp": _graph_text(c.get("hp", []))})
	else:
		var n: int = c.glyphs.size()
		text = TranslationServer.translate("CARD_GLYPHS_ONE" if n == 1 else "CARD_GLYPHS_MANY").format({"n": n})
	if c.has("max_hp"):
		text += " · " + TranslationServer.translate("CARD_SPELL_HP").format({
				"hp": Glyphs.num_text(Targets.spell_stat(c, "hp")), "max": Glyphs.num_text(float(c.max_hp))})
	return text


## A stat graph as short text: "3" for a single Value 3, "?" for anything worked out in play.
static func _graph_text(list: Array) -> String:
	if list.size() == 1 and list[0].id == "value" and list[0].p.get("mode") == "num":
		return Glyphs.num_text(list[0].p.get("num", 0))
	return "?" if not list.is_empty() else "–"


## The chips of a card: one per glyph for a spell; for a unit card its species and one chip
## per ability (2026-12-03).
static func frame_chips(c: Dictionary) -> Array:
	var out := []
	if not CardFrames.is_unit(c):
		for g in c.get("glyphs", []):
			out.append(make_chip(g))
		return out
	for t in c.get("types", []):
		var chip := Label.new()
		chip.text = str(t)
		chip.theme_type_variation = &"ChipValue"
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		out.append(chip)
	for kind in [["triggers", "trigger"], ["activate", "activate"], ["passive", "passive"]]:
		for a in c.get(kind[0], []):
			var chip := Label.new()
			chip.text = TranslationServer.translate("CHIP_" + kind[1].to_upper())
			chip.tooltip_text = CardFrames.ability_text(kind[1], a)
			chip.theme_type_variation = &"ChipEffect"
			chip.mouse_filter = Control.MOUSE_FILTER_PASS
			out.append(chip)
	return out


## Marks while a target is picked: 0 none, 1 can be picked (yellow), 2 can't (dimmed).
## Spells on the spell zone can be targets (2026-12-03).
func set_target_mark(mode: int) -> void:
	self_modulate = Color(1.0, 0.92, 0.45) if mode == 1 else Color.WHITE
	modulate.a = 0.4 if mode == 2 else (0.5 if pending else 1.0)


## A chip for one glyph. Also used by the stack bar (main.gd), which lights chips up with
## light_chip() while their glyph resolves.
static func make_chip(g: Dictionary) -> Label:
	var chip := Label.new()
	chip.text = Glyphs.label(g)
	chip.tooltip_text = Glyphs.description(g.id)
	chip.theme_type_variation = CHIP_VARIATIONS.get(Glyphs.category(g.id), &"ChipValue")
	# PASS: the chip gets the mouse (for its tooltip) but still lets clicks reach the card.
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	return chip


## Lit (white border + glow, variation ChipEffectOn...) or normal.  (JS: .chip.on)
static func light_chip(chip: Label, on: bool) -> void:
	var base := String(chip.theme_type_variation).trim_suffix("On")
	chip.theme_type_variation = StringName(base + "On" if on else base)


func _gui_input(event: InputEvent) -> void:
	if double_click_enabled and event is InputEventMouseButton and event.double_click \
			and event.button_index == MOUSE_BUTTON_LEFT:
		double_clicked.emit(card)
		accept_event()


# ---------- drag & drop (phase 6) ----------
# Godot calls _get_drag_data on the Control under the mouse when the left button is held
# and the mouse moves a few pixels. Returning something (not null) starts a drag carrying
# that value; the Control under the mouse at release gets _can_drop_data / _drop_data.
# (JS: draggable=true + dragstart + dataTransfer.setData('text/card', id))

## Start dragging this card. at_position = where on the card the mouse grabbed it.
func _get_drag_data(at_position: Vector2) -> Variant:
	if drag_source == "":
		return null  # null = no drag. (Dragging while a play animates is fine: the move is queued.)
	# The preview follows the mouse. It's a second copy of this card scene, shifted so the
	# spot you grabbed stays under the mouse (the preview's own origin sits at the mouse).
	var copy: CardView = load(scene_file_path).instantiate()
	copy.custom_minimum_size = size  # same width as the original
	copy.position = -at_position
	var preview := Control.new()
	preview.modulate.a = 0.85
	preview.add_child(copy)
	set_drag_preview(preview)  # adds it to the screen, so copy's %nodes are ready now
	copy.show_card(card)
	copy.set_compact(compact)
	modulate.a = 0.4  # fade the original while it's "in the air"
	return {"type": "card", "card": card, "from": drag_source}


## Every node gets NOTIFICATION_DRAG_END when any drag ends (dropped or cancelled).
## If the card didn't move, it's still here: un-fade it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		modulate.a = 0.5 if pending else 1.0


## Keep the CardViews in `container` in step with `cards` (same order), the same way
## ZonePieces3D.show_zone does for board objects: a card that is still there keeps its view
## (matched by card_id), new cards get a new view, views of cards that left are freed.
## Other children of the container (e.g. an "empty" hint label) are left alone and stay
## in front. `configure` is called for every card as configure.call(view, card, index)
## and should call view.show_card(...).
## Returns the views in card order.
static func sync(container: Control, cards: Array, scene: PackedScene, configure: Callable) -> Array:
	var old_views := {}  # card_id -> view
	for child in container.get_children():
		if child is CardView:
			old_views[child.card.card_id] = child
	var views := []
	for i in cards.size():
		var c: Dictionary = cards[i]
		var view: CardView = old_views.get(c.card_id)
		if view:
			old_views.erase(c.card_id)
		else:
			view = scene.instantiate()
			container.add_child(view)
		container.move_child(view, -1)  # moving each to the end in turn = card order
		configure.call(view, c, i)
		views.append(view)
	for v in old_views.values():
		container.remove_child(v)
		v.queue_free()
	return views
