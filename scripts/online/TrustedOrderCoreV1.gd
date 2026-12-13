extends RefCounted
# Shared trusted execution contract. Each invocation restores fresh state;
# reusable processes must not retain one match's authority for the next.
const Authority = preload("res://scripts/online/MatchAuthorityV1.gd")
const MAX_SNAPSHOT_BYTES := 1048576
const MAX_FILE_BYTES := 6291456

static func execute(data: Dictionary) -> Dictionary:
    var view_only: bool = Authority.exact_keys(data,["snapshot","seat","revision","op"]) and data.get("op")=="view"
    if not view_only and not Authority.exact_keys(data,["snapshot","seat","revision","order"]):
        return {}
    if not data["snapshot"] is String or data["snapshot"].to_utf8_buffer().size()>MAX_SNAPSHOT_BYTES or not Authority.whole(data["seat"],0,1) or not Authority.whole(data["revision"],0,Authority.MAX_REVISION):
        return {}
    if not view_only and (not data["order"] is String or data["order"].to_utf8_buffer().size()>Authority.MAX_ORDER_BYTES):
        return {}
    var host := Authority.new()
    if not host.restore(data["snapshot"],int(data["revision"])):
        return {}
    var result: Dictionary = {"ok":true,"view":host.view_for(int(data["seat"]))} if view_only else host.submit(int(data["seat"]),data["order"])
    if not view_only and result.get("ok",false):
        var checkpoint := host.checkpoint()
        var snapshot: String = checkpoint.get("snapshot","")
        if snapshot.is_empty() or snapshot.to_utf8_buffer().size()>MAX_SNAPSHOT_BYTES:
            return {}
        result["snapshot"] = snapshot
    return result
