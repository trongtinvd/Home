class_name BoardObject
extends RefCounted
## Anything that can sit on a zone: a unit, an item (sword), a zone effect (fire)...
## This is pure game data: no nodes, no drawing. The UI draws it with a view scene
## (see scripts/ui/board/zone_view.gd), so the rules engine and tests never need a screen.
##
## Subclasses: Unit (unit.gd). Later e.g. Item, ZoneEffect: `extends BoardObject`,
## override kind(), and (optionally) give it its own view scene.
##
## A zone can hold many objects (Zone.objects), and an object can carry other objects
## (attachments): a sword on a unit, two pilot units inside a robot.

## Emitted whenever a value of this object changes. Its view listens and redraws itself.
signal changed

## Every object gets its own id, shared counter for all objects.
## "static var" = one variable for the whole class, not one per object.
static var _next_id := 1

var object_id: int
## Where it is. Attachments copy their host's position.
var row := -1
var col := -1
## Who controls it: "me" or "opp". Empty = decided by the row when placed (rows 2-3 = me).
var controller := ""

var name := "":
	set(value):
		name = value
		changed.emit()

## Objects attached to this one (sword on a unit, pilots in a robot).
var attachments: Array[BoardObject] = []

# The object this one is attached to. A WeakRef, because the host already holds this
# object in its attachments: two strong references to each other would never be freed
# (RefCounted objects are freed when nothing refers to them any more).
var _host: WeakRef = null


func _init(object_name := "") -> void:
	object_id = _next_id
	_next_id += 1
	name = object_name


## What kind of object this is. Views are chosen by this (zone_view.gd VIEW_SCENES).
func kind() -> StringName:
	return &"object"


## The object this one is attached to, or null if it sits on the zone by itself.
func host() -> BoardObject:
	return _host.get_ref() if _host else null


## Attach obj to this object (it leaves its zone or previous host first).
## Note: removing it from a zone's list is the Board's job: use Board.attach().
func add_attachment(obj: BoardObject) -> void:
	obj.detach()
	attachments.append(obj)
	obj._host = weakref(self)
	obj.row = row
	obj.col = col
	changed.emit()


## Detach from the host, if any. The object then belongs to nothing until it is placed again.
func detach() -> void:
	var h := host()
	if h == null:
		return
	h.attachments.erase(self)
	_host = null
	h.changed.emit()


## This object and everything attached to it, attachments of attachments included.
func with_attachments() -> Array[BoardObject]:
	var out: Array[BoardObject] = [self]
	for a in attachments:
		out.append_array(a.with_attachments())
	return out


## Read a stat by its glyph name ("hp", "maxhp", "shield", "power"). Objects without
## stats return 0, like the web version's readStat() on an empty zone.
func get_stat(_stat: String) -> float:
	return 0.0
