extends RefCounted
class_name TarvokaSaveStore

const Codec = preload("res://scripts/core/SaveCodec.gd")
const DEFAULT_PATH := "user://tarvoka_battle_v1.json"
const MAX_BYTES := 262144

# The caller owns state. The previous *valid* snapshot is retained as .bak.
# A deliberate new game retires old recovery history before publishing a
# new primary, while keeping at least the latest valid checkpoint.
static func save(state: Dictionary, path: String = DEFAULT_PATH, retain_previous: bool = true) -> bool:
    if not _valid_path(path):
        return false
    var raw: String = Codec.encode(state)
    if raw.is_empty() or raw.to_utf8_buffer().size() > MAX_BYTES:
        return false

    var tmp := path + ".tmp"
    var backup := path + ".bak"
    var temp_file := FileAccess.open(tmp, FileAccess.WRITE)
    if temp_file == null:
        return false
    temp_file.store_string(raw)
    temp_file.flush()
    var write_error := temp_file.get_error()
    temp_file.close()
    var tmp_abs := ProjectSettings.globalize_path(tmp)
    var main_abs := ProjectSettings.globalize_path(path)
    var backup_abs := ProjectSettings.globalize_path(backup)
    if write_error != OK or not _verified_temporary(tmp, raw):
        DirAccess.remove_absolute(tmp_abs)
        return false

    # file_exists() also returns false on access denial. Treat only a
    # confirmed missing file as absent, never discard an unreadable save.
    var primary := _read_bounded(path)
    var existing_valid := not _decode_snapshot(primary).is_empty()
    var previous := _read_bounded(backup, not retain_previous and not existing_valid)
    if primary["error"] not in [OK, ERR_FILE_NOT_FOUND] or previous["error"] not in [OK, ERR_FILE_NOT_FOUND]:
        DirAccess.remove_absolute(tmp_abs)
        return false
    if not retain_previous:
        var reset_ok := _promote_reset(tmp_abs, main_abs, backup_abs, previous)
        if not reset_ok:
            DirAccess.remove_absolute(tmp_abs)
        return reset_ok
    if existing_valid:
        # No old backup should mask a newer valid main file.
        if previous["error"] == OK and DirAccess.remove_absolute(backup_abs) != OK:
            DirAccess.remove_absolute(tmp_abs)
            return false
        if DirAccess.rename_absolute(main_abs, backup_abs) != OK:
            DirAccess.remove_absolute(tmp_abs)
            return false
    elif primary["error"] == OK:
        # A corrupted primary must never replace a valid backup.
        # If promotion fails, load() still falls back to the previous .bak.
        if DirAccess.remove_absolute(main_abs) != OK:
            DirAccess.remove_absolute(tmp_abs)
            return false

    if DirAccess.rename_absolute(tmp_abs, main_abs) != OK:
        if existing_valid:
            DirAccess.rename_absolute(backup_abs, main_abs)
        DirAccess.remove_absolute(tmp_abs)
        return false

    return true

# Reset has a different recovery contract from ordinary rotation. Never
# publish a new campaign while an old backup is still eligible for load.
# The validated staging file is already on disk. If only the backup is
# valid, promote it to primary first; a failed rename leaves it recoverable.
# Godot 4.3 rename_absolute can overwrite an unprotected destination file.
# No new disk format or recovery marker is needed. A failed reset may retire
# the older backup, but preserves the latest valid checkpoint under normal
# single-writer filesystem rename semantics.
static func _promote_reset(tmp_abs: String, main_abs: String, backup_abs: String, previous: Dictionary) -> bool:
    if previous["error"] == OK:
        # The backup is read in full only when the primary is not valid.
        if not _decode_snapshot(previous).is_empty():
            if DirAccess.rename_absolute(backup_abs, main_abs) != OK:
                return false
        elif DirAccess.remove_absolute(backup_abs) != OK:
            return false
    # The old latest checkpoint is now the primary, if one existed.
    # Replacement does not first remove it or rotate it back into .bak.
    return DirAccess.rename_absolute(tmp_abs, main_abs) == OK

static func load(path: String = DEFAULT_PATH) -> Dictionary:
    return load_report(path)["state"]

# Metadata lets UI state when we had to recover the previous valid snapshot.
static func load_report(path: String = DEFAULT_PATH) -> Dictionary:
    if not _valid_path(path):
        return {"state": {}, "recovered": false}
    var current: Dictionary = _load_single(path)
    if not current.is_empty():
        return {"state": current, "recovered": false}
    var backup: Dictionary = _load_single(path + ".bak")
    if not backup.is_empty():
        return {"state": backup, "recovered": true}
    return {"state": {}, "recovered": false}

static func _valid_path(path: String) -> bool:
    if not path.begins_with("user://") or not path.ends_with(".json"):
        return false
    # Reject traversal and ambiguous separators before any filesystem access.
    # Nested user:// folders remain supported for legitimate save slots.
    if path.contains("\\"):
        return false
    var relative := path.substr("user://".length())
    for segment in relative.split("/"):
        if segment.is_empty() or segment == "." or segment == "..":
            return false
    return true

# Never normalize staging bytes through get_as_text(). Godot strips a
# leading BOM and can silently ignore bytes after a NUL.
static func _read_bounded(path: String, read_contents: bool = true) -> Dictionary:
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return {"error": FileAccess.get_open_error()}
    var bytes := PackedByteArray()
    if read_contents:
        var length := file.get_length()
        if length > 0 and length <= MAX_BYTES:
            bytes = file.get_buffer(length)
            if bytes.size() != length or file.get_error() != OK:
                file.close()
                return {"error": ERR_FILE_CANT_READ}
    file.close()
    return {"error": OK, "bytes": bytes}

static func _load_single(path: String) -> Dictionary:
    return _decode_snapshot(_read_bounded(path))

static func _decode_snapshot(snapshot: Dictionary) -> Dictionary:
    if snapshot["error"] != OK:
        return {}
    var bytes: PackedByteArray = snapshot["bytes"]
    if bytes.is_empty() or bytes.has(0):
        return {}
    # Godot's UTF-8 decoder can replace invalid input with U+FFFD and
    # return a parseable JSON document. Never promote that altered state
    # to primary/backup. Keep compatibility with one legacy leading BOM.
    if bytes.size() >= 3 and bytes[0] == 0xef and bytes[1] == 0xbb and bytes[2] == 0xbf:
        bytes = bytes.slice(3)
    if bytes.is_empty():
        return {}
    var text := bytes.get_string_from_utf8()
    if text.to_utf8_buffer() != bytes:
        return {}
    return Codec.decode(text)

# Verify the whole byte sequence before rotating either committed file.
# Decode the verified text too, so the portable-save authority still applies.
static func _verified_temporary(path: String, expected: String) -> bool:
    if expected.is_empty():
        return false
    var staged := _read_bounded(path)
    return staged["error"] == OK and staged["bytes"] == expected.to_utf8_buffer() and not Codec.decode(expected).is_empty()
