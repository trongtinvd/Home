class_name BoardLayout
extends RefCounted
## Where everything sits on the screen: the numbers of the "Glyphcast board layout spec"
## doc, in one place. Static only (like SavedCards): nothing to instantiate.
##
## Units: the screen is 32 x 18 "layout units", centred on (0, 0), x to the right, y UP
## (like the Blender top view). 1 unit = 50 px at 1600x900 before the stretch scale.
## A layout point (x, y) is the 3D point (x, height, -y): the board lies on the XZ plane,
## the top-down camera looks down -Y, and "up on screen" is -Z.
##
## Rect2 here are in layout units with y up: position = bottom-left corner.
## Board3D.screen_rect() turns one into a screen rectangle for the 2D overlay.

## Zone tile centres. Columns left to right, rows top to bottom (Game row 0 = opponent's back row).
const TILE_X := [-7.4, -4.5, -1.6, 1.3, 4.2]
const ROW_Y := [4.8, 1.9, -1.9, -4.8]
const TILE := 2.6
## One small card (hand, piles, drawers): 5:7.
const CARD := Vector2(1.8, 2.52)
## How far the hand tray sinks toward the screen edge when the mouse is not over it.
const HAND_SINK := 1.4

const SCREEN := Rect2(-16, -9, 32, 18)
const BOARD := Rect2(-8.9, -6.3, 14.6, 12.6)
const LEFT_PANEL := Rect2(-15.7, -8.7, 4.2, 17.4)
const RIGHT_PANEL := Rect2(8.3, -8.7, 7.4, 17.4)
const MY_HAND := Rect2(-8.9, -9.0, 14.6, 2.6)
const OPP_HAND := Rect2(-8.9, 6.4, 14.6, 2.6)
## The "Other" side of my hand tray: it opens over my half of the board.
const MY_OTHER := Rect2(-8.9, -9.0, 14.6, 8.4)
const MY_PLATE := Rect2(-11.2, -8.8, 2.0, 2.4)
const OPP_PLATE := Rect2(-11.2, 6.4, 2.0, 2.4)
## The two free corners right of the hand trays.
const MY_CORNER := Rect2(6.0, -8.8, 2.0, 2.4)
const OPP_CORNER := Rect2(6.0, 6.4, 2.0, 2.4)

## Piles: id -> [column x (left edge), Game row whose height it shares, side, label key].
## Left column, top to bottom: Opp Deck, Opp Extra, My Exile, My Grave.
## Right column, top to bottom: Opp Grave, Opp Exile, My Extra, My Deck.
const PILES := {
	&"opp_deck": [-11.2, 0, "opp", "PILE_DECK"],
	&"opp_extra": [-11.2, 1, "opp", "PILE_EXTRA"],
	&"my_exile": [-11.2, 2, "me", "PILE_EXILE"],
	&"my_grave": [-11.2, 3, "me", "PILE_GRAVE"],
	&"opp_grave": [6.0, 0, "opp", "PILE_GRAVE"],
	&"opp_exile": [6.0, 1, "opp", "PILE_EXILE"],
	&"my_extra": [6.0, 2, "me", "PILE_EXTRA"],
	&"my_deck": [6.0, 3, "me", "PILE_DECK"],
}
const PILE_W := 2.0


static func tile_rect(row: int, col: int) -> Rect2:
	return Rect2(TILE_X[col] - TILE / 2, ROW_Y[row] - TILE / 2, TILE, TILE)


static func row_rect(row: int) -> Rect2:
	return Rect2(BOARD.position.x, ROW_Y[row] - TILE / 2, BOARD.size.x, TILE)


## The 5 action buttons sit in the strip between the two front rows, one per column.
static func action_rect(i: int) -> Rect2:
	return Rect2(TILE_X[i] - TILE / 2, -0.5, TILE, 1.0)


static func pile_rect(id: StringName) -> Rect2:
	var p: Array = PILES[id]
	return Rect2(p[0], ROW_Y[p[1]] - TILE / 2, PILE_W, TILE)


## A pile's drawer covers the board row next to it.
static func drawer_rect(id: StringName) -> Rect2:
	return row_rect(PILES[id][1])


static func centre(r: Rect2) -> Vector2:
	return r.position + r.size / 2


## Layout point -> 3D point.
static func to_world(p: Vector2, height := 0.0) -> Vector3:
	return Vector3(p.x, height, -p.y)
