extends RefCounted
class_name TarvokaTerrainVisualMapBridge3D

# Read-only handoff contract for a future 3D battle renderer. Never writes
# to the authoritative map or exposes unseen terrain under fog of war.
const Rules = preload("res://scripts/core/Rules.gd")
const CHUNK_SIDE := 8
const MAX_CHUNK_SIDE := 16
const KINDS := ["plain","forest","mountain","road","water"]

const NONE := {"north":false,"south":false,"west":false,"east":false}

# On which sides there is that kind of ground, as far as it is known.
static func _sides(terrain: Array, cell: Vector2i, size: Vector2i,
        kind: String, explored: Dictionary, use_fog: bool) -> Dictionary:
    var x: int = cell.x
    var y: int = cell.y
    var north: bool = y > 0 and terrain[y-1][x] == kind and (not use_fog or explored.has(Vector2i(x,y-1)))
    var south: bool = y < size.y-1 and terrain[y+1][x] == kind and (not use_fog or explored.has(Vector2i(x,y+1)))
    var west: bool = x > 0 and terrain[y][x-1] == kind and (not use_fog or explored.has(Vector2i(x-1,y)))
    var east: bool = x < size.x-1 and terrain[y][x+1] == kind and (not use_fog or explored.has(Vector2i(x+1,y)))
    return {"north":north,"south":south,"west":west,"east":east} if north or south or west or east else NONE

# `checked`: whoever asks for the whole board piece by piece validates it once.
static func collect(terrain: Array, from: Vector2i,
        requested_size: Vector2i = Vector2i(CHUNK_SIDE,CHUNK_SIDE),
        explored: Dictionary = {}, visible: Dictionary = {},
        use_fog: bool = false, checked: bool = false) -> Dictionary:
    if not checked and not Rules.valid_terrain(terrain):
        return {}
    if requested_size.x <= 0 or requested_size.y <= 0:
        return {}
    if requested_size.x > MAX_CHUNK_SIDE or requested_size.y > MAX_CHUNK_SIDE:
        return {}
    var board_size: Vector2i = Rules.map_size(terrain)
    if from.x < 0 or from.y < 0 or from.x >= board_size.x or from.y >= board_size.y:
        return {}
    var reach: Vector2i = Vector2i(
        mini(requested_size.x,board_size.x-from.x),
        mini(requested_size.y,board_size.y-from.y))
    var tiles: Array[Dictionary] = []
    var hidden_count: int = 0
    var explored_count: int = 0
    for dy in range(reach.y):
        for dx in range(reach.x):
            var cell := from+Vector2i(dx,dy)
            var is_seen: bool = not use_fog or explored.has(cell)
            var is_visible: bool = not use_fog or visible.has(cell)
            var record: Dictionary = {
                "cell":cell, "kind":"unknown",
                "seen":is_seen,"visible":is_visible,
                "details":false,"roads":NONE,"shore":NONE}
            if not is_seen:
                hidden_count += 1
                tiles.append(record)
                continue
            var kind: String = str(terrain[cell.y][cell.x])
            record["kind"] = kind
            record["details"] = is_visible
            explored_count += 1
            # Edges are derived only from *known* adjacent cells: water
            # and bridges must never reveal unexplored map information.
            # The ground of what was explored is drawn also while nobody looks.
            if kind == "road":
                record["roads"] = _sides(terrain,cell,board_size,"road",explored,use_fog)
                # A road that comes to the edge of the map leaves it, instead of
                # dying one step before. Where the map ends is no secret.
                for side in [["north","south",Vector2i.UP],["south","north",Vector2i.DOWN],["west","east",Vector2i.LEFT],["east","west",Vector2i.RIGHT]]:
                    if record["roads"][side[1]] and not Rules.inside(cell+side[2],terrain):
                        record["roads"][side[0]] = true
            if kind != "water":
                record["shore"] = _sides(terrain,cell,board_size,"water",explored,use_fog)
            tiles.append(record)
    return {
        "board_size":board_size,
        "origin":from,
        "size":reach,
        "cells":tiles,
        "tile_count":tiles.size(),
        "hidden":hidden_count,
        "known":explored_count,
        "visual_only":true}
