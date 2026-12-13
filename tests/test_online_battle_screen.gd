extends SceneTree
const Scene = preload("res://scenes/OnlineBattlePrototype.tscn")
const Provider = preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Model = preload("res://scripts/online/OnlineTacticalIntentV1.gd")
const KEY := "sb_publishable_qa_test_only_123"
const MATCH := "00000000-0000-0000-0000-000000000003"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args:=OS.get_cmdline_user_args()
    assert(args.size()==2)
    var session=Controller.new()
    root.add_child(session)
    assert(session.configure_test_journal(args[1]))
    var provider=Provider.new()
    root.add_child(provider)
    assert(provider.configure(session,args[0],args[0],KEY,true))
    assert(provider.sign_in("qa@example.invalid","test-password-only"))
    var auth: Dictionary=await provider.completed
    assert(auth["ok"])
    assert(session.refresh_inbox("matches"))
    var result: Array=await session.operation_result
    assert(result[1]["ok"])
    assert(session.open_match(MATCH))
    result=await session.operation_result
    assert(result[1]["ok"] and session.can_order())
    var original: Dictionary=session.current_view()
    var screen=Scene.instantiate()
    assert(screen.bind_match(session,provider,MATCH))
    root.add_child(screen)
    await process_frame
    assert(screen._canvas._view==original and screen._own.item_count==1 and screen._enemy.item_count==1)
    assert(screen._canvas._view["terrain"][7][9]=="unknown")
    assert(Model.build(original,0,"resupply","map_0")=={"kind":"resupply","args":{"unit":"map_0"}})
    assert(Model.build(original,0,"move","map_1","",Vector2i(1,0)).is_empty())
    assert(Model.build(original,0,"attack","map_0","hidden").is_empty())
    assert(Model.build(original,0,"move","map_0","",Vector2i(99,0)).is_empty())
    var tampered:=original.duplicate(true)
    tampered["units"][1]["pos"]=[9,7]
    assert(Model.build(tampered,0,"end_turn").is_empty())
    screen._mode.select(0)
    screen._own.select(0)
    screen._selected_cell(Vector2i(1,0))
    assert(not screen._submit.disabled)
    screen._ask_order()
    screen._selected_cell(Vector2i(2,0))
    assert(screen._pending.is_empty())
    screen._confirm.confirmed.emit()
    assert(not session.busy())
    screen._selected_cell(Vector2i(1,0))
    screen._ask_order()
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    result=await session.operation_result
    assert(not result[1]["ok"] and not session.pending_order().is_empty())
    assert(session.current_view()==original and screen._submit.disabled and not screen._retry.disabled)
    var pending: Dictionary=session.pending_order()
    screen._ask_retry()
    assert(screen._pending["retry"]==pending)
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    result=await session.operation_result
    assert(result[1]["ok"] and session.pending_order().is_empty())
    assert(session.current_view()==original and not session.can_order())
    screen._refresh.pressed.emit()
    result=await session.operation_result
    assert(result[1]["ok"] and session.current_view()["units"][0]["pos"]==[1,0])
    screen._mode.select(1)
    screen._own.select(0)
    screen._enemy.select(0)
    screen._actions()
    assert(not screen._submit.disabled)
    screen._ask_order()
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    result=await session.operation_result
    assert(result[1]["ok"] and int(session.current_view()["units"][1]["hp"])==10)
    screen._refresh.pressed.emit()
    result=await session.operation_result
    assert(result[1]["ok"] and int(session.current_view()["units"][1]["hp"])==4)
    screen._mode.select(3)
    screen._actions()
    screen._ask_order()
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    result=await session.operation_result
    assert(result[1]["ok"] and int(session.current_view()["active_seat"])==0)
    screen._refresh.pressed.emit()
    result=await session.operation_result
    assert(result[1]["ok"] and int(session.current_view()["active_seat"])==1)
    assert(screen._submit.disabled and not session.can_order())
    provider.logout_local()
    assert(screen._canvas._view.is_empty() and screen._own.item_count==0 and screen._enemy.item_count==0 and screen._submit.disabled)
    screen.queue_free()
    provider.queue_free()
    session.queue_free()
    await process_frame
    print("PASS Online tactical screen: scoped fog, exact retry, confirmed move, attack and end turn")
    quit(0)
