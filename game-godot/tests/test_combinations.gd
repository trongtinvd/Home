extends TestSuite
## Which node combinations the card checker accepts.  (JS: tests/combinations.js)


func register() -> void:
	# --- illegal combinations (must be rejected) ---
	var illegal := [
		["empty card", []],
		["Magic damage without a value", card([g("magicdmg"), opp()])],
		["Summon missing HP", card([g("summon"), auto("mine", "empty"), g("string"), v(1)])],
		["Summon with no inputs", [g("summon")]],
		["Math with one input", card([g("magicdmg"), opp(), g("math2"), v(1)])],
		["String on its own", [g("string")]],
		["Two abilities on one card (one top node since 2026-12-03)", card([md(1, [g("auto")]), sum("X", 1, 1, pick())])],
		["Object type on its own", ty("enemy", "creature")],
		["Target on its own", [g("manual")]],
		["Copy target on its own", card([md(1), g("copyt")])],
		["Object type under an ability, not a target", card([g("magicdmg"), ty("enemy", "creature"), v(2)])],
		["Object type in a value slot", card([g("magicdmg"), opp(), ty("enemy", "creature"), v(2)])],
		["Target in front of the ability (old style)", card([g("manual"), md(2, [])])],
		["Value before the target", card([g("magicdmg"), v(2), opp()])],
		["Value \"stat of\" with a value instead of a target", card([g("magicdmg"), opp(), g("value", {"mode": "stat"}), v(2)])],
		["Extra value after a complete Magic damage", card([md(2), v(9)])],
	]
	for entry in illegal:
		var gl: Array = entry[1]
		test("Illegal: " + entry[0], func(): ok(not legal(gl), "should be illegal"))

	test("Illegal cards cannot be added to hand or deck", func():
		var bad := card([g("magicdmg"), opp()])
		var designer: CardDesigner = runner.context.get("designer")
		if designer:  # in the game (and the headless runner): the designer's buttons are off
			var keep := designer.design
			designer.design = bad
			designer.render()
			ok(designer._add_hand.disabled and designer._add_deck.disabled, "buttons disabled")
			designer.design = keep
			designer.render()
		# and the actions refuse the card anyway
		ok(not Game.add_to_hand(Game.mk("Bad", bad)), "add_to_hand refuses")
		ok(not Game.add_to_deck(Game.mk("Bad", bad)), "add_to_deck refuses")
		eq(Game.hand.size(), 0, "hand unchanged")
		eq(Game.deck.size(), 0, "deck unchanged"))

	# --- legal combinations (must be accepted) ---
	var legal_cards := [
		["Magic damage + Opponent + value", md(3)],
		["Magic damage + Target + type + value", md(2, pick("enemy", "creature"))],
		["Magic damage with Me / Copy target", card([g("and"), md(1, [g("tme")]), md(1, [g("copyt")])])],
		["Summon with String / Value / Math inputs", [g("summon"), g("auto"), g("string"), g("math2"), v(1), v(2), v(3)]],
		["Value used as a name", card([g("summon"), auto("mine", "empty"), v(5), v(1), v(1)])],
		["Two abilities bundled with And", card([g("and"), md(1, [g("auto")]), sum("X", 1, 1, pick())])],
		["Value on its own (warned)", [v(3)]],
		["Math on its own (warned)", [g("math2"), v(1), v(2)]],
		["Value: stat of a target", card([g("magicdmg"), opp(), g("value", {"mode": "stat", "stat": "hp"}), g("tme")])],
		["Value: stat of with no target", card([g("magicdmg"), opp(), g("value", {"mode": "stat", "stat": "hp"})])],
	]
	for entry in legal_cards:
		var gl: Array = entry[1]
		test("Legal: " + entry[0], func(): eq(errors_text(gl), "", "should be legal"))

	test("A value on top is legal but warned about", func():
		ok(any_contains(CardCheck.analyze([v(3)])[0].warn, text("CHECK_VALUE_ON_TOP")), "warning")
		eq(CardCheck.analyze(md(1))[0].warn.size(), 0, "an ability on top: no warning"))

	test("Old value sources are reported as illegal", func():
		var errs := CardCheck.errors(card([g("magicdmg"), opp(), g("value", {"mode": "target", "stat": "hp"})]))
		ok(any_contains(errs, text("CHECK_REMOVED_SOURCE")), "old \"target\" source"))
