extends Control
## The main screen (Main.tscn). Connects the Game autoload's signals to the UI.
## Later phases add the hand, designer... here or in their own scenes.

## Log colors by kind (same as the web version's .good / .hit / .dim / .sys classes).
const LOG_COLORS := {
	"good": "#7ee787",
	"hit": "#ff8e86",
	"dim": "#9aa1b0",
	"sys": "#79c0ff",
}

## The cell scene, loaded once when this script loads. instantiate() makes a copy of it.
const CellScene := preload("res://scenes/ui/cell.tscn")

## _cells[row][col] = the BoardCell node for that zone.
var _cells: Array = []


func _ready() -> void:
	_build_board()

	# Signals: "when Game emits X, call this function". The logic never touches UI nodes.
	Game.logged.connect(_on_game_logged)
	Game.changed.connect(_refresh)
	# Buttons are signals too: Button.pressed fires on click.
	%DeckPile.pressed.connect(Game.draw_top)
	%ResetButton.pressed.connect(_on_reset_pressed)
	%OpponentFace.pressed.connect(_on_face_pressed)
	%MyFace.pressed.connect(_on_face_pressed)

	_refresh()
	Game.game_log("Sandbox ready. Your deck has %d sample cards: click it to draw." % Game.deck.size(), "sys")


## Build the board ONCE: per row, a row label + 5 cells (the GridContainer has 6 columns,
## so it wraps to the next row by itself). _refresh() only updates what the cells show.
func _build_board() -> void:
	for r in Game.ROWS:
		var label := Label.new()
		label.text = Game.NAMES[r]
		label.custom_minimum_size = Vector2(90, 0)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size_flags_vertical = Control.SIZE_FILL
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color("#9aa1b0"))
		%Board.add_child(label)

		var row_cells := []
		for c in Game.COLS:
			var cell: BoardCell = CellScene.instantiate()
			cell.row = r  # set before add_child: the cell's _ready() uses row for its color
			cell.col = c
			cell.pressed.connect(_on_cell_pressed)
			%Board.add_child(cell)  # _ready() of the cell runs here
			row_cells.append(cell)
		_cells.append(row_cells)


func _on_game_logged(message: String, kind: String) -> void:
	var line := message.replace("[", "[lb]")  # escape BBCode so card names can't break formatting
	if LOG_COLORS.has(kind):
		line = "[color=%s]%s[/color]" % [LOG_COLORS[kind], line]
	%Log.append_text(line + "\n")


## Redraw from Game's state.  (JS: render())
func _refresh() -> void:
	for r in Game.ROWS:
		for c in Game.COLS:
			_cells[r][c].show_unit(Game.board[r][c])
	for face: PlayerFace in [%OpponentFace, %MyFace]:
		face.show_hp(Game.hp[face.who], Game.max_hp[face.who], Game.sh[face.who])
	%DeckPile.text = "%d\ndraw" % Game.deck.size()


## Reset board button.  (JS: $('#resetBtn').onclick in dragdrop.js)
## Phase 8 adds: cancel targeting first, like the web's choose(null).
func _on_reset_pressed() -> void:
	Game.reset_board()  # emits changed -> _refresh()
	Game.game_log("Board reset.", "sys")
	%StackName.text = "Idle"
	%StackMessage.text = "Board reset."


## Clicks on the board and the player bars. They only matter while a card asks for a
## target, which comes in phase 8 (manual targeting). Until then they do nothing.
func _on_cell_pressed(_row: int, _col: int) -> void:
	pass


func _on_face_pressed(_who: String) -> void:
	pass
