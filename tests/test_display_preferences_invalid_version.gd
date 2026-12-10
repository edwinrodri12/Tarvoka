extends SceneTree

const Preferences = preload("res://scripts/ui/DisplayPreferences.gd")
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const TEST_PATH := "user://tarvoka_display_preferences_invalid_version_test.cfg"

func _initialize() -> void:
    call_deferred("_run")

func _remove_config() -> void:
    if FileAccess.file_exists(TEST_PATH):
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH)) == OK)

func _run() -> void:
    if not Storage.begin("display_schema"):
        push_error("Display schema test requires an isolated QA profile")
        quit(1)
        return
    assert(not FileAccess.file_exists(TEST_PATH))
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
            Storage.finish([TEST_PATH])
            quit(1)
            return

    print("PASS display preference versions: valid integer v1; malformed versions fall back")
    _check_boolean_schema(saved)
    if not Storage.finish([TEST_PATH]):
        push_error("Display schema test could not clean its isolated profile")
        quit(1)
        return
    quit(0)


# Exercise all boolean combinations, and the independence of each setting
# when a valid-version config contains an absent or wrongly typed value.
func _check_boolean_schema(saved: Dictionary) -> void:
    var fields: Array = Preferences.FIELDS
    assert(fields.size() == 4)
    var valid_count := 0
    for mask in range(16):
        var values: Dictionary = {}
        for i in range(fields.size()):
            values[fields[i]] = bool(mask & (1 << i))
        var frozen: Dictionary = values.duplicate(true)
        assert(Preferences.save_config(values,TEST_PATH))
        var committed := FileAccess.get_file_as_string(TEST_PATH)
        assert(not committed.is_empty())
        assert(Preferences.load_config(false,TEST_PATH) == frozen)
        assert(Preferences.load_config(true,TEST_PATH) == frozen)
        assert(values == frozen and FileAccess.get_file_as_string(TEST_PATH) == committed)
        valid_count += 1

    var invalid: Array = [0,1,1.0,"true",[],{},Vector2i(1,0)]
    var read_count := 0
    for field in fields:
        # null removes the key in ConfigFile; the other seven are
        # deliberately not booleans. The other fields must survive.
        for value in invalid + [null]:
            var config := ConfigFile.new()
            config.set_value("display","version",Preferences.VERSION)
            for key in fields:
                config.set_value("display",key,saved[key])
            config.set_value("display",field,value)
            assert(config.save(TEST_PATH) == OK)
            var contents := FileAccess.get_file_as_string(TEST_PATH)
            for mobile in [false,true]:
                var expected: Dictionary = saved.duplicate(true)
                expected[field] = Preferences.defaults(mobile)[field]
                assert(Preferences.load_config(mobile,TEST_PATH) == expected)
                assert(FileAccess.get_file_as_string(TEST_PATH) == contents)
                read_count += 1

    # An invalid request cannot overwrite the last valid configuration.
    assert(Preferences.save_config(saved,TEST_PATH))
    var baseline := FileAccess.get_file_as_string(TEST_PATH)
    var write_count := 0
    for field in fields:
        for value in invalid:
            var rejected: Dictionary = saved.duplicate(true)
            rejected[field] = value
            var frozen: Dictionary = rejected.duplicate(true)
            assert(not Preferences.save_config(rejected,TEST_PATH))
            assert(rejected == frozen)
            assert(FileAccess.get_file_as_string(TEST_PATH) == baseline)
            assert(Preferences.load_config(true,TEST_PATH) == saved)
            write_count += 1
    for field in ["isometric","battery_saver","minimap_enabled"]:
        var incomplete: Dictionary = saved.duplicate(true)
        incomplete.erase(field)
        assert(not Preferences.save_config(incomplete,TEST_PATH))
        assert(FileAccess.get_file_as_string(TEST_PATH) == baseline)
        write_count += 1
    # Backward compatibility: old callers may omit only ai_detailed.
    var legacy: Dictionary = saved.duplicate(true)
    legacy.erase("ai_detailed")
    var expected: Dictionary = saved.duplicate(true)
    expected["ai_detailed"] = false
    assert(Preferences.save_config(legacy,TEST_PATH))
    assert(not legacy.has("ai_detailed"))
    assert(Preferences.load_config(false,TEST_PATH) == expected)
    assert(Preferences.load_config(true,TEST_PATH) == expected)
    assert(valid_count == 16 and read_count == 64 and write_count == 31)
    print("PASS display schema matrix: 16 boolean states, 64 isolated field fallbacks, 31 rejected writes and legacy compatibility")
