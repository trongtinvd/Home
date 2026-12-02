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


func _ready() -> void:
	_build_board()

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
		entry.mouse_filter = Control.MOUSE_FILTER_STOP  # Labels ignore the mouse by default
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
	view.show_card(card, 0, false, true, true)
	if not view.double_clicked.is_connected(_on_hand_card_double_clicked):
		view.double_clicked.connect(_on_hand_card_double_clicked, CONNECT_DEFERRED)
		view.edit_pressed.connect(_on_card_edit_pressed)


func _configure_queue_card(view: CardView, card: Dictionary, i: int) -> void:
	view.show_card(card, i + 1, true)
	if not view.remove_pressed.is_connected(Game.queue_to_hand):
		view.remove_pressed.connect(Game.queue_to_hand, CONNECT_DEFERRED)


## Double-click a hand card -> spell zone. The ignored bool is to_queue's return value.
func _on_hand_card_double_clicked(card: Dictionary) -> void:
	Game.to_queue(card)


## ✎ on a hand card. The designer (phase 9) will load the glyphs; for now only the name.
func _on_card_edit_pressed(card: Dictionary) -> void:
	%CardName.text = card.name


func _on_deck_entry_input(event: InputEvent, card: Dictionary) -> void:
	if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
		Game.take_from_deck.call_deferred(card)  # deferred: see _configure_hand_card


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
