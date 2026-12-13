extends Node
# Provider-owned authentication adapter. No credentials or tokens on disk.
# Configuration must come from the application, never from a map or player.
signal completed(result: Dictionary)
signal changed
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const MAX_RESPONSE := 65536
var _controller
var _auth_origin := ""
var _game_origin := ""
var _publishable := ""
var _local_qa := false
var _request: HTTPRequest
var _epoch := 0
var _generation := -1
var _actor := ""
var _refresh := ""
var _expires_at := 0
var _candidate: Dictionary={}
var _phase := ""

func configure(controller: Variant, auth_origin: String, game_origin: String, publishable: String, local_qa: bool = false) -> bool:
    if busy() or not controller is Controller or not is_instance_valid(controller) or not controller.is_node_ready() or controller.has_session():
        return false
    if is_instance_valid(_controller) and (_controller.has_session() or not _actor.is_empty()):
        return false
    if not Protocol.valid_origin(auth_origin,local_qa) or not Protocol.valid_origin(game_origin,local_qa):
        return false
    # Only the modern public client key; no service role or secret keys.
    if not Protocol._matches("^sb_publishable_[A-Za-z0-9_-]{10,200}$",publishable):
        return false
    _controller=controller
    _auth_origin=auth_origin
    _game_origin=game_origin
    _publishable=publishable
    _local_qa=local_qa
    return true

func configured_for(controller: Variant) -> bool:
    return is_instance_valid(_controller) and _controller==controller and not _auth_origin.is_empty() and not _game_origin.is_empty()

func busy() -> bool:
    return not _phase.is_empty()

func has_session() -> bool:
    return is_instance_valid(_controller) and _controller.has_session() and not _actor.is_empty() and _controller.session_generation()==_generation and Time.get_ticks_msec()<_expires_at

func renewal_due() -> bool:
    return has_session() and Time.get_ticks_msec()+60000>=_expires_at

func sign_in(email: String, password: String) -> bool:
    if not is_inside_tree() or not is_instance_valid(_controller) or busy() or _controller.has_session() or _auth_origin.is_empty():
        return false
    if email.to_utf8_buffer().size()>254 or email.strip_edges()!=email or not Protocol._matches("^[^@\\s]+@[^@\\s]+$",email) or password.is_empty() or password.to_utf8_buffer().size()>1024:
        return false
    _clear()
    _generation=_controller.session_generation()
    _phase="password"
    var sent := _send("/auth/v1/token?grant_type=password",{"email":email,"password":password})
    if not sent:
        _clear()
    changed.emit()
    return sent

func renew() -> bool:
    if not has_session() or busy() or _controller.busy() or _refresh.is_empty():
        return false
    _phase="refresh"
    var expected := _generation
    if not _controller.begin_session_renewal(expected):
        if _controller.session_generation()!=expected:
            _invalidate_external()
        else:
            _phase=""
            changed.emit()
        return false
    # Refresh credentials rotate. Never retry an ambiguous refresh automatically.
    var value := _refresh
    _refresh=""
    var sent := _send("/auth/v1/token?grant_type=refresh_token",{"refresh_token":value})
    if not sent:
        _fail("transport_error")
    else:
        changed.emit()
    return sent

func logout_local() -> void:
    var was_busy := busy()
    var owns: bool=is_instance_valid(_controller) and _controller.session_generation()==_generation
    _clear()
    if owns:
        _controller.logout()
    changed.emit()
    if was_busy:
        completed.emit({"ok":false,"code":"interrupted"})

func _clear() -> void:
    _epoch+=1
    if is_instance_valid(_request):
        var node := _request
        _request=null
        node.cancel_request()
        node.queue_free()
    _actor=""
    _refresh=""
    _expires_at=0
    _candidate={}
    _phase=""
    _generation=-1

func _invalidate_external() -> void:
    var was_busy := busy()
    _clear()
    changed.emit()
    if was_busy:
        completed.emit({"ok":false,"code":"session_changed"})

func _exit_tree() -> void:
    var owns: bool=is_instance_valid(_controller) and _controller.is_inside_tree() and not _controller.is_queued_for_deletion() and _controller.session_generation()==_generation
    _clear()
    if owns:
        _controller.logout()

func _process(_delta: float) -> void:
    if _generation<0:
        return
    if not is_instance_valid(_controller) or _controller.session_generation()!=_generation:
        _invalidate_external()
    elif not _actor.is_empty() and Time.get_ticks_msec()>=_expires_at:
        _fail("session_expired")

func _notification(what: int) -> void:
    if what==NOTIFICATION_APPLICATION_PAUSED and busy():
        _fail("interrupted")

func _send(path: String, payload: Dictionary, bearer: String = "") -> bool:
    if is_instance_valid(_request):
        return false
    var node := HTTPRequest.new()
    node.timeout=15.0
    node.body_size_limit=MAX_RESPONSE
    node.max_redirects=0
    node.accept_gzip=false
    add_child(node)
    _request=node
    node.request_completed.connect(_done.bind(node,_epoch),CONNECT_ONE_SHOT)
    var headers := PackedStringArray(["apikey: "+_publishable,"Accept: application/json"])
    var method := HTTPClient.METHOD_POST
    var body := JSON.stringify(payload)
    if path=="/auth/v1/user":
        method=HTTPClient.METHOD_GET
        body=""
        headers.append("Authorization: Bearer "+bearer)
    else:
        headers.append("Content-Type: application/json")
    if node.request(_auth_origin+path,headers,method,body)!=OK:
        _request=null
        node.queue_free()
        return false
    return true

static func _user_id(value: Variant) -> String:
    if not value is Dictionary or not Protocol.valid_uuid(value.get("id")) or value.get("role")!="authenticated" or value.get("aud")!="authenticated":
        return ""
    if value.get("is_anonymous",false)!=false or not value.get("is_anonymous",false) is bool:
        return ""
    return value["id"]

static func _token_fields(value: Dictionary) -> Dictionary:
    var access: Variant=value.get("access_token")
    var refresh: Variant=value.get("refresh_token")
    var actor := _user_id(value.get("user"))
    if actor.is_empty() or not access is String or not Protocol.valid_token(access) or not refresh is String or not Protocol._matches("^[A-Za-z0-9_-]{1,2048}$",refresh):
        return {}
    if value.get("token_type")!="bearer" or not Protocol.whole(value.get("expires_in"),10,7200):
        return {}
    return {"actor":actor,"access":access,"refresh":refresh,"expires_at":Time.get_ticks_msec()+int(value["expires_in"])*1000-5000}

func _fail(code: String) -> void:
    var owns: bool=is_instance_valid(_controller) and _controller.session_generation()==_generation
    _clear()
    if owns:
        _controller.logout()
    changed.emit()
    completed.emit({"ok":false,"code":code})

func _done(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray, node: HTTPRequest, epoch: int) -> void:
    if node!=_request or epoch!=_epoch:
        return
    _request=null
    node.queue_free()
    if not is_instance_valid(_controller) or _controller.session_generation()!=_generation:
        _invalidate_external()
        return
    if result!=HTTPRequest.RESULT_SUCCESS or status!=200:
        _fail("unauthorized" if result==HTTPRequest.RESULT_SUCCESS and status in [400,401,403] else "transport_error")
        return
    var raw := body.get_string_from_utf8()
    var value: Variant=JSON.parse_string(raw) if raw.to_utf8_buffer()==body else null
    if not value is Dictionary:
        _fail("invalid_response")
        return
    if _phase in ["password","refresh"]:
        var parsed := _token_fields(value)
        if parsed.is_empty() or (_phase=="refresh" and parsed["actor"]!=_actor):
            _fail("invalid_response")
            return
        _candidate=parsed
        _phase="verify"
        # Trust the account only after the provider independently verifies
        # this access token over the same configured HTTPS origin.
        if not _send("/auth/v1/user",{},parsed["access"]):
            _fail("transport_error")
        return
    if _phase!="verify" or _user_id(value)!=_candidate.get("actor") or Time.get_ticks_msec()>=int(_candidate.get("expires_at",0)):
        _fail("invalid_response")
        return
    var verified := _candidate
    var previous_generation := _generation
    var expected_generation := previous_generation+1
    var renewing := not _actor.is_empty()
    var attached: bool
    if renewing:
        attached=_controller.replace_renewed_session(previous_generation,_game_origin,verified["actor"],verified["access"],_local_qa)
    else:
        attached=_controller.attach_session(_game_origin,verified["actor"],verified["access"],_local_qa)
    if not attached:
        _fail("session_rejected")
        return
    # Attach emits changed synchronously. A listener may switch or close
    # the session during that signal; never claim ownership of its new token.
    if _controller.session_generation()!=expected_generation or not _controller.has_session():
        _invalidate_external()
        return
    _generation=expected_generation
    _actor=verified["actor"]
    _refresh=verified["refresh"]
    _expires_at=verified["expires_at"]
    _candidate={}
    _phase=""
    if renewing and not _controller.finish_session_renewal(previous_generation):
        _fail("session_changed")
        return
    changed.emit()
    completed.emit({"ok":true})
