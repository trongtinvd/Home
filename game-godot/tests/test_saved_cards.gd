extends TestSuite
## Saved cards, import and export (phase 10). The runner points SavedCards.path at a
## scratch file and deletes it before each test, so your own saved cards are safe.


## Saved cards can't use premade names (2026-12-03), so the tests use their own names.
func fire_bolt() -> Dictionary:
	return {"name": "My Bolt", "glyphs": sample("Fire Bolt")}


func register() -> void:
	test("Saved cards: save, load, replace by name, delete", func():
		eq(SavedCards.load_all().size(), 0, "starts empty")
		ok(SavedCards.save("My Bolt", sample("Fire Bolt")), "saved")
		ok(SavedCards.save("My Stab", sample("Backstab")), "saved")
		ok(SavedCards.save("My Bolt", md(9)), "saved again")
		var cards := SavedCards.load_all()
		eq(cards.map(func(c): return c.name), ["My Stab", "My Bolt"], "replaced, and moved to the end")
		eq(cards[1].glyphs.size(), 3, "the new Fire Bolt")
		eq(float(cards[1].glyphs[2].p.num), 9.0, "its damage survived the file")
		eq(errors_text(cards[1].glyphs), "", "still legal after loading")
		SavedCards.remove_at(0)
		eq(SavedCards.load_all().map(func(c): return c.name), ["My Bolt"], "My Stab deleted"))

	test("Saved cards with unknown nodes are kept and illegal", func():
		var f := FileAccess.open(SavedCards.path, FileAccess.WRITE)
		f.store_string(JSON.stringify([{"name": "Old", "glyphs": [{"id": "fireball", "p": {}}]}]))
		f.close()
		SavedCards.forget_cache()  # written behind SavedCards' back: drop its cached list
		var cards := SavedCards.load_all()
		if not eq(cards.size(), 1, "kept"):
			return
		ok(not legal(cards[0].glyphs), "illegal")
		ok(not SavedCards.valid_card(cards[0]), "can't be exported / imported"))

	test("Import adds cards, replaces same names, fills in missing params", func():
		SavedCards.save("My Bolt", md(1))
		var text := JSON.stringify({"format": "glyphcast-cards", "version": 1, "cards": [
			fire_bolt(),
			{"name": "  Bare  ", "glyphs": [{"id": "magicdmg"}, {"id": "topp"}, {"id": "value"}]},
			{"name": "", "glyphs": [{"id": "magicdmg"}]},
			{"name": "Nope", "glyphs": []},
		]})
		var r := SavedCards.import_text(text)
		eq(r.added, 2, "two valid cards")
		eq(r.skipped, 2, "no name / no nodes skipped")
		var cards := SavedCards.load_all()
		eq(cards.map(func(c): return c.name), ["My Bolt", "Bare"], "replaced My Bolt, trimmed name")
		eq(float(cards[0].glyphs[2].p.num), 4.0, "the imported My Bolt")
		eq(float(cards[1].glyphs[2].p.num), 3.0, "Value got its default number")
		eq(cards[1].glyphs[2].p.mode, "num", "and its default source"))

	test("Import errors save nothing", func():
		eq(SavedCards.import_text("{oops").error, "IMPORT_ERR_JSON", "bad JSON")
		eq(SavedCards.import_text("{\"hello\": 1}").error, "IMPORT_ERR_NO_CARDS", "no cards")
		eq(SavedCards.import_text("[{\"name\": \"x\", \"glyphs\": [{\"id\": \"nope\"}]}]").added, 0, "only invalid cards")
		eq(SavedCards.load_all().size(), 0, "nothing saved"))

	test("File names are made safe", func():
		eq(SavedCards.file_safe("Fire Bolt!"), "Fire_Bolt", "spaces and signs")
		eq(SavedCards.file_safe("__x__"), "x", "trimmed")
		eq(SavedCards.file_safe("???"), "card", "nothing left"))

	test("Panel: Save card, Export and Import through files", func():
		var panel: SavedPanel = runner.context.get("saved")
		var d: CardDesigner = runner.context.get("designer")
		if panel == null or d == null:
			return
		var keep := d.current_card()
		d.clear()
		panel.save_current()
		ok(logged("LOG_ADD_GLYPH_FIRST"), "an empty card is not saved")
		d.load_card({"name": "", "glyphs": sample("Backstab")})
		panel.save_current()
		eq(SavedCards.load_all().map(func(c): return c.name), ["Card 1"], "saved under a default name")
		var file := "user://test_export.json"
		ok(panel.write_export(file, SavedCards.load_all()), "exported")
		SavedCards.store([])
		eq(panel.import_text(FileAccess.get_file_as_string(file), "test_export.json"), 1, "imported back")
		panel.import_files(PackedStringArray([file, "user://does_not_exist.json"]))
		ok(logged("LOG_IMPORT_FAILED"), "a missing file is reported")
		eq(SavedCards.load_all().size(), 1, "same name: still one card")
		DirAccess.remove_absolute(file)
		if keep.is_empty():
			d.clear()
		else:
			d.load_card(keep)
		panel.render())
