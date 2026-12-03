class_name PaletteEntry
extends PanelContainer
## One node type in the designer's palette (scenes/designer/palette_entry.tscn):
## name + short description. Click it to add the node at the end of the card, or drag
## it onto the card to put it in a chosen place.  (JS: .g in buildPalette)

signal pressed(id: String)

const PANEL_VARIATIONS := {"effect": &"PaletteEntryEffect", "logic": &"PaletteEntryEffect", "passive": &"PaletteEntryEffect", "target": &"PaletteEntryTarget", "value": &"PaletteEntryValue"}

var glyph_id := ""
## True between a left-button press on this entry and its release, unless a drag started.
var _pressing := false
var _hover := false


func _ready() -> void:
	mouse_entered.connect(func(): _hover = true; _update_look())
	mouse_exited.connect(func(): _hover = false; _update_look())


func setup(id: String) -> void:
	glyph_id = id
	%EntryName.text = Glyphs.name_of(id)
	%EntryName.theme_type_variation = ChainNodeView.NAME_VARIATIONS.get(Glyphs.category(id), &"ChainNameValue")
	%Description.text = Glyphs.description(id)
	tooltip_text = Glyphs.description(id)  # the full text; the label shows 2 lines
	_update_look()


## Hover look = another theme variation (JS: .g:hover).
func _update_look() -> void:
	var base: StringName = PANEL_VARIATIONS.get(Glyphs.category(glyph_id), &"PaletteEntryValue")
	theme_type_variation = StringName(String(base) + "Hover") if _hover else base


## A click is press + release on the entry. Godot has no "clicked" signal for a
## PanelContainer (Buttons have `pressed`), so we watch the mouse button ourselves.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressing = true
		elif _pressing:
			_pressing = false
			pressed.emit(glyph_id)


## A drag that starts here is not a click.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		_pressing = false


## (JS: dragstart with text/glyph)
func _get_drag_data(_at: Vector2) -> Variant:
	set_drag_preview(ChainNodeView.make_drag_preview(glyph_id))
	return {"type": "glyph", "id": glyph_id}
