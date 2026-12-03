class_name SavedPanel
extends Node
## The Saved cards panel and the designer's Save card / Export buttons (phase 10; JS: saved.js).
##   - Save card: the designer's card goes into SavedCards (replacing one with the same name)
##   - each saved card: To hand / To deck (through the same queued actions as the designer),
##     Export, Edit (load into the designer), ✕ delete
##   - Export (designer), Export (row), Export all: write a glyphcast-cards .json file
##   - Import: read one or more .json files and save their cards
##   - Premade tab (2026-12-03): the premade cards, with To hand / To deck / Edit (a copy)
##
## Pool rules (CardPools): a card can't be saved or imported under a premade card's name or
## when it would capsule itself; Export adds the saved cards a card capsules.
##
## Files: on the desktop a FileDialog asks where to write / what to read (the operating
## system's own dialog, see use_native_dialog). In a web build there is no file system to
## browse, so Export downloads the file and Import opens the browser's file picker
## (JavaScriptBridge, see the bottom of this script).
##
## A plain Node added by main.gd, which hands it its controls (setup), like CardDesigner.

## To hand (where = "hand") or To deck (where = "deck") on a saved card.
signal add_requested(where: String, card_name: String, glyphs: Array, frame: Dictionary)
## Edit on a saved card (or a copy of a premade card).
signal edit_requested(card: Dictionary)
## To hand / To deck on a premade card (main.gd makes it with pool "premade").
signal premade_add_requested(where: String, card_name: String, glyphs: Array, frame: Dictionary)

const RowScene := preload("res://scenes/saved/saved_card_row.tscn")

## The folder the last file dialog was in, so the next one opens there too.
static var last_dir := ""

var _list: Container
var _empty_label: Label
var _designer: CardDesigner
var _premade_list: Container
## The open file dialog, if any (only one at a time).
var _dialog: FileDialog
## Cards waiting for the export dialog's answer.
var _export_cards: Array = []
## Web only: the JavaScript callback for the browser's file picker. Kept here because the
## callback stops working once nothing references it.
var _web_import_callback: JavaScriptObject


func setup(list: Container, save_button: Button, export_card_button: Button, import_button: Button,
		export_all_button: Button, designer: CardDesigner) -> void:
	_list = list
	_empty_label = list.get_node("SavedEmpty")
	_empty_label.theme_type_variation = &"SmallDimLabel"
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_designer = designer
	save_button.pressed.connect(save_current)
	export_card_button.pressed.connect(export_current)
	import_button.pressed.connect(open_import)
	export_all_button.pressed.connect(export_all)
	render()


## The Premade tab's list. Built once: premade cards don't change while playing.
func setup_premade(list: Container) -> void:
	_premade_list = list
	for c in CardPools.premade():
		var row: SavedCardRow = RowScene.instantiate()
		list.add_child(row)
		row.show_card(c, -1, "premade")
		row.to_hand_pressed.connect(func(x): premade_add_requested.emit("hand", x.name, Glyphs.clone(x.glyphs), CardFrames.fields(x)))
		row.to_deck_pressed.connect(func(x): premade_add_requested.emit("deck", x.name, Glyphs.clone(x.glyphs), CardFrames.fields(x)))
		# Edit = a copy under a free name: the premade name can't be saved by the player.
		row.edit_pressed.connect(func(x): edit_requested.emit(_copy_of(x)))


## "Fire Bolt copy", "Fire Bolt copy 2"... the first name no pool uses.
func copy_name(card_name: String) -> String:
	var n := 1
	while true:
		var nm := tr("CARD_COPY_NAME" if n == 1 else "CARD_COPY_NAME_N").format({"card": card_name, "n": n})
		if CardPools.find(nm).is_empty():
			return nm
		n += 1
	return card_name


## Rebuild the list from the file. A handful of rows, so rebuilding is simplest.  (JS: renderSaved)
func render() -> void:
	for child in _list.get_children():
		if child is SavedCardRow:
			_list.remove_child(child)
			child.queue_free()
	var cards := SavedCards.load_all()
	_empty_label.visible = cards.is_empty()
	for i in cards.size():
		var row: SavedCardRow = RowScene.instantiate()
		_list.add_child(row)
		row.show_card(cards[i], i, "player")
		row.to_hand_pressed.connect(func(c): add_requested.emit("hand", c.name, Glyphs.clone(c.glyphs), CardFrames.fields(c)))
		row.to_deck_pressed.connect(func(c): add_requested.emit("deck", c.name, Glyphs.clone(c.glyphs), CardFrames.fields(c)))
		row.export_pressed.connect(func(c): export_cards([c], SavedCards.file_safe(c.name)))
		row.edit_pressed.connect(func(c): edit_requested.emit(c))
		# Deferred: render() frees the row that is still sending the signal.
		row.delete_pressed.connect(delete, CONNECT_DEFERRED)


## A premade card as a new card for the designer: "<name> copy", every graph copied.
func _copy_of(c: Dictionary) -> Dictionary:
	var out := {"name": copy_name(c.name), "glyphs": Glyphs.clone(c.glyphs)}
	out.merge(CardFrames.fields(c))
	return out


# ---------- buttons ----------

## Save card: save the designer's card. No name -> "Card N" (N = saved count + 1).  (JS: #saveCard)
func save_current() -> void:
	var c := _designer.current_card()
	if c.is_empty():
		Game.game_log("LOG_ADD_GLYPH_FIRST", "dim")
		return
	var card_name: String = c.name
	if card_name == "":
		card_name = CardPools.default_name()  # "Card N": the first N no pool uses
	var refused := SavedCards.check_save(card_name, c)
	if refused:
		Game.game_log("LOG_SAVE_REFUSED", "hit", {"card": card_name, "reason": tr(refused)})
		return
	if SavedCards.save(card_name, c.glyphs, c):
		Game.game_log("LOG_SAVED", "sys", {"card": card_name})
	else:
		Game.game_log("LOG_SAVE_FAILED", "hit")
	render()


func delete(index: int) -> void:
	SavedCards.remove_at(index)
	render()


## Export (designer): the card being designed.  (JS: #exportCard)
func export_current() -> void:
	var c := _designer.current_card()
	if c.is_empty():
		export_cards([], "card")  # logs "Nothing to export."
		return
	if c.name == "":
		c.name = tr("CARD_UNNAMED")
	export_cards([c], SavedCards.file_safe(c.name))


## Export all: every saved card that could be imported again.  (JS: #exportAll)
func export_all() -> void:
	export_cards(SavedCards.load_all().filter(SavedCards.valid_card), "glyphcast-cards")


## Ask where to write `cards`, suggesting <base_name>.json. The saved cards they capsule
## go into the file too (CardPools.dependencies), so it works on its own.  (JS: exportCards)
func export_cards(cards: Array, base_name: String) -> void:
	if cards.is_empty():
		Game.game_log("LOG_NOTHING_TO_EXPORT", "dim")
		return
	cards = SavedCards.with_dependencies(cards)
	var file_name := base_name + ".json"
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(SavedCards.cards_to_json(cards).to_utf8_buffer(), file_name, "application/json")
		_log_exported(cards.size(), file_name)
		return
	_export_cards = cards
	var d := _open_dialog(FileDialog.FILE_MODE_SAVE_FILE, "DIALOG_EXPORT_TITLE")
	d.current_file = file_name
	d.file_selected.connect(func(p: String): write_export(p, _export_cards))


## Write a card file. Separate from the dialog so tests can call it.
func write_export(file_path: String, cards: Array) -> bool:
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		Game.game_log("LOG_EXPORT_FAILED", "hit", {"file": file_path.get_file()})
		return false
	f.store_string(SavedCards.cards_to_json(cards))
	f.close()
	_log_exported(cards.size(), file_path.get_file())
	return true


func _log_exported(n: int, file_name: String) -> void:
	Game.game_log("LOG_EXPORTED_ONE" if n == 1 else "LOG_EXPORTED_MANY", "sys", {"n": n, "file": file_name})


## Import: pick one or more .json files.  (JS: #importCards + the hidden file input)
func open_import() -> void:
	if OS.has_feature("web"):
		_web_open_files()
		return
	var d := _open_dialog(FileDialog.FILE_MODE_OPEN_FILES, "DIALOG_IMPORT_TITLE")
	d.files_selected.connect(import_files)


func import_files(paths: PackedStringArray) -> void:
	for p in paths:
		if not FileAccess.file_exists(p):
			_log_import({"added": 0, "skipped": 0, "error": "IMPORT_ERR_READ"}, p.get_file())
			continue
		import_text(FileAccess.get_file_as_string(p), p.get_file())


## Import one file's text and log what happened.  (JS: importCards)
func import_text(text: String, file_name: String) -> int:
	var r := SavedCards.import_text(text)
	_log_import(r, file_name)
	render()
	return r.added


func _log_import(r: Dictionary, file_name: String) -> void:
	for x in r.get("refused", []):
		Game.game_log("LOG_IMPORT_REFUSED", "hit", {"card": x.name, "reason": tr(x.reason)})
	if r.error:
		Game.game_log("LOG_IMPORT_FAILED", "hit", {"file": file_name, "error": tr(r.error)})
	elif r.added == 0:
		Game.game_log("LOG_IMPORT_NONE_SKIPPED" if r.skipped else "LOG_IMPORT_NONE", "hit",
				{"file": file_name, "skipped": r.skipped})
	else:
		var skipped: String = tr("IMPORT_SKIPPED").format({"n": r.skipped}) if r.skipped else ""
		Game.game_log("LOG_IMPORTED_ONE" if r.added == 1 else "LOG_IMPORTED_MANY", "sys",
				{"n": r.added, "file": file_name, "skipped": skipped})


# ---------- file dialogs (desktop) ----------

## A FileDialog made for one use and freed afterwards. FileDialog is a Window, so it
## needs to be in the tree: it is added as a child of this Node.
func _open_dialog(mode: FileDialog.FileMode, title_key: String) -> FileDialog:
	if is_instance_valid(_dialog):  # a dialog still open: replace it
		_dialog.queue_free()
	var d := FileDialog.new()
	d.file_mode = mode
	d.access = FileDialog.ACCESS_FILESYSTEM  # the whole computer, not just res:// or user://
	d.use_native_dialog = true  # the Windows / macOS / Linux file dialog, where available
	d.title = tr(title_key)
	d.filters = PackedStringArray(["*.json ; " + tr("DIALOG_JSON_FILES")])
	if last_dir == "":
		last_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	d.current_dir = last_dir
	# Remember the folder, then free the dialog once it's answered (picked or cancelled).
	# Deferred: the caller's own handler for the same signal still has to run.
	d.file_selected.connect(func(p: String):
		last_dir = p.get_base_dir()
		d.queue_free.call_deferred())
	d.files_selected.connect(func(ps: PackedStringArray):
		if ps:
			last_dir = ps[0].get_base_dir()
		d.queue_free.call_deferred())
	d.canceled.connect(func(): d.queue_free.call_deferred())
	add_child(d)
	_dialog = d
	d.popup_centered_ratio(0.6)
	return d


# ---------- web build ----------
# Godot can't read files from the visitor's computer in a browser. So we run a bit of
# JavaScript: it makes a hidden <input type="file">, clicks it, reads every picked file as
# text and hands (file name, text) back to GDScript through a callback.
# JavaScriptBridge only exists in web builds; on the desktop these functions are never called.

func _web_open_files() -> void:
	if _web_import_callback == null:
		_web_import_callback = JavaScriptBridge.create_callback(_on_web_file)
		var window: Variant = JavaScriptBridge.get_interface("window")  # Variant: its JS properties aren't known to GDScript
		window.glyphcastImportFile = _web_import_callback
	JavaScriptBridge.eval("""(function () {
		var input = document.createElement('input');
		input.type = 'file';
		input.accept = '.json,application/json';
		input.multiple = true;
		input.onchange = async function () {
			for (const f of input.files) window.glyphcastImportFile(f.name, await f.text());
		};
		input.click();
	})();""", true)


## Called from JavaScript with args = [file name, text].
func _on_web_file(args: Array) -> void:
	import_text(str(args[1]), str(args[0]))
