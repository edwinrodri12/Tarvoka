extends SceneTree

const Preferences = preload("res://scripts/ui/DisplayPreferences.gd")
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const PATH := "user://display_atomic_test.cfg"
const OLD := {"isometric":true,"battery_saver":false,"minimap_enabled":true,"ai_detailed":false}
const NEW := {"isometric":false,"battery_saver":true,"minimap_enabled":false,"ai_detailed":true}

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Storage.begin("display_atomic"):
        push_error("Atomic display test requires isolated profile")
        quit(1)
        return
    var target := ProjectSettings.globalize_path(PATH)
    var temp := target + ".tmp"
    assert(Preferences.save_config(OLD,PATH))
    assert(Preferences.load_config(false,PATH) == OLD)
    var original := FileAccess.get_file_as_bytes(PATH)
    assert(not original.is_empty())
    assert(not FileAccess.file_exists(PATH+".tmp"))

    # Blocking staging must leave the complete previous profile untouched.
    assert(DirAccess.make_dir_absolute(temp)==OK)
    assert(not Preferences.save_config(NEW,PATH))
    assert(FileAccess.get_file_as_bytes(PATH)==original)
    assert(Preferences.load_config(false,PATH)==OLD)
    assert(DirAccess.remove_absolute(temp)==OK)

    # A writable parent directory must not let a caller replace an
    # unreadable committed configuration. Real permission test on POSIX.
    if OS.get_name() in ["Linux","macOS"]:
        var permissions := FileAccess.get_unix_permissions(target)
        assert(FileAccess.set_unix_permissions(target,0)==OK)
        var readable := FileAccess.open(PATH,FileAccess.READ)
        if readable == null:
            var accepted := Preferences.save_config(NEW,PATH)
            assert(FileAccess.set_unix_permissions(target,permissions)==OK)
            assert(not accepted)
            assert(FileAccess.get_file_as_bytes(PATH)==original)
            assert(not FileAccess.file_exists(PATH+".tmp"))
            print("PASS unreadable display profile: exact previous bytes preserved")
        else:
            readable.close()
            assert(FileAccess.set_unix_permissions(target,permissions)==OK)
            print("SKIP unreadable display profile: process can read mode 000")

    # An interrupted old staging file is never used by the loader.
    var interrupted := FileAccess.open(PATH+".tmp",FileAccess.WRITE)
    assert(interrupted!=null)
    interrupted.store_string("[display]\nversion=")
    interrupted.close()
    assert(Preferences.load_config(false,PATH)==OLD)
    assert(Preferences.save_config(NEW,PATH))
    assert(Preferences.load_config(true,PATH)==NEW)
    assert(not FileAccess.file_exists(PATH+".tmp"))

    # Reject aliases even if they resolve to the real committed file.
    var committed := FileAccess.get_file_as_bytes(PATH)
    for alias in ["user://./display_atomic_test.cfg",
            "user://other/../display_atomic_test.cfg",
            "user:///display_atomic_test.cfg",
            "user://other\\display_atomic_test.cfg",
            "res://display_atomic_test.cfg",
            "user://display_atomic_test.cfg.tmp"]:
        assert(not Preferences.save_config(OLD,alias))
        assert(Preferences.load_config(false,alias)==Preferences.defaults(false))
        assert(FileAccess.get_file_as_bytes(PATH)==committed)

    # Directory at target is a real write failure, not a reason to delete it.
    var blocked := "user://blocked_display.cfg"
    var blocked_abs := ProjectSettings.globalize_path(blocked)
    assert(DirAccess.make_dir_absolute(blocked_abs)==OK)
    assert(not Preferences.save_config(OLD,blocked))
    assert(DirAccess.dir_exists_absolute(blocked_abs))
    assert(not FileAccess.file_exists(blocked+".tmp"))
    assert(DirAccess.remove_absolute(blocked_abs)==OK)

    # Nested legitimate slots remain independent.
    var nested_dir := ProjectSettings.globalize_path("user://nested_display")
    assert(DirAccess.make_dir_absolute(nested_dir)==OK)
    var nested := "user://nested_display/settings.cfg"
    assert(Preferences.save_config(OLD,nested))
    assert(Preferences.load_config(false,nested)==OLD)
    assert(FileAccess.get_file_as_bytes(PATH)==committed)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(nested))==OK)
    assert(DirAccess.remove_absolute(nested_dir)==OK)

    var legacy := OLD.duplicate()
    legacy.erase("ai_detailed")
    assert(Preferences.save_config(legacy,PATH))
    assert(Preferences.load_config(false,PATH)==OLD)
    assert(not legacy.has("ai_detailed"))
    assert(Storage.finish([PATH,blocked]))
    print("PASS atomic display preferences: blocked staging, stale staging, aliases, directory target, nested slot and legacy")
    quit(0)
