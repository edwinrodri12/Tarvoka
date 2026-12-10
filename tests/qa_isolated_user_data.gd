extends RefCounted

# Test-only profile guard. The production scenes keep their normal paths,
# but a local QA process must never read or overwrite a player's profile.
static var _owned_dir: String = ""

static func begin(tag: String) -> bool:
    if not _owned_dir.is_empty() or not tag.is_valid_identifier():
        return false
    var previous := OS.get_user_data_dir().simplify_path()
    ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
    ProjectSettings.set_setting("application/config/custom_user_dir_name",
        "tarvoka-qa-%s-%s-%s" % [tag, OS.get_process_id(), Time.get_ticks_usec()])
    var candidate := OS.get_user_data_dir().simplify_path()
    var probe := ProjectSettings.globalize_path("user://profile_probe.json")
    # Fail closed if this platform caches the original profile location.
    if candidate.is_empty() or candidate == previous or probe.get_base_dir().simplify_path() != candidate:
        return false
    if DirAccess.dir_exists_absolute(candidate) or DirAccess.make_dir_absolute(candidate) != OK:
        return false
    _owned_dir = candidate
    return true

static func finish(slots: Array) -> bool:
    if _owned_dir.is_empty() or OS.get_user_data_dir().simplify_path() != _owned_dir:
        return false
    # Validate every requested file before deleting even one. Only direct
    # user:// filenames are allowed; no traversal, resource paths or trees.
    var paths: Array[String] = []
    for slot in slots:
        if not slot is String or not slot.begins_with("user://"):
            return false
        var name: String = slot.substr("user://".length())
        if name.is_empty() or name in [".",".."] or name.contains("/") or name.contains("\\"):
            return false
        for suffix in ["",".bak",".tmp"]:
            var path: String = ProjectSettings.globalize_path(slot+suffix)
            if path.get_base_dir().simplify_path() != _owned_dir:
                return false
            if not paths.has(path):
                paths.append(path)
    for path in paths:
        if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
            return false
    # Never recursively delete an unexpected directory or file.
    if DirAccess.remove_absolute(_owned_dir) != OK:
        return false
    _owned_dir = ""
    return true
