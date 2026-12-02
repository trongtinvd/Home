class_name Board
extends RefCounted
## The 4x5 grid of zones, and the only place that moves objects around.
## Game owns one (Game.board) and forwards `changed` as Game.changed.
## Stat changes (unit.hp -= 2) do NOT go through here: the object emits its own `changed`.

## Emitted when objects are placed, removed, attached or detached.
signal changed

var rows: int
var cols: int
var _zones: Array = []  # _zones[row][col] = Zone


func _init(row_count: int, col_count: int) -> void:
	rows = row_count
	cols = col_count
	clear()


## Remove everything: fresh empty zones.
func clear() -> void:
	_zones = []
	for r in rows:
		var line := []
		for c in cols:
			line.append(Zone.new(r, c))
		_zones.append(line)
	changed.emit()


func zone(r: int, c: int) -> Zone:
	return _zones[r][c]


## All zones, row by row (top-left to bottom-right).
func zones() -> Array[Zone]:
	var out: Array[Zone] = []
	for line in _zones:
		out.append_array(line)
	return out


## Put obj on zone (r, c). It leaves wherever it was first.  Returns obj, so you can write
## var u := board.place(Unit.new("Wolf", 2, 3), 2, 0)
func place(obj: BoardObject, r: int, c: int) -> BoardObject:
	_take_out(obj)
	zone(r, c).objects.append(obj)
	obj.row = r
	obj.col = c
	if obj.controller == "":
		obj.controller = "me" if r >= 2 else "opp"
	for a in obj.with_attachments():  # attachments move with their host
		a.row = r
		a.col = c
	changed.emit()
	return obj


## Take obj off the board (and off its host). Its attachments go with it.
func remove(obj: BoardObject) -> void:
	_take_out(obj)
	obj.row = -1
	obj.col = -1
	changed.emit()


## Attach obj to host (sword onto a unit, pilot into a robot).
func attach(obj: BoardObject, host: BoardObject) -> void:
	_take_out(obj)
	host.add_attachment(obj)
	changed.emit()


## Drop an attached object onto its host's zone (e.g. the sword stays when its unit dies).
func drop(obj: BoardObject) -> void:
	var h := obj.host()
	if h == null:
		return
	place(obj, h.row, h.col)  # place() detaches it first


## Every object on the board, attachments included.
func all_objects() -> Array[BoardObject]:
	var out: Array[BoardObject] = []
	for z in zones():
		out.append_array(z.all_objects())
	return out


## Every unit sitting directly on a zone.
func units() -> Array[Unit]:
	var out: Array[Unit] = []
	for z in zones():
		out.append_array(z.units())
	return out


# Remove obj from its zone list or its host, wherever it is.
func _take_out(obj: BoardObject) -> void:
	obj.detach()
	if obj.row >= 0 and obj.col >= 0:
		zone(obj.row, obj.col).objects.erase(obj)
