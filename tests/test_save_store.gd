extends SceneTree

const Store = preload("res://scripts/core/SaveStore.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _initialize() -> void:
    var root := "user://tarvoka_save_store_test_" + str(OS.get_process_id()) + "_" + str(Time.get_ticks_usec())
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(root)) == OK)
    var path := root + "/battle.json"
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
    var folder := root + "/path_guard"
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
        folder + "/../path_guard/slot.json",
        "user://./" + folder.substr("user://".length()) + "/slot.json",
        folder + "\\slot.json"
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
    _check_interrupted_writes(state,root)
    _check_staged_snapshot_identity(state,root)
    _check_recovery_matrix(state,root)
    _check_missing_roster(state,root)
    _check_binary_corruption(state,root)
    _check_unreadable_checkpoints(state,root)
    for suffix in ["",".bak",".tmp"]:
        if FileAccess.file_exists(path+suffix):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix)) == OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(root)) == OK)
    print("PASS save store: roundtrip, rejected invalid state/path, malformed and missing file")
    quit(0)

# Use actual filesystem failures rather than mocking a successful write.
# A unique nested fixture also verifies that slots cannot affect each other.
func _write_fixture(path: String, contents: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_string(contents)
    file.close()

func _check_interrupted_writes(initial: Dictionary, root: String) -> void:
    var folder := root + "/recovery"
    var path := folder + "/battle.json"
    var manual := folder + "/manual.json"
    var tmp := path + ".tmp"
    var backup := path + ".bak"
    assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) == OK)
    var next: Dictionary = initial.duplicate(true)
    next["units"][0]["hp"] = 9
    var newest: Dictionary = initial.duplicate(true)
    newest["units"][0]["hp"] = 8
    assert(Store.save(initial,manual))
    assert(Store.save(initial,path))
    var checked := 0

    # A directory occupying the temporary file path prevents a write.
    # The valid primary must remain untouched.
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(tmp)) == OK)
    assert(not Store.save(next,path))
    assert(Store.load_report(path) == {"state":initial,"recovered":false})
    assert(not FileAccess.file_exists(backup))
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp)) == OK)
    checked += 1

    # A nonempty directory occupying the backup path prevents rotation.
    # The old primary and the independent manual save must survive.
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(backup)) == OK)
    _write_fixture(backup+"/marker.txt","do not remove")
    assert(not Store.save(next,path))
    assert(Store.load_report(path) == {"state":initial,"recovered":false})
    assert(FileAccess.file_exists(backup+"/marker.txt"))
    assert(not FileAccess.file_exists(tmp))
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(backup+"/marker.txt")) == OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(backup)) == OK)
    checked += 1

    assert(Store.save(next,path))
    assert(Store.load_report(path) == {"state":next,"recovered":false})
    # A crash can leave a valid temporary file and no primary after
    # rotation. Recover the committed backup, never the unpromoted file.
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
    assert(Store.save(newest,folder+"/unpromoted.json"))
    assert(DirAccess.rename_absolute(ProjectSettings.globalize_path(folder+"/unpromoted.json"),ProjectSettings.globalize_path(tmp)) == OK)
    assert(Store.load_report(path) == {"state":initial,"recovered":true})
    checked += 1

    # Oversized or malformed primaries cannot replace a good backup.
    _write_fixture(path," ".repeat(Store.MAX_BYTES+1))
    assert(Store.load_report(path) == {"state":initial,"recovered":true})
    checked += 1
    _write_fixture(path,"{broken")
    assert(Store.load_report(path) == {"state":initial,"recovered":true})
    checked += 1
    assert(Store.save(newest,path))
    assert(Store.load_report(path) == {"state":newest,"recovered":false})
    _write_fixture(path,"{broken again")
    assert(Store.load_report(path) == {"state":initial,"recovered":true})
    checked += 1

    # An intentional new game drops the previous recovery history.
    assert(Store.save(next,path,false))
    assert(not FileAccess.file_exists(backup))
    assert(Store.load_report(path) == {"state":next,"recovered":false})
    _write_fixture(path,"{broken new game")
    assert(Store.load_report(path) == {"state":{},"recovered":false})
    assert(Store.load(manual) == initial)
    checked += 1
    for slot in [path,manual]:
        for suffix in ["",".bak",".tmp"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(slot+suffix))
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK)
    assert(checked == 7)
    print("PASS save recovery interruption: seven filesystem scenarios, independent manual save preserved")

func _check_staged_snapshot_identity(initial: Dictionary, root: String) -> void:
    var folder := root + "/staged_identity"
    var path := folder + "/battle.json"
    var backup := path + ".bak"
    var staged := path + ".tmp"
    assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) == OK)
    var current: Dictionary = initial.duplicate(true)
    current["units"][0]["hp"] = 9
    var intended: Dictionary = initial.duplicate(true)
    intended["units"][0]["hp"] = 8
    assert(Store.save(initial,path) and Store.save(current,path))
    var expected: String = Codec.encode(intended)
    var committed: String = Codec.encode(current)
    var prior: String = Codec.encode(initial)
    assert(not expected.is_empty() and expected != committed and expected != prior)
    var checked := 0
    # Missing staging file must not validate.
    assert(not Store._verified_temporary(staged,expected))
    checked += 1
    # The previous verifier would accept either valid but wrong snapshot.
    for text in [committed,prior,expected+" ",expected.substr(0,expected.length()-1),"{broken"," ".repeat(Store.MAX_BYTES+1),""]:
        _write_fixture(staged,text)
        assert(not Store._verified_temporary(staged,expected))
        assert(Store.load_report(path) == {"state":current,"recovered":false})
        assert(Store._load_single(backup) == initial)
        checked += 1
    _write_fixture(staged,expected)
    assert(Store._verified_temporary(staged,expected))
    assert(not Store._verified_temporary(staged,""))
    assert(Store.load_report(path) == {"state":current,"recovered":false})
    assert(Store._load_single(backup) == initial)
    checked += 2
    # Equality alone is not sufficient: a forged expected string must
    # still be rejected by the codec's authority.
    _write_fixture(staged,"{broken")
    assert(not Store._verified_temporary(staged,"{broken"))
    checked += 1
    assert(Store.save(intended,path))
    assert(Store.load_report(path) == {"state":intended,"recovered":false})
    assert(Store._load_single(backup) == current)
    assert(not FileAccess.file_exists(staged))
    checked += 1
    for suffix in ["",".bak",".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK)
    assert(checked == 12)
    print("PASS staged save identity: 12 filesystem checks, wrong valid snapshots rejected before rotation")


# Model crash leftovers independently of Store.save, so no writer can
# normalize the malformed fixtures before the reader is exercised.
func _check_recovery_matrix(initial: Dictionary, root: String) -> void:
    var path := root + "/matrix.json"
    var current: Dictionary = initial.duplicate(true)
    current["units"][0]["hp"] = 9
    var uncommitted: Dictionary = initial.duplicate(true)
    uncommitted["units"][0]["hp"] = 8
    var prior_raw: String = Codec.encode(initial)
    var current_raw: String = Codec.encode(current)
    var staged_raw: String = Codec.encode(uncommitted)
    assert(not prior_raw.is_empty() and not current_raw.is_empty() and not staged_raw.is_empty())
    var incompatible: Dictionary = JSON.parse_string(current_raw)
    incompatible["version"] = 999
    var primary_cases: Array = [null,current_raw,current_raw.substr(0,current_raw.length()-1),
        JSON.stringify(incompatible)," ".repeat(Store.MAX_BYTES+1)]
    var backup_cases: Array = [null,prior_raw,"{broken",JSON.stringify(incompatible)]
    var staged_cases: Array = [null,staged_raw]
    var checked := 0
    for primary in primary_cases:
        for backup in backup_cases:
            for staged in staged_cases:
                var fixtures: Array = [primary,backup,staged]
                var suffixes: Array[String] = ["",".bak",".tmp"]
                for i in range(suffixes.size()):
                    var fixture_path: String = path + suffixes[i]
                    if FileAccess.file_exists(fixture_path):
                        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path)) == OK)
                    if fixtures[i] != null:
                        _write_fixture(fixture_path,str(fixtures[i]))
                var expected: Dictionary = {}
                var recovered := false
                if primary is String and primary == current_raw:
                    expected = current
                elif backup is String and backup == prior_raw:
                    expected = initial
                    recovered = true
                assert(Store.load_report(path) == {"state":expected,"recovered":recovered})
                assert(Store.load(path) == expected)
                # Returned snapshots must not alias a later read or modify
                # any of the three on-disk files (including stale staging).
                var detached: Dictionary = Store.load(path)
                if not detached.is_empty():
                    detached["units"][0]["hp"] = 1
                    assert(Store.load(path) == expected)
                for i in range(suffixes.size()):
                    var fixture_path: String = path + suffixes[i]
                    assert(FileAccess.file_exists(fixture_path) == (fixtures[i] != null))
                    if fixtures[i] != null:
                        assert(FileAccess.get_file_as_string(fixture_path) == fixtures[i])
                checked += 1
    for suffix in ["",".bak",".tmp"]:
        if FileAccess.file_exists(path+suffix):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix)) == OK)
    assert(checked == 40)
    print("PASS save recovery matrix: 40 primary/backup/staging combinations, read-only recovery")


func _check_missing_roster(initial: Dictionary, root: String) -> void:
    var path := root + "/roster.json"
    var empty := initial.duplicate(true)
    empty["units"].clear()
    assert(Store.save(initial,path))
    assert(not Store.save(empty,path))
    assert(not FileAccess.file_exists(path + ".bak"))
    var terminal := initial.duplicate(true)
    terminal["units"][1]["hp"] = 0
    terminal["winner"] = 0
    assert(Store.save(terminal,path))
    assert(Store.load(path) == terminal)
    # Mutual elimination retains both records and the established -1 winner.
    var mutual := terminal.duplicate(true)
    mutual["units"][0]["hp"] = 0
    mutual["winner"] = -1
    assert(Codec.decode(Codec.encode(mutual)) == mutual)
    var damaged: Dictionary = JSON.parse_string(Codec.encode(initial))
    damaged["units"] = []
    _write_fixture(path,JSON.stringify(damaged))
    assert(Store.load_report(path) == {"state":initial,"recovered":true})
    assert(Store.save(terminal,path))
    assert(Store._load_single(path + ".bak") == initial)
    for suffix in ["",".bak"]:
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix)) == OK)
    print("PASS missing roster: refused empty army, recovered prior save and preserved terminal casualties")


# get_as_text() can discard a BOM or truncate at a NUL. A valid prefix
# alone must never certify the bytes that are about to replace a save.
func _check_binary_corruption(initial: Dictionary, root: String) -> void:
    var slot := root + "/binary.json"
    var current: Dictionary = initial.duplicate(true)
    current["units"][0]["id"] = "Águila"
    var raw: String = Codec.encode(current)
    var encoded := raw.to_utf8_buffer()
    var bom := PackedByteArray([0xef,0xbb,0xbf])
    assert(Store.save(initial,slot) and Store.save(current,slot))
    assert(Store._verified_temporary(slot,raw))
    for damaged in [encoded + PackedByteArray([0]),encoded + PackedByteArray([0,65]),bom + encoded]:
        var file := FileAccess.open(slot,FileAccess.WRITE)
        assert(file != null)
        file.store_buffer(damaged)
        file.close()
        assert(not Store._verified_temporary(slot,raw))
        if damaged.has(0):
            assert(Store.load_report(slot) == {"state":initial,"recovered":true})
        else:
            # Existing UTF-8 documents with a leading BOM remain readable.
            assert(Store.load_report(slot) == {"state":current,"recovered":false})
    for suffix in ["",".bak"]:
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(slot + suffix)) == OK)
    print("PASS save byte integrity: exact UTF-8 staging, NUL damage recovers backup, legacy BOM readable")


# Real permission changes stay in this suite's private fixture directory.
# A privileged runner may bypass mode 000; do not claim coverage in that case.
func _check_unreadable_checkpoints(initial: Dictionary, root: String) -> void:
    if OS.get_name() not in ["Linux","macOS"]:
        return
    var path := root + "/access.json"
    var backup := path + ".bak"
    var latest := initial.duplicate(true)
    latest["units"][0]["hp"] = 9
    var intended := initial.duplicate(true)
    intended["units"][0]["hp"] = 8
    var checked := 0
    for blocked in [path,backup]:
        for retain in [true,false]:
            assert(Store.save(initial,path,false) and Store.save(latest,path))
            var primary_bytes := FileAccess.get_file_as_bytes(path)
            var backup_bytes := FileAccess.get_file_as_bytes(backup)
            var absolute := ProjectSettings.globalize_path(blocked)
            var permissions := FileAccess.get_unix_permissions(absolute)
            assert(FileAccess.set_unix_permissions(absolute,0) == OK)
            if FileAccess.open(blocked,FileAccess.READ) != null:
                assert(FileAccess.set_unix_permissions(absolute,permissions) == OK)
                print("SKIP unreadable checkpoints: process can read mode 000")
                break
            var report: Dictionary = Store.load_report(path)
            var saved: bool = Store.save(intended,path,retain)
            assert(FileAccess.set_unix_permissions(absolute,permissions) == OK)
            assert(report == {"state":initial if blocked == path else latest,"recovered":blocked == path})
            assert(not saved and not FileAccess.file_exists(path+".tmp"))
            assert(FileAccess.get_file_as_bytes(path) == primary_bytes)
            assert(FileAccess.get_file_as_bytes(backup) == backup_bytes)
            assert(Store.save(intended,path,retain))
            assert(Store.load(path) == intended)
            assert(FileAccess.file_exists(backup) == retain)
            if retain:
                assert(Store._load_single(backup) == latest)
            checked += 1
    for slot in [path,backup]:
        if FileAccess.file_exists(slot):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(slot)) == OK)
    if checked == 4:
        print("PASS unreadable checkpoints: four refused writes, exact files preserved and retries succeed")
