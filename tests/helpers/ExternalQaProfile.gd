extends RefCounted

# Test-only guard for a user:// profile selected BEFORE renderer startup.
# Do not redirect ProjectSettings or remove directories while GLES3 is
# running: shader cache writes can continue through engine shutdown.
static var _verified_dir: String = ""

static func begin(slots: Array) -> bool:
    if not _verified_dir.is_empty():
        return false
    var profile := OS.get_environment("TARVOKA_QA_PROFILE").simplify_path()
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user_data := OS.get_user_data_dir().simplify_path()
    var physical := ProjectSettings.globalize_path("user://qa_profile_probe.tmp").simplify_path()
    if profile.is_empty() or not profile.is_absolute_path() or data != profile.path_join("data"):
        return false
    if not user_data.begins_with(data + "/") or physical.get_base_dir() != user_data:
        return false
    if not DirAccess.dir_exists_absolute(user_data):
        return false
    # Require all known production and fixture files to be absent before
    # the first live scene can restore or mutate state.
    for slot in slots:
        if not slot is String or not slot.begins_with("user://"):
            return false
        var filename: String = slot.substr("user://".length())
        if filename.is_empty() or filename in [".",".."] or filename.contains("/") or filename.contains("\\"):
            return false
        for suffix in ["",".bak",".tmp"]:
            var path: String = ProjectSettings.globalize_path(slot+suffix).simplify_path()
            if path.get_base_dir() != user_data or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
                return false
    _verified_dir = user_data
    return true

static func finish() -> bool:
    if _verified_dir.is_empty() or OS.get_user_data_dir().simplify_path() != _verified_dir:
        return false
    # The parent launcher owns disposal after the complete engine exit.
    # Leave GPU caches, logs and test files inside that disposable profile.
    _verified_dir = ""
    return true
