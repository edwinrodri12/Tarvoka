extends RefCounted
class_name TarvokaThreatAwarenessData

# Advisor, NOT a predicted enemy order. Each danger is computed from a
# CURRENTLY OBSERVED enemy and its theoretical move+weapon footprint. Never
# inspect private fuel, ammo, previous actions, invisible contacts or allies
# on behalf of the player. Targets must match the inspected unit's domain.
const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")

# Shared public authority for both tactical risk presentations. Do not
# coerce a missing or malformed faction into side zero.
static func active_view(state: Dictionary, viewer: int, vs_ai: bool) -> bool:
    return viewer in [0,1] and state.get("winner") is int and state["winner"] == -1 and state.get("faction") is int and state["faction"] == viewer and (not vs_ai or viewer == 0)

static func preview(state: Dictionary, selected_id: String, viewer: int = 0,
        vs_ai: bool = false) -> Dictionary:
    return preview_with_routes(state,selected_id,viewer,vs_ai,[],{})

# Comparators need real legal costs and current sight, not another full
# movement query. Output is detached, only requested visible destinations
# are quoted, and invalid/stale requests always clear the auxiliary data.
static func preview_with_routes(state: Dictionary, selected_id: String, viewer: int,
        vs_ai: bool, required: Array, quote: Dictionary) -> Dictionary:
    quote.clear()
    var empty := {"valid":false,"unit_id":"","cells":{},"danger":0,
        "cover":0,"destinations":0,"contacts":0,"fog":false}
    if selected_id.is_empty() or viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return empty
    if not active_view(state,viewer,vs_ai):
        return empty
    var friend: Dictionary = {}
    for unit in state["units"]:
        if unit is Dictionary and unit.get("id") is String and unit["id"] == selected_id and unit.get("faction") is int and unit["faction"] == viewer and unit.get("hp") is int and unit["hp"] > 0:
            friend = unit
            break
    # Match turn readout/navigation semantics. Missing moved is legacy;
    # explicit malformed flags must not reach coercing turn helpers.
    if friend.is_empty() or not friend.get("acted") is bool or not friend.get("moved",false) is bool or not Turns.can_act(friend,viewer):
        return empty
    var terrain: Array = state["terrain"]
    var origin = friend.get("pos",null)
    if not origin is Vector2i or not Rules.inside(origin,terrain):
        return empty
    var destinations: Dictionary=Hints.movement_for_units(state,[selected_id]).get(selected_id,{})
    if required.size()>3:
        return empty
    var requested: Dictionary={}
    for cell in required:
        if not cell is Vector2i or cell==origin or not Rules.inside(cell,terrain) or requested.has(cell) or not destinations.has(cell):
            return empty
        requested[cell]=destinations[cell]
    var positions: Array[Vector2i] = [origin]
    for destination in destinations:
        if destination is Vector2i and Rules.inside(destination,terrain):
            positions.append(destination)
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state,viewer) if fog else {}
    if fog:
        for cell in requested:
            if not visible.has(cell):
                return empty
        if not required.is_empty() and not visible.has(origin):
            return empty
    var dangerous: Dictionary = {}
    var contacts := 0
    var selected_domain: String = Domains.domain(friend)
    # Prioritize information the player can actually observe. The enemy
    # inspector deliberately ignores unknown enemy ammo/fuel and actions.
    var enemy_ids: Array[String]=[]
    for enemy in state["units"]:
        if not enemy is Dictionary or int(enemy.get("faction",-1)) == viewer or int(enemy.get("hp",0)) <= 0:
            continue
        var enemy_pos = enemy.get("pos",null)
        if not enemy_pos is Vector2i or (fog and not Visibility.sees(state,viewer,visible,enemy)):
            continue
        if selected_domain not in Domains.targets(enemy):
            continue
        enemy_ids.append(str(enemy.get("id","")))
    var batch: Dictionary=Hints.inspect_enemies(state,enemy_ids,viewer)
    for enemy_id in enemy_ids:
        var intel: Dictionary=batch.get(enemy_id,{})
        if not bool(intel.get("valid",false)) or intel.get("attacks",{}).is_empty():
            continue
        contacts += 1
        var reach: Dictionary = intel["attacks"]
        for destination in positions:
            if reach.has(destination):
                dangerous[destination] = int(dangerous.get(destination,0))+1
    var cells: Dictionary = {}
    var threatened := 0
    var protected := 0
    for position in positions:
        if fog and not visible.has(position):
            continue
        var type: String = Terrain.tile_at(terrain,position)
        var cover := 0
        # Air and naval units do not benefit from LAND terrain coverage.
        if selected_domain == Domains.GROUND:
            cover = int(Terrain.COVER.get(type,0))
            if Terrain.city_at(state.get("economy",{}),position):
                cover += Terrain.CITY_COVER
        var threats: int = int(dangerous.get(position,0))
        if threats > 0:
            threatened += 1
        if cover > 0:
            protected += 1
        cells[position] = {
            "threats":threats,"cover":cover,
            "current":position == origin
        }
    if not required.is_empty():
        quote["source"]=origin
        quote["moves"]=requested
        quote["visible"]=visible
    return {
        "valid":true,"unit_id":selected_id,
        "cells":cells,"danger":threatened,"cover":protected,
        "destinations":maxi(0,cells.size()-1),
        "contacts":contacts,"fog":fog
    }
