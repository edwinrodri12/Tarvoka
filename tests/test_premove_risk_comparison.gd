extends SceneTree

const Compare = preload("res://scripts/ui/MoveRiskComparison.gd")
const Card = preload("res://scripts/ui/MoveRiskCard.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    call_deferred("_run")

func _terrain() -> Array:
    var result: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        result.append(row)
    result[3][4] = "forest"
    result[2][3] = "mountain"
    return result

func _run() -> void:
    var ally: Dictionary = Roles.make_unit("A",0,Vector2i(3,3),"line")
    var foe: Dictionary = Roles.make_unit("X",1,Vector2i(5,3),"tank")
    foe["move_points"] = 0
    var hidden: Dictionary = Roles.make_unit("Y",1,Vector2i(9,7),"tank")
    hidden["move_points"] = 0
    var map: Array = _terrain()
    var battle: Dictionary = Session.start([ally,foe,hidden],map,
        0,false,false,false,false)
    var origin: Vector2i = Vector2i(3,3)
    var forest: Vector2i = Vector2i(4,3)
    var mountain: Vector2i = Vector2i(3,2)
    var staged: Dictionary = {"kind":"move","unit_id":"A","cell":forest,"target_id":""}
    var original: Dictionary = battle.duplicate(true)
    var result: Dictionary = Compare.evaluate(battle,staged,0,false)
    _check_risk_authority(map)
    _check_card_authority(result)
    assert(result["valid"])
    assert(result["unit_id"] == "A")
    assert(result["from"] == origin and result["to"] == forest)
    assert(result["threat_before"] == 0 and result["threat_after"] == 1)
    assert(result["threat_delta"] == 1)
    assert(result["cover_before"] == 0 and result["cover_after"] == 1)
    assert(result["cover_delta"] == 1)
    assert(result["tier"] == "higher")
    assert(result["move_cost"] > 0)
    assert(str(result["caveat"]).contains("teórico"))
    assert(battle == original)

    var high: Dictionary = Compare.evaluate(battle,
        {"kind":"move","unit_id":"A","cell":mountain},0,false)
    assert(high["valid"] and high["cover_after"] == 2)
    assert(high["cover_delta"] == 2)
    var city: Dictionary = battle.duplicate(true)
    city["economy"] = {"sites":[
        {"pos":Vector2i(2,3),"kind":"city","owner":0}
    ],"credits":[0,0]}
    var town: Dictionary = Compare.evaluate(city,
        {"kind":"move","unit_id":"A","cell":Vector2i(2,3)},0,false)
    assert(town["valid"] and town["cover_after"] == 1)
    assert(city["economy"]["sites"][0]["owner"] == 0)

    assert(not Compare.evaluate(battle,{},0)["valid"])
    assert(not Compare.evaluate(battle,{"kind":"attack","unit_id":"A","cell":forest},0)["valid"])
    assert(not Compare.evaluate(battle,{"kind":"move","unit_id":"Y","cell":forest},0)["valid"])
    assert(not Compare.evaluate(battle,{"kind":"move","unit_id":"A","cell":Vector2i(9,7)},0)["valid"])
    assert(not Compare.evaluate(battle,{"kind":"move","unit_id":"A","cell":Vector2i(-1,1)},0)["valid"])
    assert(not Compare.evaluate(battle,staged,1)["valid"])
    assert(not Compare.evaluate(battle,staged,-1)["valid"])
    var moved: Dictionary = original.duplicate(true)
    moved["units"][0]["moved"] = true
    assert(not Compare.evaluate(moved,staged,0)["valid"])
    var finished: Dictionary = original.duplicate(true)
    finished["winner"] = 0
    assert(not Compare.evaluate(finished,staged,0)["valid"])

    # Fog: changing private data belonging to an enemy outside current
    # vision cannot affect the comparison or its confidence statement.
    var with_fog: Dictionary = Session.start([ally,foe,hidden],map,
        0,true,false,false,false)
    var visible: Dictionary = Visibility.visible_cells(with_fog,0)
    assert(visible.has(forest) and not visible.has(Vector2i(9,7)))
    var fog_evaluation: Dictionary = Compare.evaluate(with_fog,staged,0,true)
    assert(fog_evaluation["valid"] and fog_evaluation["fog"])
    assert(str(fog_evaluation["caveat"]).contains("niebla"))
    var changed: Dictionary = with_fog.duplicate(true)
    for unit in changed["units"]:
        if str(unit["id"]) == "Y":
            unit["hp"] = 1
            unit["ammo"] = 0
            unit["fuel"] = 0
            unit["attack_range"] = 8
            unit["move_points"] = 12
        if str(unit["id"]) == "X":
            unit["ammo"] = 0
            unit["fuel"] = 0
            unit["acted"] = true
    assert(Compare.evaluate(changed,staged,0,true) == fog_evaluation)

    # Real battle controller: selecting a destination creates a pending
    # order and shows a brief card in BOTH horizontal HUDs; no action
    # executes until the existing confirm handler fires.
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    main.board.require_order_confirmation = true
    main.board.state = original.duplicate(true)
    main.board.selected_id = "A"
    main.board.threat_preview_enabled = false
    main._set_compact_hud(true)
    main._process(0.0)
    assert(not main.compact_move_risk_card.visible)
    assert(not main.sidebar_move_risk_card.visible)
    assert(not main.immersive_battle_hud.order_advisory.visible)
    main.board._request_order(forest,{})
    assert(main.board.pending_order.get("kind","") == "move")
    main._process(0.0)
    assert(main.compact_move_risk_card.visible)
    assert(main.sidebar_move_risk_card.visible)
    assert(not main.compact_info_panel.visible)
    assert(main._last_move_risk_snapshot["threat_delta"] == 1)
    assert(main._last_move_risk_snapshot["cover_delta"] == 1)
    assert(main.compact_move_risk_card.metrics_label.text.contains("0 → 1"))
    assert(main.compact_move_risk_card.heading_label.text.contains("MAYOR EXPOSICIÓN"))
    await _check_immersive_move_advisory(main,original)
    assert(not main.compact_move_risk_card.mouse_filter == Control.MOUSE_FILTER_STOP)
    assert(main.board.state == original)
    # An otherwise valid move must not advertise risk or permit a legacy
    # confirmation when its actor is no longer selected or input is locked.
    var original_pending:Dictionary=main.board.pending_order
    var denied:=0
    for mode in ["selection","campaign","ai","compare"]:
        main.board.selected_id="" if mode=="selection" else "A"
        main.board.campaign_locked=mode=="campaign"
        main.board._ai_running=mode=="ai"
        main.board.compare_mode=mode=="compare"
        main._process(0.0)
        assert(not main.immersive_battle_hud.pending_order_available)
        assert(not main.immersive_battle_hud.order_advisory.visible and main.immersive_battle_hud.order_advisory.text.is_empty())
        assert(not main.compact_move_risk_card.visible and not main.sidebar_move_risk_card.visible)
        assert(not main._last_move_risk_snapshot["valid"])
        assert(main.confirm_button.disabled and main.compact_confirm.disabled and main.expanded_confirm.disabled)
        if mode=="compare":
            main.board.compare_mode=true
        main.compact_confirm.pressed.emit()
        assert(main.board.state==original and is_same(main.board.pending_order,original_pending))
        denied+=1
    main.board.selected_id="A"
    main.board.campaign_locked=false
    main.board._ai_running=false
    main.board.compare_mode=false
    main._process(0.0)
    assert(denied==4 and main.immersive_battle_hud.pending_order_available and main.compact_move_risk_card.visible)
    assert(main.immersive_battle_hud.order_advisory.is_visible_in_tree())
    print("PASS classic move forecast boundary: four denied contexts, exact pending reference and restored risk")
    var pending: Dictionary = main.board.pending_order.duplicate(true)
    main.board.queue_redraw()
    await process_frame
    assert(main.board.pending_order == pending and main.board.state == original)
    main._set_compact_hud(false)
    main.board.set_isometric(true)
    main._process(0.0)
    assert(main.sidebar_move_risk_card.visible)
    assert(main.board.pending_order == pending and main.board.state == original)
    main._cancel_selection()
    main._process(0.0)
    assert(not main.compact_move_risk_card.visible)
    assert(not main.sidebar_move_risk_card.visible)
    assert(main.board.state == original)
    main.board.selected_id = "A"
    main.board._request_order(forest,{})
    main._process(0.0)
    assert(main.compact_move_risk_card.visible)
    assert(main.board.confirm_pending_order())
    main._process(0.0)
    assert(main.board.pending_order.is_empty())
    assert(not main.compact_move_risk_card.visible)
    assert(not main.sidebar_move_risk_card.visible)
    assert(main.board.state != original)

    # Attacks keep their own combat forecast instead of showing move risk.
    main.board.state = original.duplicate(true)
    main.board.selected_id = "A"
    main.board.pending_order = {"kind":"attack","unit_id":"A",
        "cell":Vector2i(5,3),"target_id":"X"}
    main._process(0.0)
    assert(not main.compact_move_risk_card.visible)
    assert(not main.sidebar_move_risk_card.visible)
    main.board.pending_order.clear()
    var enemy_turn: Dictionary = original.duplicate(true)
    enemy_turn["faction"] = 1
    main.board.state = enemy_turn
    main.board.ai_enabled = true
    main.board.pending_order = staged.duplicate(true)
    main._process(0.0)
    assert(not main._last_move_risk_snapshot["valid"])
    assert(not main.compact_move_risk_card.visible)
    assert(main.board.state == enemy_turn)
    main.queue_free()
    print("PASS premove risk: genuine legal delta, fog-safe visible intel, mountain/city cover, compact/desktop cards and zero pre-confirm actions")
    quit(0)


func _check_risk_authority(terrain: Array) -> void:
    var phases: int=0
    var actors: int=0
    var orders: int=0
    var recoveries: int=0
    for side in [0,1]:
        for fog in [false,true]:
            var base: Dictionary=Session.start([
                Roles.make_unit("A",0,Vector2i(3,3),"line"),
                Roles.make_unit("X",1,Vector2i(6,3),"line")
            ],terrain,side,fog)
            var uid: String="A" if side==0 else "X"
            var pending: Dictionary={"kind":"move","unit_id":uid,"cell":Vector2i(2 if side==0 else 7,3),"target_id":""}
            var original: Dictionary=base.duplicate(true)
            var quote: Dictionary=Compare.evaluate(base,pending,side)
            assert(quote["valid"] and quote["fog"]==fog)
            for field in ["winner","faction"]:
                for value in [null,false,"0",2,-2,"missing"]:
                    var state: Dictionary=base.duplicate(true)
                    if value is String and value=="missing":
                        state.erase(field)
                    else:
                        state[field]=value
                    var frozen: Dictionary=state.duplicate(true)
                    assert(Compare.evaluate(state,pending,side)=={"valid":false} and state==frozen)
                    phases+=1
            for field in ["id","hp","faction","pos"]:
                var state: Dictionary=base.duplicate(true)
                for unit in state["units"]:
                    if unit["id"]==uid:
                        unit[field]={"id":7,"hp":"10","faction":str(side),"pos":"3,3"}[field]
                var frozen: Dictionary=state.duplicate(true)
                assert(Compare.evaluate(state,pending,side)=={"valid":false} and state==frozen)
                actors+=1
            for field in ["kind","unit_id","cell"]:
                var malformed: Dictionary=pending.duplicate(true)
                malformed[field]={"kind":false,"unit_id":7,"cell":"2,3"}[field]
                var frozen: Dictionary=malformed.duplicate(true)
                assert(Compare.evaluate(base,malformed,side)=={"valid":false} and malformed==frozen)
                orders+=1
            assert(Compare.evaluate(base,pending,side)==quote and base==original)
            recoveries+=1
    assert(phases==48 and actors==16 and orders==12 and recoveries==4)
    print("PASS premove public authority: 48 invalid phases, 16 invalid actors, 12 invalid orders, 4 exact recoveries, no mutation")

func _check_card_authority(valid: Dictionary) -> void:
    assert(valid["valid"])
    var rejected: int=0
    var recovered: int=0
    for compact in [false,true]:
        var card=Card.new()
        card.compact=compact
        root.add_child(card)
        var original: Dictionary=valid.duplicate(true)
        for mode in range(12):
            card.bind_comparison(valid)
            assert(card.visible and not card.metrics_label.text.is_empty())
            var malformed: Dictionary=valid.duplicate(true)
            match mode:
                0: malformed["valid"]="true"
                1: malformed.erase("to")
                2: malformed["to"]="4,3"
                3: malformed["to"]=Vector2i(-1,0)
                4: malformed.erase("threat_delta")
                5: malformed["cover_after"]="1"
                6: malformed["threat_before"]=-1
                7: malformed["threat_delta"]=99
                8: malformed["cover_delta"]=99
                9: malformed["tier"]="lower"
                10: malformed["headline"]=""
                11: malformed["caveat"]=false
            var frozen: Dictionary=malformed.duplicate(true)
            card.bind_comparison(malformed)
            assert(not card.visible and card.heading_label.text.is_empty())
            assert(card.metrics_label.text.is_empty() and card.note_label.text.is_empty())
            assert(malformed==frozen and valid==original)
            rejected+=1
            card.bind_comparison(valid)
            assert(card.visible and card.heading_label.text.contains(valid["headline"]))
            assert(card.note_label.text==valid["caveat"] and valid==original)
            recovered+=1
        card.queue_free()
    assert(rejected==24 and recovered==24)
    print("PASS risk card authority: 24 invalid projections hidden, 24 legal recoveries, both native layouts, no mutation")


func _check_immersive_move_advisory(main:Control,fixture:Dictionary)->void:
    var hud:Control=main.immersive_battle_hud
    var board:Control=main.board
    var pending:Dictionary=board.pending_order
    var quote:Dictionary=main._last_move_risk_snapshot
    var frozen:Dictionary=quote.duplicate(true)
    var expected:String="Riesgo teór. 0→1 · Cob +0→+1"
    assert(hud.order_advisory.is_visible_in_tree() and hud.order_advisory.text==expected)
    assert(hud.order_advisory.tooltip_text.contains(quote["caveat"]))
    hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    var layouts:int=0
    for dims in [Vector2(560,280),Vector2(780,360),Vector2(1280,720)]:
        hud.size=dims
        hud.reflow_for_size(dims)
        await process_frame
        await process_frame
        var bounds:Rect2=hud.order_panel.get_global_rect()
        var notice:Rect2=hud.order_advisory.get_global_rect()
        assert(bounds.encloses(notice) and hud.get_global_rect().encloses(bounds))
        assert(not notice.intersects(hud.order_cancel.get_global_rect()))
        assert(hud.order_cancel.size.x>=44.0 and hud.order_cancel.size.y>=44.0)
        layouts+=1
    hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    main.layout_for_size(main.get_viewport_rect().size)
    await process_frame
    hud.bind_order_advisory(pending.duplicate(true),quote,{})
    assert(not hud.order_advisory.visible and hud.order_advisory.text.is_empty())
    hud.bind_order_advisory(pending,quote,{})
    assert(hud.order_advisory.text==expected)
    board.pending_order=pending.duplicate(true)
    hud.bind_order_advisory(pending,quote,{})
    assert(not hud.order_advisory.visible)
    board.pending_order=pending
    hud.bind_order_advisory(pending,quote,{})
    assert(hud.order_advisory.text==expected)
    for mode in range(3):
        var bad:Dictionary=quote.duplicate(true)
        match mode:
            0: bad["to"]=Vector2i(8,7)
            1: bad["unit_id"]="OTRO"
            2: bad["threat_delta"]=99
        hud.bind_order_advisory(pending,bad,{})
        assert(hud.order_advisory.text=="Riesgo sin estimación visible")
        assert(hud.order_advisory.tooltip_text.contains("No garantiza seguridad"))
        hud.bind_order_advisory(pending,quote,{})
        assert(hud.order_advisory.text==expected)
    assert(board.state==fixture and is_same(board.pending_order,pending) and quote==frozen and layouts==3)
    print("PASS immersive move advisory: 3 native layouts, 2 stale orders denied, 3 contradictory quotes withheld, exact risk recovery")
