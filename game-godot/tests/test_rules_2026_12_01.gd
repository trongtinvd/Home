extends TestSuite
## The rule set of 2026-12-01: rounding, nameless and dying summons, targets as inputs,
## Copy target.  (JS: tests/rules-2026-12-01.js)


## Summon a "Bullhead" with Power = max(greatest enemy power, greatest enemy max HP)
## and HP = min(lowest enemy power, lowest enemy max HP).
func bullhead() -> Array:
	var gs := func(agg: String, stat: String): return g("groupstat", {"group": "enemy", "agg": agg, "stat": stat})
	return card([g("summon"), auto("mine", "empty"), g("string", {"text": "Bullhead"}),
		g("math2", {"op": "max"}), gs.call("max", "power"), gs.call("max", "maxhp"),
		g("math2", {"op": "min"}), gs.call("min", "power"), gs.call("min", "maxhp")])


func register() -> void:
	test("Summon: Bullhead enters as 12/0 and dies at once", func():
		var before := units_on("mine").size()
		await play(bullhead())
		ok(logged_text(text("LOG_SUMMON_APPEARS", {"name": "Bullhead", "power": "12", "hp": "0"})), "enters as 12/0")
		ok(logged_text(text("LOG_DIES", {"name": "Bullhead"})), "then dies")
		eq(units_on("mine").size(), before, "not left on the board"))

	test("Summon with negative HP enters and dies", func():
		await play(sum("Ghost", 1, -3))
		ok(logged("LOG_SUMMON_APPEARS"), "Ghost entered")
		ok(not units_on("mine").any(func(u): return u.name == "Ghost"), "Ghost gone"))

	test("Magic damage rounds down", func():
		await play(md(4.9))
		eq(hp("opp"), 96, "4.9 → 4")
		await play(md(0.9))
		eq(hp("opp"), 96, "0.9 → 0, no damage"))

	test("Summon: empty name is allowed", func():
		await play(sum("", 2, 2))
		ok(units_on("mine").any(func(u): return u.name == "" and u.power == 2), "nameless 2/2 creature"))

	test("Summon: Power and HP round down", func():
		await play(sum("R", 2.9, 3.9))
		ok(units_on("mine").any(func(u): return u.name == "R" and u.power == 2 and u.hp == 3), "2.9/3.9 → 2/3"))

	test("Round up in front of Summon inputs", func():
		await play(card([g("summon"), auto("mine", "empty"), g("string", {"text": "U"}), g("math1", {"op": "up"}), v(2.1), g("math1", {"op": "up"}), v(3.2)]))
		ok(units_on("mine").any(func(u): return u.name == "U" and u.power == 3 and u.hp == 4), "2.1/3.2 → 3/4"))

	test("Round down / to nearest", func():
		await play(card([g("magicdmg"), opp(), g("math1", {"op": "down"}), v(4.9)]))
		eq(hp("opp"), 96, "4.9 down = 4")
		await play(card([g("magicdmg"), opp(), g("math1", {"op": "near"}), v(2.5)]))
		eq(hp("opp"), 93, "2.5 nearest = 3"))

	test("Math1 inside Math is legal; Math1 with no input is illegal", func():
		eq(errors_text(card([g("magicdmg"), opp(), g("math2"), g("math1", {"op": "up"}), v(1.5), v(2)])), "", "nested Math1")
		ok(not legal(card([g("magicdmg"), opp(), g("math1")])), "Math1 needs a value"))

	test("Magic damage: no shield, player HP can go below 0", func():
		Game.players.opp.shield = 5
		Game.players.opp.hp = 3
		await play(md(10))
		eq(hp("opp"), -7, "3 - 10 = -7, shield ignored"))

	test("Target with no Object type can pick anything, empty zone fizzles", func():
		var b := board_sig()
		var left: int = await play(md(5, pick()), [zone_key(3, 0)])
		eq(left, 0, "empty zone accepted as a target")
		eq(board_sig(), b, "nothing changes")
		ok(logged("LOG_MD_EMPTY_ZONE"), "log says it fizzled"))

	test("Target with no Object type accepts my own player", func():
		await play(md(4, pick()), ["player:me"])
		eq(hp("me"), 96, "I take 4"))

	test("Me and Opponent targets", func():
		await play(md(4, [g("tme")]))
		eq(hp("me"), 96, "Me takes 4")
		await play(md(3, [g("topp")]))
		eq(hp("opp"), 97, "Opponent takes 3"))

	test("Auto target with no Object type can land anywhere", func():
		var seen := {}
		for k in 300:
			if seen.size() >= 2:
				break
			var t: Variant = await Game.rules.choose_target("x", {"side": "any", "kind": "any"}, true)
			seen[Game.rules.targets.side_of(t)] = true
		ok(seen.has("me"), "can hit my side")
		ok(seen.has("opp"), "can hit the enemy side"))

	test("String can never be a number input", func():
		ok(any_contains(CardCheck.errors(card([g("magicdmg"), opp(), g("string", {"text": "5"})])), text("CHECK_STRING_NOT_NUMBER")),
				"String \"5\" as damage is illegal")
		ok(not legal([g("summon"), g("auto"), g("string"), g("string", {"text": "3"}), v(1)]), "String as Power is illegal"))

	test("All premade cards are legal (checked as premade)", func():
		for c in CardPools.premade():
			eq(" | ".join(CardFrames.errors(c, "premade")), "", c.name))

	# --- targets as inputs, Copy target ---
	test("Executioner: one pick, damage = that creature's HP (Copy target)", func():
		var left: int = await play(sample("Executioner"), [zone_key(1, 0)])
		eq(left, 0, "only one pick asked")
		ok(unit_at(1, 0) == null, "Goblin (6 HP) dies"))

	test("Value: stat of a second Target can read a different creature", func():
		await play(card([g("magicdmg"), pick(), g("value", {"mode": "stat", "stat": "hp"}), pick()]), ["player:opp", zone_key(1, 2)])
		eq(hp("opp"), 88, "opponent takes the Dummy's 12 HP"))

	test("Value: stat of with no target gives 0", func():
		await play(card([g("magicdmg"), opp(), g("value", {"mode": "stat", "stat": "hp"})]))
		eq(hp("opp"), 100, "0 damage"))

	test("Copy target with nothing picked before it gives no target (fails)", func():
		var gl := md(5, [g("copyt")])
		ok(CardCheck.analyze(gl)[1].warn.size() > 0, "designer warns")
		var b := board_sig()
		await play(gl)
		eq(board_sig(), b, "nothing changes"))

	test("Copy target reuses the target of an earlier ability on the card", func():
		await play(card([g("and"), md(2, pick()), md(3, [g("copyt")])]), [zone_key(1, 2)])
		eq(unit_at(1, 2).hp, 7, "Dummy takes 2 + 3"))

	test("Copy target copies Me / Opponent too", func():
		await play(card([g("and"), md(1, [g("tme")]), md(2, [g("copyt")])]))
		eq(hp("me"), 97, "both hit me"))

	test("Copy target does not carry over to the next card", func():
		await play(md(1, [g("tme")]))
		var b := board_sig()
		await play(md(5, [g("copyt")]))
		eq(board_sig(), b, "second card copies nothing"))

	test("Doppelganger copies a picked creature into an empty zone", func():
		var left: int = await play(sample("Doppelganger"), [zone_key(2, 0), unit_key(0, 4)])
		eq(left, 0, "two picks")
		var u := unit_at(2, 0)
		ok(u != null and u.name == "Wraith" and u.power == 5 and u.hp == 7, "a 5/7 Wraith copy"))

	test("Summon (basic) only takes a free zone of my front row (2026-12-04)", func():
		var b := board_sig()
		var left: int = await play(sum("X", 1, 1, pick()), [zone_key(3, 0), zone_key(1, 1), zone_key(2, 1)])
		eq(left, 0, "back row and enemy row refused, then a front zone")
		eq(Game.test_log_keys.count("LOG_NOT_VALID_TARGET"), 2, "two refusals")
		ok(unit_at(3, 0) == null and unit_at(1, 1) == null and unit_at(2, 1) != null, "summoned on my front row")
		Game.board.remove(unit_at(2, 1))
		eq(board_sig(), b, "nothing else changed")
		await play(sum("Y", 1, 1, [g("copyt")]))
		eq(board_sig(), b, "no target: nothing"))

	test("Summon fails on an occupied zone", func():
		var b := board_sig()
		await play(sum("X", 1, 1, pick()), [zone_key(2, 3)])
		eq(board_sig(), b, "Squire zone: nothing changes"))

	# English fragments of CHECK_SUMMON_PLAYER_ZONE / CHECK_SUMMON_TYPE_NEVER_EMPTY, like the web test.
	test("Designer warns when Summon's Zone can never be empty", func():
		ok(any_contains(CardCheck.analyze(sum("X", 1, 1, [g("topp")]))[0].warn, "player"), "Opponent as zone")
		ok(any_contains(CardCheck.analyze(sum("X", 1, 1, auto("enemy", "creature")))[0].warn, "never an empty zone"),
				"creature type as zone"))
