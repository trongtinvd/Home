extends TestSuite
## Card pools (2026-12-03): premade cards and the player's saved cards. Names are unique
## across both; premade cards may only capsule premade cards; export takes dependencies along.


func s(text_: String) -> Dictionary:
	return g("string", {"text": text_})


func cap(card_name: String) -> Array:
	return [g("capsule"), s(card_name)]


func register() -> void:
	test("Premade names can't be saved", func():
		eq(SavedCards.check_save("Fire Bolt", md(1)), "SAVE_ERR_PREMADE_NAME", "refused")
		ok(not SavedCards.save("Fire Bolt", md(1)), "save says no")
		eq(SavedCards.load_all().size(), 0, "nothing saved"))

	test("Import skips cards with a premade name, with a reason", func():
		var r := SavedCards.import_text(SavedCards.cards_to_json([
			{"name": "Fire Bolt", "glyphs": md(9)}, {"name": "Mine", "glyphs": md(1)}]))
		eq(r.added, 1, "only Mine")
		eq(r.refused.map(func(x): return [x.name, x.reason]), [["Fire Bolt", "SAVE_ERR_PREMADE_NAME"]], "reason")
		eq(SavedCards.load_all().map(func(c): return c.name), ["Mine"], "saved"))

	test("An old saved card with a premade name is shown as illegal", func():
		ok(any_contains(CardCheck.errors(md(1), "Fire Bolt", "player"), text("CHECK_NAME_PREMADE", {"card": "Fire Bolt"})),
				"name error")
		eq(errors_text(md(1)), "", "the same card in play (no pool) is fine"))

	test("Default names skip names already taken", func():
		eq(CardPools.default_name(), text("CARD_DEFAULT_NAME", {"n": 1}), "Card 1")
		SavedCards.save(text("CARD_DEFAULT_NAME", {"n": 1}), md(1))
		eq(CardPools.default_name(), text("CARD_DEFAULT_NAME", {"n": 2}), "Card 1 is saved")
		eq(CardPools.default_name({text("CARD_DEFAULT_NAME", {"n": 2}): true}), text("CARD_DEFAULT_NAME", {"n": 3}),
				"Card 2 is in play"))

	test("Premade cards may only capsule premade cards", func():
		SavedCards.save("Mine", md(1))
		ok(any_contains(CardCheck.errors(cap("Mine"), "Some premade", "premade"),
				text("CHECK_CAPSULE_PREMADE_ONLY", {"card": "Mine"})), "checker")
		eq(" | ".join(CardCheck.errors(cap("Fire Bolt"), "Some premade", "premade")), "", "premade -> premade is fine")
		eq(errors_text(cap("Mine")), "", "a player card may capsule it"))

	test("At run time a premade card's capsules only see premade cards", func():
		SavedCards.save("Opponent", md(3))
		var gl := card([g("capsule"), g("string", {"mode": "name"}), opp()])  # name from the board: "Opponent"
		Game.queue = [Game.mk("Premade test", gl, "premade", CardFrames.spell("", [], 1))]
		await Game.rules.play_all()
		ok(logged("LOG_CAPSULE_PREMADE_ONLY"), "refused")
		eq(hp("opp"), 100, "nothing ran"))

	test("Deleting a capsuled card makes the caller illegal (badge)", func():
		SavedCards.save("Base", md(1))
		SavedCards.save("Top", cap("Base"))
		eq(" | ".join(CardCheck.errors(cap("Base"), "Top", "player")), "", "legal")
		SavedCards.remove_at(0)
		ok(not CardCheck.errors(SavedCards.load_all()[0].glyphs, "Top", "player").is_empty(), "illegal now"))

	test("Export takes the saved cards a card capsules along (not premade ones)", func():
		SavedCards.save("Leaf", md(1))
		SavedCards.save("Mid", card([g("and"), cap("Leaf"), cap("Fire Bolt")]))
		SavedCards.save("Root", cap("Mid"))
		var names := SavedCards.with_dependencies([{"name": "Root", "glyphs": cap("Mid")}]).map(func(c): return c.name)
		eq(names, ["Root", "Mid", "Leaf"], "Mid and Leaf come along, Fire Bolt doesn't")
		eq(SavedCards.with_dependencies([{"name": "Leaf", "glyphs": md(1)}]).size(), 1, "no capsules: just the card"))

	test("The sample deck is built from the premade pool", func():
		Game.reset_deck()
		eq(Game.deck.size(), CardPools.premade().size(), "one of each")
		ok(Game.deck.all(func(c): return c.get("pool") == "premade"), "marked premade"))

	test("Export file version is 3; version 1 files still import", func():
		eq(JSON.parse_string(SavedCards.cards_to_json([])).version, 3.0, "version 3")
		var old := JSON.stringify({"format": "glyphcast-cards", "version": 1, "cards": [{"name": "Two", "glyphs": card([md(1), md(2)])}]})
		eq(SavedCards.import_text(old).added, 1, "imported")
		ok(not legal(SavedCards.load_all()[0].glyphs), "but illegal until rebuilt (two top nodes)"))
