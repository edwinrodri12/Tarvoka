extends SceneTree

const Store = preload("res://scripts/core/SaveStore.gd")
const Session = preload("res://scripts/core/BattleSession.gd")

func _initialize() -> void:
    var path := "user://tarvoka_test_save.json"
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units := [
        {"id":"a","faction":0,"hp":10,"pos":Vector2i(1,2),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"b","faction":1,"hp":8,"pos":Vector2i(8,5),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    var state: Dictionary = Session.start(units, terrain)
    assert(Store.save(state, path))
    assert(Store.load(path) == state)
    assert(not Store.save({}, path))
    assert(Store.load(path) == state)
    assert(not Store.save(state, "res://unsafe.json"))
    assert(Store.load("res://unsafe.json").is_empty())
    # Check aliases of an EXISTING save, not just nonexistent paths:
    # a rejected read must not expose it and a rejected write must not
    # replace it or create a backup. All fixtures stay inside user://.
    var folder := "user://tarvoka_path_guard_test"
    assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) == OK)
    var nested := folder + "/slot.json"
    for suffix in ["", ".bak", ".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(nested + suffix))
    assert(Store.save(state,nested))
    assert(Store.load(nested) == state)
    var changed: Dictionary = state.duplicate(true)
    changed["units"][0]["hp"] = 9
    var aliases: Array[String] = [
        folder + "/./slot.json",
        folder + "//slot.json",
        folder + "/../tarvoka_path_guard_test/slot.json",
        "user://./tarvoka_path_guard_test/slot.json",
        "user://tarvoka_path_guard_test\\slot.json"
    ]
    for alias in aliases:
        assert(not Store.save(changed,alias))
        assert(Store.load(alias).is_empty())
        assert(Store.load_report(alias) == {"state":{},"recovered":false})
        assert(Store.load(nested) == state)
        assert(not FileAccess.file_exists(nested + ".bak"))
        assert(not FileAccess.file_exists(nested + ".tmp"))
    # Legitimate nested save slots keep the existing backup contract.
    assert(Store.save(changed,nested))
    assert(Store.load(nested) == changed)
    assert(FileAccess.file_exists(nested + ".bak"))
    for suffix in ["", ".bak", ".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(nested + suffix))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
    var file := FileAccess.open(path, FileAccess.WRITE)
    assert(file != null)
    file.store_string("invalid json")
    file.close()
    assert(Store.load(path).is_empty())
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    assert(Store.load(path).is_empty())
    print("PASS save store: roundtrip, rejected invalid state/path, malformed and missing file")
    quit(0)
