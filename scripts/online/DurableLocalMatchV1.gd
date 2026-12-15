extends RefCounted
# Local durable wrapper; the socket adapter sees only request().
# Every changed receipt/state is checkpointed before replying. No client
# gets the authoritative save, file paths, credentials or journal metadata.
const Gateway = preload("res://scripts/online/LocalMatchGatewayV1.gd")
const Journal = preload("res://scripts/online/LocalMatchJournalV1.gd")
var _gateway = null
var _journal = null
var _tokens: Array = []
var _generation := -1
var _blocked := false

func create(prefix: String, snapshot: String, tokens: Array) -> bool:
    if _gateway != null or _blocked or prefix.is_empty():
        return false
    var candidate = Gateway.new()
    if not candidate.provision(snapshot,tokens):
        return false
    var journal = Journal.new(prefix)
    if not journal.commit(candidate.checkpoint(),-1):
        return false
    _gateway = candidate
    _journal = journal
    _tokens = tokens.duplicate()
    _generation = 0
    return true

func recover(prefix: String, tokens: Array) -> bool:
    if _gateway != null or _blocked or prefix.is_empty():
        return false
    var journal = Journal.new(prefix)
    var latest: Dictionary = journal.load_latest()
    if latest.is_empty():
        return false
    var candidate = Gateway.new()
    if not candidate.recover(latest["record"],tokens):
        return false
    _gateway = candidate
    _journal = journal
    _tokens = tokens.duplicate()
    _generation = latest["generation"]
    return true

func checkpoint() -> Dictionary:
    return _gateway.checkpoint() if _gateway != null else {}

func request(raw: String) -> Dictionary:
    if _gateway == null or _blocked:
        return {"ok":false,"code":"unavailable"}
    var old: Dictionary = _gateway.checkpoint()
    var candidate = Gateway.new()
    if not candidate.recover(old,_tokens):
        _blocked = true
        return {"ok":false,"code":"unavailable"}
    var reply: Dictionary = candidate.request(raw)
    var next: Dictionary = candidate.checkpoint()
    if next == old:
        return reply
    if not _journal.commit(next,_generation):
        # An ambiguous disk failure cannot safely be retried in this process.
        # Restart/recover from the last complete checksum-validated generation.
        _blocked = true
        return {"ok":false,"code":"unavailable"}
    _generation += 1
    _gateway = candidate
    return reply
