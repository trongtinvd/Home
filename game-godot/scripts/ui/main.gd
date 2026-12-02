extends Control
## The main screen (Main.tscn).
##
## Since phase 7:
##   - Game sends ONE stream of events (Game.event). An EventPlayer node plays them here one
##     by one, pausing on "wait" events, so a Play is animated even though the rules
##     resolved it all at once.  The screen is drawn from the last "state" snapshot.
##   - Player actions (draw, drag a card, Play...) go through the EventPlayer too: while
##     something is still playing they wait in its queue and are drawn as "pending".
##   - When a card asks for a target, a "choose" event starts target picking (phase 8).
##   - The card designer (phase 9) is its own Node, CardDesigner; new cards it makes go
##     through the same action queue ("add_to_hand" / "add_to_deck").
##   - Saved cards, import and export (phase 10): SavedPanel, another Node; its To hand /
##     To deck use the same queued actions.
##   - Run tests (phase 12): TestRunner (res://tests/) runs the rules tests on a
##     separate board and shows the results in the Tests panel.
##
## Looks (colors, font sizes) come from themes/main_theme.tres, texts from
## locale/strings.csv. This script only decides WHAT is shown.

## The zone scene, loaded once when this script loads. instantiate() makes a copy of it.
const ZoneScene := preload("res://scenes/board/zone_view.tscn")
const CardScene := preload("res://scenes/cards/card_view.tscn")
## ms per animation step for the Speed options Fast / Normal / Slow.  (JS: #speedSel)
const SPEEDS := [120, 350, 750]

## _zone_views[row][col] = the ZoneView node for that zone.
var _zone_views: Array = []
## Panels a card can be dropped on: panel -> its drop handler.  (phase 6)
var _drop_targets := {}

var _player := EventPlayer.new()
var _menu := TargetMenu.new()
var _designer := CardDesigner.new()
var _saved := SavedPanel.new()
## The stack bar's chips, in a flow container so a long card wraps instead of widening the page.
var _stack_chips := HFlowContainer.new()
## The last snapshot shown (Game.snapshot()).
var _state: Dictionary
## card_id -> true for cards whose move is still queued (drawn faded).
var _pending := {}
## The target pick in progress, or null.  (JS: targeting)
var _request: TargetRequest = null


func _ready() -> void:
	add_child(_player)
	add_child(_designer)
	add_child(_saved)
	add_child(_menu)  # added last, so it is drawn on top of everything
	_player.event_played.connect(_on_event_played)
	_player.pending_changed.connect(_refresh)
	_menu.picked.connect(_pick)
	_stack_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stack_chips.add_theme_constant_override(&"h_separation", 6)
	_stack_chips.add_theme_constant_override(&"v_separation", 6)
	%StackChips.add_child(_stack_chips)

	_build_board()
	_setup_drop_targets()
	_designer.setup(%CardName, %Chain, %DesignError, %AddHandButton, %AddDeckButton,
			%ClearChainButton, %Palette)
	_designer.add_requested.connect(_on_design_add_requested)
	_saved.setup(%SavedList, %SaveCardButton, %ExportCardButton, %ImportButton, %ExportAllButton, _designer)
	_saved.add_requested.connect(_on_design_add_requested)  # To hand / To deck: same as the designer's buttons
	_saved.edit_requested.connect(_designer.load_card)
	%RunTestsButton.pressed.connect(run_tests)

	# Every button just queues an action (see _do). bind() adds the action type as argument.
	%DeckPile.pressed.connect(_do.bind("draw_top"))
	%DrawButton.pressed.connect(_do.bind("draw_top"))
	%ShuffleButton.pressed.connect(_do.bind("shuffle_deck"))
	%DeckResetButton.pressed.connect(_do.bind("reset_deck"))
	%GraveyardBackButton.pressed.connect(_do.bind("gy_to_hand"))
	%PlayButton.pressed.connect(_do.bind("play"))
	%ResetButton.pressed.connect(_on_reset_pressed)
	%SkipButton.pressed.connect(_pick.bind(""))
	%OpponentFace.pressed.connect(_on_face_pressed)
	%MyFace.pressed.connect(_on_face_pressed)
	%SpeedSelect.item_selected.connect(func(i: int): Game.speed = SPEEDS[i])
	Game.speed = SPEEDS[%SpeedSelect.selected]

	_state = Game.snapshot()  # Game made its first snapshots before this screen existed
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
			view.object_pressed.connect(_on_object_pressed.bind(r, c))
			view.object_hovered.connect(_on_object_hovered)
			%Board.add_child(view)  # _ready() of the view runs here
			row_views.append(view)
		_zone_views.append(row_views)


## Queue a player action. It runs now, or after the animations that are still playing.
func _do(type: String, card := {}) -> void:
	_player.do({"type": type, "card": card})


# ---------- events from the EventPlayer ----------

func _on_event_played(ev: Dictionary) -> void:
	match ev.type:
		"state":
			_state = ev.state
			_refresh()
		"log":
			_write_log(ev.text, ev.kind)
		"stack":
			_show_stack(ev.card, ev.message)
		"stack_message":
			%StackMessage.text = tr(ev.message)
		"chip":
			var chips := _stack_chips.get_children()
			for k in chips.size():
				CardView.light_chip(chips[k], k == ev.index)
		"flash":
			_zone_views[ev.zone[0]][ev.zone[1]].flash()
		"choose":
			_start_targeting(ev.request)


## Log colors by kind (good / hit / dim / sys) are colors of the custom theme type "Log".
func _write_log(message: String, kind: String) -> void:
	var line := message.replace("[", "[lb]")  # escape BBCode so card names can't break formatting
	if kind != "" and %Log.has_theme_color(kind, &"Log"):
		var color: Color = %Log.get_theme_color(kind, &"Log")
		line = "[color=#%s]%s[/color]" % [color.to_html(false), line]
	%Log.append_text(line + "\n")


## The stack bar: the resolving card's name and chips, and a message.  (JS: setStack)
func _show_stack(card: Dictionary, message: String) -> void:
	%StackName.text = card.name if card else tr("STACK_IDLE")
	for chip in _stack_chips.get_children():
		_stack_chips.remove_child(chip)
		chip.queue_free()
	for g in card.get("glyphs", []):
		_stack_chips.add_child(CardView.make_chip(g))
	%StackMessage.text = tr(message)


# ---------- drawing ----------

## Redraw from the last snapshot, with the queued actions applied on top.  (JS: render())
func _refresh() -> void:
	var s := _with_pending(_state)
	for z in s.zones:
		_zone_views[z.row][z.col].show_zone(z)
	for face: PlayerFace in [%OpponentFace, %MyFace]:
		face.show_player(s.players[face.who])
	_refresh_cards(s)
	_apply_target_marks()


## The snapshot as it will look once the queued actions have run: their cards are moved
## already, and remembered in _pending so they are drawn faded. Only card moves are
## previewed; a move that later turns out impossible (hand full...) just snaps back.
func _with_pending(state: Dictionary) -> Dictionary:
	var s := state.duplicate()  # shallow copy: copy the lists we change
	for k in ["hand", "queue", "gy", "deck"]:
		s[k] = s[k].duplicate()
	_pending = {}
	for a in _player.pending_actions():
		match a.type:
			"to_queue": _move(a.card, s.hand, s.queue)
			"queue_to_hand": _move(a.card, s.queue, s.hand)
			"hand_to_deck_top": _move(a.card, s.hand, s.deck)
			"take_from_deck": _move(a.card, s.deck, s.hand)
			"draw_top":
				if s.deck:
					_move(s.deck.back(), s.deck, s.hand)
			"gy_to_hand":
				while s.gy and s.hand.size() < Game.HAND_MAX:
					_move(s.gy[0], s.gy, s.hand)
			"add_to_hand":  # a new card from the designer: it isn't in any list yet
				if s.hand.size() < Game.HAND_MAX:
					s.hand.push_back(a.card)
					_pending[a.card.card_id] = true
			"add_to_deck":
				s.deck.push_back(a.card)
				_pending[a.card.card_id] = true
	return s


func _move(card: Dictionary, from: Array, to: Array) -> void:
	for i in from.size():
		if from[i].card_id == card.card_id:
			to.push_back(from.pop_at(i))
			_pending[card.card_id] = true
			return


## Hand, spell zone, graveyard and deck.
func _refresh_cards(s: Dictionary) -> void:
	# Hand: full card views, kept in sync (not rebuilt) so they can be dragged.
	CardView.sync(%HandList, s.hand, CardScene, _configure_hand_card)
	%HandCount.text = tr("COUNT_OF").format({"n": s.hand.size(), "max": Game.HAND_MAX})

	# Spell zone: newest card on top, numbered 1 = resolves first (last in, first out).
	var queue_top_first: Array = s.queue.duplicate()
	queue_top_first.reverse()
	CardView.sync(%SpellList, queue_top_first, CardScene, _configure_queue_card)
	%SpellList.get_node("SpellEmpty").visible = s.queue.is_empty()  # the hint label inside the list
	var play_queued := _player.pending_actions().any(func(a): return a.type == "play")
	%PlayButton.text = "PLAY_QUEUED" if play_queued else "BTN_PLAY"
	%PlayButton.disabled = s.over or s.queue.is_empty() or play_queued

	# Graveyard: just names, newest first. Small and not interactive, so simply rebuilt.
	_clear(%GraveyardList)
	for i in range(s.gy.size() - 1, -1, -1):
		var label := Label.new()
		label.text = s.gy[i].name
		label.theme_type_variation = &"GraveyardEntry"
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		%GraveyardList.add_child(label)
	%GraveyardCount.text = tr("COUNT").format({"n": s.gy.size()})

	# Deck: the pile button, and the list top card first, numbered.
	%DeckPile.text = tr("DECK_PILE").format({"n": s.deck.size()})
	%DeckPile.theme_type_variation = &"DeckPileEmpty" if s.deck.is_empty() else &"DeckPile"
	%DeckCount.text = tr("COUNT").format({"n": s.deck.size()})
	_clear(%DeckList)
	if s.deck.is_empty():
		var hint := Label.new()
		hint.text = "DECK_EMPTY"  # auto-translated
		hint.theme_type_variation = &"SmallDimLabel"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		%DeckList.add_child(hint)
	for k in s.deck.size():
		var c: Dictionary = s.deck[s.deck.size() - 1 - k]
		var entry := Label.new()
		entry.text = tr("DECK_ENTRY").format({"n": k + 1, "name": c.name})
		entry.theme_type_variation = &"DeckEntry"
		entry.tooltip_text = tr("DECK_ENTRY_TOOLTIP").format(
				{"chain": " → ".join(PackedStringArray(c.glyphs.map(Glyphs.label)))})
		# Labels ignore the mouse by default. PASS (not STOP): the entry gets clicks and its
		# tooltip, and a card dropped on it still reaches the deck panel (phase 6).
		entry.mouse_filter = Control.MOUSE_FILTER_PASS
		entry.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if _pending.has(c.card_id):
			entry.modulate.a = 0.5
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
	view.set_pending(_pending.has(card.card_id))
	if not view.double_clicked.is_connected(_on_hand_card_double_clicked):
		view.double_clicked.connect(_on_hand_card_double_clicked, CONNECT_DEFERRED)
		view.edit_pressed.connect(_on_card_edit_pressed)


func _configure_queue_card(view: CardView, card: Dictionary, i: int) -> void:
	view.show_card(card, i + 1, true)
	view.set_pending(_pending.has(card.card_id))
	if not view.remove_pressed.is_connected(_on_queue_card_removed):
		view.remove_pressed.connect(_on_queue_card_removed, CONNECT_DEFERRED)
		# Its ✕ button is STOP: let a hand card dropped on it still land in the spell zone.
		var stops: Array[Control] = []
		_collect_stop_controls(view, stops)
		for control in stops:
			control.set_drag_forwarding(Callable(), _can_drop_card, _drop_on_spell_zone)


## Double-click a hand card -> spell zone.
func _on_hand_card_double_clicked(card: Dictionary) -> void:
	_do("to_queue", card)


## ✕ on a spell zone card -> back to the hand.
func _on_queue_card_removed(card: Dictionary) -> void:
	_do("queue_to_hand", card)


## ✎ on a hand card: load a copy of it into the designer.
func _on_card_edit_pressed(card: Dictionary) -> void:
	_designer.load_card(card)


## Add to hand / Add to deck in the designer. The card is made now (so it has its card_id
## and can be drawn as pending), and added when the action runs.  (JS: #addHand / #addDeck)
func _on_design_add_requested(where: String, card_name: String, glyphs: Array) -> void:
	if card_name == "":
		# "Card N", N = library size + 1, counting cards still waiting in the queue too.
		var waiting := _player.pending_actions().filter(
				func(a): return a.type in ["add_to_hand", "add_to_deck"]).size()
		card_name = tr("CARD_DEFAULT_NAME").format({"n": Game.lib.size() + 1 + waiting})
	_do("add_to_hand" if where == "hand" else "add_to_deck", Game.mk(card_name, glyphs))


func _on_deck_entry_input(event: InputEvent, card: Dictionary) -> void:
	if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
		_do.call_deferred("take_from_deck", card)  # deferred: see _configure_hand_card


# ---------- drag & drop (phase 6) ----------
# A card dragged from the hand (CardView._get_drag_data) can be dropped on:
#   the spell zone -> "to_queue"          (JS: #spellZone drop in dragdrop.js)
#   the deck panel -> "hand_to_deck_top"  (JS: #deckZone drop in designer.js)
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
## Allowed while a play animates: the move is queued like any other action.
func _can_drop_card(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type") == "card" and data.get("from") == "hand"


func _drop_on_spell_zone(_at: Vector2, data: Variant) -> void:
	_do("to_queue", data.card)


func _drop_on_deck(_at: Vector2, data: Variant) -> void:
	_do("hand_to_deck_top", data.card)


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


# ---------- target picking (phase 8) ----------
# The rules wait for a pick (Game.choosing). The request lists the keys that may be
# picked: "zone:r:c", "obj:id", "player:me". We mark those on the board, and turn clicks
# into keys:
#   click a player bar / a zone's background   -> that player / zone
#   click a unit card                           -> the card, or a menu when attached objects
#                                                  can be picked too (or only they can)
#   mouse onto a card whose attachments only     -> that menu right away

func _start_targeting(request: TargetRequest) -> void:
	_request = request
	%SkipButton.visible = true
	%StackMessage.text = request.prompt
	%StackMessage.theme_type_variation = &"StackPrompt"
	_apply_target_marks()


func _end_targeting() -> void:
	_request = null
	_menu.close()
	%SkipButton.visible = false
	%StackMessage.theme_type_variation = &"DimLabel"
	%StackMessage.text = tr("STACK_RESOLVING")
	_apply_target_marks()


## Answer the request ("" = skip). The play continues right inside Game.choose_target,
## and its events come back through the EventPlayer.
func _pick(key: String) -> void:
	if _request == null:
		return
	_end_targeting()
	Game.choose_target(key)


func _legal(key: String) -> bool:
	return _request != null and _request.allows(key)


## Keys that may be picked among an object and everything attached to it (object first).
func _legal_keys(obj: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var k := "obj:%d" % obj.object_id
	if _legal(k):
		out.append(k)
	for a in obj.attachments:
		out.append_array(_legal_keys(a))
	return out


## Yellow borders on what can be picked, everything else faded. Also clears the marks.
func _apply_target_marks() -> void:
	for row_views in _zone_views:
		for zv: ZoneView in row_views:
			var zone_ok := _legal("zone:%d:%d" % [zv.row, zv.col])
			var any_obj := false
			for ov in zv.object_views():
				ov.set_targetable(_legal("obj:%d" % ov.data.object_id))
				any_obj = any_obj or not _legal_keys(ov.data).is_empty()
			zv.set_target_marks(zone_ok, _request != null and not zone_ok and not any_obj)
	for face: PlayerFace in [%OpponentFace, %MyFace]:
		var ok := _legal("player:" + face.who)
		face.set_target_marks(ok, _request != null and not ok)


func _on_zone_pressed(row: int, col: int) -> void:
	var key := "zone:%d:%d" % [row, col]
	if _legal(key):
		_pick(key)


func _on_face_pressed(who: String) -> void:
	if _legal("player:" + who):
		_pick("player:" + who)


func _on_object_pressed(view: BoardObjectView, row: int, col: int) -> void:
	if _request == null:
		return
	var keys := _legal_keys(view.data)
	var own := "obj:%d" % view.data.object_id
	if keys.is_empty():
		_on_zone_pressed(row, col)  # nothing on this card can be picked: maybe the zone can
	elif keys == [own]:
		_pick(own)
	else:
		_open_menu(view, keys)


func _on_object_hovered(view: BoardObjectView) -> void:
	if _request == null:
		return
	var keys := _legal_keys(view.data)
	if keys and not _legal("obj:%d" % view.data.object_id):
		_open_menu(view, keys)  # only attachments can be picked: show them right away


func _open_menu(view: BoardObjectView, keys: Array[String]) -> void:
	var own := "obj:%d" % view.data.object_id
	var entries := []
	for k in keys:
		var text: String = _request.labels.get(k, k)
		entries.append([k, text if k == own else tr("ATTACHMENT").format({"name": text})])
	var rect := view.get_global_rect()
	_menu.open(tr("TARGET_MENU_TITLE"), entries, Vector2(rect.end.x + 4, rect.position.y))


# ---------- tests (phase 12) ----------

## Run tests button: run every test in res://tests/ and list the results, failures first.
## The tests play on their own board and hand (TestRunner swaps Game's state out and back
## in), so what you were doing is still there afterwards.  (JS: runTests in runner.js)
## Returns the results, so the headless runner (tests/run_tests.gd) can use it too.
func run_tests() -> Array:
	if _player.is_busy() or not _player.pending_actions().is_empty():
		Game.game_log("LOG_TESTS_BUSY", "dim")
		return []
	%RunTestsButton.disabled = true
	var runner: TestRunner = load("res://tests/test_runner.gd").new()
	var results: Array = await runner.run_all({"designer": _designer, "saved": _saved})
	%RunTestsButton.disabled = false
	_saved.render()  # the saved-card tests used a scratch file; show the real list again

	var passed := results.filter(func(r): return r.ok).size()
	%TestSummary.text = tr("TESTS_SUMMARY").format({"passed": passed, "total": results.size()})
	%TestSummary.theme_type_variation = &"TestSummaryOk" if passed == results.size() else &"TestSummaryFail"
	_clear(%TestList)
	# Failures first, otherwise in run order. (Not sort_custom: Godot's sort isn't stable,
	# it would shuffle the passed tests.)
	var sorted := results.filter(func(r): return not r.ok) + results.filter(func(r): return r.ok)
	for r in sorted:
		var row := HFlowContainer.new()
		var mark := Label.new()
		mark.text = "✔" if r.ok else "✖"
		mark.theme_type_variation = &"TestPass" if r.ok else &"TestFail"
		row.add_child(mark)
		var test_name := Label.new()
		test_name.text = r.name
		test_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # test names are plain English
		test_name.theme_type_variation = &"TestMessage" if r.ok else &"TestFail"
		row.add_child(test_name)
		if r.message != "":
			var msg := Label.new()
			msg.text = "— " + r.message
			msg.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			msg.theme_type_variation = &"TestMessage"
			msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(msg)
		%TestList.add_child(row)
	Game.game_log("LOG_TESTS_DONE", "good" if passed == results.size() else "hit",
			{"passed": passed, "total": results.size()})
	return results


# ---------- reset ----------

## Reset board button: acts at once, even during a play. Everything not shown yet and
## every queued action is dropped.  (JS: $('#resetBtn').onclick in dragdrop.js)
func _on_reset_pressed() -> void:
	_player.cancel_all()
	_end_targeting()
	Game.reset_board()  # its snapshot is shown at once: nothing else is playing now
	Game.game_log("LOG_BOARD_RESET", "sys")
	_show_stack({}, "STACK_BOARD_RESET")
