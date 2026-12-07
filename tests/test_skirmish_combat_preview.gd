extends SceneTree

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Preview = preload("res://scripts/ui/CombatPreviewData.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var attacker := Roles.make_unit("A",0,Vector2i(1,2),"line")
    var defender := Roles.make_unit("X",1,Vector2i(2,2),"line")
    var map: Array = Scenarios.terrain(1)
    assert(map[2][2] == "forest")
    var state: Dictionary = Session.start([attacker,defender],map,0,true)
    var snapshot: Dictionary = state.duplicate(true)
    var preview_order := {
        "kind":"attack","unit_id":"A","target_id":"X","cell":Vector2i(2,2)
    }
    var hinted: Dictionary = Hints.for_unit(state,"A")["attacks"][Vector2i(2,2)]
    var forecast: Dictionary = Preview.estimate(state,preview_order)
    assert(bool(forecast["valid"]))
    assert(int(forecast["enemy_loss"]) == mini(int(defender["hp"]),int(hinted["damage"])))
    assert(int(forecast["counter_max"]) == int(hinted["counter_damage"]))
    assert(int(forecast["defender_after"]) == maxi(0,int(defender["hp"])-int(hinted["damage"])))
    assert(str(forecast["explanation"]).contains("Cobertura enemiga: +1"))
    assert(str(forecast["counter_note"]).contains("MAXIMA"))
    assert(state == snapshot)
    var summit: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(4,0),"line"),
        Roles.make_unit("X",1,Vector2i(4,1),"line")
    ],map)
    var high_order := {"kind":"attack","unit_id":"A","target_id":"X","cell":Vector2i(4,1)}
    assert(str(Preview.estimate(summit,high_order)["explanation"]).contains("Ataque desde altura: +1"))
    var uphill: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(4,1),"line"),
        Roles.make_unit("X",1,Vector2i(4,0),"line")
    ],map)
    high_order["cell"] = Vector2i(4,0)
    assert(str(Preview.estimate(uphill,high_order)["explanation"]).contains("Ataque cuesta arriba: -1"))
    var disposable: Dictionary = Session.start([
        Roles.make_unit("F",0,Vector2i(2,2),"fpv"),
        Roles.make_unit("T",1,Vector2i(3,2),"tank")
    ],map)
    var kamikaze: Dictionary = Preview.estimate(disposable,{
        "kind":"attack","unit_id":"F","target_id":"T","cell":Vector2i(3,2)
    })
    assert(bool(kamikaze["valid"]))
    assert(bool(kamikaze["consumed"]) and int(kamikaze["attacker_after_min"]) == 0)
    # A hypothetical unseen reacted flag is never used to tell the player
    # that a defender cannot respond. No hidden ammo or readiness leaks.
    var altered: Dictionary = state.duplicate(true)
    altered["units"][1]["reacted"] = true
    assert(int(Preview.estimate(altered,preview_order)["counter_max"]) == int(forecast["counter_max"]))
    var forged: Dictionary = preview_order.duplicate(true)
    forged["target_id"] = "OTRO"
    assert(not bool(Preview.estimate(state,forged).get("valid",false)))
    var hidden: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,2),"line"),
        Roles.make_unit("X",1,Vector2i(8,6),"line")
    ],map,0,true)
    forged["target_id"] = "X"
    forged["cell"] = Vector2i(8,6)
    assert(not bool(Preview.estimate(hidden,forged).get("valid",false)))
    assert(not bool(Preview.estimate(state,{}).get("valid",false)))

    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board = main.board
    assert(main.skirmish_setup != null)
    assert(not main.skirmish_setup.visible)
    var battle_snapshot: Dictionary = board.state.duplicate(true)
    main._prepare_skirmish()
    var setup: Control = main.skirmish_setup
    assert(setup.visible)
    assert(board.state == battle_snapshot)
    setup.apply_preset(0)
    var choices: Dictionary = setup.options()
    assert(choices["roster"] == 0 and choices["economy"] == 0 and choices["size"] == 0)
    setup.apply_preset(2)
    choices = setup.options()
    assert(choices["roster"] == 2 and choices["economy"] == 1 and choices["objective"] == 1)
    assert(choices["scenario"] == Scenarios.RANDOM_SCENARIO_ID)
    assert(board.state == battle_snapshot)
    setup.load_choices({"scenario":0,"size":0,"roster":0,"fog":0,"economy":1,
        "objective":0,"balance":0,"first":0,"seed":12345})
    assert(setup.options()["economy"] == 0) # Invalid classic+economy combination normalized.
    assert(setup.economy_picker.disabled)
    # The setup button only requests an existing confirmation. No automatic reset.
    setup.start_button.pressed.emit()
    assert(board.state == battle_snapshot)
    assert(main.new_game_dialog != null)
    main.new_game_dialog.confirmed.emit()
    assert(not setup.visible)
    assert(board.state["faction"] == 0)
    assert(board.state["terrain"].size() == 8)

    board.state = state
    board.selected_id = "A"
    board.inspected_cell = Vector2i(2,2)
    board.pending_order = preview_order
    main._process(0.0)
    assert(main.compact_combat_preview.visible)
    assert(main.sidebar_combat_preview.visible)
    assert(main.compact_combat_preview.exchange.text.contains("Respuesta hasta"))
    assert(main.compact_combat_preview.effects.text.contains("Cobertura enemiga"))
    assert(not main.compact_info_panel.visible) # One compact overlay, never two.
    var same_state: Dictionary = board.state.duplicate(true)
    _check_classic_forecast_boundary(main,preview_order)
    board.cancel_selection()
    main._process(0.0)
    assert(not main.compact_combat_preview.visible)
    assert(board.state == same_state)

    main.queue_free()
    for suffix in ["",".bak"]:
        var path: String = "user://tarvoka_autosave_v1.json" + suffix
        if FileAccess.file_exists(path):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
    print("PASS skirmish setup and combat forecast: presets, confirmation, forest cover, counter upper bound, fog privacy, HUD")
    quit(0)

func _check_classic_forecast_boundary(main:Control,order:Dictionary)->void:
    var board:Control=main.board
    board.autosave_enabled=false
    var original:Dictionary=board.state
    var old_ai:bool=board.ai_enabled
    var old_confirm:bool=board.require_order_confirmation
    board.require_order_confirmation=true
    var denied:=0
    for mode in ["selection","campaign","ai","compare","rival"]:
        board.state=original.duplicate(true)
        board.ai_enabled=old_ai
        board.selected_id="A"
        board.campaign_locked=false
        board._ai_running=false
        board.compare_mode=false
        board.pending_order=order.duplicate(true)
        if mode=="selection":
            board.selected_id=""
        elif mode=="campaign":
            board.campaign_locked=true
        elif mode=="ai":
            board._ai_running=true
        elif mode=="compare":
            board.compare_mode=true
        else:
            board.ai_enabled=true
            board.state["faction"]=1
            board.selected_id="X"
            board.pending_order={"kind":"attack","unit_id":"X","target_id":"A","cell":Vector2i(1,2)}
        # The pure quote really is valid even while its UI context is not.
        assert(Preview.estimate(board.state,board.pending_order).get("valid",false))
        var snapshot:Dictionary=board.state.duplicate(true)
        var pending_ref:Dictionary=board.pending_order
        var pending_snapshot:Dictionary=pending_ref.duplicate(true)
        main._process(0.0)
        assert(not main.immersive_battle_hud.pending_order_available)
        assert(not main.compact_combat_preview.visible and not main.sidebar_combat_preview.visible)
        assert(main.order_preview_label.text=="Orden no disponible. Cancela la selección.")
        assert(main.confirm_button.disabled and main.compact_confirm.disabled and main.expanded_confirm.disabled)
        assert(not main.cancel_button.disabled and not main.compact_cancel.disabled and not main.expanded_cancel.disabled)
        # Main may retire a conflicting compare session during refresh.
        # Reproduce the same context at dispatch, before the next frame.
        if mode=="compare":
            board.compare_mode=true
        main.confirm_button.pressed.emit()
        main.compact_confirm.pressed.emit()
        main.expanded_confirm.pressed.emit()
        assert(board.state==snapshot and is_same(board.pending_order,pending_ref) and board.pending_order==pending_snapshot)
        denied+=1
    board.state=original
    board.ai_enabled=old_ai
    board.selected_id="A"
    board.campaign_locked=false
    board._ai_running=false
    board.compare_mode=false
    board.require_order_confirmation=old_confirm
    board.pending_order=order.duplicate(true)
    main._process(0.0)
    assert(main.immersive_battle_hud.pending_order_available)
    assert(main.compact_combat_preview.visible and main.sidebar_combat_preview.visible)
    assert(not main.confirm_button.disabled and not main.compact_confirm.disabled and not main.expanded_confirm.disabled)
    assert(denied==5)
    print("PASS classic combat forecast boundary: five valid pure quotes denied by context, fifteen forced confirmations and recovery")
