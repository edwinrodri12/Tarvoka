extends RefCounted
# Ephemeral per-session rating. No reporter identities or persistent cache.
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const REASONS := ["inappropriate_title","copied_content","unplayable","other"]

static func summary(context: Dictionary, reply: Dictionary) -> Dictionary:
    if not Protocol.exact(reply,["ok","id","count","total","own_rating","can_rate"]) or reply["ok"]!=true or not reply["ok"] is bool:
        return {}
    if not Protocol.valid_uuid(reply["id"]) or reply["id"]!=context.get("id") or not reply["can_rate"] is bool:
        return {}
    if not Protocol.whole(reply["count"],0,1000000) or not Protocol.whole(reply["total"],0,5000000):
        return {}
    var count := int(reply["count"])
    var total := int(reply["total"])
    if total<count or total>count*5:
        return {}
    var own: Variant=reply["own_rating"]
    if own!=null:
        if not Protocol.whole(own,1,5) or not reply["can_rate"] or count<1:
            return {}
        own=int(own)
        if total-own<count-1 or total-own>(count-1)*5:
            return {}
    if context.has("rating") and own!=context["rating"]:
        return {}
    return {"ok":true,"id":reply["id"],"count":count,"total":total,"own_rating":own,"can_rate":reply["can_rate"]}

static func reported(context: Dictionary, reply: Dictionary) -> bool:
    return Protocol.exact(reply,["ok","id","code"]) and reply["ok"] is bool and reply["ok"] and Protocol.valid_uuid(reply["id"]) and reply["id"]==context.get("id") and reply["code"]=="reported"
