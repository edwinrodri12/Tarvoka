extends Node
# Caller supplies trusted deployment origin and an access token obtained from
# a future authentication provider. No token persistence or refresh credentials.
signal completed(operation: String, context: Dictionary, result: Dictionary)
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
var _origin := ""
var _token := ""
var _request: HTTPRequest
var _epoch := 0
var _suspended := false

func configure(origin: String, local_qa: bool = false) -> bool:
    if not Protocol.valid_origin(origin,local_qa):
        return false
    clear_session()
    _origin=origin
    return true

func set_access_token(token: String) -> bool:
    if _origin.is_empty() or not Protocol.valid_token(token):
        return false
    clear_session()
    _token=token
    return true

func clear_session() -> void:
    _epoch+=1
    _token=""
    cancel()

func cancel() -> void:
    if is_instance_valid(_request):
        var old := _request
        _request=null
        old.cancel_request()
        old.queue_free()

func busy() -> bool:
    return is_instance_valid(_request)

func has_session() -> bool:
    return not _token.is_empty()

# Controller owns the reservation across the provider's two HTTP exchanges.
func suspend_requests(value: bool) -> void:
    _suspended=value

func send(operation: String, data: Dictionary = {}) -> bool:
    if not is_inside_tree() or _suspended or busy() or not has_session():
        return false
    var built := Protocol.build(operation,data)
    if built.is_empty():
        return false
    var node := HTTPRequest.new()
    node.timeout=15.0
    node.body_size_limit=Protocol.MAX_RESPONSE
    node.max_redirects=0
    node.accept_gzip=false
    add_child(node)
    _request=node
    node.request_completed.connect(_done.bind(node,_epoch,operation,data.duplicate(true)),CONNECT_ONE_SHOT)
    var headers := PackedStringArray(["Authorization: Bearer "+_token,"Accept: application/json"])
    var method := HTTPClient.METHOD_GET
    if built["method"]=="POST":
        method=HTTPClient.METHOD_POST
        headers.append("Content-Type: application/json")
    # Godot's default TLS certificate/hostname verification stays enabled.
    var err := node.request(_origin+built["path"],headers,method,built["body"])
    if err!=OK:
        cancel()
        return false
    return true

func _done(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray,
    node: HTTPRequest, epoch: int, operation: String, context: Dictionary) -> void:
    if node!=_request or epoch!=_epoch:
        return
    _request=null
    node.queue_free()
    var reply := {"ok":false,"code":"transport_error"}
    if result==HTTPRequest.RESULT_SUCCESS:
        reply=Protocol.parse_response(status,body)
    if status==401 and result==HTTPRequest.RESULT_SUCCESS:
        # Do not refresh or retry automatically. Session provider owns login.
        _token=""
        reply={"ok":false,"code":"unauthorized"}
    completed.emit(operation,context,reply)
