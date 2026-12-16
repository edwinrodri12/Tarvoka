extends RefCounted
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
var _view: Dictionary={}

func reset() -> void:
    _view={}

func view() -> Dictionary:
    return _view.duplicate(true)

static func season_valid(value: Variant) -> bool:
    return value is String and Protocol._matches("^[a-z0-9_-]{1,32}$",value)

static func stats_valid(item: Dictionary,own: bool) -> bool:
    var keys: Array=["rating","games","wins","opted_in" if own else "handle"]
    if not Protocol.exact(item,keys) or not Protocol.whole(item["rating"],100,3000) or not Protocol.whole(item["games"],0,2147483647) or not Protocol.whole(item["wins"],0,int(item["games"])):
        return false
    return item["opted_in"] is bool if own else Protocol.handle_valid(item["handle"]) and int(item["games"])>=5

func accept_view(reply: Dictionary) -> bool:
    if not Protocol.exact(reply,["ok","season","own","leaders"]) or not reply["ok"] is bool or not reply["ok"] or not reply["leaders"] is Array or reply["leaders"].size()>32:
        return false
    if reply["season"]==null:
        if reply["own"]!=null or not reply["leaders"].is_empty(): return false
    elif not season_valid(reply["season"]) or (reply["own"]!=null and (not reply["own"] is Dictionary or not stats_valid(reply["own"],true))):
        return false
    var prior: Dictionary={}
    var seen: Dictionary={}
    for row in reply["leaders"]:
        if not row is Dictionary or not stats_valid(row,false) or seen.has(row["handle"]): return false
        if not prior.is_empty():
            if row["rating"]>prior["rating"] or (row["rating"]==prior["rating"] and (row["games"]>prior["games"] or (row["games"]==prior["games"] and row["handle"]<=prior["handle"]))):
                return false
        seen[row["handle"]]=true
        prior=row
    _view=reply.duplicate(true)
    return true

func accept_consent(context: Dictionary,reply: Dictionary) -> bool:
    if Protocol.build("ranked_consent",context).is_empty() or not Protocol.exact(reply,["ok","season","opted_in"]) or not reply["ok"] is bool or not reply["ok"] or not reply["opted_in"] is bool or reply["season"]!=context["season"] or reply["opted_in"]!=context["opted_in"]:
        return false
    # Invalidate rather than guess the resulting score and leaderboard.
    reset()
    return true
