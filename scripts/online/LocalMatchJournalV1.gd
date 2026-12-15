extends RefCounted
# Development journal: two alternating files, checksummed records and
# compare-before-write generation. One trusted process/writer ONLY.
# Not a replacement for a transactional production database.
const Authority = preload("res://scripts/online/MatchAuthorityV1.gd")
const MAX_BYTES := 2097152
const VERSION := 1
var _prefix: String

func _init(prefix: String) -> void:
    _prefix = prefix

func _path(slot: int) -> String:
    return _prefix + "." + str(slot) + ".json"

func _read(slot: int) -> Dictionary:
    var path := _path(slot)
    if not FileAccess.file_exists(path):
        return {}
    var file := FileAccess.open(path,FileAccess.READ)
    if file == null or file.get_length() > MAX_BYTES:
        return {}
    var raw := file.get_as_text()
    file.close()
    var parser := JSON.new()
    if parser.parse(raw) != OK or not parser.data is Dictionary:
        return {}
    var envelope: Dictionary = parser.data
    if not Authority.exact_keys(envelope, ["version","generation","payload","sha256"]):
        return {}
    if not Authority.whole(envelope["version"],VERSION,VERSION) or not Authority.whole(envelope["generation"],0,Authority.MAX_REVISION):
        return {}
    var generation := int(envelope["generation"])
    if generation % 2 != slot or not envelope["payload"] is String or not envelope["sha256"] is String:
        return {}
    var payload: String = envelope["payload"]
    # Bind generation as well as content to catch accidental corruption.
    if (str(generation)+":"+payload).sha256_text() != envelope["sha256"]:
        return {}
    if parser.parse(payload) != OK or not parser.data is Dictionary:
        return {}
    return {"generation":generation,"record":parser.data,"sha256":envelope["sha256"]}

func load_latest() -> Dictionary:
    var a := _read(0)
    var b := _read(1)
    if a.is_empty():
        return b
    if b.is_empty():
        return a
    return a if a["generation"] > b["generation"] else b

func commit(record: Dictionary, expected: int) -> bool:
    if _prefix.is_empty() or expected < -1 or expected >= Authority.MAX_REVISION or record.is_empty():
        return false
    var latest := load_latest()
    if latest.is_empty():
        # Never silently overwrite two corrupted records as a new match.
        if expected != -1 or FileAccess.file_exists(_path(0)) or FileAccess.file_exists(_path(1)):
            return false
    elif latest["generation"] != expected:
        return false
    var generation := expected+1
    var payload := JSON.stringify(record,"",true)
    var raw := JSON.stringify({"version":VERSION,"generation":generation,
        "payload":payload,"sha256":(str(generation)+":"+payload).sha256_text()},"",true)
    if raw.to_utf8_buffer().size()>MAX_BYTES:
        return false
    var slot := generation%2
    var file := FileAccess.open(_path(slot),FileAccess.WRITE)
    if file == null:
        return false
    file.store_string(raw)
    file.flush()
    var err := file.get_error()
    file.close()
    if err != OK:
        return false
    var readback := _read(slot)
    return not readback.is_empty() and readback["generation"]==generation and readback["sha256"]==(str(generation)+":"+payload).sha256_text()
