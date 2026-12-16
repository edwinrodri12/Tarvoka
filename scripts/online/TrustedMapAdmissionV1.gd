extends SceneTree
# Trusted private file protocol for the authored-map admission backend.
# Never return a combat snapshot or accept arbitrary resources from the map.
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size()!=2 or args[0]==args[1] or FileAccess.file_exists(args[1]):
        quit(2)
        return
    var source := FileAccess.open(args[0],FileAccess.READ)
    if source==null or source.get_length()>Maps.MAX_BYTES:
        quit(2)
        return
    var raw := source.get_as_text()
    source.close()
    var map := Maps.decode(raw)
    var valid := false
    if not map.is_empty():
        # Both starting seats must yield a serializable official battle.
        var first := Maps.start_battle(map,0)
        var second := Maps.start_battle(map,1)
        valid=not first.is_empty() and not second.is_empty()
        if valid:
            valid=not Codec.encode(first).is_empty() and not Codec.encode(second).is_empty()
    var receipt := {"ok":valid,"code":"validated" if valid else "invalid_map","digest":raw.sha256_text()}
    var target := FileAccess.open(args[1],FileAccess.WRITE)
    if target==null:
        quit(2)
        return
    target.store_string(JSON.stringify(receipt,"",true))
    target.flush()
    var err := target.get_error()
    target.close()
    quit(0 if err==OK else 2)
