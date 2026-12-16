extends Node
# UI-facing orchestration. The eventual verified authentication provider
# supplies actor and access token. Never derive identity from an unverified JWT.
signal changed
signal operation_result(operation: String, result: Dictionary)
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Api = preload("res://scripts/online/OnlineApiClientV1.gd")
const MatchState = preload("res://scripts/online/OnlineMatchStateV1.gd")
const RoomJournal = preload("res://scripts/online/OnlineRoomRequestJournalV1.gd")
const RoomsState = preload("res://scripts/online/OnlineRoomsStateV1.gd")
const RankedQueueState=preload("res://scripts/online/OnlineRankedQueueStateV1.gd")
const RankedState = preload("res://scripts/online/OnlineRankedStateV1.gd")
const LobbyState = preload("res://scripts/online/OnlineLobbyStateV1.gd")
const Feedback = preload("res://scripts/online/WorkshopFeedbackV1.gd")
const Workshop = preload("res://scripts/online/WorkshopClientStateV1.gd")
const Downloads = preload("res://scripts/online/WorkshopOfflineLibraryV1.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Journal = preload("res://scripts/online/OnlinePendingOrderJournalV1.gd")
var _workshop = Workshop.new()
var _downloads = Downloads.new()
var _journal = Journal.new()
var _journal_blocked := false
var _api = Api.new()
var _lobby = LobbyState.new()
var _ranked=RankedState.new()
var _ranked_queue=RankedQueueState.new()
var _ranked_journal=RoomJournal.new("user://online_ranked_pending_v1")
var _ranked_mutation: Dictionary={}
var _ranked_journal_blocked:=false
var _rooms = RoomsState.new()
var _room_journal=RoomJournal.new()
var _room_mutation: Dictionary={}
var _room_journal_blocked:=false
var _match = MatchState.new()
var _session_generation := 0
var _renewal_generation := -1
var _actor := ""
var _origin := ""
var _opponent: Dictionary = {}

# Trusted QA-only path override, before attaching a session.
func configure_test_journal(directory: String) -> bool:
    if not OS.is_debug_build() or not _actor.is_empty() or directory.is_empty():
        return false
    _journal=Journal.new(directory)
    _room_journal=RoomJournal.new(directory.path_join("rooms"))
    _ranked_journal=RoomJournal.new(directory.path_join("ranked"))
    return true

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

func begin_session_renewal(expected_generation: int) -> bool:
    if expected_generation!=_session_generation or busy() or not has_session():
        return false
    _renewal_generation=expected_generation
    _api.suspend_requests(true)
    changed.emit()
    return _renewal_generation==expected_generation and _session_generation==expected_generation

func _release_renewal() -> void:
    _renewal_generation=-1
    _api.suspend_requests(false)

func replace_renewed_session(expected_generation: int, origin: String, verified_actor: String, access_token: String, local_qa: bool = false) -> bool:
    if expected_generation!=_session_generation or expected_generation!=_renewal_generation or origin!=_origin or verified_actor!=_actor:
        return false
    return _attach_session(origin,verified_actor,access_token,local_qa,true)

func finish_session_renewal(expected_generation: int) -> bool:
    if _renewal_generation!=expected_generation or _session_generation!=expected_generation+1 or not has_session():
        return false
    _release_renewal()
    changed.emit()
    return _session_generation==expected_generation+1 and has_session()

func attach_session(origin: String, verified_actor: String, access_token: String, local_qa: bool = false) -> bool:
    return _attach_session(origin,verified_actor,access_token,local_qa,false)

func _attach_session(origin: String, verified_actor: String, access_token: String, local_qa: bool, renewing: bool) -> bool:
    if not Protocol.valid_origin(origin,local_qa) or not Protocol.valid_uuid(verified_actor) or not Protocol.valid_token(access_token):
        return false
    if _actor!=verified_actor or _origin!=origin:
        _workshop.reset()
        _lobby.reset()
        _ranked.reset()
        _ranked_queue.reset()
        _rooms.reset()
        _match.reset()
        _opponent={}
    else:
        _match.mark_interrupted()
        _match.require_refresh()
    if not _api.configure(origin,local_qa) or not _api.set_access_token(access_token):
        logout()
        return false
    _session_generation+=1
    _actor=verified_actor
    _origin=origin
    _restore_journal()
    _restore_room_journal()
    _restore_ranked_journal()
    if not renewing:
        _release_renewal()
    changed.emit()
    return true

func logout() -> void:
    _session_generation+=1
    _api.clear_session()
    _release_renewal()
    _actor=""
    _origin=""
    _journal_blocked=false
    _room_mutation={}
    _room_journal_blocked=false
    _workshop.reset()
    _lobby.reset()
    _ranked.reset()
    _ranked_queue.reset()
    _ranked_mutation={}
    _ranked_journal_blocked=false
    _rooms.reset()
    _match.reset()
    _opponent={}
    changed.emit()

# Opaque session generation for UI confirmation invalidation. No identity/token.
func session_generation() -> int:
    return _session_generation

func workshop_has_more(kind: String) -> bool:
    return has_session() and not _workshop.request_page(kind,true).is_empty()

func busy() -> bool:
    return _renewal_generation>=0 or _api.busy()

func has_session() -> bool:
    return _api.has_session()

func ranked_queue() -> Dictionary:
    return _ranked_queue.current() if has_session() else {}

func ranked_mutation() -> Dictionary:
    return _ranked_mutation.duplicate(true) if has_session() else {}

func ranked_journal_blocked() -> bool:
    return has_session() and _ranked_journal_blocked

func _restore_ranked_journal() -> void:
    _ranked_mutation={}
    var loaded: Dictionary=_ranked_journal.load_pending(_origin,_actor)
    _ranked_journal_blocked=loaded["status"]=="blocked"
    if loaded["status"]=="ready":
        _ranked_mutation=loaded["record"]
        _ranked_journal_blocked=_ranked_mutation["operation"] not in ["ranked_enqueue","ranked_queue_cancel"]

func refresh_ranked_queue() -> bool:
    return has_session() and not busy() and _api.send("ranked_queue_context")

func _send_ranked_mutation(operation: String,data: Dictionary) -> bool:
    if not has_session() or busy() or _ranked_journal_blocked or not _ranked_mutation.is_empty(): return false
    var entry: Dictionary=RoomJournal.record(operation,data)
    if entry.is_empty(): return false
    if not _ranked_journal.save_pending(_origin,_actor,entry):
        _ranked_journal_blocked=true
        changed.emit()
        return false
    _ranked_mutation=entry
    var sent: bool=_api.send(operation,data)
    changed.emit()
    return sent

func enqueue_ranked(template: String,season: String) -> bool:
    var own: Variant=_ranked.view().get("own")
    if _ranked.view().get("season")!=season or not own is Dictionary or not own.get("opted_in",false): return false
    var request: Dictionary=_ranked_queue.create_request(template)
    if request.is_empty() or request["season"]!=season: return false
    return _send_ranked_mutation("ranked_enqueue",request)

func cancel_ranked_ticket(id: String) -> bool:
    var ticket: Variant=_ranked_queue.current().get("ticket")
    if not ticket is Dictionary or ticket["id"]!=id or ticket["status"]!="waiting": return false
    return _send_ranked_mutation("ranked_queue_cancel",{"id":id})

func retry_ranked_mutation() -> bool:
    if not has_session() or busy() or _ranked_journal_blocked or _ranked_mutation.is_empty(): return false
    if not _ranked_journal.save_pending(_origin,_actor,_ranked_mutation):
        _ranked_journal_blocked=true
        changed.emit()
        return false
    return _api.send(_ranked_mutation["operation"],_ranked_mutation["data"])

func discard_ranked_mutation(expected: Dictionary) -> bool:
    if not has_session() or busy() or _ranked_journal_blocked or expected.is_empty() or expected!=_ranked_mutation: return false
    if not _ranked_journal.clear_pending(_origin,_actor,expected):
        _ranked_journal_blocked=true
        changed.emit()
        return false
    _ranked_mutation={}
    _ranked_queue.reset()
    changed.emit()
    return true

func ranked_view() -> Dictionary:
    return _ranked.view() if has_session() else {}

func refresh_ranked() -> bool:
    return has_session() and not busy() and _api.send("ranked_view")

func consent_ranked(season: String,opted_in: bool) -> bool:
    if not has_session() or busy() or _ranked.view().get("season")!=season: return false
    return _api.send("ranked_consent",{"season":season,"opted_in":opted_in})

func profile() -> Dictionary:
    return _lobby.profile() if has_session() else {}

func inbox(kind: String) -> Array:
    return _lobby.items(kind) if has_session() else []

func current_view() -> Dictionary:
    return _match.current_view() if has_session() else {}

func pending_order() -> Dictionary:
    return _match.pending_order() if has_session() else {}

func journal_blocked() -> bool:
    return _journal_blocked

func can_claim_timeout() -> bool:
    return has_session() and not busy() and not _journal_blocked and _match.can_claim_timeout()

func can_surrender() -> bool:
    return has_session() and not busy() and not _journal_blocked and _match.can_surrender()

func can_order() -> bool:
    return has_session() and not busy() and not _journal_blocked and _match.can_order()

# Workshop operations share the existing verified transport and one in-flight
# request. Offline documents contain no account or session data.
func workshop_search_context() -> Dictionary:
    return _workshop.search_context() if has_session() else {}

func search_workshop(query: String,width: int,more: bool=false) -> bool:
    if not has_session() or busy(): return false
    var request: Dictionary=_workshop.request_search(query,width,more)
    return not request.is_empty() and _api.send("workshop_search",request)

func workshop_items(kind: String) -> Array:
    return _workshop.items(kind) if has_session() else []

func refresh_workshop(kind: String, more: bool = false) -> bool:
    var request: Dictionary=_workshop.request_page(kind,more)
    return not request.is_empty() and _api.send("workshop_catalogue" if kind=="catalogue" else "workshop_own",request)

func submit_workshop_map(id: String, document: Dictionary) -> bool:
    var raw: String=Maps.encode(document)
    return not raw.is_empty() and _api.send("workshop_submit",{"id":id,"document":raw})

func workshop_status(id: String) -> bool:
    return _api.send("workshop_status",{"id":id})

func withdraw_workshop_map(id: String) -> bool:
    return _api.send("workshop_withdraw",{"id":id})

func download_workshop_map(id: String) -> bool:
    return _api.send("workshop_download",{"id":id})

func workshop_rating(id: String) -> bool:
    return _api.send("workshop_rating",{"id":id})

func rate_workshop_map(id: String, rating: int) -> bool:
    return _api.send("workshop_rate",{"id":id,"rating":rating})

func report_workshop_map(id: String, reason: String) -> bool:
    return _api.send("workshop_report",{"id":id,"reason":reason})

func offline_maps() -> Array:
    return _downloads.list_documents()

func offline_map(id: String) -> Dictionary:
    return _downloads.load_document(id)

func start_offline_map(id: String, starter: int = 0) -> Dictionary:
    return _downloads.start_offline(id,starter)

func remove_offline_map(id: String) -> bool:
    return _downloads.remove_document(id)

func copy_offline_map_to_drafts(id: String, drafts: Variant) -> String:
    return _downloads.copy_to_drafts(id,drafts)

# Debug-only isolated library for native QA. No path is accepted from HTTP.
func configure_test_downloads(directory: String) -> bool:
    if not OS.is_debug_build() or not _actor.is_empty() or directory.is_empty():
        return false
    _downloads=Downloads.new(directory)
    return true

func rooms_items() -> Array:
    return _rooms.items() if has_session() else []

func rooms_has_more() -> bool:
    return has_session() and not _rooms.page(true).is_empty()

func rooms_ticket() -> Dictionary:
    return _rooms.ticket() if has_session() else {}

func rooms_receipt() -> Dictionary:
    return _rooms.receipt() if has_session() else {}

func rooms_pending() -> bool:
    return has_session() and (_rooms.pending() or not _room_mutation.is_empty())

func room_mutation() -> Dictionary:
    return _room_mutation.duplicate(true) if has_session() else {}

func room_journal_blocked() -> bool:
    return has_session() and _room_journal_blocked

func _restore_room_journal() -> void:
    _room_mutation={}
    var loaded: Dictionary=_room_journal.load_pending(_origin,_actor)
    _room_journal_blocked=loaded["status"]=="blocked"
    if loaded["status"]=="ready":
        _room_mutation=loaded["record"]
        _room_journal_blocked=not _rooms.restore_mutation(_room_mutation["operation"],_room_mutation["data"])

func _send_room_mutation(operation: String,data: Dictionary) -> bool:
    if not has_session() or busy() or _room_journal_blocked or not _room_mutation.is_empty(): return false
    var entry: Dictionary=RoomJournal.record(operation,data)
    if entry.is_empty(): return false
    if not _room_journal.save_pending(_origin,_actor,entry):
        _room_journal_blocked=true
        changed.emit()
        return false
    _room_mutation=entry
    var sent: bool=_api.send(operation,data)
    changed.emit()
    return sent

func retry_room_mutation() -> bool:
    if not has_session() or busy() or _room_journal_blocked or _room_mutation.is_empty(): return false
    if not _room_journal.save_pending(_origin,_actor,_room_mutation):
        _room_journal_blocked=true
        changed.emit()
        return false
    return _api.send(_room_mutation["operation"],_room_mutation["data"])

# Explicit local discard only, never an assertion of server cancellation.
func discard_room_mutation(expected: Dictionary) -> bool:
    if not has_session() or busy() or _room_journal_blocked or expected.is_empty() or expected!=_room_mutation: return false
    if not _room_journal.clear_pending(_origin,_actor,expected):
        _room_journal_blocked=true
        changed.emit()
        return false
    _room_mutation={}
    _rooms.reset()
    changed.emit()
    return true

func recover_room() -> bool:
    return has_session() and not busy() and _room_mutation.is_empty() and not _room_journal_blocked and _api.send("rooms_recover")

func refresh_rooms(more: bool=false) -> bool:
    if not has_session() or busy(): return false
    var request: Dictionary=_rooms.page(more)
    return not request.is_empty() and _api.send("rooms_list",request)

func create_room(template: String, mode: String) -> bool:
    if not has_session() or busy() or _room_journal_blocked or not _room_mutation.is_empty(): return false
    var request: Dictionary=_rooms.create_request(template,mode)
    if request.is_empty(): return false
    return _send_room_mutation("rooms_create",request)

func act_room(action: String, id: String) -> bool:
    if not has_session() or busy() or _room_journal_blocked or not _room_mutation.is_empty(): return false
    if action=="join":
        if _rooms.pending(): return false
        var listed:=false
        for item in _rooms.items():
            if item["id"]==id: listed=true
        if not listed: return false
    elif action in ["status","cancel"]:
        if _rooms.ticket().get("id")!=id: return false
    else: return false
    return _api.send("rooms_status",{"id":id}) if action=="status" else _send_room_mutation("rooms_"+action,{"id":id})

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
    return _opponent.duplicate(true) if has_session() else {}

func invite_selected(invitation_id: String, template: String) -> bool:
    if _opponent.is_empty():
        return false
    return _api.send("invite",{"invitation_id":invitation_id,"invitee_id":_opponent["player_id"],"template":template})

func act_invitation(id: String, action: String) -> bool:
    return action in ["join","cancel"] and _api.send(action,{"id":id})

func inbox_has_more(kind: String) -> bool:
    return has_session() and not _lobby.next_request(kind).is_empty()

func selected_match_id() -> String:
    return str(_match.view_request().get("id","")) if has_session() else ""

func has_selected_match() -> bool:
    return not selected_match_id().is_empty()

func refresh_inbox(kind: String, more: bool = false) -> bool:
    var request: Dictionary=_lobby.next_request(kind) if more else _lobby.refresh_request(kind)
    return not request.is_empty() and _api.send("inbox",request)

func open_match(id: String) -> bool:
    if busy() or not has_session() or _journal_blocked or not _match.pending_order().is_empty():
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
    if not (can_claim_timeout() if kind=="claim_timeout" else (can_surrender() if kind=="surrender" else can_order())):
        return false
    var request: Dictionary=_match.queue_order(kind,args)
    if request.is_empty():
        return false
    var entry: Dictionary=Journal.record(request,_match.selected_seat())
    if not _journal.save_pending(_origin,_actor,entry):
        _journal_blocked=true
        _match.mark_interrupted()
        changed.emit()
        return false
    var sent: bool=_api.send("submit",request)
    if not sent:
        _match.mark_interrupted()
    changed.emit()
    return sent

func retry_order() -> bool:
    var request: Dictionary=_match.pending_order()
    if request.is_empty() or not has_session() or busy() or _journal_blocked:
        return false
    if not _journal.save_pending(_origin,_actor,Journal.record(request,_match.selected_seat())):
        _journal_blocked=true
        changed.emit()
        return false
    return _api.send("submit",request)

func interrupt() -> void:
    _match.mark_interrupted()
    _match.require_refresh()
    _api.cancel()
    changed.emit()

func abandon_pending() -> bool:
    if busy() or not has_session() or _journal_blocked or _match.pending_order().is_empty():
        return false
    if not _journal.clear_pending(_origin,_actor,Journal.record(_match.pending_order(),_match.selected_seat())):
        _journal_blocked=true
        changed.emit()
        return false
    _match.abandon_pending()
    changed.emit()
    return true

func _restore_journal() -> void:
    var loaded: Dictionary=_journal.load_pending(_origin,_actor)
    _journal_blocked=loaded["status"]=="blocked"
    if loaded["status"]=="empty":
        if not _match.pending_order().is_empty():
            _journal_blocked=true
        return
    if _journal_blocked:
        return
    var entry: Dictionary=loaded["record"]
    if not _match.pending_order().is_empty():
        _journal_blocked=Journal.record(_match.pending_order(),_match.selected_seat())!=entry
        return
    _journal_blocked=not _match.restore_pending(Journal.request_from(entry),int(entry["seat"]))

func _completed(operation: String, context: Dictionary, result: Dictionary) -> void:
    var reply := result
    if operation=="submit":
        var pending: Dictionary=_match.pending_order()
        var seat: int=_match.selected_seat()
        var resolved: bool=_match.accept_receipt(context,result)
        if resolved and not _journal.clear_pending(_origin,_actor,Journal.record(pending,seat)):
            _match.restore_pending(pending,seat)
            _journal_blocked=true
            reply={"ok":false,"code":"journal_blocked"}
        elif result.get("ok")==true and not resolved:
            reply={"ok":false,"code":"invalid_response"}
    elif result.get("ok")==true:
        var valid := false
        match operation:
            "ranked_view":
                valid=_ranked.accept_view(result)
            "ranked_consent":
                valid=_ranked.accept_consent(context,result)
                if valid: _ranked_queue.reset()
            "ranked_queue_context":
                valid=_ranked_queue.accept_context(result)
            "ranked_enqueue","ranked_queue_cancel":
                valid=_ranked_queue.accept_receipt(operation,context,result)
                if valid and not _ranked_mutation.is_empty():
                    if _ranked_mutation!=RoomJournal.record(operation,context) or not _ranked_journal.clear_pending(_origin,_actor,_ranked_mutation):
                        _ranked_journal_blocked=true
                        reply={"ok":false,"code":"ranked_journal_blocked"}
                    else:
                        _ranked_mutation={}
            "rooms_recover":
                valid=_rooms.accept_recovery(result)
            "rooms_list":
                valid=_rooms.accept_page(context,result)
            "rooms_create","rooms_status","rooms_join","rooms_cancel":
                valid=_rooms.accept_receipt(operation,context,result)
                if valid and operation!="rooms_status" and not _room_mutation.is_empty():
                    if _room_mutation!=RoomJournal.record(operation,context) or not _room_journal.clear_pending(_origin,_actor,_room_mutation):
                        _room_journal_blocked=true
                        reply={"ok":false,"code":"room_journal_blocked"}
                    else:
                        _room_mutation={}
            "workshop_search":
                valid=_workshop.accept_search(context,result)
            "workshop_catalogue","workshop_own":
                valid=_workshop.accept_page("catalogue" if operation=="workshop_catalogue" else "own",context,result)
            "workshop_submit","workshop_status","workshop_withdraw":
                valid=Workshop.valid_receipt(operation,context,result)
                if valid and operation!="workshop_status":
                    _workshop.reset()
            "workshop_rating","workshop_rate":
                var checked: Dictionary=Feedback.summary(context,result)
                valid=not checked.is_empty()
                if valid:
                    reply=checked
            "workshop_report":
                valid=Feedback.reported(context,result)
            "workshop_download":
                var local_id: String=_downloads.import_download(context.get("id",""),result)
                valid=not local_id.is_empty()
                if valid:
                    reply={"ok":true,"id":result["id"],"map_id":local_id}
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
        _session_generation+=1
        _match.mark_interrupted()
        _match.require_refresh()
        _workshop.reset()
        _ranked.reset()
        _ranked_queue.reset()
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
