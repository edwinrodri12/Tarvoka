extends RefCounted

const Moves = preload("res://scripts/core/MoveActions.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Vision = preload("res://scripts/core/Visibility.gd")

# Prefer the committed route under fog; otherwise reconstruct the cheapest route.
# The engine may have spent fuel by now. Never infer a route from the end state.
static func record(before: Dictionary, after: Dictionary, actor: Dictionary, target: Vector2i, viewer: int, ai: bool, committed: Array = []) -> Dictionary:
    var origin: Vector2i = actor["pos"]
    var guarded := int(actor["faction"]) != viewer and (Vision.enabled(before) or Vision.enabled(after))
    var old_sight := Vision.visible_cells(before,viewer) if guarded else {}
    var new_sight := Vision.visible_cells(after,viewer) if guarded else {}
    var arrived: Dictionary = actor.duplicate(false)
    arrived["pos"] = target
    if guarded and (not Vision.sees(before,viewer,old_sight,actor) or not Vision.sees(after,viewer,new_sight,arrived)):
        return {}
    if origin==target:
        return {}
    var path: Array[Vector2i] = []
    if not committed.is_empty():
        if committed.size()<2 or committed.front()!=origin or committed.back()!=target:
            return {}
        for cell in committed:
            if not cell is Vector2i or not before.get("terrain") is Array or not Rules.inside(cell,before["terrain"]):
                return {}
            if not path.is_empty():
                var delta: Vector2i = cell-path.back()
                if absi(delta.x)+absi(delta.y)!=1:
                    return {}
            path.append(cell)
    else:
        var parents := {}
        var field := Moves.movement_field(before["units"],actor,before["terrain"],Weather.from_state(before),parents)
        if not field.has(target):
            return {}
        path.append(target)
        while path.back()!=origin:
            if not parents.has(path.back()) or path.size()>parents.size():
                return {}
            path.append(parents[path.back()])
        path.reverse()
    if guarded:
        for cell in path:
            if not old_sight.has(cell) or not new_sight.has(cell):
                return {}
    var n := path.size()-1
    var duration := minf(0.26+0.06*(n-1) if n<=2 else 0.16*n,0.56 if ai else 1.6)
    return {"id":actor["id"],"from":origin,"to":target,"path":path,"duration":duration,"elapsed":0.0,
        "viewer":viewer,"side":actor["faction"],"role":actor.get("role","line"),"ai":ai}

static func sample(effect: Dictionary) -> Dictionary:
    var path: Array = effect.get("path",[effect["from"],effect["to"]])
    var phase := clampf(float(effect["elapsed"])/float(effect.get("duration",0.32)),0.0,1.0)
    var distance := (path.size()-1)*phase
    var index := mini(int(distance),path.size()-2)
    var a: Vector2i = path[index]
    var b: Vector2i = path[index+1]
    var alpha := distance-index
    return {"a":a,"b":b,"alpha":alpha,"heading":b-a,"position":Vector2(a).lerp(Vector2(b),alpha),"phase":phase}
