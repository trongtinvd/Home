extends TestSuite
## Abilities that fail (fizzle) and must leave the board alone.  (JS: tests/fizzles.js)
##
## Godot difference: a Target's pick is a key. "The Goblin's cell" (JS {cell:[1,0]}) is
## either its zone (zone_key) or the Goblin itself (unit_key); a creature-only target
## needs the unit, an "any" target accepts both.


func register() -> void:
	test("Summon fails when its Zone type is a creature", func():
		var b := board_sig()
		await play(sum("Golem", 1, 1, auto("enemy", "creature")))
		eq(board_sig(), b, "board must not change")
		ok(logged("LOG_NO_VALID_TARGET"), "log should say it fizzled: a creature is never a free zone"))

	test("Summon fails when its Zone is a player", func():
		var b := board_sig()
		await play(sum("X", 1, 1, pick("any", "player")), ["player:opp"])
		eq(board_sig(), b, "board must not change")
		await play(sum("X", 1, 1, [g("tme")]))
		eq(board_sig(), b, "Me as Zone: board must not change"))

	test("Summon fails when the chosen side has no empty zone", func():
		for r in range(2, 4):
			for c in Game.COLS:
				if not Game.board.zone(r, c).has_unit():
					Game.board.place(Unit.new("Filler", 0, 1), r, c)
		var b := board_sig()
		await play(sum())
		eq(board_sig(), b, "board must not change"))

	test("Summon fails when the Target prompt is skipped", func():
		var b := board_sig()
		await play(sum("X", 1, 1, pick()), [SKIP])
		eq(board_sig(), b, "board must not change"))

	test("Summon with no Zone input is legal but fails", func():
		var gl := [g("summon"), g("string", {"text": "X"}), v(1), v(1)]
		eq(errors_text(gl), "", "legal")
		ok(CardCheck.analyze(gl)[0].warn.size() > 0, "warns")
		var b := board_sig()
		await play(gl)
		eq(board_sig(), b, "board must not change"))

	test("Magic damage fails when Auto target finds no valid target", func():
		clear_rows(0, 1)
		var b := board_sig()
		await play(md(5, auto("enemy", "creature")))
		eq(board_sig(), b, "nothing may take damage")
		ok(logged("LOG_NO_VALID_TARGET"), "log should say no valid target"))

	test("Magic damage fails when Target prompt is skipped", func():
		var b := board_sig()
		await play(md(5, pick()), [SKIP])
		eq(board_sig(), b, "nothing may take damage"))

	test("Magic damage with no Target input is legal but fails", func():
		var gl := [g("magicdmg"), v(5)]
		eq(errors_text(gl), "", "legal")
		var b := board_sig()
		await play(gl)
		eq(board_sig(), b, "nothing may take damage"))

	test("Target rejects an invalid pick and asks again", func():
		var left: int = await play(md(7, pick("enemy", "player")), [unit_key(1, 0), "player:me", "player:opp"])
		eq(hp("opp"), 93, "opponent takes 7")
		eq(hp("me"), 100, "you are untouched")
		eq(unit_at(1, 0).hp, 6, "Goblin untouched")
		eq(left, 0, "all 3 picks were asked for"))

	test("Auto target only hits the allowed type (my creature)", func():
		await play(md(3, auto("mine", "creature")))
		eq(unit_at(2, 3).hp, 3, "Squire takes 3")
		eq(hp("opp"), 100, "opponent untouched"))

	test("A fizzled card still goes to the graveyard", func():
		await play(sum("X", 1, 1, auto("enemy", "player")))
		eq(Game.gy.size(), 1, "1 card in graveyard"))

	test("Summon on an enemy empty zone fails: only my own front row (2026-12-04)", func():
		var b := board_sig()
		await play(sum("Spy", 1, 1, auto("enemy", "empty")))
		eq(board_sig(), b, "no Spy anywhere")
		ok(logged("LOG_NO_VALID_TARGET"), "no zone fits"))

	test("Negative damage deals nothing", func():
		var b := board_sig()
		await play(md(-4))
		eq(board_sig(), b, "nothing changes"))

	test("Division by zero gives 0", func():
		await play(card([g("magicdmg"), opp(), g("math2", {"op": "div"}), v(10), v(0)]))
		eq(hp("opp"), 100, "0 damage"))

	test("Math nests correctly: (2×3)+log2(8) = 9", func():
		await play(card([g("magicdmg"), opp(), g("math2", {"op": "add"}), g("math2", {"op": "mul"}), v(2), v(3),
				g("math2", {"op": "log"}), v(8), v(2)]))
		eq(hp("opp"), 91, "9 damage"))

	test("An illegal card that reaches play fizzles instead of resolving", func():
		var b := board_sig()
		await play(card([g("magicdmg"), opp()]))
		eq(board_sig(), b, "nothing changes")
		eq(Game.gy.size(), 1, "goes to graveyard"))
