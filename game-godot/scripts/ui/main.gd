extends Control
## The main screen (Main.tscn). Connects the Game autoload's signals to the UI.
## Later phases add the hand, designer... here or in their own scenes.
##
## Looks (colors, font sizes) come from themes/main_theme.tres, texts from
## locale/strings.csv. This script only decides WHAT is shown.

## The zone scene, loaded once when this script loads. instantiate() makes a copy of it.
const ZoneScene := preload("res://scenes/board/zone_view.tscn")
const CardScene := preload("res://scenes/cards/card_view.tscn")

## _zone_views[row][col] = the ZoneView node for that zone.
var _zone_views: Array = []
## Panels a card can be dropped on: panel -> its drop handler.  (phase 6)
var _drop_targets := {}


func _ready() -> void:
	_build_board()
	_setup_drop_targets()

	# Signals: "when Game emits X, call this function". The logic never touches UI nodes.
	Game.logged.connect(_on_game_logged)
	Game.changed.connect(_refresh)
	# Buttons are signals too: Button.pressed fires on click.
	%DeckPile.pressed.connect(Game.draw_top)
	%DrawButton.pressed.connect(Game.draw_top)
	%ShuffleButton.pressed.connect(Game.shuffle_deck)
	%DeckResetButton.pressed.connect(Game.reset_deck_to_samples)
	%GraveyardBackButton.pressed.connect(Game.gy_to_hand)
	%ResetButton.pressed.connect(_on_reset_pressed)
	%OpponentFace.pressed.connect(_on_face_pressed)
	%MyFace.pressed.connect(_on_face_pressed)

	_refresh()
	Game.game_log("LOG_READY", "sys", {"n": Game.deck.size()})


## Build the board ONCE: per row, a row label + 5 zones (the GridContainer has 6 columns,
## so it wraps to the next row by itself). _refresh() only updates what the zones show.
func _build_board() -> void:
	for r in Game.ROWS:
		var label := Label.new()
		label.text = Game.NAMES[r]  # a translation key: Labels translate their text by themselves
		label.theme_type_variation = &"RowLabel"
		label.custom_minimum_size = Vector2(90, 0)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size_flags_vertical = Control.SIZE_FILL
		%Board.add_child(label)

		var row_views := []
		for c in Game.COLS:
			var view: ZoneView = ZoneScene.instantiate()
			view.row = r  # set before add_child: the view's _ready() uses row for its look
			view.col = c
			view.pressed.connect(_on_zone_pressed)
			%Board.add_child(view)  # _ready() of the view runs here
			row_views.append(view)
		_zone_views.append(row_views)


## Log colors by kind (good / hit / dim / sys) are colors of the custom theme type "Log".
func _on_game_logged(message: String, kind: String) -> void:
	var line := message.replace("[", "[lb]")  # escape BBCode so card names can't break formatting
	if kind != "" and %Log.has_theme_color(kind, &"Log"):
		var color: Color = %Log.get_theme_color(kind, &"Log")
		line = "[color=#%s]%s[/color]" % [color.to_html(false), line]
	%Log.append_text(line + "\n")


## Redraw from Game's state.  (JS: render())
func _refresh() -> void:
	for r in Game.ROWS:
		for c in Game.COLS:
			_zone_views[r][c].show_zone(Game.board.zone(r, c))
	for face: PlayerFace in [%OpponentFace, %MyFace]:
		face.show_hp(Game.hp[face.who], Game.max_hp[face.who], Game.sh[face.who])
	_refresh_cards()


## Hand, spell zone, graveyard and deck.  (JS: the second half of render())
func _refresh_cards() -> void:
	# Hand: full card views, kept in sync (not rebuilt) so phase 6 can drag them.
	CardView.sync(%HandList, Game.hand, CardScene, _configure_hand_card)
	%HandCount.text = tr("COUNT_OF").format({"n": Game.hand.size(), "max": Game.HAND_MAX})

	# Spell zone: newest card on top, numbered 1 = resolves first (last in, first out).
	var queue_top_first := Game.queue.duplicate()
	queue_top_first.reverse()
	CardView.sync(%SpellList, queue_top_first, CardScene, _configure_queue_card)
	%SpellList.get_node("SpellEmpty").visible = Game.queue.is_empty()  # the hint label inside the list
	%PlayButton.disabled = Game.busy or Game.over or Game.queue.is_empty()

	# Graveyard: just names, newest first. Small and not interactive, so simply rebuilt.
	_clear(%GraveyardList)
	for i in range(Game.gy.size() - 1, -1, -1):
		var label := Label.new()
		label.text = Game.gy[i].name
		label.theme_type_variation = &"GraveyardEntry"
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		%GraveyardList.add_child(label)
	%GraveyardCount.text = tr("COUNT").format({"n": Game.gy.size()})

	# Deck: the pile button, and the list top card first, numbered.
	%DeckPile.text = tr("DECK_PILE").format({"n": Game.deck.size()})
	%DeckPile.theme_type_variation = &"DeckPileEmpty" if Game.deck.is_empty() else &"DeckPile"
	%DeckCount.text = tr("COUNT").format({"n": Game.deck.size()})
	_clear(%DeckList)
	if Game.deck.is_empty():
		var hint := Label.new()
		hint.text = "DECK_EMPTY"  # auto-translated
		hint.theme_type_variation = &"SmallDimLabel"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		%DeckList.add_child(hint)
	for k in Game.deck.size():
		var c: Dictionary = Game.deck[Game.deck.size() - 1 - k]
		var entry := Label.new()
		entry.text = tr("DECK_ENTRY").format({"n": k + 1, "name": c.name})
		entry.theme_type_variation = &"DeckEntry"
		entry.tooltip_text = tr("DECK_ENTRY_TOOLTIP").format(
				{"chain": " → ".join(PackedStringArray(c.glyphs.map(Glyphs.label)))})
		# Labels ignore the mouse by default. PASS (not STOP): the entry gets clicks and its
		# tooltip, and a card dropped on it still reaches the deck panel (phase 6).
		entry.mouse_filter = Control.MOUSE_FILTER_PASS
		entry.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		# bind(c): when the signal fires, c is passed as an extra last argument.
		entry.gui_input.connect(_on_deck_entry_input.bind(c))
		%DeckList.add_child(entry)


## Free all children of a container right away (remove_child first, so the container
## doesn't still hold them until the end of the frame when queue_free runs).
func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


## Called by CardView.sync for each hand card. Signals are connected only once, when the
## view is new (is_connected check), because sync reuses views on later refreshes.
## CONNECT_DEFERRED: the handler runs at the end of the frame instead of right away.
## The handler moves the card, which frees this very view; doing that while the view is
## still in the middle of handling its own click is asking for trouble.
func _configure_hand_card(view: CardView, card: Dictionary, _i: int) -> void:
	view.show_card(card, 0, false, true, true, "hand")  # "hand": draggable (phase 6)
	if not view.double_clicked.is_connected(_on_hand_card_double_clicked):
		view.double_clicked.connect(_on_hand_card_double_clicked, CONNECT_DEFERRED)
		view.edit_pressed.connect(_on_card_edit_pressed)


func _configure_queue_card(view: CardView, card: Dictionary, i: int) -> void:
	view.show_card(card, i + 1, true)
	if not view.remove_pressed.is_connected(Game.queue_to_hand):
		view.remove_pressed.connect(Game.queue_to_hand, CONNECT_DEFERRED)
		# Its ✕ button is STOP: let a hand card dropped on it still land in the spell zone.
		var stops: Array[Control] = []
		_collect_stop_controls(view, stops)
		for control in stops:
			control.set_drag_forwarding(Callable(), _can_drop_card, _drop_on_spell_zone)


## Double-click a hand card -> spell zone. The ignored bool is to_queue's return value.
func _on_hand_card_double_clicked(card: Dictionary) -> void:
	Game.to_queue(card)


## ✎ on a hand card. The designer (phase 9) will load the glyphs; for now only the name.
func _on_card_edit_pressed(card: Dictionary) -> void:
	%CardName.text = card.name


func _on_deck_entry_input(event: InputEvent, card: Dictionary) -> void:
	if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
		Game.take_from_deck.call_deferred(card)  # deferred: see _configure_hand_card


# ---------- drag & drop (phase 6) ----------
# A card dragged from the hand (CardView._get_drag_data) can be dropped on:
#   the spell zone -> Game.to_queue          (JS: #spellZone drop in dragdrop.js)
#   the deck panel -> Game.hand_to_deck_top  (JS: #deckZone drop in designer.js)
# SpellZone and DeckPanel are plain PanelContainers in Main.tscn with no script of their
# own, so instead of giving each a script with _can_drop_data/_drop_data, we FORWARD
# those calls to functions here with set_drag_forwarding.
#
# How Godot picks the drop target: it starts at the Control under the mouse and asks it
# "_can_drop_data?". If not, it asks the parent, and so on, but it stops at the first
# Control whose mouse_filter is STOP. So children with STOP (the deck buttons) get the
# same forwarding, and cards / deck entries use PASS so the question goes up to the panel.

func _setup_drop_targets() -> void:
	_add_drop_target(%SpellZone, _drop_on_spell_zone)
	_add_drop_target(%DeckPanel, _drop_on_deck)
	set_process(false)  # _process only runs during a drag (see _notification)


func _add_drop_target(panel: Control, on_drop: Callable) -> void:
	_drop_targets[panel] = on_drop
	var controls: Array[Control] = [panel]
	_collect_stop_controls(panel, controls)
	for control in controls:
		# Callable() = this control doesn't START drags; it only accepts drops.
		control.set_drag_forwarding(Callable(), _can_drop_card, on_drop)


## Every descendant that would stop the "can you take this?" question on its way up.
func _collect_stop_controls(node: Node, out: Array[Control]) -> void:
	for child in node.get_children():
		if child is Control and child.mouse_filter == Control.MOUSE_FILTER_STOP:
			out.append(child)
		_collect_stop_controls(child, out)


## Called over and over while a drag hovers a target. true = the mouse shows "can drop"
## and _drop_data is called on release. (JS: dragover + preventDefault)
func _can_drop_card(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type") == "card" and data.get("from") == "hand" \
			and not Game.busy


## to_queue logs "spell zone is full" itself. The dropped card's view is freed by the
## refresh, which is fine here: the drop is handled by the target, not by the card view.
func _drop_on_spell_zone(_at: Vector2, data: Variant) -> void:
	Game.to_queue(data.card)


func _drop_on_deck(_at: Vector2, data: Variant) -> void:
	Game.hand_to_deck_top(data.card)


## Highlight the target under the mouse (JS: the "over" class, added on dragover and
## removed on dragleave). Godot has no "drag left" callback, so while a drag is going on
## we check every frame which target the mouse is over.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		set_process(true)
	elif what == NOTIFICATION_DRAG_END:
		set_process(false)
		for panel: Control in _drop_targets:
			panel.theme_type_variation = &""


func _process(_delta: float) -> void:
	var viewport := get_viewport()
	var data: Variant = viewport.gui_get_drag_data()
	var hovered := viewport.gui_get_hovered_control()  # the Control under the mouse, or null
	for panel: Control in _drop_targets:
		var over := hovered != null and (hovered == panel or panel.is_ancestor_of(hovered)) \
				and _can_drop_card(Vector2.ZERO, data)
		panel.theme_type_variation = &"DropTargetOver" if over else &""


## Reset board button.  (JS: $('#resetBtn').onclick in dragdrop.js)
## Phase 8 adds: cancel targeting first, like the web's choose(null).
func _on_reset_pressed() -> void:
	Game.reset_board()  # emits changed -> _refresh()
	Game.game_log("LOG_BOARD_RESET", "sys")
	%StackName.text = "STACK_IDLE"
	%StackMessage.text = "STACK_BOARD_RESET"


## Clicks on the board and the player bars. They only matter while a card asks for a
## target, which comes in phase 8 (manual targeting). Until then they do nothing.
func _on_zone_pressed(_row: int, _col: int) -> void:
	pass


func _on_face_pressed(_who: String) -> void:
	pass
