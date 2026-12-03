extends TestSuite
## Card frames (2026-12-03): spell HP and the counter mechanic, unit cards, Summon unit,
## "#n" names, the front row, damage ledgers, Remove damage / Gain life, species and Is type,
## the version 3 file format.


# ---------- helpers ----------

## A spell card in play with its own HP.
func spell(card_name: String, glyphs: Array, spell_hp := 1.0) -> Dictionary:
	return Game.mk(card_name, glyphs, "", CardFrames.spell("", [], spell_hp))


## A unit card in play.
func unit_card(card_name: String, power := 2.0, hp_ := 3.0, types := [], triggers := [], activate := []) -> Dictionary:
	return Game.mk_card(CardFrames.unit(card_name, power, hp_, types, triggers, activate))


## Put cards on the spell zone through the hand, like the player does (HP worked out; since
## 2026-12-04 unit cards pick their zone when they resolve, so `picks` is for triggers' sorts).
func cast(cards: Array, picks: Array = []) -> void:
	Game.test_picks = picks.duplicate()
	for c in cards:
		Game.hand.append(c)
		await Game.to_queue(c)
	Game.test_picks = null


## Resolve the spell zone, answering its prompts with `picks`.
func resolve(picks: Array = []) -> void:
	Game.test_picks = picks.duplicate()
	await Game.rules.play_all()
	Game.test_picks = null


## Magic damage aimed at a spell on the spell zone (picked by key).
func snap(n: float) -> Array:
	return md(n, card([g("manual"), ty("any", "spell")]))


func in_gy(card_name: String) -> bool:
	return Game.gy.any(func(c): return c.name == card_name)


func summon_unit(card_name: String, zone: Variant = null) -> Array:
	return card([g("summonunit"), zone if zone != null else auto("mine", "empty"), g("string", {"text": card_name})])


func register() -> void:
	# ---------- spell HP and countering ----------
	test("Every spell gets its HP when it enters the spell zone", func():
		var a := spell("Bolt", md(5), 2)
		await cast([a])
		eq(Game.queue.size(), 1, "on the spell zone")
		eq(a.max_hp, 2.0, "HP 2")
		eq(Targets.spell_stat(a, "hp"), 2.0, "no damage yet")
		Game.queue_to_hand(a)
		ok(not a.has("max_hp"), "back in the hand: no spell-zone fields"))

	test("The spell zone has no size limit (2026-12-03: the old limit of 8 is gone)", func():
		var many := []
		for i in 12:
			many.append(spell("Bolt %d" % i, md(1)))
		await cast(many)
		eq(Game.queue.size(), 12, "12 spells wait on the spell zone"))

	test("A response that brings a spell to 0 HP counters it: no effect, card to the graveyard", func():
		var a := spell("Bolt", md(5), 3)
		var b := spell("Snap", snap(3))
		await cast([a, b])
		await resolve(["spell:%d" % a.card_id])
		eq(hp("opp"), 100, "Bolt never resolved")
		ok(logged("LOG_SPELL_COUNTERED"), "logged as countered")
		ok(in_gy("Bolt") and in_gy("Snap"), "both in the graveyard")
		eq(Game.queue.size(), 0, "spell zone empty"))

	test("Partial damage: the spell still resolves, its ledger keeps the source", func():
		var a := spell("Bolt", md(5), 3)
		var b := spell("Snap", snap(2))
		await cast([a, b])
		await resolve(["spell:%d" % a.card_id])
		eq(hp("opp"), 95, "Bolt resolved")
		eq(a.damage.size(), 1, "one ledger entry")
		eq(a.damage[0].card_name, "Snap", "from Snap")
		eq(a.damage[0].amount, 2.0, "2 damage"))

	test("A countered spell cast by an ability just disappears", func():
		var a := spell("Ability spell", md(5), 1)
		a["from"] = "ability"
		Game.queue.append(a)
		Game.enter_spell_zone(a)
		Game.queue.append(spell("Snap", snap(1)))
		await resolve(["spell:%d" % a.card_id])
		eq(hp("opp"), 100, "countered")
		ok(not in_gy("Ability spell"), "not in the graveyard")
		ok(in_gy("Snap"), "the card that countered it is"))

	test("A resolved spell cast by an ability disappears too", func():
		var a := spell("Ability spell", md(2), 1)
		a["from"] = "ability"
		Game.queue.append(a)
		await resolve()
		eq(hp("opp"), 98, "resolved")
		ok(not in_gy("Ability spell"), "gone"))

	test("Old cards without HP are illegal and fizzle", func():
		var a := Game.mk("Old", md(5))
		ok(any_contains(CardFrames.errors(a), text("CHECK_NEEDS_HP")), "needs HP")
		ok(not Game.add_to_hand(a), "can't be added to the hand")
		Game.queue.append(a)
		await resolve()
		eq(hp("opp"), 100, "fizzled"))

	test("Spell HP graphs: no abilities, no Target or Choose (2026-12-04); Auto target picks at random", func():
		ok(any_contains(CardCheck.errors(md(1), "", "", "value"), text("CHECK_EFFECT_IN_VALUE")), "Magic damage in an HP graph")
		var picked := card([g("value", {"mode": "stat", "stat": "hp"}), g("manual"), ty("enemy", "player")])
		ok(any_contains(CardCheck.errors(picked, "", "", "value"), text("CHECK_PICK_IN_VALUE")), "Target: illegal")
		var chosen := card([g("choose"), v(1), v(2)])
		ok(any_contains(CardCheck.errors(chosen, "", "", "value"), text("CHECK_PICK_IN_VALUE")), "Choose: illegal")
		var hp_graph := card([g("value", {"mode": "stat", "stat": "hp"}), g("auto"), ty("enemy", "player")])
		eq(" | ".join(CardCheck.errors(hp_graph, "", "", "value")), "", "Auto target is legal")
		var a := Game.mk("Big", md(1), "", {"frame": "spell", "hp": hp_graph})
		Game.test_picks = ["player:me"]  # must not be used
		Game.hand.append(a)
		await Game.to_queue(a)
		eq(Game.test_picks.size(), 1, "nothing asked")
		Game.test_picks = null
		eq(a.max_hp, 100.0, "HP = the opponent's HP"))

	# ---------- unit cards ----------
	test("A unit card goes on the spell zone without a pick; its zone is picked when it resolves", func():
		var c := unit_card("Grey Wolf", 2, 3, ["Canis lupus"])
		await cast([c])
		eq(Game.queue.size(), 1, "on the spell zone, nothing asked")
		ok(not c.has("target_zone"), "no zone yet")
		eq(c.max_hp, 3.0, "its spell HP is the unit's HP")
		await resolve([zone_key(2, 0)])
		var u := unit_at(2, 0)
		if not ok(u != null, "summoned"):
			return
		eq(u.name, "Grey Wolf", "name")
		eq([u.power, u.hp, u.max_hp], [2.0, 3.0, 3.0], "stats")
		eq(u.types, ["Canis lupus"], "species")
		eq(u.card_name, "Grey Wolf", "card name")
		eq(u.source_entry, c.card_id, "summoned by that card")
		ok(in_gy("Grey Wolf"), "the card goes to the graveyard"))

	test("Only free zones of my front row can be picked for a unit card", func():
		var c := unit_card("Pup")
		await cast([c])
		await resolve([zone_key(3, 0), zone_key(2, 3), zone_key(1, 1), zone_key(2, 4)])
		ok(unit_at(2, 4) != null and unit_at(2, 4).name == "Pup", "back row, Squire's zone and the enemy row refused")
		eq(Game.test_log_keys.count("LOG_NOT_VALID_TARGET"), 3, "three refusals"))

	test("Skipping the zone pick at resolution: the summon fails, the card goes to the graveyard", func():
		var c := unit_card("Pup")
		await cast([c])
		var before := Game.board.units().size()
		await resolve([SKIP])
		eq(Game.board.units().size(), before, "nothing summoned")
		ok(logged("LOG_SUMMON_NO_ZONE_FREE"), "logged")
		ok(in_gy("Pup"), "in the graveyard"))

	test("Full front row: the simulator still takes a unit card, it fizzles at resolution", func():
		for col in Game.COLS:
			if Game.board.zone(2, col).first_unit() == null:
				Game.board.place(Unit.new("Wall", 0, 5), 2, col)
		var c := unit_card("Pup")
		await cast([c])
		eq(Game.queue.size(), 1, "on the spell zone (refusing is the UI's job)")
		await resolve()
		ok(logged("LOG_SUMMON_NO_ZONE_FREE"), "fizzled")
		ok(in_gy("Pup"), "in the graveyard"))

	test("A countered unit card summons nothing; damage on it never reaches the unit", func():
		var c := unit_card("Pup", 2, 3)
		await cast([c, spell("Snap", snap(3))])
		await resolve(["spell:%d" % c.card_id])
		ok(unit_at(2, 0) == null, "countered: no unit")
		var d := unit_card("Pup", 2, 3)
		await cast([d, spell("Snap", snap(1))])
		await resolve(["spell:%d" % d.card_id, zone_key(2, 1)])
		var u := unit_at(2, 1)
		ok(u != null and u.hp == 3.0 and u.damage.is_empty(), "summoned at full HP"))

	test("A zone filled while the unit card waited can't be picked", func():
		var c := unit_card("Pup")
		await cast([c])
		Game.board.place(Unit.new("Squatter", 1, 1), 2, 0)
		await resolve([zone_key(2, 0), zone_key(2, 1)])
		eq(unit_at(2, 0).name, "Squatter", "still the squatter")
		ok(unit_at(2, 1) != null and unit_at(2, 1).name == "Pup", "the pup went next door"))

	test("Units from the same card are numbered; dead ones still count", func():
		for i in 3:
			await cast([unit_card("Cultist")])
			await resolve([zone_key(2, i)])
		eq([unit_at(2, 0).name, unit_at(2, 1).name, unit_at(2, 2).name], ["Cultist", "Cultist #2", "Cultist #3"], "names")
		await play(md(5, card([g("manual")])), [unit_key(2, 1)])
		ok(unit_at(2, 1) == null, "Cultist #2 died")
		await cast([unit_card("Cultist")])
		await resolve([zone_key(2, 1)])
		eq(unit_at(2, 1).name, "Cultist #4", "the next one is #4"))

	test("Abilities are copied onto the unit as instances", func():
		var trig := CardFrames.new_trigger()
		trig.effect = md(1)
		var act := CardFrames.new_activated()
		act.name = "Bite"
		act.effect = md(2)
		var c := unit_card("Pup", 1, 1, [], [trig], [act])
		await cast([c])
		await resolve([zone_key(2, 0)])
		var u := unit_at(2, 0)
		eq(u.abilities.map(func(a): return a.kind), ["trigger", "activate"], "two abilities")
		eq(u.abilities[1].def.name, "Bite", "its definition")
		eq(u.abilities[0].source, "base", "from the card")
		eq(hp("opp"), 99, "phase 2: its \"when summoned (self)\" trigger ran"))

	# ---------- Summon unit node ----------
	test("Summon unit summons a saved unit card on a free front-row zone", func():
		SavedCards.save("Pup", [], CardFrames.unit("Pup", 2, 4, ["dog"]))
		await play(summon_unit("Pup", card([g("manual")])), [zone_key(3, 0), zone_key(2, 1)])
		var u := unit_at(2, 1)
		if not ok(u != null, "summoned at (2, 1)"):
			return
		eq([u.name, u.power, u.hp], ["Pup", 2.0, 4.0], "stats from its graphs")
		eq(u.types, ["dog"], "types")
		ok(unit_at(3, 0) == null, "the back row was refused"))

	test("Summon unit: missing card, not a unit card, illegal unit card -> 0", func():
		ok(any_contains(CardCheck.errors(summon_unit("Nope")), text("CHECK_SUMMON_NOT_FOUND", {"card": "Nope"})), "checker: missing")
		ok(any_contains(CardCheck.errors(summon_unit("Fire Bolt")), text("CHECK_SUMMON_NOT_UNIT", {"card": "Fire Bolt"})), "checker: a spell")
		var before := Game.board.units().size()
		# Illegal cards never run, so run the nodes directly (like a name from the board would)
		await Game.rules.run_glyphs(card([g("then"), summon_unit("Nope"), md(1)]), "X")
		ok(logged("LOG_SUMMON_UNIT_NOT_FOUND"), "missing logged")
		await Game.rules.run_glyphs(card([g("then"), summon_unit("Fire Bolt"), md(1)]), "X")
		ok(logged("LOG_SUMMON_NOT_UNIT"), "not a unit logged")
		SavedCards.save("Broken", [], {"frame": "unit", "power": [], "hp": [v(1)]})
		await Game.rules.run_glyphs(summon_unit("Broken"), "X")
		ok(logged("LOG_CAPSULE_ILLEGAL"), "illegal logged")
		eq(Game.board.units().size(), before, "nothing summoned")
		eq(hp("opp"), 100, "Then stopped every time"))

	test("Summon unit with the front row full fails", func():
		for col in Game.COLS:
			if Game.board.zone(2, col).first_unit() == null:
				Game.board.place(Unit.new("Wall", 0, 5), 2, col)
		await play(summon_unit("Grey Wolf"))
		ok(logged("LOG_NO_VALID_TARGET") or logged("LOG_SUMMON_NO_ZONE_FREE"), "no free zone"))

	test("Premade cards may only summon premade unit cards", func():
		SavedCards.save("Pup", [], CardFrames.unit("Pup", 2, 4))
		ok(any_contains(CardCheck.errors(summon_unit("Pup"), "Some premade", "premade"),
				text("CHECK_CAPSULE_PREMADE_ONLY", {"card": "Pup"})), "checker")
		Game.queue = [Game.mk("Premade test", summon_unit("Pup"), "premade", CardFrames.spell("", [], 1))]
		await resolve()
		ok(logged("LOG_CAPSULE_PREMADE_ONLY"), "refused at run time")
		await play(summon_unit("Grey Wolf"))
		eq(Game.board.units().filter(func(u): return u.card_name == "Grey Wolf").size(), 1, "a premade unit card is fine"))

	test("Call the Pack: two Grey Wolves on my front row", func():
		await play(sample("Call the Pack"))
		var wolves := Game.board.units().filter(func(u): return u.card_name == "Grey Wolf")
		eq(wolves.size(), 2, "two wolves")
		ok(wolves.all(func(u): return u.row == 2), "front row")
		var names := wolves.map(func(u): return u.name)
		names.sort()  # the zones are random
		eq(names, ["Grey Wolf", "Grey Wolf #2"], "numbered"))

	# ---------- damage ledger ----------
	test("Damage is kept per source: Fire Ball 3 + Double Fire Ball 3×2", func():
		SavedCards.save("Fire Ball", md(3, card([g("manual"), ty("enemy", "creature")])), CardFrames.spell("", [], 1))
		var dummy := unit_key(1, 2)  # Training Dummy, 12 HP
		await cast([spell("Fire Ball", md(3, card([g("manual"), ty("enemy", "creature")])))])
		await resolve([dummy])
		await cast([spell("Double Fire Ball", card([g("and"), g("capsule"), g("string", {"text": "Fire Ball"}),
			g("capsule"), g("string", {"text": "Fire Ball"})]))])
		await resolve([dummy, dummy])
		var u := unit_at(1, 2)
		eq(u.damage.size(), 3, "three entries")
		eq(u.hp, 3.0, "12 - 9")
		eq(u.damage.map(func(d): return d.card_name), ["Fire Ball", "Double Fire Ball", "Double Fire Ball"], "sources")
		eq(u.damage[1].via, ["Fire Ball"], "through the Fire Ball capsule")
		eq(Ledger.text(u.damage), "Fire Ball 3 · Double Fire Ball 3×2", "grouped by source"))

	test("A unit dies at 0 HP and goes to the graveyard as a record", func():
		await play(md(6, card([g("manual")])), [unit_key(1, 0)])  # Goblin, 6 HP
		ok(unit_at(1, 0) == null, "dead")
		var rec: Array = Game.gy.filter(func(c): return c.get("kind") == "unit")
		if not ok(rec.size() == 1, "one unit record"):
			return
		eq(rec[0].name, "Goblin", "the Goblin")
		eq(Ledger.total(rec[0].damage), 6.0, "with its ledger")
		Game.gy_to_hand()
		eq(Game.hand.map(func(c): return c.name), ["Test card"], "dead units don't go to the hand"))

	test("Remove damage takes the newest hits off first", func():
		var u := unit_at(1, 2)
		u.take_damage(2, {"card_name": "A"})
		u.take_damage(3, {"card_name": "B"})
		await play(card([g("removedmg"), g("manual"), v(4)]), [unit_key(1, 2)])
		eq(u.damage.size(), 1, "B gone, A split")
		eq(u.damage[0].card_name, "A", "A left")
		eq(u.damage[0].amount, 1.0, "1 of A left")
		eq(u.hp, 11.0, "12 - 1"))

	test("Remove damage on a player fizzles; Gain life gives players HP", func():
		await play(card([g("then"), g("removedmg"), opp(), v(3), md(1)]))
		ok(logged("LOG_RD_PLAYER"), "players have no ledger")
		eq(hp("opp"), 100, "Then stopped")
		await play(card([g("gainlife"), g("tme"), v(5)]))
		eq(hp("me"), 105, "no maximum")
		await play(card([g("gainlife"), g("manual"), v(5)]), [unit_key(1, 0)])
		ok(logged("LOG_GL_NOT_PLAYER"), "not on units"))

	test("Remove damage works on a spell on the spell zone", func():
		var a := spell("Bolt", md(5), 3)
		var fix := spell("Fix", card([g("removedmg"), g("manual"), ty("any", "spell"), v(1)]))
		await cast([a, fix, spell("Snap", snap(2))])
		var key := "spell:%d" % a.card_id
		await resolve([key, key])  # Snap resolves first (on top), then Fix
		eq(a.damage.size(), 1, "one entry left")
		eq(a.damage[0].amount, 1.0, "2 - 1")
		eq(hp("opp"), 95, "Bolt still resolved"))

	# ---------- species ----------
	test("Species: is_a follows the tree, names and aliases both work", func():
		ok(Species.is_a("dog", "Mammalia"), "a dog is a mammal")
		ok(Species.is_a("dog", "wolf"), "a dog is a wolf")
		ok(Species.is_a("Canis lupus familiaris", "canis   LUPUS"), "case and spaces don't matter")
		ok(not Species.is_a("human", "Aves"), "a human is not a bird")
		ok(not Species.is_a("Unicorn", "Mammalia"), "unknown: false")
		ok(not Species.is_a("Mammalia", "dog"), "not the other way round")
		eq(Species.canonical("dog"), "Canis lupus familiaris", "canonical name"))

	test("Species search ranks by string distance", func():
		var hits := Species.search("wolf")
		ok(not hits.is_empty() and hits[0].name == "Canis lupus", "wolf -> Canis lupus first")
		var typo := Species.search("wofl").map(func(h): return h.name)
		ok(not typo.is_empty() and typo[0] == "Canis lupus", "a typo still finds it first: " + str(typo))
		ok(Species.search("").is_empty(), "nothing typed: nothing"))

	test("Is type reads a unit's species", func():
		SavedCards.save("Pup", [], CardFrames.unit("Pup", 1, 9, ["dog"]))
		await play(summon_unit("Pup", card([g("manual")])), [zone_key(2, 0)])
		var key := unit_key(2, 0)
		var bane := func(species: String) -> Array:
			return card([g("if"), g("istype"), g("manual"), g("string", {"text": species}),
				g("magicdmg"), g("copyt"), v(5), g("magicdmg"), g("copyt"), v(1)])
		await play(bane.call("Mammalia"), [key])
		eq(unit_at(2, 0).hp, 4.0, "a mammal: 5 damage")
		await play(bane.call("Aves"), [key])
		eq(unit_at(2, 0).hp, 3.0, "not a bird: 1 damage")
		await play(bane.call("Mammalia"), [unit_key(1, 0)])
		eq(unit_at(1, 0).hp, 5.0, "a stage Goblin has no species: 1 damage"))

	test("Unknown species only warn", func():
		var c := CardFrames.unit("Thing", 1, 1, ["Unicornus"])
		eq(CardFrames.errors(c), [], "legal")
		eq(CardFrames.warnings(c).size(), 1, "one warning"))

	# ---------- file format ----------
	test("Version 3 files keep both frames", func():
		var trig := CardFrames.new_trigger()
		trig.when = "died"
		trig.effect = md(2)
		var u := CardFrames.unit("Pup", 2, 3, ["dog"], [trig])
		ok(SavedCards.save("Pup", [], u), "unit saved")
		ok(SavedCards.save("Zap", md(4), CardFrames.spell("", [], 2)), "spell saved")
		SavedCards.forget_cache()
		var cards := SavedCards.load_all()
		eq(cards.map(func(c): return CardFrames.frame(c)), ["unit", "spell"], "frames")
		eq(cards[0].types, ["dog"], "types")
		eq(cards[0].triggers[0].when, "died", "trigger")
		eq(float(cards[0].triggers[0].effect[2].p.num), 2.0, "trigger effect")
		eq(float(cards[1].hp[0].p.num), 2.0, "spell HP")
		eq(CardFrames.errors(cards[0]), [], "unit legal")
		eq(CardFrames.errors(cards[1]), [], "spell legal")
		var again := SavedCards.parse(SavedCards.cards_to_json(cards))
		eq(SavedCards.cards_to_json(again.cards), SavedCards.cards_to_json(cards), "round trip"))

	test("Version 2 cards load as spells that need HP", func():
		var old := JSON.stringify({"format": "glyphcast-cards", "version": 2, "cards": [{"name": "Old", "glyphs": md(1)}]})
		eq(SavedCards.import_text(old).added, 1, "imported")
		var c: Dictionary = SavedCards.load_all()[0]
		eq(CardFrames.frame(c), "spell", "a spell")
		ok(any_contains(CardFrames.errors(c), text("CHECK_NEEDS_HP")), "illegal: needs HP"))

	test("Every premade spell has HP", func():
		for c in CardPools.premade():
			ok(not c.get("hp", []).is_empty(), c.name + " has HP"))

	test("Export takes the unit cards a spell summons along", func():
		SavedCards.save("Pup", [], CardFrames.unit("Pup", 1, 1))
		var names := SavedCards.with_dependencies([{"name": "Caller", "glyphs": summon_unit("Pup"), "frame": "spell", "hp": [v(1)]}]).map(func(c): return c.name)
		eq(names, ["Caller", "Pup"], "Pup comes along")
		var t2 := CardFrames.new_trigger()
		t2.effect = card([g("capsule"), g("string", {"text": "Loop"})])
		eq(SavedCards.check_save("Loop", CardFrames.unit("Loop", 1, 1, [], [t2])), "SAVE_ERR_LOOP", "a capsule loop inside an ability is refused"))
