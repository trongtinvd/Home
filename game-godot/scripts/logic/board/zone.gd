class_name Zone
extends RefCounted
## One tile of the board. It can hold any number of objects (units, items, zone effects).
## Only objects that sit on the zone directly are in `objects`; attached ones hang
## off their host (BoardObject.attachments). Use all_objects() to get everything.

var row: int
var col: int
## Objects lying directly on this zone, in the order they arrived.
var objects: Array[BoardObject] = []


func _init(zone_row: int, zone_col: int) -> void:
	row = zone_row
	col = zone_col


## Rows 0-1 are the opponent's, rows 2-3 are mine.
func is_mine() -> bool:
	return row >= 2


func is_empty() -> bool:
	return objects.is_empty()


## Every object here, attachments included.
func all_objects() -> Array[BoardObject]:
	var out: Array[BoardObject] = []
	for o in objects:
		out.append_array(o.with_attachments())
	return out


## Units sitting directly on the zone (not pilots inside a robot, for example).
func units() -> Array[Unit]:
	var out: Array[Unit] = []
	for o in objects:
		if o is Unit:
			out.append(o)
	return out


func has_unit() -> bool:
	return not units().is_empty()


## The first unit that arrived, or null.
## (Handy while most rules still think "one unit per zone", like the web version.)
func first_unit() -> Unit:
	var u := units()
	return u[0] if u else null


## A plain copy for the UI: {row, col, objects: [object snapshots]}.
func snapshot() -> Dictionary:
	return {"row": row, "col": col, "objects": objects.map(func(o: BoardObject): return o.snapshot())}
