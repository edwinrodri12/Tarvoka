extends SceneTree

# Executed in a separate process with the same environment as the test.
# Refuse to run the test unless the actual Godot user:// resolves inside
# the runner's newly allocated data directory.
func _initialize() -> void:
    var profile := OS.get_environment("TARVOKA_QA_PROFILE").simplify_path()
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user_data := OS.get_user_data_dir().simplify_path()
    var probe_path := ProjectSettings.globalize_path("user://qa_profile_probe.tmp").simplify_path()
    if profile.is_empty() or not profile.is_absolute_path() or data != profile.path_join("data") or not user_data.begins_with(data + "/") or probe_path.get_base_dir() != user_data:
        push_error("QA profile probe: actual user data is outside the disposable profile")
        quit(1)
        return
    var file := FileAccess.open("user://qa_profile_probe.tmp",FileAccess.WRITE)
    if file == null:
        push_error("QA profile probe: disposable user data is not writable")
        quit(1)
        return
    file.store_string("isolated")
    file.close()
    if FileAccess.get_file_as_string("user://qa_profile_probe.tmp") != "isolated" or DirAccess.remove_absolute(probe_path) != OK:
        push_error("QA profile probe: read or cleanup failed")
        quit(1)
        return
    print("PASS isolated QA profile probe")
    quit(0)
