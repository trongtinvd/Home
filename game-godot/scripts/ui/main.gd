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
##   - New layout (2026-12-03): the board is 3D (Board3D, scripts/board3d/), drawn from a
##     BoardTheme with generated placeholders where no model exists.
##     Left panel: Spells <-> Log (FlipPanel). Right panel: Inspector <-> Builder.
##     Piles open drawers over their row. The hand tray sinks when the mouse is away
##     (HandTray); its "Other" side holds saved cards, test results and settings.
##   - All 3D (2026-12-03, later): the 2D board overlay is gone. Units, piles, player
##     plates and the action strip (Play, Skip, Draw, Reset board, Run tests) are 3D
##     pieces, clicked through BoardInput (a see-through Control that asks Board3D.pick()
##     what is under the mouse). Only the panels, the hand / Other tray and the drawers
##     are 2D, placed by _layout() with Board3D.ui_rect().
##     Two views: top-down (default) and side, switched with the corner button or V.
##   - Triggers (phase 2, 2026-12-04): the spell zone lists the OLDEST spell on top; a new one
##     goes below (the bottom one resolves first), so waiting spells never move. New triggered
##     spells of mine are put in order in the sorting zone under it (drag; top = goes on the
##     spell zone first), with a trash can for the ones that may be skipped.
##     The UI also refuses a summon-only card while my front row is full (_queue_card).
##   - Activated abilities (phase 3, 2026-12-04): click my unit -> a menu beside it lists its
##     activated abilities (greyed when the condition is 0); a pick sends an "activate" action.
##
## Looks (colors, font sizes) come from themes/main_theme.tres, texts from
## locale/strings.csv, 3D models from the BoardTheme. This script only decides WHAT is shown.

const CardScene := preload("res://scenes/cards/card_view.tscn")
## ms per animation step for the Speed options Fast / Normal / Slow.  (JS: #speedSel)
const SPEEDS := [120, 350, 750]

## The action strip buttons, left to right (Board3D.set_action / BoardInput.action_pressed).
enum Action { PLAY, SKIP, DRAW, RESET, TESTS }
## Panels a card can be dropped on: panel -> [its drop handler, its normal theme variation].  (phase 6)
var _drop_targets := {}

## The 3D board under everything, and the mouse on it.
var _board3d := Board3D.new()
var _board_input := BoardInput.new()
var _inspector := Inspector.new()
## The pile whose drawer is open, or &"".
var _open_drawer: StringName = &""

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
## Sorting zone (a "sort" request): the triggered spells in the order shown, and the card_ids
## dropped on the trash can.
var _sort_order: Array = []
var _sort_trashed: Array = []
## Hitch log (2026-12-03, Draw spam stutter): a frame slower than this prints one line to
## the Output panel, with how many redraws ran in it and how long they took, so a slow
## redraw (our script) can be told apart from a slow render (e.g. a shader compiling).
const HITCH_MS := 50.0
var _last_frame_us := 0
var _redraws := 0
var _redraw_us := 0
## Time per part of the redraws this frame: board, cards, marks, inspector (µs).
var _part_us := [0, 0, 0, 0]
## A redraw is already asked for this frame (_refresh).
var _redraw_queued := false
## What the deck / graveyard drawer lists were last built from. Built only while that drawer
## is open, and only when this changed (2026-12-04, stutter fix). "" = build next time.
var _deck_sig := ""
var _grave_sig := ""


func _ready() -> void:
	add_child(_board3d)  # 3D: drawn behind every Control of this screen
	add_child(_board_input)
	move_child(_board_input, 0)  # first Control = under all panels: they get the mouse first
	_board_input.board = _board3d
	add_child(_player)
	add_child(_inspector)
	add_child(_designer)
	add_child(_saved)
	add_child(_menu)  # added last, so it is drawn on top of everything
	_player.event_played.connect(_on_event_played)
	_player.pending_changed.connect(_refresh)
	_menu.picked.connect(_on_menu_picked)
	_stack_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stack_chips.add_theme_constant_override(&"h_separation", 6)
	_stack_chips.add_theme_constant_override(&"v_separation", 6)
	%StackChips.add_child(_stack_chips)

	_connect_board()
	_setup_drop_targets()
	_inspector.setup(%InspectName, %InspectType, %InspectStats, %InspectChips, %InspectLines, %InspectHint)
	%MyHandTray.board = _board3d
	_designer.setup(%CardName, %Chain, %DesignError, %AddHandButton, %AddDeckButton,
			%ClearChainButton, %Palette, %FrameSelect)
	_designer.add_requested.connect(_on_design_add_requested)
	_saved.setup(%SavedList, %SaveCardButton, %ExportCardButton, %ImportButton, %ExportAllButton, _designer)
	_saved.add_requested.connect(_on_design_add_requested)  # To hand / To deck: same as the designer's buttons
	_saved.edit_requested.connect(_designer.load_card)
	_saved.setup_premade(%PremadeList)
	_saved.premade_add_requested.connect(_on_premade_add_requested)

	# Every button just queues an action (see _do). bind() adds the action type as argument.
	%ShuffleButton.pressed.connect(_do.bind("shuffle_deck"))
	%DeckResetButton.pressed.connect(_do.bind("reset_deck"))
	%GraveyardBackButton.pressed.connect(_do.bind("gy_to_hand"))
	%SpeedSelect.item_selected.connect(func(i: int): Game.speed = SPEEDS[i])
	Game.speed = SPEEDS[%SpeedSelect.selected]
	%TurnSelect.selected = 0 if Game.turn_player == "me" else 1
	%TurnSelect.item_selected.connect(_on_turn_selected)
	%SortPlaceButton.pressed.connect(_place_sorted)

	# Flip panels and the Other side of the hand tray: only the screen changes, never Game.
	%ShowLogButton.pressed.connect(%LeftPanel.flip)
	%ShowSpellsButton.pressed.connect(%LeftPanel.flip)
	%ShowBuilderButton.pressed.connect(%RightPanel.flip)
	%ShowInspectorButton.pressed.connect(%RightPanel.flip)
	%OtherToggle.pressed.connect(func(): _show_other(not %OtherPanel.visible))
	for i in 4:
		%OtherTabs.set_tab_title(i, ["OTHER_TAB_SAVED", "OTHER_TAB_PREMADE", "OTHER_TAB_TESTS", "OTHER_TAB_SETTINGS"][i])
	for drawer: Control in [%DeckDrawer, %GraveDrawer, %EmptyDrawer]:
		drawer.get_node("Margin/VBox/Header/Close").pressed.connect(_close_drawer)
		# Put it back to its row size when its contents shrink: a wrapping label measured
		# before it had its width asks for a huge height, and a Control never shrinks by
		# itself (the empty drawer grew over the whole board and swallowed its clicks).
		drawer.minimum_size_changed.connect(func():
			if _open_drawer and _drawer_of(_open_drawer) == drawer:
				_put(drawer, BoardLayout.drawer_rect(_open_drawer)))

	%ViewToggle.pressed.connect(_board3d.toggle_view)
	_board3d.view_changed.connect(_on_view_changed)
	_on_view_changed(false)

	get_viewport().size_changed.connect(_layout)
	_layout()

	RenderingServer.frame_post_draw.connect(_on_frame_drawn)

	_state = Game.snapshot()  # Game made its first snapshots before this screen existed
	_refresh()
	Game.game_log("LOG_READY", "sys", {"n": Game.deck.size()})


## The 3D board's clicks and the action strip buttons.
func _connect_board() -> void:
	_board_input.tile_pressed.connect(_on_zone_pressed)
	_board_input.object_pressed.connect(_on_object_pressed)
	_board_input.object_hovered.connect(_on_object_hovered)
	_board_input.pile_pressed.connect(_toggle_drawer)
	_board_input.plate_pressed.connect(_on_face_pressed)
	_board_input.action_pressed.connect(_on_action_pressed)
	_board_input.card_dropped.connect(func(_pile: StringName, card: Dictionary): _do("hand_to_deck_top", card))
	_board3d.set_action(Action.PLAY, "BTN_PLAY", false)
	_board3d.set_action(Action.SKIP, "BTN_SKIP_TARGET", false)
	_board3d.set_action(Action.DRAW, "BTN_DRAW", true)
	_board3d.set_action(Action.RESET, "BTN_RESET_BOARD", true)
	_board3d.set_action(Action.TESTS, "BTN_RUN_TESTS", true)


## An action strip button was clicked (disabled ones do nothing).
func _on_action_pressed(i: int) -> void:
	if not _board3d.action_enabled(i):
		return
	_board3d.press_action(i)
	match i:
		Action.PLAY: _do("play")
		Action.SKIP: _pick("")
		Action.DRAW: _do("draw_top")
		Action.RESET: _on_reset_pressed()
		Action.TESTS: run_tests()


## V (input action "toggle_view") switches the camera too. _unhandled_input: a V typed
## into the card name field is used by the field and never gets here.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_view"):
		_board3d.toggle_view()
		get_viewport().set_input_as_handled()


func _on_view_changed(side: bool) -> void:
	%ViewToggle.text = "BTN_VIEW_TOP" if side else "BTN_VIEW_SIDE"
	_menu.close()
	_open_branch_menu()


## Put every 2D panel at its spot of the layout. Runs at start and whenever the window
## size changes. BoardLayout has the numbers, Board3D.ui_rect turns them into screen
## rectangles (the same in both views: the panels don't move with the camera).
func _layout() -> void:
	if not is_inside_tree():
		return
	_put(%MyCorner, BoardLayout.MY_CORNER)
	_put(%ViewCorner, BoardLayout.OPP_CORNER)
	_put(%LeftPanel, BoardLayout.LEFT_PANEL)
	_put(%RightPanel, BoardLayout.RIGHT_PANEL)
	_put(%OtherPanel, BoardLayout.MY_OTHER)
	if _open_drawer:
		_put(_drawer_of(_open_drawer), BoardLayout.drawer_rect(_open_drawer))
	%MyHandTray.layout()


func _put(control: Control, layout_rect: Rect2) -> void:
	var r := _board3d.ui_rect(layout_rect)
	control.position = r.position
	control.size = r.size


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
			_board3d.flash_tile(ev.zone[0], ev.zone[1])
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
## (2026-12-04, stutter fix) Asks for ONE redraw at the end of this frame: several state
## events, queued actions or clicks in the same frame now cost one redraw, not one each.
func _refresh() -> void:
	if _redraw_queued:
		return
	_redraw_queued = true
	_redraw.call_deferred()


## The actual redraw (runs once, at the end of the frame _refresh was called in).
func _redraw() -> void:
	_redraw_queued = false
	var t0 := Time.get_ticks_usec()
	var s := _with_pending(_state)
	_board3d.show_zones(s.zones)
	for who in ["opp", "me"]:
		_board3d.show_player(who, s.players[who])
	var t1 := Time.get_ticks_usec()
	_refresh_cards(s)
	var t2 := Time.get_ticks_usec()
	_apply_target_marks()
	var t3 := Time.get_ticks_usec()
	_refresh_inspector(s)
	var t4 := Time.get_ticks_usec()
	_redraws += 1
	_redraw_us += t4 - t0
	_part_us[0] += t1 - t0
	_part_us[1] += t2 - t1
	_part_us[2] += t3 - t2
	_part_us[3] += t4 - t3


## Prints a line for frames slower than HITCH_MS (debug builds only), with how long each
## part of the redraws took: board (3D zones + players), cards (hand, spell zone, piles,
## drawers), marks (target highlights), inspector.
func _on_frame_drawn() -> void:
	var now := Time.get_ticks_usec()
	if _last_frame_us > 0 and OS.is_debug_build():
		var ms := (now - _last_frame_us) / 1000.0
		if ms > HITCH_MS:
			print("[hitch] frame took %.0f ms: %d redraws took %.1f ms (board %.1f, cards %.1f, marks %.1f, inspector %.1f), the rest is Godot (layout, text, rendering)" \
					% [ms, _redraws, _redraw_us / 1000.0, _part_us[0] / 1000.0, _part_us[1] / 1000.0, _part_us[2] / 1000.0, _part_us[3] / 1000.0])
	_last_frame_us = now
	_redraws = 0
	_redraw_us = 0
	_part_us = [0, 0, 0, 0]


## The Inspector follows the object it shows: new damage, or "nothing" when it is gone.
func _refresh_inspector(s: Dictionary) -> void:
	if _inspector.shown_object < 0:
		return
	var found := _find_object(s.zones.reduce(func(acc, z): return acc + z.objects, []), _inspector.shown_object)
	if found.is_empty():
		_inspector.clear()
	else:
		_inspector.show_object(found)


func _find_object(objects: Array, id: int) -> Dictionary:
	for o in objects:
		if o.object_id == id:
			return o
		var inner := _find_object(o.attachments, id)
		if not inner.is_empty():
			return inner
	return {}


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
			"to_queue": _move(a.card, s.hand, s.queue)  # at the end = the bottom of the spell zone
			"queue_to_hand": _move(a.card, s.queue, s.hand)
			"hand_to_deck_top": _move(a.card, s.hand, s.deck)
			"take_from_deck": _move(a.card, s.deck, s.hand)
			"draw_top":
				if s.deck:
					_move(s.deck.back(), s.deck, s.hand)
			"gy_to_hand":
				for c in s.gy.filter(func(c): return c.get("kind") != "unit"):
					_move(c, s.gy, s.hand)
			"add_to_hand":  # a new card from the designer: it isn't in any list yet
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
	%MyHandTray.fan()
	%HandCount.text = tr("COUNT").format({"n": s.hand.size()})

	# Spell zone (2026-12-04): oldest card on top, a new one goes below it. The bottom one
	# resolves first (last in, first out). So a waiting card keeps its place (and number).
	CardView.sync(%SpellList, s.queue, CardScene, _configure_queue_card)
	%SpellList.get_node("SpellEmpty").visible = s.queue.is_empty()  # the hint label inside the list
	var play_queued := _player.pending_actions().any(func(a): return a.type == "play")
	_board3d.set_action(Action.PLAY, "PLAY_QUEUED" if play_queued else "BTN_PLAY",
			not (s.over or s.queue.is_empty() or play_queued))

	# Graveyard drawer list (only built while it is open and changed).
	_fill_grave_list(s)
	%GraveyardCount.text = tr("COUNT").format({"n": s.gy.size()})

	# Piles: the count and the height of each 3D stack. Only my deck and graveyard exist
	# in the rules so far; the other piles stay at 0. The opponent has no hand yet.
	for id: StringName in BoardLayout.PILES:
		_board3d.set_pile_count(id, {&"my_deck": s.deck.size(), &"my_grave": s.gy.size()}.get(id, 0))
	_board3d.set_opp_hand_count(0)

	# Deck drawer: the count, and the list (only built while it is open and changed).
	%DeckCount.text = tr("COUNT").format({"n": s.deck.size()})
	_fill_deck_list(s)


## The graveyard drawer's list: just names, newest first. Small and not interactive, so simply
## rebuilt, but only while the drawer is open and only when the graveyard changed.
func _fill_grave_list(s: Dictionary) -> void:
	if not %GraveDrawer.visible:
		_grave_sig = ""  # build it when it opens
		return
	var sig := JSON.stringify(s.gy.map(func(c): return [c.get("card_id"), c.get("object_id"), c.name, c.get("damage", []).size()]))
	if sig == _grave_sig:
		return
	_grave_sig = sig
	_clear(%GraveyardList)
	for i in range(s.gy.size() - 1, -1, -1):
		var label := Label.new()
		var entry: Dictionary = s.gy[i]
		label.text = tr("GRAVE_UNIT").format({"name": entry.name}) if entry.get("kind") == "unit" else entry.name
		if entry.get("kind") == "unit" and not entry.get("damage", []).is_empty():
			label.tooltip_text = tr("INSPECT_DAMAGE").format({"text": Ledger.text(entry.damage)})
			label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.theme_type_variation = &"GraveyardEntry"
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		%GraveyardList.add_child(label)


## The deck drawer's list, top card first, numbered. Only while the drawer is open and only
## when the deck (or which of its cards are pending) changed: it is ~25 labels.
func _fill_deck_list(s: Dictionary) -> void:
	if not %DeckDrawer.visible:
		_deck_sig = ""
		return
	var sig := JSON.stringify(s.deck.map(func(c): return [c.card_id, _pending.has(c.card_id)]))
	if sig == _deck_sig:
		return
	_deck_sig = sig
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
				{"chain": CardView.summary_text(c) if CardFrames.is_unit(c) else " → ".join(PackedStringArray(c.glyphs.map(Glyphs.label)))})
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
	view.set_compact(true)  # small card: name + glyph count; the Inspector shows the rest
	view.set_pending(_pending.has(card.card_id))
	if not view.double_clicked.is_connected(_on_hand_card_double_clicked):
		view.double_clicked.connect(_on_hand_card_double_clicked, CONNECT_DEFERRED)
		view.edit_pressed.connect(_on_card_edit_pressed)
		view.mouse_entered.connect(func(): _inspector.show_card(view.card))


func _configure_queue_card(view: CardView, card: Dictionary, i: int) -> void:
	view.show_card(card, i + 1, card.get("from", "card") == "card")  # ✕ only for cards: an ability's spell has no card to take back
	view.show_chips(false)  # name, glyph count and HP only; the Inspector shows the glyphs
	view.set_pending(_pending.has(card.card_id))
	if not view.remove_pressed.is_connected(_on_queue_card_removed):
		view.remove_pressed.connect(_on_queue_card_removed, CONNECT_DEFERRED)
		view.mouse_entered.connect(func(): _inspector.show_card(view.card))
		# A spell on the spell zone can be a target (Magic damage on a spell: the counter
		# mechanic, 2026-12-03): click it while it is marked.
		view.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_on_spell_card_pressed(view.card))
		# Its ✕ button is STOP: let a hand card dropped on it still land in the spell zone.
		var stops: Array[Control] = []
		_collect_stop_controls(view, stops)
		for control in stops:
			control.set_drag_forwarding(Callable(), _can_drop_card, _drop_on_spell_zone)


## Double-click a hand card -> spell zone.
func _on_hand_card_double_clicked(card: Dictionary) -> void:
	_queue_card(card)


## Hand -> spell zone, unless the card only summons and my front row has no free zone: the UI
## refuses that (2026-12-04; the simulator itself would just let it fizzle). It looks at the
## board as shown now, not at what the spells waiting on the spell zone might change.
func _queue_card(card: Dictionary) -> void:
	if CardFrames.summon_only(card) and not _front_row_free(_state):
		Game.game_log("LOG_NO_FRONT_ZONE", "dim", {"card": card.name})
		return
	_do("to_queue", card)


## Is a zone of my front row (row 2) free of units in this snapshot?
func _front_row_free(s: Dictionary) -> bool:
	return s.zones.any(func(z): return z.row == 2 and not z.objects.any(func(o): return o.kind == &"unit"))


## ✕ on a spell zone card -> back to the hand.
func _on_queue_card_removed(card: Dictionary) -> void:
	_do("queue_to_hand", card)


## ✎ on a hand card: load a copy of it into the designer.
func _on_card_edit_pressed(card: Dictionary) -> void:
	_designer.load_card(card)


## Add to hand / Add to deck in the designer. The card is made now (so it has its card_id
## and can be drawn as pending), and added when the action runs.  (JS: #addHand / #addDeck)
func _on_design_add_requested(where: String, card_name: String, glyphs: Array, frame: Dictionary = {}) -> void:
	if card_name == "":
		# "Card N": the first N that no pool and no card in play (or still queued) uses.
		var taken := Game.card_names()
		for a in _player.pending_actions():
			if a.type in ["add_to_hand", "add_to_deck"]:
				taken[a.card.name] = true
		card_name = CardPools.default_name(taken)
	_do("add_to_hand" if where == "hand" else "add_to_deck", Game.mk(card_name, glyphs, "", frame))


## To hand / To deck on the Premade tab: the copy remembers it is premade (its capsules may
## only call premade cards).
func _on_premade_add_requested(where: String, card_name: String, glyphs: Array, frame: Dictionary = {}) -> void:
	_do("add_to_hand" if where == "hand" else "add_to_deck", Game.mk(card_name, glyphs, "premade", frame))


func _on_deck_entry_input(event: InputEvent, card: Dictionary) -> void:
	if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
		_do.call_deferred("take_from_deck", card)  # deferred: see _configure_hand_card


# ---------- drag & drop (phase 6) ----------
# A card dragged from the hand (CardView._get_drag_data) can be dropped on:
#   the spell zone -> "to_queue"          (JS: #spellZone drop in dragdrop.js)
#   my deck pile   -> "hand_to_deck_top"  (JS: #deckZone drop in designer.js)
# The deck pile is 3D now: BoardInput takes that drop (its card_dropped signal).
# SpellZone is a plain PanelContainer with no script of its own, so instead of giving
# it a script with _can_drop_data/_drop_data, we FORWARD those calls to functions here
# with set_drag_forwarding.
#
# How Godot picks the drop target: it starts at the Control under the mouse and asks it
# "_can_drop_data?". If not, it asks the parent, and so on, but it stops at the first
# Control whose mouse_filter is STOP. So children with STOP (the deck buttons) get the
# same forwarding, and cards / deck entries use PASS so the question goes up to the panel.

func _setup_drop_targets() -> void:
	_add_drop_target(%SpellZone, _drop_on_spell_zone)
	set_process(false)  # _process only runs during a drag (see _notification)


func _add_drop_target(panel: Control, on_drop: Callable) -> void:
	_drop_targets[panel] = [on_drop, panel.theme_type_variation]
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
	_queue_card(data.card)


## Highlight the target under the mouse (JS: the "over" class, added on dragover and
## removed on dragleave). Godot has no "drag left" callback, so while a drag is going on
## we check every frame which target the mouse is over.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		set_process(true)
	elif what == NOTIFICATION_DRAG_END:
		set_process(false)
		for panel: Control in _drop_targets:
			panel.theme_type_variation = _drop_targets[panel][1]


func _process(_delta: float) -> void:
	var viewport := get_viewport()
	var data: Variant = viewport.gui_get_drag_data()
	var hovered := viewport.gui_get_hovered_control()  # the Control under the mouse, or null
	for panel: Control in _drop_targets:
		var over := hovered != null and (hovered == panel or panel.is_ancestor_of(hovered)) \
				and _can_drop_card(Vector2.ZERO, data)
		panel.theme_type_variation = &"DropTargetOver" if over else _drop_targets[panel][1]


# ---------- target picking (phase 8) ----------
# The rules wait for a pick (Game.choosing). The request lists the keys that may be
# picked: "zone:r:c", "obj:id", "player:me". We mark those on the 3D board, and turn
# clicks (BoardInput) into keys:
#   click a player plate / a zone tile          -> that player / zone
#   click a unit                                -> the unit, or a menu when attached objects
#                                                  can be picked too (or only they can)
#   mouse onto a unit whose attachments only     -> that menu right away

func _start_targeting(request: TargetRequest) -> void:
	if request.kind == "sort":
		_start_sorting(request)
		return
	_request = request
	_board3d.set_action(Action.SKIP, "BTN_SKIP_TARGET", true)
	%StackMessage.text = request.prompt
	%StackMessage.theme_type_variation = &"StackPrompt"
	_apply_target_marks()
	_open_branch_menu()


## A Choose node asks which input to run (request.kind "branch"): a menu in the middle of
## the board lists the two options. Clicking the board opens it again if it was closed.
func _open_branch_menu() -> void:
	if _request == null or _request.kind != "branch":
		return
	var entries := []
	for k in _request.keys:
		entries.append([k, _request.labels.get(k, k)])
	var r := _board3d.ui_rect(BoardLayout.BOARD)
	_menu.open(_request.prompt, entries, r.get_center() - Vector2(120, 40))


func _end_targeting() -> void:
	_request = null
	_sort_order = []
	_sort_trashed = []
	%SortZone.visible = false
	_menu.close()
	_board3d.set_action(Action.SKIP, "BTN_SKIP_TARGET", false)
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


## Yellow on what can be picked, everything else darkened. Also clears the marks.
## A Choose (branch) request marks nothing: its options are in the menu.
func _apply_target_marks() -> void:
	var picking := _request != null and _request.kind == "target"
	for r in Game.ROWS:
		for c in Game.COLS:
			var zone_ok := _legal("zone:%d:%d" % [r, c])
			var pieces := _board3d.zone(r, c).pieces()
			var any_obj := false
			for p in pieces:
				any_obj = any_obj or not _legal_keys(p.data).is_empty()
			var dim := picking and not zone_ok and not any_obj
			for p in pieces:
				p.set_mark(1 if _legal("obj:%d" % p.data.object_id) else (2 if dim else 0))
			_board3d.set_tile_mark(r, c, 1 if zone_ok else (2 if dim else 0))
	for who in ["opp", "me"]:
		var ok := _legal("player:" + who)
		_board3d.set_plate_mark(who, 1 if ok else (2 if picking else 0))
	for view in %SpellList.get_children():
		if view is CardView:
			view.set_target_mark(1 if _legal("spell:%d" % view.card.card_id) else (2 if picking else 0))


func _on_spell_card_pressed(card: Dictionary) -> void:
	var key := "spell:%d" % card.card_id
	if _legal(key):
		_pick.call_deferred(key)  # deferred: the pick redraws the list this view is in


func _on_zone_pressed(row: int, col: int) -> void:
	_open_branch_menu()
	var key := "zone:%d:%d" % [row, col]
	if _legal(key):
		_pick(key)


func _on_face_pressed(who: String) -> void:
	if _legal("player:" + who):
		_pick("player:" + who)


func _on_object_pressed(piece: ObjectPiece3D) -> void:
	if _request == null:
		_open_ability_menu(piece)  # phase 3: my unit's activated abilities
		return
	if _request.kind == "branch":
		_open_branch_menu()
		return
	var keys := _legal_keys(piece.data)
	var own := "obj:%d" % piece.data.object_id
	if keys.is_empty():
		_on_zone_pressed(piece.row, piece.col)  # nothing on this unit can be picked: maybe the zone can
	elif keys == [own]:
		_pick(own)
	else:
		_open_menu(piece, keys)


func _on_object_hovered(piece: ObjectPiece3D) -> void:
	_inspector.show_object(piece.data)
	if _request == null or _request.kind == "branch":
		return
	var keys := _legal_keys(piece.data)
	if keys and not _legal("obj:%d" % piece.data.object_id):
		_open_menu(piece, keys)  # only attachments can be picked: show them right away


## The menu opens right of the unit as it is drawn now (token or figure).
func _open_menu(piece: ObjectPiece3D, keys: Array[String]) -> void:
	var own := "obj:%d" % piece.data.object_id
	var entries := []
	for k in keys:
		var text: String = _request.labels.get(k, k)
		entries.append([k, text if k == own else tr("ATTACHMENT").format({"name": text})])
	var rect := _board3d.node_screen_rect(piece.visible_body())
	_menu.open(tr("TARGET_MENU_TITLE"), entries, Vector2(rect.end.x + 4, rect.position.y))


# ---------- activated abilities (phase 3, 2026-12-04) ----------
# Click one of my units while nothing is being picked: a menu beside it lists its activated
# abilities (and those of my units attached to it). One whose condition is 0 right now is
# greyed out. Picking one queues an "activate" action: its spell goes straight onto the spell
# zone (Game.activate). The opponent's units get no menu: the bot doesn't activate.

## [object, ability index, ability def] for every activated ability of my units in `obj`
## (the unit itself first, then what is attached to it).
func _activatable(obj: Dictionary) -> Array:
	var out := []
	if obj.get("kind") == &"unit" and obj.get("side") == "me":
		var k := 0
		for a in obj.get("abilities", []):
			if a.kind == "activate":
				out.append([obj, k, a.def])
				k += 1
	for a in obj.get("attachments", []):
		out.append_array(_activatable(a))
	return out


func _open_ability_menu(piece: ObjectPiece3D) -> void:
	var list := _activatable(piece.data)
	if list.is_empty():
		return
	var entries := []
	for item in list:
		var obj: Dictionary = item[0]
		var text := Rules.ability_name(item[2], item[1])
		if obj.object_id != piece.data.object_id:
			text = tr("ACTIVATED_ENTRY").format({"unit": obj.name, "ability": text})
		var usable := Game.can_activate(obj.object_id, item[1])
		var tip := CardFrames.ability_text("activate", item[2])
		entries.append(["act:%d:%d" % [obj.object_id, item[1]],
				text if usable else tr("ABILITY_MENU_NOT_NOW").format({"text": text}), not usable, tip])
	var rect := _board3d.node_screen_rect(piece.visible_body())
	_menu.open(tr("ABILITY_MENU_TITLE").format({"unit": piece.data.name}), entries, Vector2(rect.end.x + 4, rect.position.y))


## A menu entry was clicked: an ability to activate ("act:<object_id>:<index>"), or a target.
func _on_menu_picked(key: String) -> void:
	if key.begins_with("act:"):
		var parts := key.split(":")
		_player.do({"type": "activate", "object_id": int(parts[1]), "index": int(parts[2])})
	else:
		_pick(key)


# ---------- sorting zone (phase 2, 2026-12-04) ----------
# Several of my triggers fired at once: the rules wait (a "sort" request) while I put their
# spells in order under the spell zone. Same top-down layout as the spell zone: the top one
# goes on the spell zone first, so it ends up higher there and resolves later. Drag to
# reorder; drag one that may be skipped (an activation, later) onto the trash can. "Place"
# answers with Game.choose_sort. Once on the spell zone their order can't change.

func _start_sorting(request: TargetRequest) -> void:
	_request = request
	_sort_order = request.entries.duplicate()
	_sort_trashed = []
	%LeftPanel.show_face(false)  # the Spells side
	%SortZone.visible = true
	%StackMessage.text = request.prompt
	%StackMessage.theme_type_variation = &"StackPrompt"
	_board3d.set_action(Action.SKIP, "BTN_SKIP_TARGET", false)
	_render_sort()


func _render_sort() -> void:
	CardView.sync(%SortList, _sort_order, CardScene, _configure_sort_card)
	if not %SortTrash.has_meta(&"drop_ready"):
		%SortTrash.set_meta(&"drop_ready", true)
		%SortTrash.set_drag_forwarding(Callable(), _can_drop_trash, _drop_on_trash)
		for control: Control in [%SortZone] + _stop_controls(%SortZone).filter(func(c): return c != %SortTrash):
			control.set_drag_forwarding(Callable(), _can_drop_sort.bind(control), _drop_on_sort.bind(control))


func _configure_sort_card(view: CardView, card: Dictionary, i: int) -> void:
	view.show_card(card, i + 1, false, false, false, "sort")
	view.show_chips(false)
	if not view.has_meta(&"sort_ready"):
		view.set_meta(&"sort_ready", true)
		view.mouse_entered.connect(func(): _inspector.show_card(view.card))
		# Godot asks the Control under the mouse first: the card (and its buttons) must
		# forward the drop question too. Callable() for the drag: the card still starts its
		# own drag (_get_drag_data).
		for control: Control in [view] + _stop_controls(view):
			control.set_drag_forwarding(Callable(), _can_drop_sort.bind(control), _drop_on_sort.bind(control))


func _stop_controls(node: Node) -> Array[Control]:
	var out: Array[Control] = []
	_collect_stop_controls(node, out)
	return out


func _can_drop_sort(_at: Vector2, data: Variant, _control: Control) -> bool:
	return _request != null and _request.kind == "sort" and data is Dictionary and data.get("from") == "sort"


## A sorted card dropped somewhere on the sorting zone: it goes where the mouse is.
func _drop_on_sort(at: Vector2, data: Variant, control: Control) -> void:
	var y: float = (control.get_global_transform() * at).y
	var index := 0
	for view in %SortList.get_children():
		if view is CardView and view.card.card_id != data.card.card_id and view.get_global_rect().get_center().y < y:
			index += 1
	sort_move(data.card.card_id, index)


## Put the sorted spell `card_id` at position `index` (0 = top).
func sort_move(card_id: int, index: int) -> void:
	for i in _sort_order.size():
		if _sort_order[i].card_id == card_id:
			var c: Dictionary = _sort_order.pop_at(i)
			_sort_order.insert(clampi(index, 0, _sort_order.size()), c)
			_render_sort()
			return


func _can_drop_trash(_at: Vector2, data: Variant) -> bool:
	return _can_drop_sort(_at, data, null) and data.card.get("skippable", false)


func _drop_on_trash(_at: Vector2, data: Variant) -> void:
	sort_trash(data.card.card_id)


## Skip a sorted spell that may be skipped (dropped on the trash can).
func sort_trash(card_id: int) -> void:
	for i in _sort_order.size():
		if _sort_order[i].card_id == card_id and _sort_order[i].get("skippable", false):
			_sort_trashed.append(card_id)
			_sort_order.remove_at(i)
			_render_sort()
			return


## "Place on the spell zone": answer the rules with the order shown.
func _place_sorted() -> void:
	if _request == null or _request.kind != "sort":
		return
	var order := _sort_order.map(func(c): return c.card_id)
	var trashed := _sort_trashed.duplicate()
	_end_targeting()
	Game.choose_sort(order, trashed)


## Settings: whose turn it is (no turns yet; decides who places triggers first).
func _on_turn_selected(i: int) -> void:
	var who := "me" if i == 0 else "opp"
	Game.set_turn_player(who)
	Game.game_log("LOG_TURN_PLAYER", "sys", {"who": tr("TURN_ME" if who == "me" else "TURN_OPP")})


# ---------- tests (phase 12) ----------

## Run tests button: run every test in res://tests/ and list the results, failures first.
## The tests play on their own board and hand (TestRunner swaps Game's state out and back
## in), so what you were doing is still there afterwards.  (JS: runTests in runner.js)
## Returns the results, so the headless runner (tests/run_tests.gd) can use it too.
func run_tests() -> Array:
	if _player.is_busy() or not _player.pending_actions().is_empty():
		Game.game_log("LOG_TESTS_BUSY", "dim")
		return []
	_board3d.set_action(Action.TESTS, "BTN_RUN_TESTS", false)
	var runner: TestRunner = load("res://tests/test_runner.gd").new()
	var results: Array = await runner.run_all({"designer": _designer, "saved": _saved})
	_board3d.set_action(Action.TESTS, "BTN_RUN_TESTS", true)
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
	_show_other(true)  # the results are on the Other side of the hand tray
	%OtherTabs.current_tab = %OtherTabs.get_node("TestsTab").get_index()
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


# ---------- piles, drawers, Other (new layout) ----------

## Which drawer shows a pile: my deck and graveyard have their own (with their buttons),
## every other pile shares the "nothing uses this yet" drawer.
func _drawer_of(id: StringName) -> Control:
	match id:
		&"my_deck": return %DeckDrawer
		&"my_grave": return %GraveDrawer
		_: return %EmptyDrawer


## Open a pile's drawer over its board row (one at a time), or close it if it is open.
## (Clicking a 3D pile: BoardInput.pile_pressed.) The drawer is 2D and sits where the row
## is in the top-down view, in both views.
## It grows out of the pile's side of the board (scale.x 0 -> 1, pivot on that edge).
func _toggle_drawer(id: StringName) -> void:
	var was := _open_drawer
	_close_drawer()
	if was == id:
		return
	_open_drawer = id
	var drawer := _drawer_of(id)
	if drawer == %EmptyDrawer:
		%EmptyDrawerTitle.text = "PILE_" + String(id).to_upper()
	drawer.visible = true
	_redraw()  # its list is only built while it is open (stutter fix): build it now
	_put(drawer, BoardLayout.drawer_rect(id))
	var from_left: bool = BoardLayout.PILES[id][0] < BoardLayout.BOARD.position.x
	drawer.pivot_offset = Vector2(0 if from_left else drawer.size.x, drawer.size.y / 2)
	drawer.scale.x = 0.0
	create_tween().tween_property(drawer, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_SINE)


## A click anywhere outside the open drawer closes it (and still does what it does there).
## _input sees every click before the panels and the board do. A click on the open
## drawer's own pile is left alone: the pile's own toggle closes it.
func _input(event: InputEvent) -> void:
	if _open_drawer == &"" or not (event is InputEventMouseButton and event.pressed) \
			or event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	var at: Vector2 = event.position  # canvas coordinates (the viewport converts them for _input)
	if _drawer_of(_open_drawer).get_global_rect().has_point(at):
		return
	var info := _board3d.pick(at)
	if info.get("type") == "pile" and info.id == _open_drawer and not _over_panel(at):
		return
	_close_drawer()


## Is a 2D panel (not the see-through board input) under this point?
func _over_panel(at: Vector2) -> bool:
	for c: Control in [%LeftPanel, %RightPanel, %MyHandTray, %OtherPanel, %MyCorner, %ViewCorner]:
		if c.is_visible_in_tree() and c.get_global_rect().has_point(at):
			return true
	return false


func _close_drawer() -> void:
	_open_drawer = &""
	for drawer: Control in [%DeckDrawer, %GraveDrawer, %EmptyDrawer]:
		drawer.visible = false


## The Other side of my hand tray: saved cards, test results, settings. It opens over my
## half of the board; the hand comes back with the same button.
func _show_other(on: bool) -> void:
	%OtherPanel.visible = on
	%MyHandTray.visible = not on
	%OtherToggle.text = "BTN_SHOW_HAND" if on else "BTN_SHOW_OTHER"
