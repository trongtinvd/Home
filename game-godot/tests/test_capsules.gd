extends TestSuite
## Capsules (2026-12-03): run another card by name like a function. The runner gives every
## test an empty scratch saved-cards file, so the player pool starts empty.


func s(text_: String) -> Dictionary:
	return g("string", {"text": text_})


## Capsule(name) as a list of nodes.
func cap(card_name: String) -> Array:
	return [g("capsule"), s(card_name)]


func save(card_name: String, glyphs: Array) -> bool:
	return ok(SavedCards.save(card_name, glyphs), "saved " + card_name)


func register() -> void:
	test("Capsule of a premade card runs it (with its target pick)", func():
		var left: int = await play(cap("Fire Bolt"), ["player:opp"])
		eq(left, 0, "Fire Bolt asked for its target")
		eq(hp("opp"), 96, "4 damage")
		ok(logged("LOG_CAPSULE_RUN"), "the call is logged"))

	test("Double Fire Bolt (premade): two capsules, two picks", func():
		var left: int = await play(sample("Double Fire Bolt"), ["player:opp", unit_key(1, 2)])
		eq(left, 0, "two picks")
		eq(hp("opp"), 96, "first bolt")
		eq(unit_at(1, 2).hp, 8, "second bolt on the Dummy"))

	test("A value-only card capsuled into a number input", func():
		save("Five", [v(5)])
		eq(errors_text(card([g("magicdmg"), opp(), cap("Five")])), "", "legal")
		await play(card([g("magicdmg"), opp(), cap("Five")]))
		eq(hp("opp"), 95, "5 damage"))

	test("Late binding: editing a card changes every card that capsules it", func():
		save("Bolt", md(2))
		await play(cap("Bolt"))
		eq(hp("opp"), 98, "2 damage")
		save("Bolt", md(3))
		await play(cap("Bolt"))
		eq(hp("opp"), 95, "now 3 damage"))

	test("Capsules nest", func():
		save("A", md(1))
		save("B", card([g("and"), cap("A"), cap("A")]))
		save("C", card([g("and"), cap("B"), cap("B")]))
		await play(cap("C"))
		eq(hp("opp"), 96, "4 × 1 damage"))

	test("Capsule gives back the called card's number", func():
		save("Pick", card([g("if"), v(1), v(7), v(2)]))
		await play(card([g("magicdmg"), opp(), cap("Pick")]))
		eq(hp("opp"), 93, "7 damage"))

	test("A capsule target that doesn't exist: illegal, and 0 at run time", func():
		ok(any_contains(CardCheck.errors(cap("Nope")), text("CHECK_CAPSULE_NOT_FOUND", {"card": "Nope"})), "checker")
		save("Gone", md(1))
		var gl := card([g("magicdmg"), opp(), cap("Gone")])
		SavedCards.store([])  # deleted after the card was built
		ok(not legal(gl), "now illegal")
		Game.queue = [Game.mk("X", gl)]
		await Game.rules.run_glyphs(gl, "X")
		ok(logged("LOG_CAPSULE_NOT_FOUND"), "run time: not found")
		eq(hp("opp"), 100, "0 damage"))

	test("A name from the board is warned about and looked up at run time", func():
		save("Opponent", md(3))  # a saved card named like the opponent player
		var gl := card([g("capsule"), g("string", {"mode": "name"}), opp()])
		eq(errors_text(gl), "", "legal")
		ok(any_contains(CardCheck.analyze(gl)[0].warn, text("CHECK_CAPSULE_FROM_BOARD")), "warned")
		await play(gl)
		eq(hp("opp"), 97, "it ran the card named after the target"))

	test("Loops are refused on save, direct or through other cards", func():
		eq(SavedCards.check_save("Self", cap("Self")), "SAVE_ERR_LOOP", "direct")
		ok(not SavedCards.save("Self", cap("Self")), "not saved")
		save("L1", cap("L2"))  # L2 doesn't exist yet: allowed (shown as illegal)
		eq(SavedCards.check_save("L2", cap("L1")), "SAVE_ERR_LOOP", "L2 -> L1 -> L2")
		eq(SavedCards.check_save("L2", md(1)), "", "a different L2 is fine")
		ok(any_contains(CardCheck.errors(cap("L1"), "L2"), text("CHECK_CAPSULE_LOOP", {"card": "L2"})), "the checker sees it too"))

	test("Import skips cards that loop; cards of one file may capsule each other", func():
		var file := func(cards: Array): return SavedCards.cards_to_json(cards)
		var r: Dictionary = SavedCards.import_text(file.call([{"name": "P", "glyphs": cap("Q")}, {"name": "Q", "glyphs": cap("P")}]))
		eq(r.added, 0, "both loop")
		eq(r.refused.size(), 2, "two refused")
		eq(r.refused[0].reason, "SAVE_ERR_LOOP", "reason")
		r = SavedCards.import_text(file.call([{"name": "P", "glyphs": cap("Q")}, {"name": "Q", "glyphs": md(1)}]))
		eq(r.added, 2, "P capsules Q from the same file")
		eq(errors_text(SavedCards.load_all()[0].glyphs), "", "P is legal"))

	test("Run-time loop guard: a name from the board that is already running gives 0", func():
		clear_rows(0, 1)
		Game.board.place(Unit.new("Echo", 1, 9), 1, 0)
		save("Echo", card([g("capsule"), g("string", {"mode": "name"}), auto("enemy", "creature")]))
		await play(cap("Echo"))
		ok(logged("LOG_CAPSULE_LOOP"), "refused at run time"))

	test("Depth limit from the settings", func():
		save("D1", md(1))
		for k in range(2, 6):
			save("D%d" % k, cap("D%d" % (k - 1)))
		Settings.overrides["rules/capsule_max_depth"] = 3
		await play(cap("D5"))
		eq(hp("opp"), 100, "too deep: nothing")
		ok(logged("LOG_CAPSULE_TOO_DEEP"), "logged")
		Settings.overrides["rules/capsule_max_depth"] = 5
		await play(cap("D5"))
		eq(hp("opp"), 99, "5 levels are fine"))

	test("Call limit per Play from the settings", func():
		save("One", md(1))
		Settings.overrides["rules/capsule_max_calls"] = 3
		await play(card([g("all", {"count": 4}), cap("One"), cap("One"), cap("One"), cap("One")]))
		eq(hp("opp"), 97, "only 3 calls ran")
		ok(logged("LOG_CAPSULE_TOO_MANY"), "logged")
		await play(card([g("and"), cap("One"), cap("One")]))
		eq(hp("opp"), 95, "the count starts again at the next Play"))

	test("Copy target: each capsule call has its own last target", func():
		save("Peek", md(5, [g("copyt")]))
		save("Poke", md(1, pick()))
		await play(card([g("and"), md(2, pick()), cap("Peek")]), [unit_key(1, 2)])
		eq(unit_at(1, 2).hp, 10, "Peek saw no target: Dummy takes only 2")
		await play(card([g("all", {"count": 3}), md(2, pick()), cap("Poke"), md(3, [g("copyt")])]),
				[unit_key(1, 2), unit_key(1, 0)])
		eq(unit_at(1, 2).hp, 5, "Dummy 10 - 2 - 3: the pick inside Poke didn't leak out")
		eq(unit_at(1, 0).hp, 5, "Goblin took Poke's 1"))

	test("A capsuled illegal card gives 0", func():
		var f := FileAccess.open(SavedCards.path, FileAccess.WRITE)
		f.store_string(SavedCards.cards_to_json([{"name": "Broken", "glyphs": card([g("magicdmg"), opp()])}]))
		f.close()
		SavedCards.forget_cache()
		await play(card([g("magicdmg"), opp(), g("math2", {"op": "add"}), v(1), cap("Broken")]))
		ok(logged("LOG_CAPSULE_ILLEGAL"), "logged")
		eq(hp("opp"), 99, "1 + 0"))

	test("A capsule of an ability in a number input is warned about", func():
		save("Hit", md(1))
		ok(any_contains(CardCheck.analyze(card([g("magicdmg"), opp(), cap("Hit")]))[2].warn,
				text("CHECK_CAPSULE_GIVES_SUCCESS", {"card": "Hit"})), "warned"))
