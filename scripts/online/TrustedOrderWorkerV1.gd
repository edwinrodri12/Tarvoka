extends SceneTree
# Trusted one-shot development worker. Never accepts client paths or identity.
# Input/output live in a private directory created by the backend adapter.
const Authority = preload("res://scripts/online/MatchAuthorityV1.gd")
const MAX_SNAPSHOT_BYTES := 1048576
const MAX_FILE_BYTES := 6291456

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size()!=2 or args[0]==args[1] or FileAccess.file_exists(args[1]):
        quit(2)
        return
    var input := FileAccess.open(args[0],FileAccess.READ)
    if input==null or input.get_length()>MAX_FILE_BYTES:
        quit(2)
        return
    var parser := JSON.new()
    var raw := input.get_as_text()
    input.close()
    if parser.parse(raw)!=OK or not parser.data is Dictionary:
        quit(2)
        return
    var data: Dictionary = parser.data
    var view_only: bool = Authority.exact_keys(data,["snapshot","seat","revision","op"]) and data.get("op")=="view"
    if not view_only and not Authority.exact_keys(data,["snapshot","seat","revision","order"]):
        quit(2)
        return
    if not data["snapshot"] is String or data["snapshot"].to_utf8_buffer().size()>MAX_SNAPSHOT_BYTES or not Authority.whole(data["seat"],0,1) or not Authority.whole(data["revision"],0,Authority.MAX_REVISION):
        quit(2)
        return
    if not view_only and (not data["order"] is String or data["order"].to_utf8_buffer().size()>Authority.MAX_ORDER_BYTES):
        quit(2)
        return
    var host := Authority.new()
    if not host.restore(data["snapshot"],int(data["revision"])):
        quit(2)
        return
    var result: Dictionary = {"ok":true,"view":host.view_for(int(data["seat"]))} if view_only else host.submit(int(data["seat"]),data["order"])
    if not view_only and result.get("ok",false):
        var checkpoint := host.checkpoint()
        var snapshot: String = checkpoint.get("snapshot","")
        if snapshot.is_empty() or snapshot.to_utf8_buffer().size()>MAX_SNAPSHOT_BYTES:
            quit(2)
            return
        result["snapshot"] = snapshot
    var output := FileAccess.open(args[1],FileAccess.WRITE)
    if output==null:
        quit(2)
        return
    output.store_string(JSON.stringify(result,"",true))
    output.flush()
    var err := output.get_error()
    output.close()
    quit(0 if err==OK else 2)
