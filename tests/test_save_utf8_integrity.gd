extends SceneTree

const Store = preload("res://scripts/core/SaveStore.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const SLOT := "user://utf8_integrity_fixture.json"

func _initialize() -> void:
    call_deferred("_run")

func _state(identity: String, hp: int) -> Dictionary:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units := [
        {"id":identity,"faction":0,"hp":hp,"pos":Vector2i(1,2),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"b","faction":1,"hp":8,"pos":Vector2i(8,5),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    return Session.start(units,terrain)

func _write(path: String, bytes: PackedByteArray) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_buffer(bytes)
    file.close()
    assert(FileAccess.get_file_as_bytes(path) == bytes)

func _run() -> void:
    if not Storage.begin("save_utf8"):
        push_error("UTF-8 save QA requires isolated profile")
        quit(1)
        return
    var prior := _state("prior",10)
    var latest := _state("alpha",9)
    var intended := _state("next",8)
    var raw := Codec.encode(latest)
    var offset := raw.find("alpha")
    assert(offset >= 0)
    var bytes := raw.to_utf8_buffer()
    var left := bytes.slice(0,offset)
    var right := bytes.slice(offset+5)
    var corruptions := [
        PackedByteArray([0xff]),
        PackedByteArray([0x80]),
        PackedByteArray([0xc0,0xaf]),
        PackedByteArray([0xed,0xa0,0x80]),
        PackedByteArray([0xf4,0x90,0x80,0x80]),
        PackedByteArray([0xe2,0x82]),
        PackedByteArray([0]),
    ]
    for invalid in corruptions:
        assert(Store.save(prior,SLOT,false))
        assert(Store.save(latest,SLOT))
        var backup := FileAccess.get_file_as_bytes(SLOT+".bak")
        var damaged: PackedByteArray = left + invalid + right
        _write(SLOT,damaged)
        assert(Store.load_report(SLOT)=={"state":prior,"recovered":true})
        assert(FileAccess.get_file_as_bytes(SLOT)==damaged)
        assert(FileAccess.get_file_as_bytes(SLOT+".bak")==backup)
        # The damaged primary must never replace the valid backup.
        assert(Store.save(intended,SLOT))
        assert(Store.load(SLOT)==intended)
        assert(FileAccess.get_file_as_bytes(SLOT+".bak")==backup)
        # A damaged backup must not become a recovery candidate either.
        _write(SLOT+".bak",damaged)
        _write(SLOT,PackedByteArray([0xff]))
        assert(Store.load_report(SLOT)=={"state":{},"recovered":false})

    # Real U+FFFD is a legitimate character, not evidence of corruption.
    # Valid 2/3/4-byte characters and a single historical BOM must survive.
    var bom := PackedByteArray([0xef,0xbb,0xbf])
    for identity in ["Águila","漢字","unidad🚀","unidad�"]:
        var state := _state(identity,9)
        var encoded := Codec.encode(state).to_utf8_buffer()
        assert(not encoded.is_empty())
        for prefix in [PackedByteArray(),bom]:
            _write(SLOT,prefix+encoded)
            assert(Store.load_report(SLOT)=={"state":state,"recovered":false})
            assert(FileAccess.get_file_as_bytes(SLOT)==prefix+encoded)
    assert(Storage.finish([SLOT]))
    print("PASS strict UTF-8 save integrity: seven damaged byte sequences, primary/backup recovery, four valid Unicode IDs and legacy BOM")
    quit(0)
