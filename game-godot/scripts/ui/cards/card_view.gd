class_name CardView
extends PanelContainer
## One card (scenes/cards/card_view.tscn): name, a colored chip per glyph, "N glyphs",
## and optional extras: a queue number, a ✎ button and a ✕ button.  (JS: cardEl + chipsEl)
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
	"target": &"ChipTarget",
	"value": &"ChipValue",
}

## The card shown: {card_id, name, glyphs}.
var card: Dictionary
var double_click_enabled := false


func _ready() -> void:
	%RemoveButton.pressed.connect(func(): remove_pressed.emit(card))
	%EditButton.pressed.connect(func(): edit_pressed.emit(card))


## Show a card. Call after add_child (it uses the %Name nodes).
## Options are set every refresh, so the same view can e.g. get a new queue number.
##   number:  0 = no badge, otherwise the badge text   (JS: num)
##   remove / edit: show the ✕ / ✎ button              (JS: x / edit)
##   double_click: emit double_clicked on double-click (JS: dbl)
func show_card(c: Dictionary, number := 0, remove := false, edit := false, double_click := false) -> void:
	var glyphs_changed: bool = card.is_empty() or card.glyphs != c.glyphs
	card = c
	%CardName.text = c.name
	%Number.visible = number > 0
	%Number.text = str(number)
	%RemoveButton.visible = remove
	%EditButton.visible = edit
	double_click_enabled = double_click
	var n: int = c.glyphs.size()
	%GlyphCount.text = tr("CARD_GLYPHS_ONE" if n == 1 else "CARD_GLYPHS_MANY").format({"n": n})
	if glyphs_changed:
		_build_chips()


## One Label per glyph, colored by its category. The hover text is the glyph's description.
func _build_chips() -> void:
	for chip in %Chips.get_children():
		chip.queue_free()
	for g in card.glyphs:
		var chip := Label.new()
		chip.text = Glyphs.label(g)
		chip.tooltip_text = Glyphs.DEFS[g.id].d if Glyphs.DEFS.has(g.id) else ""
		chip.theme_type_variation = CHIP_VARIATIONS.get(Glyphs.category(g.id), &"ChipValue")
		# PASS: the chip gets the mouse (for its tooltip) but still lets clicks reach the card.
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		%Chips.add_child(chip)


func _gui_input(event: InputEvent) -> void:
	if double_click_enabled and event is InputEventMouseButton and event.double_click \
			and event.button_index == MOUSE_BUTTON_LEFT:
		double_clicked.emit(card)
		accept_event()


## Keep the CardViews in `container` in step with `cards` (same order), the same way
## ZoneView.show_zone does for board objects: a card that is still there keeps its view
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
