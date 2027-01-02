extends SceneTree

const Storage = preload("res://tests/helpers/ExternalQaProfile.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Playback=preload("res://scripts/ui/CampOrderPlayback3D.gd")
const Actions=preload("res://scripts/ui/CampBattleActions3D.gd")
const Report=preload("res://scripts/ui/BattleReport.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")

# The public inspection is separate from private service forecasts.
# Mirror visible/hidden camps and test that the HUD resets its text.
func _check_public_inspection(main:Control,map:Array)->void:
    var board:Control=main.board
    var hud:Control=main.immersive_battle_hud
    var saved:Dictionary=board.state
    var old_cell:Vector2i=board.inspected_cell
    var old_id:String=board.selected_id
    var old_ai:bool=board.ai_enabled
    board.ai_enabled=false
    for side in [0,1]:
        var own:=Vector2i(2 if side==0 else 7,5)
        var near:=Vector2i(2 if side==0 else 7,2)
        var far:=Vector2i(7 if side==0 else 2,5)
        var state:Dictionary=Session.start([
            Roles.make_unit("observer",side,Vector2i(2 if side==0 else 7,1),"line"),
            Roles.make_unit("foe",1-side,Vector2i(8 if side==0 else 1,6),"line")
        ],map,side,true)
        state["camps"]=[
            {"kind":"defensivo","owner":side,"pos":own,"hp":3,"max_hp":7,"vision":0},
            {"kind":"medico","owner":1-side,"pos":near,"hp":4,"max_hp":5,"vision":0},
            {"kind":"suministros","owner":1-side,"pos":far,"hp":6,"max_hp":6,"vision":0}]
        state=Visibility.update_exploration(state)
        assert(not Visibility.visible_cells(state,side).has(own))
        assert(Visibility.visible_cells(state,side).has(near))
        var before:Dictionary=state.duplicate(true)
        assert(Report.camp_inspection(state,side,own)=={"kind":"defensivo","owner":side,"hp":3,"max_hp":7})
        assert(Report.camp_inspection(state,side,near)["hp"]==4)
        assert(Report.camp_inspection(state,side,far).is_empty())
        board.state=state
        board.selected_id=""
        board.inspected_cell=own
        hud.refresh_from_board()
        assert(hud.idle_label.text=="Defensivo aliado · 3/7 PV")
        board.inspected_cell=near
        hud.refresh_from_board()
        assert(hud.idle_label.text=="Medico rival · 4/5 PV")
        board.inspected_cell=far
        hud.refresh_from_board()
        assert(hud.idle_label.text=="Selecciona una unidad para actuar" and hud.idle_label.tooltip_text.is_empty())
        var bad:Dictionary=state.duplicate(true)
        bad["camps"][1]["hp"]="4"
        assert(Report.camp_inspection(bad,side,near).is_empty())
        bad=state.duplicate(true)
        bad["camps"].append(bad["camps"][1].duplicate(true))
        assert(Report.camp_inspection(bad,side,near).is_empty())
        var finished:Dictionary=state.duplicate(true)
        finished["winner"]=side
        assert(Report.camp_inspection(finished,side,far)["hp"]==6)
        assert(state==before and board.state==before)
    board.state=saved
    board.inspected_cell=old_cell
    board.selected_id=old_id
    board.ai_enabled=old_ai
    hud.refresh_from_board()
    print("PASS camp health inspection: both viewers, hidden rival, known ally and cleared HUD")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Storage.begin(["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg", "user://camp_restore_configured_ci.json", "user://camp_restore_legacy_ci.json", "user://camp_restore_missing_ci.json"]):
        push_error("camp_order_hud QA requires a pre-start isolated profile; use tools/run_isolated_godot_qa.py")
        quit(1)
        return
    var main:Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board:Control=main.board
    board.autosave_enabled=false
    board.ai_enabled=false
    board.require_order_confirmation=true
    board.new_game(0,false,false,false,false,true,true,0,0,Vector2i(10,8))
    var map:Array=[]
    for y in range(8):
        var row:Array=[]
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var state:Dictionary=Session.start([
        Roles.make_unit("eng",0,Vector2i(3,2),"engineer"),
        Roles.make_unit("guard",0,Vector2i(4,3),"line"),
        Roles.make_unit("enemy",1,Vector2i(4,2),"engineer"),
        Roles.make_unit("other",1,Vector2i(8,6),"tank")
    ],map,0,false,false,true,true)
    board.state=state
    _check_public_inspection(main,map)
    main._open_battle_3d()
    var view:Control=main.battle_3d_view
    var hud:Control=view.immersive_hud
    assert(view.tap_battle_cell(Vector2i(3,2)))
    assert(not hud.camp_action_button.visible)
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    board.state=Session.configure_camps(state,rules)["state"]
    board.state["camps"]=[{"kind":"defensivo","owner":1,"pos":Vector2i(4,2),"hp":7,"max_hp":7,"vision":0}]
    view._refresh_from_board()
    assert(view.tap_battle_cell(Vector2i(3,2)))
    var before:Dictionary=board.state.duplicate(true)
    assert(hud.camp_action_button.visible)
    hud.camp_action_button.pressed.emit()
    assert(board.pending_order["kind"]=="deploy_camp")
    assert(hud.order_panel.visible and hud.camp_confirm_button.visible)
    assert(not hud.camp_confirm_button.disabled and board.state==before)
    var prepared_build:Dictionary=board.pending_order.duplicate(true)
    board.state["economy"]["credits"][0]=79
    var poor:Dictionary=board.state.duplicate(true)
    hud.refresh_from_board()
    assert(hud.camp_confirm_button.disabled and hud.order_cancel.visible)
    assert(hud.order_detail.text=="Orden ya no disponible")
    assert(board.state==poor and board.pending_order==prepared_build)
    board.state=before.duplicate(true)
    hud.refresh_from_board()
    assert(not hud.camp_confirm_button.disabled and hud.order_detail.text.contains("80 cr."))
    hud.order_cancel.pressed.emit()
    assert(board.pending_order.is_empty() and board.state==before)
    assert(view._scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
    hud.camp_action_button.pressed.emit()
    assert(board.state==before)
    hud.camp_confirm_button.pressed.emit()
    assert(board.pending_order.is_empty() and board.state["camps"].size()==2)
    assert(board.state["economy"]["credits"][0]==before["economy"]["credits"][0]-80)
    assert(view._scene.get_node_or_null("CampamentoTactico_defensivo_3_2")!=null)
    var camp_fx:Node=view._scene.get_node(Playback.CONTROLLER_NAME)
    var deployed_model:Node3D=view._scene.get_node("CampamentoTactico_defensivo_3_2")
    assert(camp_fx.active_count()==1 and deployed_model.get_meta("visual_deploy_progress")==0.0)
    camp_fx.advance(Actions.DEPLOY_TIME*0.5)
    assert(is_equal_approx(deployed_model.get_meta("visual_deploy_progress"),0.5))
    camp_fx.stop()
    assert(deployed_model.get_meta("visual_deploy_progress")==1.0 and camp_fx.active_count()==0)
    board.selected_id="eng"
    hud.refresh_from_board()
    assert(hud.unit_stats.text.contains("Defensivo aliado · 7/7 PV"))
    board.selected_id=""
    # An occupied enemy tile first retains the original unit-attack intent.
    assert(view.tap_battle_cell(Vector2i(4,3)))
    assert(view.tap_battle_cell(Vector2i(4,2)))
    assert(board.pending_order["kind"]=="attack")
    assert(hud.camp_action_button.visible)
    var prior:Dictionary=board.state.duplicate(true)
    hud.camp_action_button.pressed.emit()
    assert(board.pending_order["kind"]=="attack_camp")
    assert(board.state==prior and not hud.camp_confirm_button.disabled)
    assert(hud.order_detail.text=="Campamento · 7→2 PV")
    assert(hud.order_detail.tooltip_text.contains("-5 PV previstos"))
    var staged_attack:Dictionary=board.pending_order.duplicate(true)
    board.state["camps"][0]["kind"]="medico"
    board.state["camps"][0]["hp"]=5
    board.state["camps"][0]["max_hp"]=5
    var replacement:Dictionary=board.state.duplicate(true)
    hud.refresh_from_board()
    assert(hud.camp_confirm_button.visible and hud.camp_confirm_button.disabled)
    assert(hud.order_cancel.visible and hud.order_detail.text=="Orden ya no disponible")
    assert(hud.order_detail.tooltip_text.is_empty())
    assert(board.state==replacement and board.pending_order==staged_attack)
    board.state=prior.duplicate(true)
    board.selected_id="eng"
    hud.refresh_from_board()
    assert(hud.camp_confirm_button.disabled and hud.order_detail.text=="Orden ya no disponible")
    board.selected_id="guard"
    hud.refresh_from_board()
    assert(not hud.camp_confirm_button.disabled and hud.order_detail.text.contains("Campamento"))
    assert(board.state==prior and board.pending_order==staged_attack)
    hud.camp_confirm_button.pressed.emit()
    assert(board.state["camps"][0]["hp"]==2)
    camp_fx=view._scene.get_node(Playback.CONTROLLER_NAME)
    assert(camp_fx.active_count()==1 and camp_fx.get_child_count()==1)
    assert(camp_fx.get_child(0).get_meta("structural_damage")==5)
    assert(not camp_fx.get_child(0).get_meta("destroyed"))
    camp_fx.advance(Actions.HIT_TIME+0.1)
    assert(camp_fx.active_count()==0 and camp_fx.get_child_count()==0)
    assert(Report.camp_inspection(board.state,0,Vector2i(4,2))["hp"]==2)
    var lethal:Dictionary=prior.duplicate(true)
    lethal["camps"][0]["hp"]=2
    assert(Report.pending_preview(lethal,staged_attack).contains("2→0 PV · destrucción"))
    assert(board.state["units"][2]["hp"]==prior["units"][2]["hp"])
    assert(board.pending_order.is_empty() and not hud.camp_confirm_button.visible)
    assert(Codec.decode(Codec.encode(board.state))==board.state)
    # Confirm a real lethal attack through the same HUD and inspect the
    # rebuilt scene. The destroyed structure must never be resurrected.
    var surviving:Dictionary=board.state.duplicate(true)
    var finishing:Dictionary=surviving.duplicate(true)
    finishing["units"][1]["acted"]=false
    board.state=finishing
    view._refresh_from_board()
    assert(view.tap_battle_cell(Vector2i(4,3)))
    assert(view.tap_battle_cell(Vector2i(4,2)))
    hud.camp_action_button.pressed.emit()
    assert(board.pending_order["kind"]=="attack_camp")
    var exact:Dictionary=Session.attack_camp(finishing,"guard",Vector2i(4,2))
    assert(exact["valid"] and exact["destroyed"])
    hud.camp_confirm_button.pressed.emit()
    assert(board.state==exact["state"])
    assert(view._scene.get_node_or_null("CampamentoTactico_defensivo_4_2")==null)
    assert(view._scene.get_node_or_null("Unidad3D_enemy")!=null)
    camp_fx=view._scene.get_node(Playback.CONTROLLER_NAME)
    assert(camp_fx.active_count()==1 and camp_fx.get_child(0).get_meta("destroyed"))
    assert(camp_fx.get_child(0).get_meta("structural_damage")==2)
    camp_fx.advance(Actions.DESTROY_TIME+0.1)
    assert(camp_fx.active_count()==0 and camp_fx.get_child_count()==0)
    board.state=surviving
    view._refresh_from_board()
    assert(view._scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
    print("PASS camp live 3D playback: HUD deployment, surviving and lethal impacts, scene cleanup")
    # An acted friendly infantry occupant still receives the end-turn
    # forecast, not an immediate charge or a second action.
    board.state["camps"].append({"kind":"medico","owner":0,"pos":Vector2i(4,3),"hp":5,"max_hp":5,"vision":0})
    board.state["units"][1]["hp"]=7
    board.selected_id="guard"
    var service_before:Dictionary=board.state.duplicate(true)
    hud.refresh_from_board()
    assert(hud.unit_panel.visible and hud.unit_stats.text.contains("Fin de turno: +2 PV · 40 cr."))
    assert(board.state==service_before)
    board.selected_id="eng"
    hud.refresh_from_board()
    assert(not hud.unit_stats.text.contains("Fin de turno:"))
    # Real disk restore is a lifecycle boundary for a live 3D camp order.
    # Missing files must preserve the prepared order, but successful
    # restores discard it without charging or applying it to the new state.
    const Store=preload("res://scripts/core/SaveStore.gd")
    var configured_path: String="user://camp_restore_configured_ci.json"
    var legacy_path: String="user://camp_restore_legacy_ci.json"
    var missing_path: String="user://camp_restore_missing_ci.json"
    for path in [configured_path,legacy_path,missing_path]:
        for suffix in ["",".bak",".tmp"]:
            if FileAccess.file_exists(path+suffix):
                assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))==OK)
    assert(Store.save(before,configured_path,false))
    assert(Store.save(state,legacy_path,false))
    assert(main._load_game(configured_path))
    assert(board.state==before and not view.visible)
    assert(board.pending_order.is_empty() and board.selected_id.is_empty())
    main._process(0.0)
    main._open_battle_3d()
    assert(view.visible and view.tap_battle_cell(Vector2i(3,2)))
    assert(hud.camp_action_button.visible)
    hud.camp_action_button.pressed.emit()
    assert(board.pending_order.get("kind")=="deploy_camp")
    var saved_order:Dictionary=board.pending_order.duplicate(true)
    assert(not main._load_game(missing_path))
    assert(view.visible and board.pending_order==saved_order and board.state==before)
    # Restore a legacy match with no policy from a real file.
    assert(main._load_game(legacy_path))
    assert(not view.visible and board.state==state)
    assert(board.pending_order.is_empty() and board.selected_id.is_empty())
    assert(board.inspected_cell==Vector2i(-1,-1))
    assert(not board.state.has("camp_rules"))
    main._process(0.0)
    main._open_battle_3d()
    assert(view.visible and view.tap_battle_cell(Vector2i(3,2)))
    assert(not hud.camp_action_button.visible and board.pending_order.is_empty())
    # A subsequent load of the original configured match must re-enable
    # camp orders and preserve the exact pre-construction balance.
    assert(main._load_game(configured_path))
    assert(not view.visible and board.state==before)
    main._process(0.0)
    main._open_battle_3d()
    assert(view.visible and view.tap_battle_cell(Vector2i(3,2)))
    assert(hud.camp_action_button.visible)
    assert(board.state==before and board.pending_order.is_empty())
    view.close_view()
    _check_live_lethal_playback(main,map,rules)
    _check_live_ai_playback(main,map,rules)
    _check_live_ai_deployment(main,map,rules)
    for path in [configured_path,legacy_path,missing_path]:
        for suffix in ["",".bak",".tmp"]:
            if FileAccess.file_exists(path+suffix):
                assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))==OK)
    main.queue_free()
    await process_frame
    if not Storage.finish():
        push_error("camp_order_hud QA profile changed during test")
        quit(1)
        return
    print("PASS camp_order_hud profile isolation: live Main and disk fixtures use temporary player data")
    print("PASS camp order HUD: opt-in real 3D, explicit confirmation, cancellation, separate structural target, save and restore lifecycle")
    quit(0)


# The actual map-confirm button must consume precisely one real attack.
# Verify both hotseat viewers, stale cancellation, and the destroyed
# target's short-lived effect without leaving an actor in the new scene.
func _check_live_lethal_playback(main:Control,map:Array,rules:Dictionary)->void:
    var board:Control=main.board
    var view:Control=main.battle_3d_view
    var hud:Control=view.immersive_hud
    var events:Array[Dictionary]=[]
    var listener:Callable=func(event:Dictionary): events.append(event.duplicate(true))
    board.tactical_action_committed.connect(listener)
    for side in [0,1]:
        var target:=Vector2i(4,2)
        var state:Dictionary=Session.start([
            Roles.make_unit("guard",side,Vector2i(4,3),"line"),
            Roles.make_unit("enemy",1-side,target,"line"),
            Roles.make_unit("reserve",1-side,Vector2i(8,6),"tank")
        ],map,side,false,false,true,true)
        var configured:Dictionary=Session.configure_camps(state,rules)
        assert(configured["valid"])
        state=configured["state"]
        state["camps"]=[{"kind":"defensivo","owner":1-side,"pos":target,"hp":1,"max_hp":7,"vision":0}]
        var expected:Dictionary=Session.attack_camp(state,"guard",target)
        assert(expected["valid"] and expected["destroyed"])
        for stale in [true,false]:
            board.state=state.duplicate(true)
            board.selected_id=""
            board.pending_order.clear()
            assert(view.open_from_board(board))
            assert(view.tap_battle_cell(Vector2i(4,3)))
            assert(view.tap_battle_cell(target))
            assert(hud.camp_action_button.visible)
            hud.camp_action_button.pressed.emit()
            assert(board.pending_order["kind"]=="attack_camp")
            assert(view._scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
            events.clear()
            if stale:
                board.state["units"][0]["acted"]=true
                var snapshot:Dictionary=board.state.duplicate(true)
                view._confirm_3d_order()
                assert(board.state==snapshot and board.pending_order.is_empty() and events.is_empty())
                assert(view._scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
            else:
                hud.camp_confirm_button.pressed.emit()
                assert(board.state==expected["state"] and events.size()==1)
                assert(events[0]["kind"]=="attack_camp" and events[0]["result"]==expected)
                assert(view._scene.get_meta("viewer")==side)
                assert(view._scene.get_node_or_null("CampamentoTactico_defensivo_4_2")==null)
                var controller:Node=view._scene.get_node(Playback.CONTROLLER_NAME)
                assert(controller.active_count()==1 and controller.get_child_count()==1)
                assert(controller.get_child(0).get_meta("destroyed"))
                assert(controller.get_child(0).get_meta("structural_damage")==1)
                controller.advance(Actions.DESTROY_TIME)
                assert(controller.active_count()==0 and controller.get_child_count()==0)
                view._confirm_3d_order()
                assert(events.size()==1 and board.state==expected["state"])
                assert(Codec.decode(Codec.encode(board.state))==board.state)
            view.close_view()
            assert(view._scene==null and board.pending_order.is_empty())
    board.tactical_action_committed.disconnect(listener)
    print("PASS camp live mirrored playback: destruction, one signal, stale rejection and cleanup")


# Real Main processing drives the same automatic refresh as the game.
# A hidden action must not rebuild the public scene, and a closed or
# superseded action must never leak an old impact into a new scene.
func _check_live_ai_playback(main:Control,map:Array,rules:Dictionary)->void:
    var board:Control=main.board
    var view:Control=main.battle_3d_view
    board.ai_enabled=true
    board.set_process(false)
    for mode in ["visible","hidden","no_fog","fast","closed","stale"]:
        var target:=Vector2i(7,5)
        var observer:=Vector2i(1,1) if mode=="hidden" else Vector2i(7,3)
        var state:Dictionary=Session.start([
            Roles.make_unit("observer",0,observer,"line"),
            Roles.make_unit("raider",1,Vector2i(8,5),"line")
        ],map,1,mode!="no_fog",false,true)
        var configured:Dictionary=Session.configure_camps(state,rules)
        assert(configured["valid"])
        state=configured["state"]
        state["units"][1]["moved"]=true
        state["camps"]=[{"kind":"defensivo","owner":0,"pos":target,"hp":5,"max_hp":7,"vision":0}]
        state=Visibility.update_exploration(state)
        var expected:Dictionary=Session.attack_camp(state,"raider",target)
        assert(expected["valid"] and expected["destroyed"])
        board.state=state
        board.selected_id=""
        board.pending_order.clear()
        board.ai_detailed=mode!="fast"
        assert(view.open_from_board(board))
        assert(board.is_connected("tactical_action_committed",view._on_camp_board_action))
        var old_scene:Node3D=view._scene
        var previous_id:int=old_scene.get_instance_id()
        main._process(0.0)
        assert(board._begin_ai_turn() and board._advance_ai_action())
        assert(board.state==expected["state"])
        assert(view._camp_ai_receipt.is_empty()==(mode in ["hidden","fast"]))
        if mode=="closed":
            view.close_view()
            assert(not board.is_connected("tactical_action_committed",view._on_camp_board_action))
            assert(view._camp_ai_receipt.is_empty())
            assert(view.open_from_board(board))
        if mode=="stale":
            board._complete_ai_turn()
        main._process(0.0)
        assert(view._camp_ai_receipt.is_empty())
        var active:Node=view._scene.get_node_or_null(Playback.CONTROLLER_NAME)
        if mode in ["visible","no_fog"]:
            assert(active!=null and active.active_count()==1)
            assert(active.get_child(0).get_meta("destroyed"))
            assert(view._scene.get_node_or_null("CampamentoTactico_defensivo_7_5")==null)
            assert(view._scene.get_instance_id()!=previous_id)
            active.stop()
        else:
            assert(active==null)
            if mode=="hidden":
                assert(view._scene.get_instance_id()==previous_id)
        if board._ai_running:
            board._complete_ai_turn()
        assert(board.state==Session.end_turn(expected["state"])["state"])
        main._process(0.0)
        assert(view._scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
        assert(view._camp_ai_receipt.is_empty())
        view.close_view()
        assert(not board.is_connected("tactical_action_committed",view._on_camp_board_action))
    board.ai_enabled=false
    board.set_process(true)
    print("PASS camp live AI playback: real Main refresh, visible/hidden/fast, close and stale turn cleanup")

# Deployments use a different path: there is no prior camp model to capture.
# Exercise Main._process rather than calling the animation helper directly.
func _check_live_ai_deployment(main:Control,map:Array,rules:Dictionary)->void:
    var board:Control=main.board
    var view:Control=main.battle_3d_view
    board.ai_enabled=true
    board.set_process(false)
    var cell:=Vector2i(6,2)
    for mode in ["visible","hidden","no_fog","fast","replaced","mode_changed"]:
        var state:Dictionary=Session.start([
            Roles.make_unit("engineer",1,cell,"engineer"),
            Roles.make_unit("artillery",0,Vector2i(6,4),"artillery")
        ],map,1,mode!="no_fog",false,true,true)
        for site in state["economy"]["sites"]:
            site["owner"]=1
        var configured:Dictionary=Session.configure_camps(state,rules)
        assert(configured["valid"])
        state=configured["state"]
        state["units"][0]["moved"]=true
        state["units"][1]["vision"]=1 if mode=="hidden" else 3
        state=Visibility.update_exploration(state)
        var before:Dictionary=state.duplicate(true)
        var expected:Dictionary=Session.deploy_camp(state,"engineer","defensivo")
        assert(expected["valid"])
        board.state=state
        board.selected_id=""
        board.pending_order.clear()
        board.ai_detailed=mode!="fast"
        assert(view.open_from_board(board))
        assert(view._scene.get_node_or_null("CampamentoTactico_defensivo_6_2")==null)
        assert(board.is_connected("tactical_action_committed",view._on_camp_board_action))
        var scene_id:int=view._scene.get_instance_id()
        main._process(0.0)
        assert(board._begin_ai_turn() and board._advance_ai_action())
        assert(board.state==expected["state"] and state==before)
        assert(view._camp_ai_receipt.is_empty()==(mode in ["hidden","fast"]))
        if mode=="replaced":
            var actual:Dictionary=board.state
            board.state=actual.duplicate(true)
            assert(board.state==actual and not is_same(board.state,actual))
        elif mode=="mode_changed":
            board.ai_detailed=false
        main._process(0.0)
        assert(view._camp_ai_receipt.is_empty())
        var controller:Node=view._scene.get_node_or_null(Playback.CONTROLLER_NAME)
        var model:Node3D=view._scene.get_node_or_null("CampamentoTactico_defensivo_6_2")
        if mode in ["visible","no_fog"]:
            assert(controller!=null and controller.active_count()==1 and model!=null)
            assert(view._scene.get_instance_id()!=scene_id)
            assert(model.get_meta("visual_deploy_progress")==0.0)
            controller.advance(Actions.DEPLOY_TIME)
            assert(controller.active_count()==0 and model.get_meta("visual_deploy_progress")==1.0)
        else:
            assert(controller==null)
            if mode=="hidden":
                assert(view._scene.get_instance_id()==scene_id and model==null)
            else:
                assert(model!=null and model.get_meta("visual_deploy_progress")==1.0)
        assert(board.state==expected["state"])
        assert(Codec.decode(Codec.encode(board.state))==board.state)
        board._complete_ai_turn()
        assert(board.state==Session.end_turn(expected["state"])["state"])
        main._process(0.0)
        assert(view._camp_ai_receipt.is_empty() and view._scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
        view.close_view()
        assert(not board.is_connected("tactical_action_committed",view._on_camp_board_action))
    board.ai_enabled=false
    board.set_process(true)
    print("PASS camp live AI deployment: real Main refresh, six modes, identity and exact ledger")
