extends SceneTree
# Private development mailbox worker. Its directory comes from the trusted
# parent process, not an Android client. Every job restores fresh authority.
const Core = preload("res://scripts/online/TrustedOrderCoreV1.gd")
const Authority = preload("res://scripts/online/MatchAuthorityV1.gd")
var _root: String
var _failed := false

func _initialize() -> void:
    call_deferred("_boot")

func _fail() -> void:
    _failed = true
    quit(2)

func _boot() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size()!=1 or not args[0].is_absolute_path() or not DirAccess.dir_exists_absolute(args[0]):
        _fail()
        return
    _root = args[0]
    if not _publish("ready","v1"):
        _fail()
        return
    process_frame.connect(_tick)

func _publish(name: String, raw: String) -> bool:
    var target := _root.path_join(name)
    var temporary := target + ".tmp"
    if FileAccess.file_exists(target) or FileAccess.file_exists(temporary) or raw.to_utf8_buffer().size()>Core.MAX_FILE_BYTES:
        return false
    var file := FileAccess.open(temporary,FileAccess.WRITE)
    if file==null:
        return false
    file.store_string(raw)
    file.flush()
    var err := file.get_error()
    file.close()
    return err==OK and DirAccess.rename_absolute(temporary,target)==OK

func _tick() -> void:
    if _failed:
        return
    var request := _root.path_join("request.json")
    if not FileAccess.file_exists(request):
        return
    if FileAccess.file_exists(_root.path_join("reply.json")):
        _fail()
        return
    var file := FileAccess.open(request,FileAccess.READ)
    if file==null or file.get_length()>Core.MAX_FILE_BYTES:
        _fail()
        return
    var parser := JSON.new()
    var raw := file.get_as_text()
    file.close()
    if parser.parse(raw)!=OK or not parser.data is Dictionary:
        _fail()
        return
    var data: Dictionary = parser.data
    if not Authority.exact_keys(data,["job","payload"]) or not data["job"] is String or data["job"].length()!=32 or not data["payload"] is Dictionary:
        _fail()
        return
    for i in range(32):
        if not data["job"].substr(i,1) in "0123456789abcdef":
            _fail()
            return
    var result := Core.execute(data["payload"])
    if result.is_empty() or DirAccess.remove_absolute(request)!=OK:
        _fail()
        return
    if not _publish("reply.json",JSON.stringify({"job":data["job"],"result":result},"",true)):
        _fail()
