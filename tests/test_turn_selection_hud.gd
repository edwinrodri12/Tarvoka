extends SceneTree

const Readout = preload("res://scripts/ui/BattleTurnReadout.gd")
const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var ally: Dictionary = Roles.make_unit("A",0,Vector2i(1,2),"tank")
    var enemy: Dictionary = Roles.make_unit("X",1,Vector2i(2,2),"tank")
    var state: Dictionary = Session.start([ally,enemy],Scenarios.terrain(0),0,true,false,true,true)
    state[Identity.STATE_FIELD] = {"0":"union_verde","1":"orden_onix"}
    var before: Dictionary = state.duplicate(true)
    _check_readout_authority(before)
    _check_action_flag_parity(before)
    _check_unique_unit_identity()
    var idle: Dictionary = Readout.snapshot(state,"",{},true)
    assert(idle["state"] == "active")
    assert(idle["title"] == "TU TURNO")
    assert(idle["total"] == 1 and idle["ready"] == 1)
    assert(str(idle["detail"]).contains("Selecciona una unidad"))
    assert(idle["turn_text"] == Identity.name_for(state,0))
    var chosen: Dictionary = Readout.snapshot(state,"A",{},true)
    assert(chosen["selected"] == "A")
    assert(chosen["state"] == "selected")
    assert(str(chosen["detail"]).contains("ARMA PREPARADA"))
    assert(str(chosen["detail"]).contains("MOVIMIENTO SIN USAR"))
    state["units"][0]["moved"] = true
    var moved: Dictionary = Readout.snapshot(state,"A",{},true)
    assert(str(moved["detail"]).contains("MOVIMIENTO AGOTADO"))
    state["units"][0]["acted"] = true
    var used: Dictionary = Readout.snapshot(state,"A",{},true)
    assert(used["state"] == "used" and used["ready"] == 0)
    # Restore the exact source state: old saves may not have a "moved" key.
    state = before.duplicate(true)
    var order: Dictionary = Readout.snapshot(state,"A",
        {"kind":"attack","cell":Vector2i(2,2),"target_id":"X"},true)
    assert(order["state"] == "pending" and order["detail"].contains("SIN CONFIRMAR"))
    assert(state == before)

    # In solo mode, opponent status must not reveal army counts, HP or ammo.
    state["faction"] = 1
    var hidden: Dictionary = Readout.snapshot(state,"X",{},true)
    assert(hidden["state"] == "enemy")
    assert(hidden["total"] == 0 and hidden["ready"] == 0)
    assert(hidden["selected"] == "")
    assert(hidden["detail"] == "Espera a que termine el turno enemigo.")
    var local: Dictionary = Readout.snapshot(state,"X",{},false)
    assert(local["title"] == "TURNO JUGADOR 2")
    assert(local["total"] == 1 and local["ready"] == 1)
    assert(local["selected"] == "X")
    state["winner"] = 0
    assert(Readout.snapshot(state,"X",{},true)["state"] == "finished")

    # Actual Main scene: compact/desktop share the same readout and a
    # turn-change notification never changes the match or saves.
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.ai_enabled = false
    main.board.autosave_enabled = false
    main.board.battery_saver = false
    main.board.state = before.duplicate(true)
    main.board.selected_id = "A"
    main._last_turn_side = 0
    main._process(0.0)
    assert(main.compact_turn_cue != null and main.expanded_turn_cue != null)
    assert(main.compact_turn_cue.text == main.expanded_turn_cue.text)
    assert(main.compact_turn_cue.text.contains("ARMA PREPARADA"))
    assert(main.board.state == before)
    main.board.require_order_confirmation = true
    main.board._request_order(Vector2i(2,2),{"id":"X"})
    assert(main.board.pending_order.get("kind","") == "attack")
    main._process(0.0)
    assert(main.compact_turn_cue.text.contains("SIN CONFIRMAR"))
    var unchanged: Dictionary = main.board.state.duplicate(true)
    main._end_turn()
    assert(main.board.state == unchanged)
    assert(not main.board.pending_order.is_empty())
    main.board.pending_order.clear()
    main.board.selected_id = ""
    main._process(0.0)
    main._end_turn()
    main._process(0.0)
    assert(int(main.board.state["faction"]) == 1)
    assert(main.turn_banner.visible)
    assert(main.turn_banner_label.text.contains("TURNO JUGADOR 2"))
    assert(main.compact_turn_cue.text.contains("TURNO JUGADOR 2"))
    assert(main.board.state != unchanged)
    main.board.battery_saver = true
    main._show_turn_banner("Prueba",Color.WHITE)
    assert(not main.turn_banner.visible)
    main.queue_free()
    print("PASS turn/selection HUD: legal unit statuses, hotseat, safe fog, pending orders, turn cue and battery saver")
    quit(0)


func _check_readout_authority(fixture:Dictionary)->void:
    var phases:int=0
    var malformed_rows:int=0
    for side in [0,1]:
        var base:Dictionary=fixture.duplicate(true)
        base["faction"]=side
        var uid:String="A" if side==0 else "X"
        var enemy_id:String="X" if side==0 else "A"
        for field in ["winner","faction"]:
            for value in [null,false,"0",2,-2]:
                var state:Dictionary=base.duplicate(true)
                state[field]=value
                var frozen:Dictionary=state.duplicate(true)
                var report:Dictionary=Readout.snapshot(state,uid,{},false)
                assert(report["state"]=="inactive" and report["ready"]==0 and report["total"]==0)
                assert(report["selected"]=="" and report["turn_text"]=="")
                assert(state==frozen)
                phases+=1
        for field in ["faction","hp","id"]:
            var state:Dictionary=base.duplicate(true)
            for unit in state["units"]:
                if unit["id"]==uid:
                    unit[field]={"faction":str(side),"hp":"10","id":7}[field]
            var frozen:Dictionary=state.duplicate(true)
            var report:Dictionary=Readout.snapshot(state,uid,{},false)
            assert(report["state"]=="active" and report["total"]==0 and report["ready"]==0)
            assert(report["selected"]=="" and not report["detail"].contains(enemy_id+" ·"))
            assert(state==frozen)
            malformed_rows+=1
        var legal:Dictionary=Readout.snapshot(base,uid,{},false)
        assert(legal["state"]=="selected" and legal["selected"]==uid and legal["total"]==1 and legal["ready"]==1)
    assert(phases==20 and malformed_rows==6)
    print("PASS turn readout authority: 20 invalid phases, 6 malformed own rows ignored, 2 legal recoveries")

# A corrupted flag cannot claim a ready unit in either native presenter;
# attention navigation remains a read-only inspection of a real low-HP unit.
func _check_action_flag_parity(fixture: Dictionary) -> void:
    var denied: int = 0
    var legacy: int = 0
    var valid: int = 0
    for side in [0,1]:
        var base: Dictionary = fixture.duplicate(true)
        base["faction"] = side
        var index: int = side
        var uid: String = base["units"][index]["id"]
        base["units"][index]["hp"] = 2
        base["units"][index]["acted"] = false
        base["units"][index].erase("moved")
        var canonical: Dictionary = Readout.snapshot(base,uid,{},false)
        var queues: Dictionary = Navigation.queues(base,side,false)
        assert(canonical["ready"] == 1 and canonical["state"] == "selected")
        assert(queues["ready"].size() == 1 and queues["attention"].size() == 1)
        for field in ["acted","moved"]:
            for n in range(7):
                var state: Dictionary = base.duplicate(true)
                if n == 6:
                    state["units"][index].erase(field)
                else:
                    state["units"][index][field] = [null,"false",0,0.0,{},[]][n]
                var frozen: Dictionary = state.duplicate(true)
                var reading: Dictionary = Readout.snapshot(state,uid,{},false)
                var nav: Dictionary = Navigation.queues(state,side,false)
                if field == "moved" and n == 6:
                    assert(reading == canonical and nav == queues)
                    legacy += 1
                else:
                    assert(reading["ready"] == 0 and reading["total"] == 1)
                    assert(reading["state"] == "unavailable" and reading["detail"].contains("ACCIONES NO DISPONIBLES"))
                    assert(nav["ready"].is_empty() and nav["attention"] == queues["attention"])
                    denied += 1
                assert(state == frozen)
        for moved in [false,true]:
            for acted in [false,true]:
                var state: Dictionary = base.duplicate(true)
                state["units"][index]["moved"] = moved
                state["units"][index]["acted"] = acted
                var frozen: Dictionary = state.duplicate(true)
                var reading: Dictionary = Readout.snapshot(state,uid,{},false)
                var nav: Dictionary = Navigation.queues(state,side,false)
                assert(reading["ready"] == (0 if acted else 1))
                assert(nav["ready"].size() == reading["ready"] and nav["attention"] == queues["attention"])
                assert(reading["state"] == ("used" if acted else "selected"))
                assert(state == frozen)
                valid += 1
    assert(denied == 26 and legacy == 2 and valid == 8)
    print("PASS HUD action flag parity: 26 malformed flags denied, 2 legacy omissions, 8 legal combinations, attention retained")

# A conflicting hostile or destroyed record must not make a friendly
# shortcut ambiguous. Unrelated legal units remain available.
func _check_unique_unit_identity() -> void:
    var checks: int = 0
    for side in [0,1]:
        var base: Dictionary = Session.start([
            Roles.make_unit("A",side,Vector2i(1,1),"line"),
            Roles.make_unit("B",side,Vector2i(1,2),"line"),
            Roles.make_unit("X",1-side,Vector2i(8,5),"line")
        ],Scenarios.terrain(0),side,false)
        base["units"][0]["hp"] = 2
        var canonical: Dictionary = Navigation.queues(base,side)
        assert(canonical["ready"].size() == 2 and canonical["attention"].size() == 1)
        for mode in range(5):
            var state: Dictionary = base.duplicate(true)
            match mode:
                0: state["units"][2]["id"] = "A"
                1: state["units"][2]["id"] = "A"; state["units"][2]["hp"] = 0
                2:
                    var duplicate: Dictionary = state["units"][0].duplicate(true)
                    duplicate["acted"] = true
                    state["units"].append(duplicate)
                3: state["units"][0]["pos"] = Vector2i(-1,1)
                4: state["units"][0]["pos"] = "1,1"
            var frozen: Dictionary = state.duplicate(true)
            var reading: Dictionary = Readout.snapshot(state,"A",{},false)
            var nav: Dictionary = Navigation.queues(state,side)
            assert(reading["total"] == 1 and reading["ready"] == 1 and reading["selected"].is_empty())
            assert(nav["ready"].size() == 1 and nav["ready"][0]["id"] == "B")
            assert(nav["attention"].is_empty())
            assert(Navigation.next_unit(nav,"ready","A")["id"] == "B")
            assert(state == frozen)
            checks += 1
        assert(Navigation.queues(base,side) == canonical)
    assert(checks == 10)
    print("PASS quick navigation identity: ten ambiguous or invalid positions denied, both viewers, unrelated units and recovery preserved")
