extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Site = preload("res://scripts/ui/SiteInteractionData.gd")
const Card = preload("res://scripts/ui/BuildingInfoPanel.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    call_deferred("_run")

func _unit(state: Dictionary, uid: String) -> Dictionary:
    for unit in state["units"]:
        if unit["id"]==uid:
            return unit
    return {}

func _run() -> void:
    var map: Array = []
    for y in range(8):
        var row: Array = []
        row.resize(10)
        row.fill("plain")
        map.append(row)
    map[0][0]="water"
    map[0][9]="water"
    var dock := Vector2i(9,0)
    var air := Vector2i(9,6)
    var red := Vector2i(4,4)
    var attack := Roles.make_unit("M",0,Vector2i(3,4),"line")
    var state: Dictionary = Session.start([
        attack,Roles.make_unit("R",1,red,"line"),
        Roles.make_unit("S",0,Vector2i(8,0),"line"),
        Roles.make_unit("A",0,air,"engineer")
    ],map,0,false,false,true,true)
    assert(not state.is_empty())
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.ai_enabled=false
    main.board.autosave_enabled=false
    main.board.state=state
    main.board.selected_id=""
    main._open_battle_3d()
    var view = main.battle_3d_view
    # The attacker occupies the neutral city, S holds the pier, A the airstrip.
    var badges: Array=[]
    assert(view.status_overlay._captures.size()==3)
    for entry in view.status_overlay._captures:
        assert(is_instance_valid(entry.model) and entry.left==20 and entry.strength==10)
        badges.append(str(entry.model.name))
    badges.sort()
    assert(badges==["Unidad3D_A","Unidad3D_M","Unidad3D_S"])
    assert(view.tap_battle_cell(red) and view.enemy_card.is_visible_in_tree())
    assert(view.enemy_card.unit_id=="R" and view.enemy_card.health_label.text.contains("/"))
    assert(not str(view.enemy_card.find_children("*","Label",true,false).map(func(item):return item.text)).contains("Combustible") and main.board.state==state)
    assert(view.tap_battle_cell(Vector2i(3,4)))
    assert(not view.enemy_card.visible)
    assert(view.tap_battle_cell(red) and view.enemy_card.visible)
    assert(main.board.state==state)
    assert(view.tap_battle_cell(red))
    var now: Dictionary = main.board.state
    var loss: int = int(_unit(state,"R")["hp"])-int(_unit(now,"R")["hp"])
    assert(loss>0)
    # The number waits for the hit: saying it with the shot still in the air
    # told the end of the exchange before it was seen.
    assert(view.hit_feedback.numbers_now().is_empty())
    var readout := false
    for i in range(240):
        await process_frame
        readout = view.hit_feedback.numbers_now().any(func(number): return number["text"]=="-%d" % loss)
        if readout:
            break
    assert(readout)
    assert(view.immersive_hud.unit_stats.text.contains("PV ") and view.immersive_hud.unit_stats.text.contains("/"))
    view.close_view()
    var shadow: Dictionary = state.duplicate(true)
    shadow["fog_enabled"]=true
    for unit in shadow["units"]:
        if unit["faction"]==0:
            unit["vision"]=1
    _unit(shadow,"R")["pos"]=Vector2i(7,3)
    shadow=Visibility.update_exploration(shadow)
    main.board.state=shadow
    main.board.selected_id=""
    main._open_battle_3d()
    view.tap_battle_cell(Vector2i(7,3))
    assert(not view.enemy_card.visible)
    view.close_view()

    var marker: Dictionary = Site.describe(state,dock,0)
    var ground_marker: Dictionary = Site.describe(state,air,0)
    assert(marker["capture_pending"] and ground_marker["capture_pending"])
    var card := Card.new()
    root.add_child(card)
    card.bind_site(marker,false)
    assert(card.status_label.text.contains("0/20") and card.capture_label.text.contains("Faltan 2 turnos"))
    assert(marker.capturers[0].at_site and marker.capturers[0].id=="S" and marker.capturers[0].distance==0)
    var halfway: Dictionary = Session.end_turn(state).state
    assert(Economy.site_at(halfway.economy,dock).owner==1)
    card.bind_site(Site.describe(halfway,dock,0),false)
    assert(card.status_label.text.contains("10/20") and card.capture_label.text.contains("Falta 1 turno"))
    var injured: Dictionary=halfway.duplicate(true)
    _unit(injured,"S").hp=4
    card.bind_site(Site.describe(injured,dock,0),false)
    assert(card.status_label.text.contains("10/20") and card.capture_label.text.contains("Faltan 3 turnos"))
    var captured: Dictionary = Session.end_turn(Session.end_turn(halfway).state).state
    assert(Economy.site_at(captured["economy"],dock)["owner"]==0)
    assert(Economy.site_at(captured["economy"],air)["owner"]==0)
    assert(Economy.site_at(state["economy"],dock)["owner"]==1)
    var occupied: Dictionary = state.duplicate(true)
    occupied["units"].append(Roles.make_unit("N",1,dock,"patrol"))
    assert(not bool(Site.describe(occupied,dock,0)["capture_pending"]))
    assert(Economy.site_at(Economy.finish_turn(occupied)["economy"],dock)["owner"]==1)
    card.free()
    main.free()
    print("PASS battle readability: visible enemy card, real HP loss, hidden intel, coast and airfield capture")
    quit(0)
