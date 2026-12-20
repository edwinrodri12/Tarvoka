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
    var hits: Node = view._scene.get_node_or_null("LecturasDeDañoConfirmado")
    assert(loss>0 and hits!=null)
    var readout := false
    for hit in hits.get_children():
        readout = readout or hit.text.begins_with("−%d PV" % loss)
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
    assert(card.capture_label.text.contains("0/1") and card.capture_label.text.contains("Falta"))
    var captured: Dictionary = Economy.finish_turn(state)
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
