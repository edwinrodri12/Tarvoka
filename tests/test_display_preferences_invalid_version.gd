extends SceneTree

const Preferences = preload("res://scripts/ui/DisplayPreferences.gd")
const TEST_PATH := "user://tarvoka_display_preferences_invalid_version_test.cfg"

func _initialize() -> void:
    call_deferred("_run")

func _remove_config() -> void:
    if FileAccess.file_exists(TEST_PATH):
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH)) == OK)

func _run() -> void:
    _remove_config()
    var saved: Dictionary = {
        "isometric": false, "battery_saver": true,
        "minimap_enabled": false, "ai_detailed": true
    }
    assert(Preferences.save_config(saved, TEST_PATH))
    assert(Preferences.load_config(true, TEST_PATH) == saved)

    var invalid_versions: Array = [
        "1", 1.25, true, [1], {"version": 1}, Vector2i(1, 0), -1
    ]
    for invalid_version in invalid_versions:
        var config := ConfigFile.new()
        config.set_value("display", "version", invalid_version)
        for key in saved:
            config.set_value("display", key, saved[key])
        assert(config.save(TEST_PATH) == OK)
        var mobile: Dictionary = Preferences.load_config(true, TEST_PATH)
        var desktop: Dictionary = Preferences.load_config(false, TEST_PATH)
        if mobile != Preferences.defaults(true) or desktop != Preferences.defaults(false):
            push_error("Unsupported display config version must fall back: %s" % var_to_str(invalid_version))
            _remove_config()
            quit(1)
            return

    _remove_config()
    print("PASS display preference versions: valid integer v1; malformed versions fall back")
    quit()
