extends Control
# Navigation host for the certified Workshop and local editor. Main can bind
# its real session and receive battle/exit requests without replacing saves.
signal back_requested
signal offline_battle_ready(state: Dictionary)
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Drafts = preload("res://scripts/community/CommunityMapDraftStoreV1.gd")
const WorkshopScene = preload("res://scenes/WorkshopPrototype.tscn")
const EditorScene = preload("res://scenes/CommunityMapEditorPrototype.tscn")
const Codec = preload("res://scripts/core/SaveCodec.gd")
var _session
var _drafts = Drafts.new()
var _workshop
var _editor
var _navigation_pending := false

func bind_session(session: Variant, drafts: Variant = null) -> bool:
    if is_inside_tree() or not session is Controller or not is_instance_valid(session):
        return false
    if drafts!=null and not drafts is Drafts:
        return false
    _session=session
    if drafts!=null:
        _drafts=drafts
    return true

func _ready() -> void:
    if not is_instance_valid(_session):
        _session=Controller.new()
        add_child(_session)
    _workshop=WorkshopScene.instantiate()
    if not _workshop.bind_session(_session,_drafts):
        _workshop.free()
        _workshop=null
        return
    _workshop.back_requested.connect(_exit_workshop)
    _workshop.editor_requested.connect(func(): _open_editor(""))
    _workshop.edit_draft_requested.connect(_open_editor)
    _workshop.offline_battle_ready.connect(_forward_battle)
    add_child(_workshop)

func _exit_workshop() -> void:
    if not is_instance_valid(_editor) and not _navigation_pending:
        back_requested.emit()

func _open_editor(id: String) -> void:
    if _navigation_pending or is_instance_valid(_editor) or not is_instance_valid(_workshop):
        return
    var next=EditorScene.instantiate()
    if not next.bind_library(_drafts,id):
        next.free()
        return
    _editor=next
    _editor.back_requested.connect(_return_to_workshop)
    _editor.offline_battle_ready.connect(_forward_editor_battle)
    _workshop.hide()
    add_child(_editor)

func _return_to_workshop() -> void:
    if _navigation_pending or not is_instance_valid(_editor):
        return
    _navigation_pending=true
    _editor.hide()
    _editor.queue_free()
    _editor=null
    call_deferred("_restore_workshop")

func _restore_workshop() -> void:
    if is_instance_valid(_workshop):
        _workshop.refresh_local_library()
        _workshop.show()
    _navigation_pending=false

func _forward_battle(state: Dictionary) -> void:
    if _navigation_pending or is_instance_valid(_editor) or not is_instance_valid(_workshop) or not _workshop.visible:
        return
    _emit_validated_battle(state)

func _forward_editor_battle(state: Dictionary) -> void:
    if _navigation_pending or not is_instance_valid(_editor) or not _editor.visible:
        return
    _emit_validated_battle(state)

func _emit_validated_battle(state: Dictionary) -> void:
    # Validate/clone rather than letting a receiver mutate the library state.
    var encoded := Codec.encode(state)
    if encoded.is_empty():
        return
    var validated := Codec.decode(encoded)
    if not validated.is_empty():
        offline_battle_ready.emit(validated)

func request_back() -> void:
    if is_instance_valid(_editor):
        _editor.request_back()
    elif _workshop._confirm.visible:
        _workshop._confirm.hide()
        _workshop._confirm.canceled.emit()
    else:
        _exit_workshop()

func save_before_play() -> bool:
    return not is_instance_valid(_editor) or _editor.save_before_play()

func show_start_error() -> void:
    if is_instance_valid(_editor):
        _editor.show_start_error()
    else:
        _workshop._status.text = "No se pudo iniciar el mapa. Tu partida se conserva."
