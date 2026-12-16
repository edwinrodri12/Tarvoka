extends RefCounted
# Presentation and request shaping only. The server computes movement,
# combat, fog, supply and turn results.
const State = preload("res://scripts/online/OnlineMatchStateV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")

static func unit(view: Dictionary, id: String) -> Dictionary:
    for item in view.get("units",[]):
        if item["id"]==id:
            return item.duplicate(true)
    return {}

static func cell_valid(view: Dictionary, cell: Vector2i) -> bool:
    var terrain: Array=view.get("terrain",[])
    return not terrain.is_empty() and cell.y>=0 and cell.y<terrain.size() and cell.x>=0 and cell.x<terrain[cell.y].size()

static func build(view: Dictionary, seat: int, kind: String, source: String = "", target: String = "", cell: Vector2i = Vector2i(-1,-1)) -> Dictionary:
    if not State.validate_view(view,seat) or int(view["active_seat"])!=seat or int(view["winner"])!=-1:
        return {}
    var args: Dictionary={}
    if kind!="end_turn":
        var own := unit(view,source)
        if own.is_empty() or int(own["faction"])!=seat or int(own["hp"])<=0:
            return {}
        match kind:
            "move":
                if not cell_valid(view,cell) or Vector2i(int(own["pos"][0]),int(own["pos"][1]))==cell:
                    return {}
                args={"unit":source,"x":cell.x,"y":cell.y}
            "attack":
                var rival := unit(view,target)
                if rival.is_empty() or int(rival["faction"])==seat or int(rival["hp"])<=0:
                    return {}
                args={"attacker":source,"defender":target}
            "resupply":
                args={"unit":source}
            _:
                return {}
    var normalized := Protocol.normalize_args(kind,args)
    return {"kind":kind,"args":normalized["args"]} if normalized["valid"] else {}
