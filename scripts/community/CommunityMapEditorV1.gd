extends RefCounted
# Bounded editor history. Valid maps only; no offline save file is touched.
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const LIMIT := 32
var _map: Dictionary = {}
var _undo: Array = []
var _redo: Array = []

func load_document(raw: String) -> bool:
    var next := Maps.decode(raw)
    if next.is_empty():
        return false
    _map = next
    _undo.clear()
    _redo.clear()
    return true

func document() -> Dictionary:
    return _map.duplicate(true)

func export_document() -> String:
    return Maps.encode(_map)

func _commit(next: Dictionary) -> bool:
    if not Maps.validate(next) or next == _map:
        return false
    if _undo.size() >= LIMIT:
        _undo.pop_front()
    _undo.append(_map)
    _map = next.duplicate(true)
    _redo.clear()
    return true

func paint(cell: Vector2i, kind: String) -> bool:
    return _commit(Maps.paint(_map,cell,kind))

func rename(title: String) -> bool:
    var next := document()
    next["title"] = title
    return _commit(next)

func set_fog(enabled: bool) -> bool:
    var next := document()
    next["fog"] = enabled
    return _commit(next)

func add_unit(seat: int, role: String, cell: Vector2i) -> bool:
    if _map.is_empty():
        return false
    var next := document()
    next["units"].append({"seat":seat,"role":role,"x":cell.x,"y":cell.y})
    return _commit(next)

func replace_unit(index: int, seat: int, role: String, cell: Vector2i) -> bool:
    if not _has_index(index):
        return false
    var next := document()
    next["units"][index] = {"seat":seat,"role":role,"x":cell.x,"y":cell.y}
    return _commit(next)

func remove_unit(index: int) -> bool:
    if not _has_index(index):
        return false
    var next := document()
    next["units"].remove_at(index)
    return _commit(next)

func _has_index(index: int) -> bool:
    return not _map.is_empty() and index >= 0 and index < _map["units"].size()

func undo() -> bool:
    if _undo.is_empty():
        return false
    _redo.append(_map)
    _map = _undo.pop_back()
    return true

func redo() -> bool:
    if _redo.is_empty():
        return false
    _undo.append(_map)
    _map = _redo.pop_back()
    return true

func preview(starter: int = 0) -> Dictionary:
    return Maps.start_battle(_map,starter)
