extends SceneTree
const Scene = preload("res://scenes/OnlineLobbyPrototype.tscn")
const Provider = preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const KEY := "sb_publishable_qa_test_only_123"
const INVITE := "00000000-0000-0000-0000-000000000003"
var _opened := ""

func _initialize() -> void:
    create_timer(70.0).timeout.connect(_watchdog)
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Native QA watchdog: script did not complete")
    quit(2)

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    assert(args.size()==2)
    var unconfigured=Scene.instantiate()
    root.add_child(unconfigured)
    assert(unconfigured._login.disabled and not unconfigured._online.visible)
    unconfigured.queue_free()
    await process_frame
    var session=Controller.new()
    root.add_child(session)
    assert(session.configure_test_journal(args[1]))
    var provider=Provider.new()
    root.add_child(provider)
    assert(provider.configure(session,args[0],args[0],KEY,true))
    var screen=Scene.instantiate()
    assert(not screen.bind_runtime(session,provider,[{"id":"../unsafe","title":"Invalid"}]))
    assert(screen.bind_runtime(session,provider,[{"id":"valley","title":"Valle"}]))
    screen.match_ready.connect(func(id: String): _opened=id)
    root.add_child(screen)
    screen._email.text="qa@example.invalid"
    screen._password.text="test-password-only"
    screen._actions()
    assert(screen._password.secret and not screen._login.disabled)
    screen._login.pressed.emit()
    assert(screen._password.text.is_empty() and not screen._online.visible)
    var auth: Dictionary=await provider.completed
    assert(auth["ok"] and screen._online.visible)
    screen._profile.pressed.emit()
    var result: Array=await session.operation_result
    assert(result[1]["ok"] and screen._handle.text=="qa_player" and not screen._handle.editable)
    screen._discoverable.button_pressed=true
    screen._register.pressed.emit()
    result=await session.operation_result
    assert(result[1]["ok"] and session.profile()["discoverable"])
    screen._lookup.text="other"
    screen._actions()
    screen._find.pressed.emit()
    result=await session.operation_result
    assert(result[1]["ok"] and not screen._invite.disabled)
    screen._invite.pressed.emit()
    screen._confirm.canceled.emit()
    screen._confirm.hide()
    assert(screen._pending.is_empty() and not session.busy())
    screen._invite.pressed.emit()
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    result=await session.operation_result
    assert(not result[1]["ok"] and not screen._invite_retry.is_empty())
    var original: String=screen._invite_retry["id"]
    screen._invite.pressed.emit()
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    result=await session.operation_result
    assert(result[1]["ok"] and result[1]["invitation_id"]==original and screen._invite_retry.is_empty())
    screen._refresh.pressed.emit()
    result=await session.operation_result
    assert(result[1]["ok"] and screen._list.item_count==1)
    screen._select(0)
    screen._act.pressed.emit()
    assert(screen._pending["action"]=="join")
    screen._tabs.current_tab=1
    assert(screen._pending.is_empty() and screen._list.item_count==0)
    screen._confirm.confirmed.emit()
    assert(not session.busy())
    screen._tabs.current_tab=0
    screen._select(0)
    screen._act.pressed.emit()
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    result=await session.operation_result
    assert(result[1]["code"]=="joined")
    screen._tabs.current_tab=1
    screen._refresh.pressed.emit()
    result=await session.operation_result
    assert(result[1]["ok"] and screen._list.item_count==1)
    screen._select(0)
    screen._act.pressed.emit()
    result=await session.operation_result
    assert(result[1]["ok"] and _opened==INVITE)
    assert(session.current_view()["revision"]==0 and not screen._resume.disabled)
    screen._logout.pressed.emit()
    assert(not provider.has_session() and not session.has_session())
    assert(screen._list.item_count==0 and not screen._online.visible and screen._handle.text.is_empty())
    assert(screen._lookup.text.is_empty() and screen._password.text.is_empty() and screen._email.text.is_empty())
    screen.queue_free()
    provider.queue_free()
    session.queue_free()
    await process_frame
    print("PASS Online lobby: actual login, profile, invitation retry, join, scoped match view and logout")
    quit(0)
