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
    var path := way(before,actor,target,committed)
    if path.is_empty():
        return {}
    if guarded:
        for cell in path:
            if not old_sight.has(cell) or not new_sight.has(cell):
                return {}
    return cue(actor,path,viewer,ai)

# The tiles that an order went through, both ends included; none if unknown.
static func way(before: Dictionary, actor: Dictionary, target: Vector2i, committed: Array = []) -> Array[Vector2i]:
    var origin: Vector2i = actor["pos"]
    var path: Array[Vector2i] = []
    if origin==target:
        return path
    if not committed.is_empty():
        if committed.size()<2 or committed.front()!=origin or committed.back()!=target:
            return []
        for cell in committed:
            if not cell is Vector2i or not before.get("terrain") is Array or not Rules.inside(cell,before["terrain"]):
                return []
            if not path.is_empty():
                var delta: Vector2i = cell-path.back()
                if absi(delta.x)+absi(delta.y)!=1:
                    return []
            path.append(cell)
        return path
    var parents := {}
    var field := Moves.movement_field(before["units"],actor,before["terrain"],Weather.from_state(before),parents)
    if not field.has(target):
        return []
    path.append(target)
    while path.back()!=origin:
        if not parents.has(path.back()) or path.size()>parents.size():
            return []
        path.append(parents[path.back()])
    path.reverse()
    return path

static func cue(actor: Dictionary, path: Array, viewer: int, ai: bool) -> Dictionary:
    var n := path.size()-1
    var duration := minf(0.26+0.06*(n-1) if n<=2 else 0.16*n,0.56 if ai else 1.6)
    return {"id":actor["id"],"from":path.front(),"to":path.back(),"path":path,"duration":duration,"elapsed":0.0,
        "viewer":viewer,"side":actor["faction"],"role":actor.get("role","line"),"ai":ai}

# A rival under fog, in a turn that is told once it is over. "record" wants its
# whole walk watched, or shows nothing; here it is seen coming out of the fog,
# or going into it. "sight" are the tiles that the viewer watches: no walk of
# a rival changes them. Who is not there until its turn comes "enters".
static func glimpse(before: Dictionary, actor: Dictionary, target: Vector2i, viewer: int, sight: Dictionary, committed: Array) -> Dictionary:
    # Without a committed route it saw every tile that it went through.
    var whole := way(before,actor,target,committed)
    if whole.is_empty():
        return {}
    var seen: Array = whole.map(func(cell: Vector2i) -> bool:
        var there: Dictionary = actor.duplicate(false)
        there["pos"] = cell
        return Vision.sees(before,viewer,sight,there))
    var first := 0
    var last := whole.size()-1
    if seen[last]:
        first = last
        while first>0 and seen[first-1]:
            first -= 1
    elif seen[0]:
        last = 0
        while seen[last+1]:
            last += 1
    else:
        return {}
    var path: Array[Vector2i] = []
    path.assign(whole.slice(first,last+1))
    if path.size()==1:
        path.append(path[0])
    var shown := cue(actor,path,viewer,true)
    shown["enters"] = first>0
    return shown

static func sample(effect: Dictionary) -> Dictionary:
    var path: Array = effect.get("path",[effect["from"],effect["to"]])
    var phase := clampf(float(effect["elapsed"])/float(effect.get("duration",0.32)),0.0,1.0)
    var distance := (path.size()-1)*phase
    var index := mini(int(distance),path.size()-2)
    var a: Vector2i = path[index]
    var b: Vector2i = path[index+1]
    var alpha := distance-index
    return {"a":a,"b":b,"alpha":alpha,"heading":b-a,"position":Vector2(a).lerp(Vector2(b),alpha),"phase":phase}
