extends Control
# Host for the online lobby, player-scoped tactical screen and Workshop.
# The application owns the configured provider/controller, not the scenes.
signal back_requested
signal offline_battle_ready(state: Dictionary)
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Provider = preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const LobbyScene = preload("res://scenes/OnlineLobbyPrototype.tscn")
const BattleScene = preload("res://scenes/OnlineBattlePrototype.tscn")
const WorkshopScene = preload("res://scenes/WorkshopNavigation.tscn")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
var _session
var _provider
var _templates: Array=[]
var _rooms_enabled:=false
var _ranked_enabled:=false
var _lobby
var _workshop
var _battle
var _switching := false

func bind_runtime(session: Variant, provider: Variant, templates: Array, rooms_enabled: bool=false, ranked_enabled: bool=false) -> bool:
    if is_inside_tree() or not session is Controller or not provider is Provider or not provider.configured_for(session):
        return false
    # Reuse the lobby's exact trusted catalogue contract before accepting the
    # runtime. No credentials are copied into the host.
    var probe=LobbyScene.instantiate()
    var valid: bool=probe.bind_runtime(session,provider,templates,rooms_enabled,ranked_enabled)
    probe.free()
    if not valid:
        return false
    _session=session
    _provider=provider
    _templates=templates.duplicate(true)
    _rooms_enabled=rooms_enabled
    _ranked_enabled=ranked_enabled
    return true

func _ready() -> void:
    if not is_instance_valid(_session):
        _session=Controller.new()
        add_child(_session)
    _lobby=LobbyScene.instantiate()
    if is_instance_valid(_provider):
        if not _lobby.bind_runtime(_session,_provider,_templates,_rooms_enabled,_ranked_enabled):
            push_error("Online lobby runtime rejected")
    _lobby.back_requested.connect(_exit_host)
    _lobby.workshop_requested.connect(_open_workshop)
    _lobby.match_ready.connect(_open_match)
    add_child(_lobby)

func _exit_host() -> void:
    if not _switching and is_instance_valid(_lobby) and _lobby.visible:
        back_requested.emit()

func _open_workshop() -> void:
    if _switching or not is_instance_valid(_lobby) or not _lobby.visible or _session.busy():
        return
    if is_instance_valid(_provider) and _provider.busy():
        return
    if not is_instance_valid(_workshop):
        _workshop=WorkshopScene.instantiate()
        if not _workshop.bind_session(_session):
            _workshop.free()
            _workshop=null
            return
        _workshop.back_requested.connect(_return_lobby,CONNECT_DEFERRED)
        _workshop.offline_battle_ready.connect(_offline_requested)
        add_child(_workshop)
    _lobby.hide()
    _workshop.show()

func _open_match(id: String) -> void:
    if _switching or not is_instance_valid(_lobby) or not _lobby.visible or is_instance_valid(_battle) or not is_instance_valid(_provider) or not Protocol.valid_uuid(id):
        return
    var next=BattleScene.instantiate()
    if not next.bind_match(_session,_provider,id):
        next.free()
        return
    _battle=next
    _battle.back_requested.connect(_return_lobby,CONNECT_DEFERRED)
    _lobby.hide()
    add_child(_battle)

func _return_lobby() -> void:
    if _switching:
        return
    _switching=true
    if is_instance_valid(_battle):
        _battle.hide()
        _battle.queue_free()
        _battle=null
    if is_instance_valid(_workshop):
        _workshop.hide()
    _lobby.show()
    _switching=false

func _offline_requested(state: Dictionary) -> void:
    if is_instance_valid(_workshop) and _workshop.visible and not _switching:
        offline_battle_ready.emit(state.duplicate(true))
