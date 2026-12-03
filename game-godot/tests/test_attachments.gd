extends TestSuite
## Zones holding several objects, and objects attached to others (Godot port, phase 4.1+).
## These rules don't exist in the web version; see "Rule interpretations with
## multi-object zones" in the handoff notes. Change the tests if you change the rules.


func register() -> void:
	test("Magic damage on a zone hits its first unit", func():
		await play(md(2, pick()), [zone_key(1, 0)])
		eq(unit_at(1, 0).hp, 4, "Goblin 6 - 2"))

	test("Magic damage on an object without HP fizzles", func():
		var hull := Game.board.place(BoardObject.new("Mech hull"), 0, 0)
		var b := board_sig()
		var left: int = await play(md(3, pick()), ["obj:%d" % hull.object_id])
		eq(left, 0, "the hull could be picked")
		eq(board_sig(), b, "nothing changes")
		ok(logged("LOG_MD_NO_HP"), "log says it has no HP"))

	test("An attached unit can be targeted and counts as a creature", func():
		var hull := Game.board.place(BoardObject.new("Mech hull"), 0, 0)
		var pilot: Unit = Unit.new("Pilot", 2, 4)
		Game.board.attach(pilot, hull)
		eq(Game.rules.eval_group({"group": "enemy", "agg": "count", "stat": "power"}), 7, "6 creatures + the pilot")
		await play(md(1, pick("enemy", "creature")), ["obj:%d" % pilot.object_id])
		eq(pilot.hp, 3, "the pilot takes 1"))

	test("A dying unit drops what is attached to it onto its zone", func():
		var squire := unit_at(2, 3)
		var sword := BoardObject.new("Sword")
		Game.board.attach(sword, squire)
		await play(md(6, [g("auto"), ty("mine", "creature")]))
		ok(unit_at(2, 3) == null, "Squire (6 HP) dies")
		ok(sword in Game.board.zone(2, 3).objects, "the sword lies on the zone")
		ok(sword.host() == null, "attached to nothing"))

	test("Summon works on a zone with objects but no unit", func():
		Game.board.place(BoardObject.new("Fire"), 2, 0)
		await play(sum("Salamander", 1, 1, pick()), [zone_key(2, 0)])
		var u := unit_at(2, 0)
		ok(u != null and u.name == "Salamander", "summoned next to the fire"))
