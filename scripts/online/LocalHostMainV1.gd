extends SceneTree
# Explicit development entry point, never the Android/main game entry point.
# godot --headless --path . --script res://scripts/online/LocalHostMainV1.gd -- <trusted-config.json>
const Authority = preload("res://scripts/online/MatchAuthorityV1.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Durable = preload("res://scripts/online/DurableLocalMatchV1.gd")
const Server = preload("res://scripts/online/LoopbackMatchServerV1.gd")
const MAX_CONFIG_BYTES := 131072
var _server = Server.new()

func _initialize() -> void:
    call_deferred("_boot")

func _fail() -> void:
    # Never print input, paths, raw snapshots or tokens.
    print("ONLINE_HOST_START_FAILED")
    quit(2)

func _boot() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size()!=1:
        _fail()
        return
    var file := FileAccess.open(args[0],FileAccess.READ)
    if file==null or file.get_length()>MAX_CONFIG_BYTES:
        _fail()
        return
    var parser := JSON.new()
    var raw := file.get_as_text()
    file.close()
    if parser.parse(raw)!=OK or not parser.data is Dictionary:
        _fail()
        return
    var config: Dictionary = parser.data
    if not config.get("mode") is String or config["mode"] not in ["create","recover"]:
        _fail()
        return
    var required := ["mode","port","journal_prefix","tokens"]
    if config["mode"]=="create":
        required.append("map")
    if not Authority.exact_keys(config,required):
        _fail()
        return
    if not Authority.whole(config["port"],1024,65535) or not config["journal_prefix"] is String or config["journal_prefix"].is_empty() or not config["tokens"] is Array:
        _fail()
        return
    var durable = Durable.new()
    var ok := false
    if config["mode"]=="create":
        if not config["map"] is Dictionary:
            _fail()
            return
        var document := Maps.decode(Maps.encode(config["map"]))
        var state := Maps.start_battle(document)
        if not state.is_empty():
            ok = durable.create(config["journal_prefix"],Codec.encode(state),config["tokens"])
    else:
        ok = durable.recover(config["journal_prefix"],config["tokens"])
    if not ok or not _server.start(durable,int(config["port"])):
        _fail()
        return
    process_frame.connect(_server.tick)
    print("ONLINE_HOST_READY")
