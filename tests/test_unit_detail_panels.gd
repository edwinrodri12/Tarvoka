extends SceneTree

const FullData = preload("res://scripts/ui/UnitDetailData.gd")
const DetailPanel = preload("res://scripts/ui/UnitDetailPanel.gd")
const CompactCard = preload("res://scripts/ui/UnitDossierView.gd")
const Dossier = preload("res://scripts/ui/UnitDossierData.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    root.size = Vector2i(960,540)
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board = main.board
    board.autosave_enabled=false
    board.ai_enabled=false
    board.new_game(0,false,false,false,true,true,true)
    var chosen: Dictionary={}
    for unit in board.state.get("units",[]):
        if unit is Dictionary and int(unit.get("faction",-1))==0 and (
                int(unit.get("hp",0))>0):
            chosen=unit
            break
    assert(not chosen.is_empty())
    var uid: String=str(chosen["id"])
    board.selected_id=uid
    board.inspected_cell=chosen["pos"]
    main._process(0.0)
    main._set_compact_hud(true)
    var hud=main.immersive_battle_hud
    assert(hud.unit_panel.visible)
    assert(hud.unit_panel.mouse_filter==Control.MOUSE_FILTER_STOP)
    var original: Dictionary=board.state.duplicate(true)
    var details: Dictionary=FullData.inspect(board.state,uid,0)
    assert(str(details.get("kind",""))=="friendly")
    assert(details.has("stat_pairs") and details["stat_pairs"].size()>=10)
    await _check_retained_detail_rows(details)
    _check_detail_identity_boundary()
    _check_compact_public_supply()
    await _check_private_panel_projection()
    assert(int(details.get("hp",0))==int(chosen["hp"]))
    assert(FullData.inspect(board.state,uid,1).is_empty())
    assert(FullData.inspect(board.state,"missing",0).is_empty())
    hud.unit_details_requested.emit(uid)
    var panel=main.unit_detail_panel
    assert(panel!=null and panel.visible)
    assert(panel.inspected_id==uid)
    assert(panel.title_label.text!="")
    assert(panel.health.value==float(chosen["hp"]))
    assert(panel.stats_grid.get_child_count()>=10)
    assert(board.state==original)
    panel.close_button.pressed.emit()
    assert(not panel.visible)

    # Tap actual clickable bottom-left HUD card, then verify switching or
    # cancelling selection closes the details with no hidden side effects.
    var tap:=InputEventMouseButton.new()
    tap.button_index=MOUSE_BUTTON_LEFT
    tap.pressed=true
    hud._on_unit_card_input(tap)
    assert(panel.visible)
    panel.close_button.pressed.emit()
    var finger:=InputEventScreenTouch.new()
    finger.index=0
    finger.position=Vector2(30,30)
    finger.pressed=true
    hud._on_unit_card_input(finger)
    assert(panel.visible)
    board.selected_id=""
    main._process(0.0)
    assert(not panel.visible)
    assert(board.state==original)

    # Previewing an enemy's private state does not unlock friendly data.
    var enemy_id: String=""
    for unit in board.state.get("units",[]):
        if unit is Dictionary and int(unit.get("faction",-1))==1:
            enemy_id=str(unit["id"])
            break
    assert(not enemy_id.is_empty())
    assert(FullData.inspect(board.state,enemy_id,0).is_empty())

    # The complete panel is also wired to the same HUD inside live 3D.
    board.selected_id=uid
    board.inspected_cell=chosen["pos"]
    main._open_battle_3d()
    var view=main.battle_3d_view
    assert(view!=null and view.visible)
    view.immersive_hud.unit_details_requested.emit(uid)
    assert(view.unit_detail_panel.visible)
    assert(view.unit_detail_panel.inspected_id==uid)
    assert(board.state==original)
    view.unit_detail_panel.close_button.pressed.emit()
    assert(not view.unit_detail_panel.visible)
    view.close_view()

    main.queue_free()
    await process_frame
    print("PASS UNIT DETAIL PANELS: real HP/attack/supply, mobile touch, 3D HUD, no enemy leaks or spending")
    quit(0)


# Native node identities and actual text, rather than timing assumptions,
# demonstrate that unchanged-schema updates do not rebuild the grid.
func _check_retained_detail_rows(details: Dictionary) -> void:
    var host := Control.new()
    root.add_child(host)
    var panel: Control = DetailPanel.new()
    host.add_child(panel)
    var closed: Array = []
    panel.close_requested.connect(func():
        closed.append(panel.inspected_id)
        panel.hide()
    )
    var frozen: Dictionary=details.duplicate(true)
    panel.bind_dossier(details)
    var initial: Array=panel.stats_grid.get_children()
    var count: int=initial.size()
    assert(count==details["stat_pairs"].size())
    var refreshes: int=0
    for frame in range(32):
        panel.bind_dossier(details.duplicate(true))
        assert(panel.stats_grid.get_children()==initial)
        for index in range(count):
            var label: Label=initial[index].get_child(0).get_child(1)
            assert(label.text==str(details["stat_pairs"][index]["value"]))
        refreshes+=1
    for frame in range(8):
        var changed: Dictionary=details.duplicate(true)
        changed["hp"]=frame+1
        changed["stat_pairs"][0]["value"]="updated %d"%frame
        panel.bind_dossier(changed)
        assert(panel.stats_grid.get_children()==initial)
        assert(initial[0].get_child(0).get_child(1).text=="updated %d"%frame)
        assert(panel.health.value==minf(float(frame+1),panel.health.max_value))
        refreshes+=1
    var other: Dictionary=details.duplicate(true)
    other["unit_id"]="other-unit"
    panel.bind_dossier(other)
    assert(panel.inspected_id=="other-unit")
    assert(panel.stats_grid.get_children()==initial)
    assert(initial[0].get_child(0).get_child(1).text==str(details["stat_pairs"][0]["value"]))
    var changed_schema: Dictionary=other.duplicate(true)
    changed_schema["stat_pairs"][0]["name"]="TEST"
    panel.bind_dossier(changed_schema)
    var replacement: Array=panel.stats_grid.get_children()
    assert(replacement.size()==count and replacement[0]!=initial[0])
    assert(replacement[0].get_child(0).get_child(0).text=="TEST")
    await process_frame
    for retired in initial:
        assert(not is_instance_valid(retired))
    panel.bind_dossier(details)
    var blocked: int=0
    for hidden in [panel,host,panel.close_button]:
        hidden.hide()
        panel.close_button.pressed.emit()
        assert(closed.is_empty())
        blocked+=1
        hidden.show()
    panel.close_button.disabled=true
    panel.close_button.pressed.emit()
    assert(closed.is_empty())
    blocked+=1
    panel.close_button.disabled=false
    panel.close_button.pressed.emit()
    assert(closed==[details["unit_id"]] and not panel.visible)
    panel.close_button.pressed.emit()
    assert(closed.size()==1)
    blocked+=1
    panel.bind_dossier({"kind":"friendly"})
    panel.close_button.pressed.emit()
    assert(closed.size()==1 and panel.inspected_id.is_empty())
    blocked+=1
    panel.bind_dossier(details)
    panel.close_button.pressed.emit()
    assert(closed==[details["unit_id"],details["unit_id"]])
    assert(details==frozen and refreshes==40 and blocked==6)
    host.queue_free()
    print("PASS retained unit detail rows: 40 stable refreshes, schema replacement freed, 6 invalid close signals blocked, 2 valid closes")

# Independent detail authority: no coerced identities, duplicate selection
# or malformed fields may bridge from a dossier to the private detail card.
func _check_detail_identity_boundary() -> void:
    var rejected: int=0
    var duplicates: int=0
    var recoveries: int=0
    for side in [0,1]:
        for role in ["line","tank"]:
            var base: Dictionary=Session.start([
                Roles.make_unit("A",side,Vector2i(2,2),role),
                Roles.make_unit("X",1-side,Vector2i(8,5),"line")
            ],Scenarios.terrain(0),side,false,false,true,role=="tank")
            var expected: Dictionary=FullData.inspect(base,"A",side)
            assert(not expected.is_empty() and expected["unit_id"]=="A")
            var seed: Dictionary=base["units"][0]
            for patch in [{"id":7},{"id":null},{"faction":str(side)},{"faction":bool(side)},
                    {"hp":"10"},{"hp":true},{"hp":0},{"pos":Vector2(2,2)},{"pos":Vector2i(-1,2)},
                    {"role":null},{"domain":true},{"target_domains":{}},{"target_domains":["ground","ground"]},
                    {"target_domains":["unknown"]},{"attack":null},{"attack_range":"1"},{"vision":[]},
                    {"acted":null},{"moved":"false"},{"ammo":[]},{"fuel":false}]:
                var bad: Dictionary=base.duplicate(true)
                bad["units"][0].merge(patch,true)
                var frozen: Dictionary=bad.duplicate(true)
                assert(FullData.inspect(bad,"A",side).is_empty())
                assert(bad==frozen)
                rejected+=1
            for mode in range(4):
                var bad: Dictionary=base.duplicate(true)
                var copy: Dictionary=seed.duplicate(true)
                if mode==1:
                    copy["faction"]=1-side
                elif mode==2:
                    copy["hp"]=0
                elif mode==3:
                    copy["attack"]=999
                bad["units"].append(copy)
                for reverse in [false,true]:
                    if reverse:
                        bad["units"].reverse()
                    var frozen: Dictionary=bad.duplicate(true)
                    assert(FullData.inspect(bad,"A",side).is_empty())
                    assert(bad==frozen)
                    duplicates+=1
            var legacy: Dictionary=base.duplicate(true)
            legacy["units"][0].erase("moved")
            var frozen: Dictionary=legacy.duplicate(true)
            assert(FullData.inspect(legacy,"A",side)==expected and legacy==frozen)
            assert(FullData.inspect(base,"A",side)==expected and FullData.inspect(base,"A",1-side).is_empty())
            recoveries+=1
    assert(rejected==84 and duplicates==32 and recoveries==4)
    print("PASS unit detail identity boundary: 84 malformed units, 32 ambiguous identities denied, 4 legacy recoveries, immutable state")

# Rebind actual graphical cards across friendly/enemy/building and malformed
# states. A stale private field never becomes public simply through a widget.
func _check_compact_public_supply() -> void:
    var host:=Control.new()
    root.add_child(host)
    var denials: int=0
    var recoveries: int=0
    var cleared: int=0
    var legacy: int=0
    var invalid:=Vector2i(-1,-1)
    for compact in [false,true]:
        var card: Control=CompactCard.new()
        card.compact=compact
        host.add_child(card)
        for side in [0,1]:
            var state: Dictionary=Session.start([
                Roles.make_unit("A",side,Vector2i(2,2),"tank"),
                Roles.make_unit("X",1-side,Vector2i(3,2),"tank")
            ],Scenarios.terrain(0),side,false,false,true,true)
            var friendly: Dictionary=Dossier.inspect(state,"A","",invalid,invalid,side)
            var enemy: Dictionary=Dossier.inspect(state,"","X",invalid,invalid,side)
            assert(friendly["kind"]=="friendly" and enemy["kind"]=="enemy")
            assert(friendly.has("ammo") and friendly.has("fuel"))
            var frozen: Dictionary=state.duplicate(true)
            card.bind_dossier(friendly)
            assert(card.visible and card._details.text.contains("Munición") and card._details.text.contains("Combustible"))
            var good_enemy: Dictionary=enemy.duplicate(true)
            card.bind_dossier(good_enemy)
            var expected: Array=[card._name.text,card._status.text,card._stats.text,card._details.text]
            for field in ["ammo","fuel","status","note","stats"]:
                var bad: Dictionary=enemy.duplicate(true)
                match field:
                    "ammo":
                        bad["ammo"]=999
                        bad["ammo_max"]=1000
                    "fuel":
                        bad["fuel"]=999
                        bad["fuel_max"]=1000
                    "status":
                        bad["status"]="PRIVATE_ACTION_999"
                    "note":
                        bad["note"]="PRIVATE_SUPPLY_999"
                    "stats":
                        bad["stats"].append({"name":"MUNICIÓN","value":"999"})
                var before: Dictionary=bad.duplicate(true)
                card.bind_dossier(bad)
                assert(card.visible and [card._name.text,card._status.text,card._stats.text,card._details.text]==expected and bad==before)
                denials+=1
            for patch in [{"hp":"10"},{"max_hp":0},{"faction":str(side)},{"role":null},{"kind":true}]:
                var bad: Dictionary=enemy.duplicate(true)
                bad.merge(patch,true)
                card.bind_dossier(bad)
                assert(not card.visible and not card._icon.visible and not card._health.visible and card._name.text=="" and card._details.text=="")
                cleared+=1
                card.bind_dossier(friendly)
                assert(card.visible and card._details.text.contains("Munición") and card._details.text.contains("Combustible"))
                recoveries+=1
            var no_side: Dictionary=friendly.duplicate(true)
            no_side.erase("faction")
            card.bind_dossier(no_side)
            assert(card.visible and card._health.visible and card._icon.faction_tint==Color.WHITE)
            legacy+=1
            assert(state==frozen and enemy==good_enemy)
    assert(denials==20 and cleared==20 and recoveries==20 and legacy==4)
    host.queue_free()
    print("PASS compact dossier public supply: 20 stale enemy fields denied, 20 invalid cards cleared, 20 friendly recoveries, 4 legacy neutral tints")

# A retired or invalid projection must not leave a native private detail
# tree attached. Real FullUnitData from both factions supplies the recovery.
func _check_private_panel_projection() -> void:
    var host:=Control.new()
    root.add_child(host)
    var panel: Control=DetailPanel.new()
    host.add_child(panel)
    var closed:Array=[]
    panel.close_requested.connect(func(): closed.append(panel.inspected_id))
    var rejected:int=0
    var recovered:int=0
    var retired:Array=[]
    for side in [0,1]:
        var state:Dictionary=Session.start([
            Roles.make_unit("A",side,Vector2i(2,2),"tank"),
            Roles.make_unit("X",1-side,Vector2i(8,5),"line")
        ],Scenarios.terrain(0),side,false,false,true,true)
        var data:Dictionary=FullData.inspect(state,"A",side)
        assert(not data.is_empty())
        var frozen:Dictionary=state.duplicate(true)
        var patches:Array=[{"kind":"enemy"},{"kind":true},{"unit_id":7},{"unit_id":""},
            {"faction":str(side)},{"faction":2},{"hp":"5"},{"hp":0},{"max_hp":0},
            {"faction_color":"#fff"},{"name":[]},{"role":null},{"status":false},
            {"features":{}},{"features":[7]},{"stat_pairs":{}},{"stat_pairs":[]},
            {"stat_pairs":[{"name":"A","value":1}]},
            {"stat_pairs":[{"name":"A","value":"1"},{"name":"A","value":"2"}]}]
        for patch in patches:
            panel.bind_dossier(data)
            assert(panel.visible and panel.inspected_id=="A" and panel.icon.visible)
            retired.append_array(panel.stats_grid.get_children())
            var bad:Dictionary=data.duplicate(true)
            bad.merge(patch,true)
            var original:Dictionary=bad.duplicate(true)
            panel.bind_dossier(bad)
            assert(not panel.visible and panel.inspected_id.is_empty() and not panel.icon.visible)
            assert(panel.stats_grid.get_child_count()==0 and panel.health.value==0)
            for label in [panel.title_label,panel.subtitle_label,panel.health_caption,panel.status_label,panel.level_label,panel.features_label,panel.note_label]:
                assert(label.text.is_empty())
            assert(panel.title_label.tooltip_text.is_empty())
            panel.close_button.pressed.emit()
            assert(closed.is_empty() and bad==original)
            rejected+=1
            panel.bind_dossier(data)
            assert(panel.visible and panel.inspected_id=="A" and panel.icon.visible)
            assert(panel.stats_grid.get_child_count()==data["stat_pairs"].size() and panel.health.value==data["hp"])
            recovered+=1
        assert(state==frozen)
    await process_frame
    for item in retired:
        assert(not is_instance_valid(item))
    assert(rejected==38 and recovered==38 and closed.is_empty())
    panel.close_button.pressed.emit()
    assert(closed==["A"])
    host.queue_free()
    print("PASS private detail projection: 38 malformed cards cleared, 38 stale callbacks denied, 38 legal recoveries, retired native stats freed")
