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
	main._close_drawer()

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

	# A unit card: pick a free zone of my front row with a click, then Play summons there
	var wolf = game.mk("Frame wolf", [], "", {"frame": "unit", "power": [val.call(2)], "hp": [val.call(3)],
		"types": ["Canis lupus"], "triggers": [], "activate": [], "passive": []})
	main._do("add_to_hand", wolf)
	main._do("to_queue", wolf)
	for i in 60:
		await _wait(0.03)
		if main._request != null: break
	var zone_keys: Array = main._request.keys if main._request else []
	ok(not zone_keys.is_empty() and zone_keys.all(func(k): return k.begins_with("zone:2:")), "a unit card asks for a zone of my front row %s" % str(zone_keys))
	var col := int(zone_keys[0].split(":")[2]) if zone_keys else 0
	await _click_at(_piece_at(b3d.tile(2, col)))
	await _settle()
	ok(game.queue.size() == 1 and wolf.get("target_zone") == [2, col], "the click picked the zone; the card is on the spell zone")
	await _click_at(_action_at(0))  # Play
	await _settle()
	var wolf_piece = null
	for p in b3d.zone(2, col).pieces():
		if p.data.name == "Frame wolf":
			wolf_piece = p
	ok(wolf_piece != null, "Play summoned the wolf on that zone")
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
