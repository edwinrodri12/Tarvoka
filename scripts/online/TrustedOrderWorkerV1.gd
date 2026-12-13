extends SceneTree
# Trusted one-shot development worker. Never accepts client paths or identity.
# Input/output live in a private directory created by the backend adapter.
const Core = preload("res://scripts/online/TrustedOrderCoreV1.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size()!=2 or args[0]==args[1] or FileAccess.file_exists(args[1]):
        quit(2)
        return
    var input := FileAccess.open(args[0],FileAccess.READ)
    if input==null or input.get_length()>Core.MAX_FILE_BYTES:
        quit(2)
        return
    var parser := JSON.new()
    var raw := input.get_as_text()
    input.close()
    if parser.parse(raw)!=OK or not parser.data is Dictionary:
        quit(2)
        return
    var data: Dictionary = parser.data
    var result := Core.execute(data)
    if result.is_empty():
        quit(2)
        return
    var output := FileAccess.open(args[1],FileAccess.WRITE)
    if output==null:
        quit(2)
        return
    output.store_string(JSON.stringify(result,"",true))
    output.flush()
    var err := output.get_error()
    output.close()
    quit(0 if err==OK else 2)
