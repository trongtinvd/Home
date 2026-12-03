extends TestSuite
## Phase 3 (2026-12-04): activated abilities. Click my unit -> menu -> the ability's spell goes
## straight onto the spell zone (Game.activate). Any time Game isn't busy, no use limit, the
## bot doesn't activate (the simulator would let it: the UI only offers my units).


# ---------- helpers ----------

## An activated ability definition (as on a unit card).
func act(ability_name: String, effect: Array, condition: Array = [], spell_hp := 1.0) -> Dictionary:
	return {"name": ability_name, "hp": [v(spell_hp)], "condition": condition, "effect": effect}


## Put a unit with these activated abilities (and triggers) on the board for `side`.
func put(unit_name: String, r: int, c: int, activate: Array, side := "me", hp_ := 5.0, triggers := []) -> Unit:
	var u := Game.rules.build_unit(CardFrames.unit(unit_name, 1, hp_, [], triggers, activate), side)
	Game.board.place(u, r, c)
	return u


func activate(u: Unit, index := 0, picks: Array = []) -> bool:
	Game.test_picks = picks.duplicate()
	var r: bool = await Game.activate(u.object_id, index)
	Game.test_picks = null
	return r


func resolve(picks: Array = []) -> void:
	Game.test_picks = picks.duplicate()
	await Game.rules.play_all()
	Game.test_picks = null


## Value: This unit's HP.
func my_hp() -> Array:
	return [g("value", {"mode": "stat", "stat": "hp"}), g("thisunit")]


func register() -> void:
	test("Activating puts the ability's spell at the bottom of the spell zone (it resolves first)", func():
		var u := put("Mage", 2, 0, [act("Zap", md(2), [], 3)])
		var waiting := Game.mk("Old spell", md(1), "", CardFrames.spell("", [], 1))
		Game.hand.append(waiting)
		await Game.to_queue(waiting)
		ok(await activate(u), "activated")
		eq(Game.queue.size(), 2, "two spells waiting")
		var e: Dictionary = Game.queue.back()
		eq(e.name, text("ACTIVATED_ENTRY", {"unit": "Mage", "ability": "Zap"}), "named after the unit and ability")
		eq(e.max_hp, 3.0, "HP from the ability")
		eq(e.from, "ability", "from an ability")
		eq(e.caster_side, "me", "cast by me")
		eq(e.caster_object, u.object_id, "caster = the unit")
		ok(logged("LOG_ACTIVATED"), "logged")
		ok(not Game.queue_to_hand(e), "it can't go to the hand")
		Game.players.opp.hp = 100
		await resolve()
		eq(Game.players.opp.hp, 97.0, "both resolved (2 + 1)")
		ok(Game.test_log.find(text("LOG_RESOLVING", {"card": e.name})) < Game.test_log.find(text("LOG_RESOLVING", {"card": "Old spell"})),
				"the activated one resolved first")
		ok(not Game.gy.any(func(c): return c.card_id == e.card_id), "gone after resolving (not in the graveyard)")
		ok(Game.gy.any(func(c): return c.name == "Old spell"), "the card went to the graveyard"))

	test("No limit on uses; each use is counted on the ability", func():
		var u := put("Mage", 2, 0, [act("Zap", md(1))])
		for i in 3:
			ok(await activate(u), "use %d" % (i + 1))
		eq(Game.queue.size(), 3, "three spells waiting")
		eq(Game.rules.activated_of(u)[0].uses, 3, "uses = 3")
		Game.players.opp.hp = 100
		await resolve()
		eq(Game.players.opp.hp, 97.0, "all three resolved"))

	test("The condition decides: 0 -> refused and logged, non-zero -> allowed", func():
		# Usable only while this unit has more than 3 HP.
		var cond := card([g("math2", {"op": "gt"}), my_hp(), v(3)])
		var u := put("Brute", 2, 1, [act("Rage", md(1), cond)], "me", 5)
		ok(Game.rules.can_activate(u, 0), "5 HP: usable")
		ok(Game.can_activate(u.object_id, 0), "Game.can_activate agrees (the UI's grey-out)")
		u.take_damage(3)
		ok(not Game.rules.can_activate(u, 0), "2 HP: not usable")
		ok(not await activate(u), "refused")
		ok(Game.queue.is_empty(), "nothing on the spell zone")
		ok(logged("LOG_ACTIVATE_NOT_NOW"), "logged why"))

	test("This unit is bound in the ability's spell; Event subject is not", func():
		var u := put("Martyr", 2, 0, [act("Sacrifice", md(2, [g("thisunit")])), act("Echo", md(1, [g("subject")]))], "me", 5)
		ok(await activate(u, 0), "Sacrifice")
		await resolve()
		eq(u.hp, 3.0, "This unit took the 2 damage")
		Game.test_log.clear()
		Game.test_log_keys.clear()
		ok(await activate(u, 1), "Echo")
		await resolve()
		ok(logged("LOG_NOT_BOUND"), "Event subject means nothing here")
		eq(u.hp, 3.0, "nothing else happened"))

	test("An unnamed ability is called \"Ability n\"", func():
		var u := put("Mage", 2, 0, [act("Zap", md(1)), act("", md(1))])
		ok(await activate(u, 1), "the second one")
		eq(Game.queue.back().name, text("ACTIVATED_ENTRY", {"unit": "Mage", "ability": text("ABILITY_UNNAMED", {"n": 2})}), "Mage: Ability 2"))

	test("Refused while busy, for a missing ability, or a unit that is gone", func():
		var u := put("Mage", 2, 0, [act("Zap", md(1))])
		Game.busy = true
		ok(not await activate(u), "busy: refused")
		Game.busy = false
		ok(not await activate(u, 5), "no ability number 5")
		ok(not await Game.activate(99999, 0), "no such unit")
		Game.board.remove(u)
		ok(not await activate(u), "a unit off the board")
		ok(Game.queue.is_empty(), "nothing on the spell zone"))

	test("The ability's spell can be countered: then it is gone", func():
		var u := put("Mage", 2, 0, [act("Zap", md(5), [], 2)])
		ok(await activate(u), "activated")
		var e: Dictionary = Game.queue.back()
		Game.queue.append(Game.mk("Snap", md(3, card([g("manual"), ty("any", "spell")])), "", CardFrames.spell("", [], 1)))
		Game.players.opp.hp = 100
		await resolve(["spell:%d" % e.card_id])
		ok(logged("LOG_SPELL_COUNTERED"), "countered")
		eq(Game.players.opp.hp, 100.0, "Zap never resolved")
		ok(not Game.gy.any(func(c): return c.card_id == e.card_id), "not in the graveyard"))

	test("Activating sets off spell_played triggers (they go right below it)", func():
		# "ally", not "self": a self trigger would also fire on its own spell, forever.
		var trig := {"when": "spell_played", "scope": "ally", "hp": [v(1)], "condition": [], "effect": card([g("gainlife"), g("tme"), v(1)])}
		put("Watcher", 2, 1, [], "me", 5, [trig])
		var u := put("Mage", 2, 0, [act("Zap", md(1))])
		ok(await activate(u), "activated")
		eq(Game.queue.size(), 2, "the ability's spell and the trigger's")
		eq(Game.queue.back().name, text("TRIGGER_ENTRY", {"unit": "Watcher"}), "the trigger is below (resolves first)")
		eq(Game.history.filter(func(h): return h.event == "spell_played").size(), 2, "spell_played for both"))

	test("An opponent's unit activated by the simulator casts for the opponent", func():
		var u := put("Foe mage", 1, 0, [act("Zap", md(2))], "opp")
		ok(await activate(u), "the simulator allows it")
		eq(Game.queue.back().caster_side, "opp", "cast by the opponent")
		Game.players.me.hp = 100
		await resolve()
		eq(Game.players.me.hp, 98.0, "\"Opponent\" seen from the opponent = me"))

	test("Premade Barn Owl: Swoop hits a picked enemy creature", func():
		var owl_card := CardPools.find("Barn Owl")
		var owl := Game.rules.build_unit(owl_card, "me")
		Game.board.place(owl, 2, 4)
		ok(Game.rules.can_activate(owl, 0), "Swoop is usable")
		ok(await activate(owl), "activated")
		var target := unit_at(1, 0)  # the Goblin
		var before := target.hp
		await resolve([unit_key(1, 0)])
		eq(target.hp, before - 1, "the Goblin took 1"))
