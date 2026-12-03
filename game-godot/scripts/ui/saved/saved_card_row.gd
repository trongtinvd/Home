class_name SavedCardRow
extends PanelContainer
## One saved card in the Saved cards list (scenes/saved/saved_card_row.tscn): its name, an
## ILLEGAL badge, its chips, and To hand / To deck / Export / Edit / ✕.  (JS: the .sv row in renderSaved)
## Like CardView it only shows a card and reports button presses; SavedPanel decides
## what they do.

signal to_hand_pressed(card: Dictionary)
signal to_deck_pressed(card: Dictionary)
signal export_pressed(card: Dictionary)
signal edit_pressed(card: Dictionary)
## ✕: delete the saved card at this index.
signal delete_pressed(index: int)

## The saved card shown: {name, glyphs}.
var card: Dictionary
var index := -1


func _ready() -> void:
	%ToHandButton.pressed.connect(func(): to_hand_pressed.emit(card))
	%ToDeckButton.pressed.connect(func(): to_deck_pressed.emit(card))
	%ExportButton.pressed.connect(func(): export_pressed.emit(card))
	%EditButton.pressed.connect(func(): edit_pressed.emit(card))
	%DeleteButton.pressed.connect(func(): delete_pressed.emit(index))


## Show a saved card. Call after add_child. pool = "player" (a saved card) or "premade" (the
## Premade tab: no Delete / Export, Edit makes a copy).
func show_card(c: Dictionary, i: int, pool := "player") -> void:
	card = c
	index = i
	%SavedName.text = c.name
	%SavedName.tooltip_text = c.name  # the name may be cut off with "…"
	for chip in %Chips.get_children():
		chip.queue_free()
	for g in c.glyphs:
		%Chips.add_child(CardView.make_chip(g))
	# An illegal card (e.g. a node that no longer exists) can only be edited, exported or deleted.
	%DeleteButton.visible = pool == "player"
	%ExportButton.visible = pool == "player"
	if pool == "premade":
		%EditButton.tooltip_text = "PREMADE_EDIT_TOOLTIP"
	# Illegal also when a capsuled card is gone, or the name is a premade card's (CardCheck pool rules).
	var errors := CardCheck.errors(c.glyphs, c.name, pool)
	%Illegal.visible = not errors.is_empty()
	%Illegal.tooltip_text = "\n".join(errors)
	for button: Button in [%ToHandButton, %ToDeckButton]:
		button.disabled = not errors.is_empty()
		button.tooltip_text = "SAVED_ILLEGAL_TOOLTIP" if errors else ""
