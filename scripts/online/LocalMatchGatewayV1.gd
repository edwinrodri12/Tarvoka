extends RefCounted
# Single-match, single-threaded local gateway. Credentials are provisioned
# by trusted host code, not by request payloads. No public network exposure.
const Authority = preload("res://scripts/online/MatchAuthorityV1.gd")
const MAX_REQUEST_BYTES := 4096
const MAX_RECEIPTS := 64
var _host = null
var _tokens: Array = []
var _receipts: Array = [{}, {}]
var _queues: Array = [[], []]

func provision(snapshot: String, tokens: Array, revision: int = 0) -> bool:
    if _host != null or tokens.size() != 2:
        return false
    if not _credential(tokens[0]) or not _credential(tokens[1]) or tokens[0] == tokens[1]:
        return false
    var candidate = Authority.new()
    if not candidate.restore(snapshot, revision):
        return false
    _host = candidate
    _tokens = tokens.duplicate()
    return true

# Production authentication will replace local high-entropy capability tokens.
static func _credential(value: Variant) -> bool:
    if not value is String or value.length() != 64:
        return false
    for ch in value:
        if not ch in "0123456789abcdef":
            return false
    return true

static func new_token() -> String:
    return Crypto.new().generate_random_bytes(32).hex_encode()

func _seat(token: Variant) -> int:
    if _host == null or not _credential(token):
        return -1
    # Fixed-length comparison; loop over both seats without early character exit.
    var match_seat := -1
    for i in range(2):
        var delta := 0
        for j in range(64):
            delta |= token.unicode_at(j) ^ _tokens[i].unicode_at(j)
        if delta == 0:
            match_seat = i
    return match_seat

func request(raw: String) -> Dictionary:
    if raw.to_utf8_buffer().size() > MAX_REQUEST_BYTES:
        return {"ok":false,"code":"invalid_request"}
    var parser := JSON.new()
    if parser.parse(raw) != OK or not parser.data is Dictionary:
        return {"ok":false,"code":"invalid_request"}
    var data: Dictionary = parser.data
    var seat := _seat(data.get("token"))
    if seat < 0:
        return {"ok":false,"code":"unauthorized"}
    if data.get("op") == "view" and Authority.exact_keys(data, ["op","token"]):
        return {"ok":true,"view":_host.view_for(seat)}
    if data.get("op") != "submit" or not Authority.exact_keys(data, ["op","token","id","order"]):
        return {"ok":false,"code":"invalid_request"}
    if not Authority.token(data["id"]) or not data["order"] is Dictionary:
        return {"ok":false,"code":"invalid_request"}
    var body := JSON.stringify(data["order"], "", true)
    if body.to_utf8_buffer().size() > Authority.MAX_ORDER_BYTES:
        return {"ok":false,"code":"invalid_request"}
    var id: String = data["id"]
    var cache: Dictionary = _receipts[seat]
    if cache.has(id):
        var entry: Dictionary = cache[id]
        if entry["body"] != body:
            return {"ok":false,"code":"request_id_conflict"}
        return entry["reply"].duplicate(true)
    var reply: Dictionary = _host.submit(seat, body)
    # Bound replay cache per seat. Evicted accepted orders still carry stale
    # revisions and cannot be applied twice. New revision = new request ID.
    if _queues[seat].size() >= MAX_RECEIPTS:
        cache.erase(_queues[seat].pop_front())
    _queues[seat].append(id)
    cache[id] = {"body":body,"reply":reply.duplicate(true)}
    return reply

# Trusted persistence API: never expose over the client protocol. Includes
# exact replay cache so reconnect after a process restart retains receipts.
func checkpoint() -> Dictionary:
    if _host == null:
        return {}
    var result: Dictionary = _host.checkpoint()
    result["receipts"] = _receipts.duplicate(true)
    result["queues"] = _queues.duplicate(true)
    return result

func recover(record: Dictionary, tokens: Array) -> bool:
    if _host != null or not Authority.exact_keys(record, ["revision","snapshot","receipts","queues"]):
        return false
    if not Authority.whole(record["revision"], 0, Authority.MAX_REVISION) or not record["snapshot"] is String:
        return false
    if not record["receipts"] is Array or not record["queues"] is Array or record["receipts"].size()!=2 or record["queues"].size()!=2:
        return false
    for i in range(2):
        var cache: Variant = record["receipts"][i]
        var queue: Variant = record["queues"][i]
        if not cache is Dictionary or not queue is Array or queue.size()!=cache.size() or queue.size()>MAX_RECEIPTS:
            return false
        var seen: Dictionary = {}
        for id in queue:
            if not Authority.token(id) or seen.has(id) or not cache.has(id):
                return false
            seen[id]=true
            var entry: Variant = cache[id]
            if not entry is Dictionary or not Authority.exact_keys(entry, ["body","reply"]) or not entry["body"] is String:
                return false
            if entry["body"].to_utf8_buffer().size()>Authority.MAX_ORDER_BYTES or not entry["reply"] is Dictionary:
                return false
            var reply: Dictionary = entry["reply"]
            if not Authority.exact_keys(reply, ["ok","code","revision"]) or not reply["ok"] is bool or not Authority.token(reply["code"]):
                return false
            if not Authority.whole(reply["revision"], 0, int(record["revision"])):
                return false
    if not provision(record["snapshot"], tokens, int(record["revision"])):
        return false
    _receipts = record["receipts"].duplicate(true)
    _queues = record["queues"].duplicate(true)
    # JSON.parse restores numbers as floats. Keep cached receipt revision
    # identical to a live authority receipt, including its Variant type.
    for seat in range(2):
        for id in _queues[seat]:
            _receipts[seat][id]["reply"]["revision"] = int(_receipts[seat][id]["reply"]["revision"])
    return true
