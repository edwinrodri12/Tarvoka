extends Node
# UI-facing orchestration. The eventual verified authentication provider
# supplies actor and access token. Never derive identity from an unverified JWT.
signal changed
signal operation_result(operation: String, result: Dictionary)
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Api = preload("res://scripts/online/OnlineApiClientV1.gd")
const MatchState = preload("res://scripts/online/OnlineMatchStateV1.gd")
const LobbyState = preload("res://scripts/online/OnlineLobbyStateV1.gd")
var _api = Api.new()
var _lobby = LobbyState.new()
var _match = MatchState.new()
var _actor := ""
var _origin := ""
var _opponent: Dictionary = {}

func _ready() -> void:
    add_child(_api)
    _api.completed.connect(_completed)

# Android may suspend a request without a reliable delivery result. Keep
# pending UUID, require a fresh view, and never replay on resume automatically.
func _notification(what: int) -> void:
    if not is_node_ready():
        return
    if what==NOTIFICATION_APPLICATION_PAUSED:
        interrupt()
    elif what==NOTIFICATION_APPLICATION_RESUMED:
        _match.require_refresh()
        changed.emit()

func attach_session(origin: String, verified_actor: String, access_token: String, local_qa: bool = false) -> bool:
    if not Protocol.valid_origin(origin,local_qa) or not Protocol.valid_uuid(verified_actor) or not Protocol.valid_token(access_token):
        return false
    if _actor!=verified_actor or _origin!=origin:
        _lobby.reset()
        _match.reset()
        _opponent={}
    else:
        _match.mark_interrupted()
        _match.require_refresh()
    if not _api.configure(origin,local_qa) or not _api.set_access_token(access_token):
        logout()
        return false
    _actor=verified_actor
    _origin=origin
    changed.emit()
    return true

func logout() -> void:
    _api.clear_session()
    _actor=""
    _origin=""
    _lobby.reset()
    _match.reset()
    _opponent={}
    changed.emit()

func busy() -> bool:
    return _api.busy()

func has_session() -> bool:
    return _api.has_session()

func profile() -> Dictionary:
    return _lobby.profile()

func inbox(kind: String) -> Array:
    return _lobby.items(kind)

func current_view() -> Dictionary:
    return _match.current_view()

func pending_order() -> Dictionary:
    return _match.pending_order()

func can_order() -> bool:
    return has_session() and not busy() and _match.can_order()

func refresh_profile() -> bool:
    return _api.send("profile")

func register_profile(handle: String, discoverable: bool) -> bool:
    return _api.send("register",{"handle":handle,"discoverable":discoverable})

func lookup(handle: String) -> bool:
    if busy():
        return false
    _opponent={}
    return _api.send("lookup",{"handle":handle})

func selected_opponent() -> Dictionary:
    return _opponent.duplicate(true)

func invite_selected(invitation_id: String, template: String) -> bool:
    if _opponent.is_empty():
        return false
    return _api.send("invite",{"invitation_id":invitation_id,"invitee_id":_opponent["player_id"],"template":template})

func act_invitation(id: String, action: String) -> bool:
    return action in ["join","cancel"] and _api.send(action,{"id":id})

func refresh_inbox(kind: String, more: bool = false) -> bool:
    var request: Dictionary=_lobby.next_request(kind) if more else _lobby.refresh_request(kind)
    return not request.is_empty() and _api.send("inbox",request)

func open_match(id: String) -> bool:
    if busy() or not has_session() or not _match.pending_order().is_empty():
        return false
    var seat: int=_lobby.match_seat(id)
    if seat<0 or not _match.select_match(id,seat):
        return false
    changed.emit()
    return refresh_match()

func refresh_match() -> bool:
    if busy() or not has_session() or _match.view_request().is_empty():
        return false
    _match.require_refresh()
    changed.emit()
    return _api.send("view",_match.view_request())

func send_order(kind: String, args: Dictionary = {}) -> bool:
    if not can_order():
        return false
    var request: Dictionary=_match.queue_order(kind,args)
    if request.is_empty():
        return false
    var sent: bool=_api.send("submit",request)
    if not sent:
        _match.mark_interrupted()
    changed.emit()
    return sent

func retry_order() -> bool:
    var request: Dictionary=_match.pending_order()
    return not request.is_empty() and _api.send("submit",request)

func interrupt() -> void:
    _match.mark_interrupted()
    _match.require_refresh()
    _api.cancel()
    changed.emit()

func abandon_pending() -> bool:
    if busy() or _match.pending_order().is_empty():
        return false
    _match.abandon_pending()
    changed.emit()
    return true

func _completed(operation: String, context: Dictionary, result: Dictionary) -> void:
    var reply := result
    if operation=="submit":
        var resolved: bool=_match.accept_receipt(context,result)
        if result.get("ok")==true and not resolved:
            reply={"ok":false,"code":"invalid_response"}
    elif result.get("ok")==true:
        var valid := false
        match operation:
            "view":
                valid=_match.accept_view(context,result)
            "profile","register":
                valid=(operation=="profile" or (result.get("handle")==context.get("handle") and result.get("discoverable")==context.get("discoverable"))) and _lobby.accept_profile(result)
            "inbox":
                valid=_lobby.accept_page(context,result,_actor)
            "lookup":
                valid=Protocol.exact(result,["ok","handle","player_id"]) and result.get("handle")==context.get("handle") and Protocol.valid_uuid(result.get("player_id")) and result["player_id"]!=_actor
                if valid:
                    _opponent=result.duplicate(true)
            "invite","join","cancel":
                valid=_valid_invitation_receipt(operation,context,result)
        if not valid:
            reply={"ok":false,"code":"invalid_response"}
    if reply.get("code")=="unauthorized":
        _match.mark_interrupted()
        _match.require_refresh()
    changed.emit()
    operation_result.emit(operation,reply.duplicate(true))

static func _valid_invitation_receipt(operation: String, context: Dictionary, reply: Dictionary) -> bool:
    var expected_id: Variant=context.get("invitation_id") if operation=="invite" else context.get("id")
    if reply.get("invitation_id")!=expected_id:
        return false
    var code: Variant=reply.get("code")
    if code=="joined" and operation in ["invite","join"]:
        return Protocol.exact(reply,["ok","code","invitation_id","match_id"]) and reply.get("match_id")==expected_id
    return Protocol.exact(reply,["ok","code","invitation_id"]) and ((operation=="invite" and code=="pending") or (operation=="cancel" and code=="cancelled"))
