extends SceneTree
## Checks of the 3D board with real mouse events (clicks on 3D pieces, drags, hovers,
## the view switch), run headless like run_tests.gd:
##
##   godot --headless --path game-godot -s res://tests/check_layout.gd
##
## Exit code 0 = all passed. Like run_tests.gd it must not name class_names whose scripts
## use the autoloads (CardView, Board3D...): -s scripts compile before the autoloads exist.
var main
var game
var b3d
var fails := 0
const BL := preload("res://scripts/board3d/board_layout.gd")


func _initialize() -> void:
	_run.call_deferred()


func ok(c: bool, msg: String) -> void:
	print(("  ok    " if c else "  FAIL  ") + msg)
	if not c: fails += 1


func _wait(s: float) -> void:
	await create_timer(s).timeout


## Window position of a canvas point / a control's centre / a 3D point.
func _win(canvas: Vector2) -> Vector2:
	return root.get_final_transform() * canvas


func _at(c: Control) -> Vector2:
	return _win(c.get_global_rect().get_center())


func _at3(world: Vector3) -> Vector2:
	return _win(b3d.screen_point(world))


func _press(pos: Vector2, pressed: bool, dbl := false, button := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.double_click = dbl
	ev.position = pos
	ev.global_position = pos
	var mask := MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_MIDDLE
	ev.button_mask = mask if pressed else 0
	root.push_input(ev)
	await process_frame


func _move(from: Vector2, to: Vector2, mask := 0) -> void:
	var steps := 12
	var last := from
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / steps)
		var ev := InputEventMouseMotion.new()
		ev.position = p
		ev.global_position = p
		ev.relative = p - last
		ev.button_mask = mask
		last = p
		root.push_input(ev)
		await process_frame


func _drag(p: Vector2, q: Vector2) -> void:
	await _move(p, p)
	await _press(p, true)
	await _move(p, q, MOUSE_BUTTON_MASK_LEFT)
	await _press(q, false)
	await _wait(0.05)


func _click_at(p: Vector2, dbl := false) -> void:
	await _move(p, p)
	await _press(p, true, dbl)
	await _press(p, false)
	await _wait(0.05)


func _click(c: Control, dbl := false) -> void:
	await _click_at(_at(c), dbl)


## Top of a 3D piece (its click box), on the screen.
func _piece_at(node: Node3D) -> Vector2:
	var box: AABB = node.get_meta(&"pick_box")
	return _at3(node.global_transform * (box.get_center() + Vector3(0, box.size.y / 2, 0)))


func _action_at(i: int) -> Vector2:
	return _piece_at(b3d._actions[i].holder)


func _pile_at(id: StringName) -> Vector2:
	return _piece_at(b3d._piles[id].holder)


func _settle() -> void:
	for i in 60:
		await _wait(0.03)
		if not main._player.is_busy() and main._player.pending_actions().is_empty():
			return


func _hand_cards() -> Array:
	return main.get_node("%HandList").get_children().filter(func(c): return c.has_method("show_card"))


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	root.push_input(ev)
	await process_frame
	ev = ev.duplicate()
	ev.pressed = false
	root.push_input(ev)
	await process_frame


## A legal thing to click while picking: a free legal zone tile, else a legal unit.
func _legal_target() -> Node3D:
	for r in 4:
		for c in 5:
			if main._legal("zone:%d:%d" % [r, c]) and b3d.zone(r, c).pieces().is_empty():
				return b3d.tile(r, c)
	for r in 4:
		for c in 5:
			for p in b3d.zone(r, c).pieces():
				if main._legal("obj:%d" % p.data.object_id):
					return p.visible_body()
	return null


## Frame fields of a spell with HP 1 (every spell has HP since 2026-12-03).
func _spell_hp() -> Dictionary:
	return {"frame": "spell", "hp": [root.get_node("Glyphs").make("value", {"mode": "num", "num": 1})]}


func _play_bolt() -> void:
	# Only the bolt in the spell zone (a random sample card there could ask for targets too).
	for c in game.queue.duplicate():
		main._do("queue_to_hand", c)
	await _settle()
	var glyphs_mod = root.get_node("Glyphs")
	var card = game.mk("Test bolt", [glyphs_mod.make("magicdmg"), glyphs_mod.make("manual"),
			glyphs_mod.make("value", {"mode": "num", "num": 1})], "", _spell_hp())
	main._do("add_to_hand", card)
	await _settle()
	main._do("to_queue", card)
	await _settle()
	await _click_at(_action_at(0))  # Play
	for i in 60:
		await _wait(0.03)
		if main._request != null: break


func _run() -> void:
	root.size = Vector2i(1600, 900)
	main = load("res://Main.tscn").instantiate()
	root.add_child(main)
	game = root.get_node("Game")
	game.speed = 5
	# Unit cards ask for a zone when played: keep the random draws below to spells.
	game.deck = game.deck.filter(func(c): return c.get("frame") != "unit")
	await _wait(0.2)
	b3d = main._board3d

	# 3D board built, all pieces placeholders (no models in the default theme)
	ok(b3d.get_child_count() > 30, "3D board has its pieces (%d nodes)" % b3d.get_child_count())
	ok(b3d.tile(0, 0).get_meta(&"placeholder") == true, "tile is a generated placeholder")
	ok(not b3d.is_side_view() and b3d.camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "starts in the top-down view")
	var units := 0
	for r in 4:
		for c in 5:
			units += b3d.zone(r, c).pieces().size()
	ok(units >= 6, "demo units are 3D pieces (%d)" % units)
	ok(main.get_node_or_null("%PlayButton") == null and main.get_node_or_null("%Zones") == null, "the 2D board overlay is gone")

	# 2D panels sit at their fixed layout spot (camera independent)
	var lp: Control = main.get_node("%LeftPanel")
	var want: Rect2 = b3d.ui_rect(BL.LEFT_PANEL)
	ok(lp.position.distance_to(want.position) < 1.0 and lp.size.distance_to(want.size) < 1.0, "left panel at its layout rect")
	var top_tile: Rect2 = b3d.screen_rect(BL.tile_rect(2, 1), 0.13)
	var ui_tile: Rect2 = b3d.ui_rect(BL.tile_rect(2, 1))
	ok(top_tile.position.distance_to(ui_tile.position) < 2.0, "top-down camera matches the 2D layout mapping")

	# Draw x3 by clicking the 3D Draw button
	for i in 3:
		await _click_at(_action_at(2))
	await _settle()
	ok(game.hand.size() == 3, "3D Draw button clicked 3 times (hand %d)" % game.hand.size())
	ok(not b3d.action_enabled(1), "Skip is disabled when nothing is picked")

	# hand tray raises under the mouse
	var tray = main.get_node("%MyHandTray")
	var mid: Vector2 = _win(b3d.ui_rect(tray.rect).get_center())
	await _move(mid, mid)
	await _wait(0.5)
	ok(tray.offset < 0.01, "hand tray raised while hovered (offset %.2f)" % tray.offset)

	# drag the first hand card onto the spell zone
	var cards := _hand_cards()
	var first_id = cards[0].card.card_id
	await _drag(_at(cards[0]), _at(main.get_node("%SpellZone")))
	await _settle()
	ok(game.queue.size() == 1 and game.queue[0].card_id == first_id, "drag hand card -> spell zone (queue %d)" % game.queue.size())

	# hand card onto the 3D deck pile. Headless, Godot gives _can_drop_data the mouse
	# position (0, 0), so the drop target is checked at the pile's screen point directly.
	var input = main._board_input
	cards = _hand_cards()
	var second = cards[0].card
	var data := {"type": "card", "card": second, "from": "hand"}
	ok(input.can_drop_at(b3d.screen_point(b3d._piles[&"my_deck"].holder.global_position), data), "deck pile accepts a hand card")
	ok(not input.can_drop_at(b3d.screen_point(b3d.tile(2, 2).global_position), data), "a tile does not")
	input._drop_data(Vector2.ZERO, data)
	await _settle()
	ok(game.deck.back().card_id == second.card_id, "drop on deck pile = top of deck")
	ok(b3d.pile_count(&"my_deck") == str(game.deck.size()), "3D pile count shows the deck size")

	# mouse away: tray sinks
	var far := _win(Vector2(800, 430))
	await _move(far, far)
	await _wait(0.6)
	ok(tray.offset > 1.3, "hand tray sinks when the mouse leaves (offset %.2f)" % tray.offset)

	# hover a unit -> inspector; tooltip of a tile
	var piece = b3d.zone(0, 1).pieces()[0]
	await _move(_piece_at(piece.visible_body()), _piece_at(piece.visible_body()))
	ok(main.get_node("%InspectName").text == piece.data.name, "hovering a 3D unit fills the Inspector (%s)" % main.get_node("%InspectName").text)
	ok(b3d.hovered().get("type") == "object", "the unit is highlighted")
	ok(input._get_tooltip(b3d.screen_point(b3d.tile(3, 0).global_position)).contains(":"), "tile tooltip")

	# click the deck pile -> drawer; double-click the top entry -> hand
	await _click_at(_pile_at(&"my_deck"))
	await _wait(0.3)
	ok(main.get_node("%DeckDrawer").visible, "3D deck pile click opens its drawer")
	var entry: Control = main.get_node("%DeckList").get_child(0)
	var hand_before: int = game.hand.size()
	await _click(entry, true)
	await _settle()
	ok(game.hand.size() == hand_before + 1, "double-click deck entry takes the card")
	await _click_at(_pile_at(&"my_deck"))
	ok(not main.get_node("%DeckDrawer").visible, "second click closes the drawer")
	await _click_at(_pile_at(&"opp_exile"))
	ok(main.get_node("%EmptyDrawer").visible, "unused pile opens the empty drawer")
	await _wait(0.3)
	var row_h: float = b3d.ui_rect(BL.drawer_rect(&"opp_exile")).size.y
	ok(absf(main.get_node("%EmptyDrawer").size.y - row_h) < 1.0, "the empty drawer is as tall as its row (%.0f / %.0f)" % [main.get_node("%EmptyDrawer").size.y, row_h])
	await _click_at(_piece_at(b3d.tile(2, 2)))
	ok(not main.get_node("%EmptyDrawer").visible, "a click outside the drawer (on a tile) closes it")
	await _click_at(_pile_at(&"my_grave"))
	await _wait(0.3)
	ok(main.get_node("%GraveDrawer").visible, "grave drawer open")
	await _click(main.get_node("%RightPanel"))
	ok(not main.get_node("%GraveDrawer").visible, "a click on a 2D panel closes the drawer too")
	main._close_drawer()

	# (2026-12-03) the Inspector shows each glyph chip once
	var long_card: Dictionary = game.mk("Long chip", [{"id": "capsule", "p": {}},
			{"id": "string", "p": {"mode": "text", "text": "A very very long card name that would never fit in a narrow panel at all"}}],
			"", {"frame": "spell", "hp": [{"id": "value", "p": {"mode": "num", "num": 1}}]})
	main._inspector.show_card(long_card)
	ok(main.get_node("%InspectChips").get_child_count() == 2, "Inspector: one chip per glyph, no duplicates (%d)" % main.get_node("%InspectChips").get_child_count())

	# (2026-12-03) no panel is stretched by a long chip: spell zone, stack bar, Inspector
	var left_before: Vector2 = main.get_node("%SpellZone").size
	var right_before: Vector2 = main.get_node("%RightPanel").size
	game.hand.append(long_card)
	game.queue.push_back(game.hand.pop_back())
	game.enter_spell_zone(long_card)
	game.state()
	main._show_stack(long_card, "STACK_RESOLVING")
	await _settle()
	await process_frame
	var queued: Control = main.get_node("%SpellList").get_child(main.get_node("%SpellList").get_child_count() - 1)
	ok(not queued.get_node("%Chips").visible, "spell zone cards show no glyph chips")
	ok(main.get_node("%SpellZone").size.x <= left_before.x + 0.5, "spell zone not widened (%.0f -> %.0f)" % [left_before.x, main.get_node("%SpellZone").size.x])
	ok(main.get_node("%RightPanel").size.x <= right_before.x + 0.5, "Inspector not widened")
	game.queue_to_hand(long_card)
	game.hand.erase(long_card)
	game.state()
	main._show_stack({}, "STACK_IDLE")
	await _settle()

	# (2026-12-03) hovering a piece that was freed meanwhile is not an error
	var gone := Node3D.new()
	var gone_info := {"type": "object", "piece": gone}
	gone.free()
	b3d._refresh_overlay(gone_info)
	b3d.set_hover({})
	ok(true, "hover info with a freed piece is ignored")

	# targeting in the top-down view
	await _play_bolt()
	ok(main._request != null, "3D Play button: play asks for a target")
	ok(b3d.action_enabled(1), "Skip is enabled while picking")
	var marked := 0
	for r in 4:
		for c in 5:
			if b3d._tile_mode[r][c] != 0: marked += 1
	ok(marked > 0, "3D tiles are marked while picking (%d)" % marked)
	main.get_node("%LeftPanel").flip()
	main.get_node("%RightPanel").flip()
	await _wait(0.4)
	ok(main._request != null, "flipping panels does not interrupt the pick")
	var target := _legal_target()
	ok(target != null, "found something legal to click")
	await _click_at(_piece_at(target))
	await _settle()
	ok(main._request == null, "click on the 3D board answered the pick")
	ok(not b3d.action_enabled(1), "Skip disabled again")
	var unmarked := true
	for r in 4:
		for c in 5:
			if b3d._tile_mode[r][c] != 0: unmarked = false
	ok(unmarked, "3D tile marks cleared after the pick")
	ok(game.queue.is_empty(), "the card resolved")

	# ---- side view ----
	var panel_before: Rect2 = lp.get_rect()
	await _click(main.get_node("%ViewToggle"))
	ok(b3d.is_side_view() and b3d.camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "corner button -> side view")
	ok(main.get_node("%ViewToggle").text == "BTN_VIEW_TOP", "button now offers the top-down view")
	ok(lp.get_rect() == panel_before, "panels don't move with the camera")
	piece = b3d.zone(0, 1).pieces()[0]
	ok(piece.get_node("Figure").visible and not piece.get_node("Token").visible, "units stand as figures")
	ok(not b3d._trays.me.visible, "my 3D tray hidden (the 2D hand stays)")

	# tilt with the middle mouse button
	var pitch: float = b3d.side_pitch
	var p0 := _win(Vector2(800, 300))
	await _move(p0, p0)
	await _press(p0, true, false, MOUSE_BUTTON_MIDDLE)
	await _move(p0, p0 + Vector2(0, 80), MOUSE_BUTTON_MASK_MIDDLE)
	await _press(p0 + Vector2(0, 80), false, false, MOUSE_BUTTON_MIDDLE)
	ok(b3d.side_pitch > pitch + 5, "middle drag tilts the camera (%.0f -> %.0f)" % [pitch, b3d.side_pitch])
	b3d.side_pitch = pitch
	b3d._apply_camera()

	# clicks work in the side view: Draw, then a pick on a figure
	var hand_n: int = game.hand.size()
	await _click_at(_action_at(2))
	await _settle()
	ok(game.hand.size() == hand_n + 1, "Draw button works in the side view")
	await _play_bolt()
	ok(main._request != null, "Play works in the side view")
	target = _legal_target()
	await _click_at(_piece_at(target))
	await _settle()
	ok(main._request == null and game.queue.is_empty(), "pick by clicking in the side view")
	await _click_at(_pile_at(&"my_grave"))
	ok(main.get_node("%GraveDrawer").visible, "3D grave pile opens its drawer in the side view")
	main._close_drawer()

	# V switches back
	await _move(p0, p0)
	await _key(KEY_V)
	ok(not b3d.is_side_view(), "V key -> top-down view")
	ok(piece.get_node("Token").visible, "units are tokens again")

	# Other toggle
	await _click(main.get_node("%OtherToggle"))
	ok(main.get_node("%OtherPanel").visible and not tray.visible, "Other side shows, hand hidden")
	await _click(main.get_node("%OtherToggle"))
	ok(not main.get_node("%OtherPanel").visible and tray.visible, "Hand side back")

	# Run tests button (3D) runs and comes back enabled
	await _click_at(_action_at(4))
	for i in 200:
		await _wait(0.05)
		if b3d.action_enabled(4): break
	ok(main.get_node("%TestSummary").text != "" and b3d.action_enabled(4), "3D Run tests button: %s" % main.get_node("%TestSummary").text)

	var tabs: TabContainer = main.get_node("%OtherTabs")
	ok(tabs.get_current_tab_control().name == "TestsTab", "Run tests shows the Tests tab")

	# Premade tab (2026-12-03): one row per premade card; To hand adds a premade copy
	var premade_rows: Array = main.get_node("%PremadeList").get_children()
	ok(premade_rows.size() == game.samples().size(), "Premade tab lists every premade card")
	ok(tabs.get_tab_title(1) == "OTHER_TAB_PREMADE", "Premade tab title (a key, translated when drawn)")
	ok(not premade_rows[0].get_node("%DeleteButton").visible and not premade_rows[0].get_node("%ExportButton").visible,
			"premade rows have no Delete / Export")
	main._show_other(true)
	tabs.current_tab = 1
	await _wait(0.1)
	var premade_hand_n: int = game.hand.size()
	await _click(premade_rows[0].get_node("%ToHandButton"))
	await _settle()
	ok(game.hand.size() == premade_hand_n + 1 and game.hand.back().get("pool") == "premade", "Premade To hand adds a premade copy")
	main._show_other(false)

	# Choose: a menu in the middle of the board, picked with a real click
	for c in game.queue.duplicate():
		main._do("queue_to_hand", c)
	await _settle()
	var gm = root.get_node("Glyphs")
	var md := func(n: float): return [gm.make("magicdmg"), gm.make("topp"), gm.make("value", {"mode": "num", "num": n})]
	var choose_card = game.mk("Test choose", [gm.make("choose")] + md.call(1) + md.call(5), "", _spell_hp())
	main._do("add_to_hand", choose_card)
	await _settle()
	main._do("to_queue", choose_card)
	await _settle()
	var opp_hp: float = game.players.opp.hp
	await _click_at(_action_at(0))  # Play
	await _settle()
	ok(main._request != null and main._request.kind == "branch", "Choose asks which input to run")
	ok(main._menu.visible, "the Choose menu is open")
	var buttons: Array = main._menu._list.get_children().filter(func(b): return b is Button)
	ok(buttons.size() == 2, "two options")
	await _click_at(_piece_at(b3d.tile(1, 1)))  # a click on the board closes the menu, then reopens it
	ok(main._menu.visible, "the Choose menu comes back")
	buttons = main._menu._list.get_children().filter(func(b): return b is Button)
	await _click(buttons[1])
	await _settle()
	ok(main._request == null and game.players.opp.hp == opp_hp - 5, "picking option 2 runs it (5 damage)")

	# Designer palette: the Logic section with the new nodes
	var palette_ids: Array = []
	for e in main.get_node("%Palette").find_children("*", "", true, false):
		if "glyph_id" in e and e.glyph_id != "":
			palette_ids.append(e.glyph_id)
	ok(["if", "and", "all", "any", "choose", "capsule", "math1"].all(func(id): return id in palette_ids), "new nodes in the palette")
	ok(not "round" in palette_ids, "Round is gone (Math1)")

	# ---------- card frames (2026-12-03) ----------
	main._show_other(false)
	for c in game.queue.duplicate():
		main._do("queue_to_hand", c)
	await _settle()
	if not main.get_node("%SpellZone").is_visible_in_tree():
		main.get_node("%LeftPanel").flip()
		await _wait(0.4)
	var val := func(n: float): return gm.make("value", {"mode": "num", "num": n})
	var bolt = game.mk("Frame bolt", md.call(4), "", {"frame": "spell", "hp": [val.call(2)]})
	var snap = game.mk("Frame snap", [gm.make("magicdmg"), gm.make("manual"), gm.make("objtype", {"side": "any", "kind": "spell"}), val.call(3)], "", _spell_hp())
	for c in [bolt, snap]:
		main._do("add_to_hand", c)
		main._do("to_queue", c)
	await _settle()
	ok(game.queue.size() == 2 and bolt.max_hp == 2.0, "spells on the spell zone have HP (%s)" % str(bolt.get("max_hp")))
	opp_hp = game.players.opp.hp
	await _click_at(_action_at(0))  # Play
	for i in 60:
		await _wait(0.03)
		if main._request != null: break
	var bolt_key := "spell:%d" % bolt.card_id
	ok(main._request != null and main._request.allows(bolt_key), "a spell on the spell zone can be picked")
	var bolt_view = null
	for v in main.get_node("%SpellList").get_children():
		if v.has_method("show_card") and v.card.card_id == bolt.card_id:
			bolt_view = v
	ok(bolt_view != null and bolt_view.self_modulate != Color.WHITE, "it is marked in the spell list")
	if bolt_view:
		await _click(bolt_view)
	await _settle()
	ok(game.players.opp.hp == opp_hp and game.gy.any(func(c): return c.name == "Frame bolt") and game.queue.is_empty(),
			"clicking it countered it (opponent untouched)")

	# A unit card: goes on the spell zone without a pick (2026-12-04); Play asks for a free
	# zone of my front row, a click picks it and the wolf appears there
	var wolf = game.mk("Frame wolf", [], "", {"frame": "unit", "power": [val.call(2)], "hp": [val.call(3)],
		"types": ["Canis lupus"], "triggers": [], "activate": [], "passive": []})
	main._do("add_to_hand", wolf)
	main._do("to_queue", wolf)
	await _settle()
	ok(main._request == null and game.queue.size() == 1, "a unit card goes on the spell zone without asking")
	await _click_at(_action_at(0))  # Play
	for i in 60:
		await _wait(0.03)
		if main._request != null: break
	var zone_keys: Array = main._request.keys if main._request else []
	ok(not zone_keys.is_empty() and zone_keys.all(func(k): return k.begins_with("zone:2:")), "resolving, it asks for a zone of my front row %s" % str(zone_keys))
	var col := int(zone_keys[0].split(":")[2]) if zone_keys else 0
	await _click_at(_piece_at(b3d.tile(2, col)))
	await _settle()
	var wolf_piece = null
	for p in b3d.zone(2, col).pieces():
		if p.data.name == "Frame wolf":
			wolf_piece = p
	ok(wolf_piece != null and game.queue.is_empty(), "the click summoned the wolf on that zone")
	# Damage it, then hover it: the Inspector shows species and damage by source
	var zap = game.mk("Frame zap", [gm.make("magicdmg"), gm.make("manual"), val.call(1)], "", _spell_hp())
	main._do("add_to_hand", zap)
	main._do("to_queue", zap)
	await _settle()
	await _click_at(_action_at(0))
	for i in 60:
		await _wait(0.03)
		if main._request != null: break
	if wolf_piece:
		await _click_at(_piece_at(wolf_piece.visible_body()))
	await _settle()
	for p in b3d.zone(2, col).pieces():
		if p.data.name == "Frame wolf":
			await _move(_piece_at(p.visible_body()) + Vector2(3, 0), _piece_at(p.visible_body()))
	await _wait(0.1)
	var lines: Array = main.get_node("%InspectLines").get_children().map(func(l): return l.text)
	ok(main.get_node("%InspectType").text.contains("Canis lupus"), "Inspector: species (%s)" % main.get_node("%InspectType").text)
	ok(lines.any(func(t): return t.contains("Frame zap 1")), "Inspector: damage by source %s" % str(lines))

	# ---------- phase 2 (2026-12-04) ----------
	# The UI refuses summon-only cards while my front row is full; the simulator doesn't.
	for c in game.queue.duplicate():
		main._do("queue_to_hand", c)
	await _settle()
	var walls := []
	for c2 in 5:
		if game.board.zone(2, c2).first_unit() == null:
			walls.append(game.board.place(load("res://scripts/logic/board/unit.gd").new("Wall", 0, 9), 2, c2))
	game.state()
	await _settle()
	var pup = game.mk("UI pup", [], "", {"frame": "unit", "power": [val.call(1)], "hp": [val.call(1)],
		"types": [], "triggers": [], "activate": [], "passive": []})
	var pack = game.mk("UI pack", game.samples().filter(func(x): return x[0] == "Call the Pack")[0][1], "", _spell_hp())
	var mixed = game.mk("UI mixed", [gm.make("then")] + md.call(1) + [gm.make("summon"), gm.make("auto"),
		gm.make("objtype", {"side": "mine", "kind": "empty"}), gm.make("string", {"mode": "text", "text": "X"}), val.call(1), val.call(1)], "", _spell_hp())
	for c in [pup, pack, mixed]:
		main._do("add_to_hand", c)
	await _settle()
	main._on_hand_card_double_clicked(pup)
	main._drop_on_spell_zone(Vector2.ZERO, {"type": "card", "from": "hand", "card": pack})
	main._on_hand_card_double_clicked(mixed)
	await _settle()
	var queued_names: Array = game.queue.map(func(c): return c.name)
	ok(queued_names == ["UI mixed"], "full front row: the unit card and Call the Pack are refused, Fire then Summon is not %s" % str(queued_names))
	game.hand.append(game.mk("Sim pup", [], "", pup))
	await game.to_queue(game.hand.back())
	ok(game.queue.size() == 2, "the simulator itself still takes a unit card")
	for c in game.queue.duplicate():
		if c.name == "Sim pup":
			game.queue.erase(c)
		else:
			main._do("queue_to_hand", c)
	for w in walls:
		game.board.remove(w)
	game.state()
	await _settle()

	# The spell zone lists the oldest spell on top; a new one goes below
	var s1 = game.mk("Order one", md.call(0), "", _spell_hp())
	var s2 = game.mk("Order two", md.call(0), "", _spell_hp())
	for c in [s1, s2]:
		main._do("add_to_hand", c)
		main._do("to_queue", c)
	await _settle()
	var listed: Array = main.get_node("%SpellList").get_children().filter(func(v): return v.has_method("show_card")).map(func(v): return v.card.name)
	ok(listed == ["Order one", "Order two"], "oldest on top, the newest below %s" % str(listed))
	for c in game.queue.duplicate():
		main._do("queue_to_hand", c)
	await _settle()

	# Several of my triggers at once: the sorting zone
	var trig_def := func(n: float): return {"when": "summoned", "scope": "ally", "hp": [val.call(1)], "condition": [],
		"effect": [gm.make("gainlife"), gm.make("tme"), val.call(n)]}
	var free_front := []
	for c2 in 5:
		if game.board.zone(2, c2).first_unit() == null:
			free_front.append(c2)
	var herald_a = game.rules.build_unit({"name": "Herald A", "power": [val.call(1)], "hp": [val.call(3)], "triggers": [trig_def.call(1)]}, "me")
	var herald_b = game.rules.build_unit({"name": "Herald B", "power": [val.call(1)], "hp": [val.call(3)], "triggers": [trig_def.call(2)]}, "me")
	game.board.place(herald_a, 2, free_front[0])
	game.board.place(herald_b, 2, free_front[1])
	var ui_caller = game.mk("UI ui_caller", [gm.make("summon"), gm.make("auto"), gm.make("objtype", {"side": "mine", "kind": "empty"}),
		gm.make("string", {"mode": "text", "text": "Newcomer"}), val.call(1), val.call(1)], "", _spell_hp())
	main._do("add_to_hand", ui_caller)
	main._do("to_queue", ui_caller)
	await _settle()
	main.get_node("%LeftPanel").show_face(true, false)  # on the Log side: sorting flips it back
	await _click_at(_action_at(0))  # Play
	for i in 80:
		await _wait(0.03)
		if main._request != null: break
	ok(main._request != null and main._request.kind == "sort", "two triggers at once: the player sorts them")
	await _wait(0.4)  # the left panel flips back to the Spells side
	ok(main.get_node("%SortZone").is_visible_in_tree(), "the sorting zone shows (Spells side)")
	var sorted_views: Array = main.get_node("%SortList").get_children().filter(func(v): return v.has_method("show_card"))
	ok(sorted_views.size() == 2, "two entries to sort")
	var sort_first: int = sorted_views[0].card.card_id if sorted_views.size() == 2 else -1
	var sort_second: int = sorted_views[1].card.card_id if sorted_views.size() == 2 else -1
	ok(not main._can_drop_trash(Vector2.ZERO, {"type": "card", "from": "sort", "card": sorted_views[0].card}), "a trigger can't go in the trash")
	ok(main._can_drop_sort(Vector2.ZERO, {"type": "card", "from": "sort", "card": sorted_views[0].card}, null), "it can be dragged within the sorting zone")
	main.sort_move(sort_second, 0)  # the second one to the top
	await process_frame
	sorted_views = main.get_node("%SortList").get_children().filter(func(v): return v.has_method("show_card"))
	ok(sorted_views.size() == 2 and sorted_views[0].card.card_id == sort_second, "moved to the top")
	await _click(main.get_node("%SortPlaceButton"))
	await _settle()
	ok(main._request == null and not main.get_node("%SortZone").visible, "placed: the sorting zone closes")
	var log_text: String = main.get_node("%Log").get_parsed_text()
	var res_a := log_text.rfind(TranslationServer.translate("LOG_RESOLVING").format({"card": "Herald A's trigger"}))
	var res_b := log_text.rfind(TranslationServer.translate("LOG_RESOLVING").format({"card": "Herald B's trigger"}))
	ok(game.queue.is_empty() and res_a >= 0 and res_b > res_a, "both resolved, in the sorted order: A (below) first, then B (%d, %d)" % [res_a, res_b])
	for u in [herald_a, herald_b]:
		game.board.remove(u)
	for u in game.board.units().filter(func(x): return x.name == "Newcomer"):
		game.board.remove(u)
	game.state()
	await _settle()
	ok(main.get_node("%TurnSelect").item_count == 2, "turn player setting")

	# ---------- phase 3 (2026-12-04): activated abilities ----------
	# Click my unit: a menu beside it lists its activated abilities, greyed when the condition is 0.
	var acts := [{"name": "Poke", "hp": [val.call(2)], "condition": [], "effect": [gm.make("magicdmg"), gm.make("topp"), val.call(1)]},
		{"name": "Never", "hp": [val.call(1)], "condition": [val.call(0)], "effect": [gm.make("magicdmg"), gm.make("topp"), val.call(1)]}]
	var adept = game.rules.build_unit({"name": "Adept", "power": [val.call(1)], "hp": [val.call(3)], "activate": acts}, "me")
	game.board.place(adept, 3, 4)
	game.state()
	await _settle()
	var adept_piece = null
	for p in b3d.zone(3, 4).pieces():
		if p.data.name == "Adept":
			adept_piece = p
	ok(adept_piece != null, "the Adept is on the board")
	if adept_piece:
		await _click_at(_piece_at(adept_piece.visible_body()))
		await _wait(0.05)
		var abuttons: Array = main._menu._list.get_children().filter(func(b): return b is Button)
		ok(main._menu.visible and abuttons.size() == 2, "clicking my unit opens its ability menu (%d entries)" % abuttons.size())
		if abuttons.size() == 2:
			ok(abuttons[0].text == "Poke" and not abuttons[0].disabled, "Poke is usable (%s)" % abuttons[0].text)
			ok(abuttons[1].disabled, "Never is greyed out (%s)" % abuttons[1].text)
			ok(abuttons[0].tooltip_text != "", "entries have the ability text as tooltip")
			await _click(abuttons[0])
			await _settle()
			var names: Array = game.queue.map(func(c): return c.name)
			ok(not main._menu.visible and names == ["Adept: Poke"], "Poke went straight onto the spell zone %s" % str(names))
			var listed_acts: Array = main.get_node("%SpellList").get_children().filter(func(x): return x.has_method("show_card")).map(func(x): return x.card.name)
			ok(listed_acts == ["Adept: Poke"], "the spell list shows it %s" % str(listed_acts))
	# An opponent's unit opens no menu (the bot doesn't activate)
	for p in b3d.zone(0, 3).pieces():
		if p.data.name == "Hex Sentry":
			await _click_at(_piece_at(p.visible_body()))
	await _wait(0.05)
	ok(not main._menu.visible, "an opponent's unit opens no ability menu")
	game.queue.clear()
	game.bindings.clear()
	game.board.remove(adept)
	game.state()
	await _settle()

	# Stutter fix (2026-12-04): many refreshes in one frame = one redraw; drawer lists are
	# only built while their drawer is open.
	var before_redraws: int = main._redraws
	for i in 5:
		main._refresh()
	ok(main._redraw_queued, "refresh only asks for a redraw")
	await process_frame
	ok(not main._redraw_queued and main._redraws - before_redraws <= 1, "5 refreshes in a frame -> at most 1 redraw (%d)" % (main._redraws - before_redraws))
	main._close_drawer()
	main._do("draw_top")
	await _settle()
	ok(main._deck_sig == "", "deck drawer closed: its list is not rebuilt")
	main._toggle_drawer(&"my_deck")
	await process_frame
	var entries_n: int = main.get_node("%DeckList").get_children().size()
	ok(entries_n == max(game.deck.size(), 1), "opening the deck drawer builds its list (%d for %d cards)" % [entries_n, game.deck.size()])
	main._close_drawer()

	# Designer: frame dropdown, unit sections, species search
	var d = main._designer
	var frame_select = main.get_node("%FrameSelect")
	ok(not frame_select.disabled and frame_select.item_count == 2, "frame dropdown: Spell and Unit")
	frame_select.select(1)
	frame_select.item_selected.emit(1)
	await process_frame
	ok(d.frame() == "unit" and d._editors.size() == 2, "Unit frame: Power and HP graphs")
	ok(not main.get_node("%AddHandButton").disabled, "a new unit card (1/1) is legal")
	d._species_edit.text = "wofl"
	d._species_edit.text_changed.emit("wofl")
	ok(d.species_suggestions().any(func(t): return t.begins_with("Canis lupus")), "species search finds the wolf for 'wofl' %s" % str(d.species_suggestions()))
	d.add_type("Canis lupus")
	await process_frame
	await process_frame
	ok(d.card().types == ["Canis lupus"], "species added as a chip")
	d.add_ability("triggers")
	await process_frame
	ok(d._editors.size() == 5, "a trigger adds HP, condition and effect graphs")
	ok(main.get_node("%AddHandButton").disabled, "a trigger without an effect is illegal")
	d.add_node("magicdmg")  # the active graph: the trigger's effect
	d.add_node("topp")
	d.add_node("value")
	ok(not main.get_node("%AddHandButton").disabled and d.card().triggers[0].effect.size() == 3, "palette nodes go to the active graph")
	# Phase 4 (2026-12-04): a passive's effect is checked in "passive" mode
	d.add_ability("passive")
	await process_frame
	ok(d._editors.back().mode == "passive", "the passive's effect graph is in passive mode")
	d.add_node("magicdmg")
	d.add_node("topp")
	d.add_node("value")
	ok(main.get_node("%AddHandButton").disabled, "Magic damage in a passive: illegal")
	d.clear()
	frame_select.select(1)
	frame_select.item_selected.emit(1)
	await process_frame
	d.add_ability("passive")
	await process_frame
	d.add_node("statmod")
	d.add_node("allunits")
	d.add_node("value")
	ok(not main.get_node("%AddHandButton").disabled and d.card().passive[0].effect.size() == 3, "Stat mod → All units → Value in a passive: legal")
	var pal_names: Array = []
	for n in main.get_node("%Palette").find_children("*", "Label", true, false):
		pal_names.append(n.text)
	ok(pal_names.has(tr("GLYPH_STATMOD")) and pal_names.has(tr("GLYPH_ALLUNITS")), "the palette has Stat mod and All units")
	# The Inspector shows a unit's passive bonus
	var pl = game.rules.build_unit({"frame": "unit", "name": "Leader UI", "power": [val.call(1)], "hp": [val.call(4)],
		"types": [], "triggers": [], "activate": [], "glyphs": [], "passive": [{"condition": [],
		"effect": [gm.make("statmod"), gm.make("allunits"), val.call(1)]}]}, "me")
	game.board.place(pl, 3, 4)
	game.rules.checkpoint()
	var buffed = null
	for o in game.board.all_objects():
		if o.has_method("set_bonus") and o.side() == "me" and o != pl and o.bonus.power == 1.0:
			buffed = o
	ok(buffed != null, "a unit of mine got +1 Power")
	if buffed:
		main._inspector.show_object(buffed.snapshot())
		var plines: Array = main.get_node("%InspectLines").get_children().map(func(l): return l.text)
		ok(plines.any(func(t): return t.contains("+1")), "Inspector: passive bonus line %s" % str(plines))
	game.board.remove(pl)
	game.rules.checkpoint()
	frame_select.select(0)
	frame_select.item_selected.emit(0)
	d.clear()
	await process_frame
	ok(d.frame() == "spell" and d._editors.size() == 2, "back to Spell: HP and Effect graphs")

	# theme fallback: bad path -> placeholder; real scene -> model
	var BT = load("res://scripts/board3d/board_theme.gd")
	var BP = load("res://scripts/board3d/board_pieces.gd")
	var th = BT.new()
	th.zone_tile = "res://does/not/exist.glb"
	var p3 = BP.make(th, &"zone_tile", Vector3(1, 1, 1), Color.RED)
	ok(p3.get_meta(&"placeholder") == true, "missing model -> placeholder")
	p3.free()
	th.zone_tile = "res://icon.svg"
	p3 = BP.make(th, &"zone_tile", Vector3(1, 1, 1), Color.RED)
	ok(p3.get_meta(&"placeholder") == true, "non-scene file -> placeholder")
	p3.free()
	var model := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	model.add_child(mesh)
	mesh.owner = model
	var packed := PackedScene.new()
	packed.pack(model)
	model.free()
	ResourceSaver.save(packed, "user://check_layout_model.tscn")
	th.zone_tile = "user://check_layout_model.tscn"
	p3 = BP.make(th, &"zone_tile", Vector3(1, 1, 1), Color.RED)
	ok(p3.get_meta(&"placeholder") == false, "a real 3D scene is used as the model")
	p3.free()
	packed = null  # let go of the test scene before quitting (else Godot reports a leak)

	print("UI checks: %d failed" % fails)
	main.queue_free()
	await process_frame
	quit(0 if fails == 0 else 1)
