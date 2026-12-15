extends SceneTree

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Dossier = preload("res://scripts/ui/UnitDossierData.gd")
const Inspection = preload("res://scripts/ui/InspectionData.gd")
const Compare = preload("res://scripts/ui/UnitComparisonData.gd")
const FullUnit = preload("res://scripts/ui/UnitDetailData.gd")
const SiteData = preload("res://scripts/ui/SiteInteractionData.gd")
const UnitPanel = preload("res://scripts/ui/UnitDetailPanel.gd")
const SitePanel = preload("res://scripts/ui/BuildingInfoPanel.gd")
const CompactDossier = preload("res://scripts/ui/UnitDossierView.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const ThemeFactory = preload("res://scripts/ui/GameUiTheme.gd")
const MainLayout = preload("res://scripts/ui/Main.gd")
const BattleLayout3D = preload("res://scripts/ui/Battle3DMapView.gd")
const TouchBoard = preload("res://scripts/ui/TouchBoard.gd")

func _initialize() -> void:
    call_deferred("_run")

# Exercise native container rectangles using the exact production layout
# functions, on a deterministic overlay independent of window stretch.
func _check_short_inspection_cards(unit_data: Dictionary, site_data: Dictionary, in_3d: bool) -> void:
    var host := Control.new()
    host.theme = ThemeFactory.create_theme()
    root.add_child(host)
    # Detached view controllers: only production layout methods are used,
    # so no scene construction or renderer is required for this geometry test.
    var layout = BattleLayout3D.new() if in_3d else MainLayout.new()
    if not in_3d:
        layout.battle_hud_overlay = host
        layout.battle_hud_compact = true
    var unit = UnitPanel.new()
    var building = SitePanel.new()
    host.add_child(unit)
    host.add_child(building)
    layout.unit_detail_panel = unit
    layout.building_info_panel = building
    var unit_layout: Callable = Callable(layout,"_layout_3d_unit_detail" if in_3d else "_layout_unit_detail")
    var building_layout: Callable = Callable(layout,"_layout_3d_building_card" if in_3d else "_layout_building_info")
    if not in_3d:
        host.resized.connect(unit_layout)
        host.resized.connect(building_layout)
    unit.minimum_size_changed.connect(unit_layout)
    building.minimum_size_changed.connect(building_layout)
    var unit_before: Dictionary = unit_data.duplicate(true)
    var site_before: Dictionary = site_data.duplicate(true)
    var requests: Array = []
    building.production_requested.connect(func(pos: Vector2i): requests.append(pos))
    unit.close_requested.connect(func(): unit.hide())
    building.close_requested.connect(func(): building.hide())
    for dimensions in [Vector2(1280,720),Vector2(882,411),Vector2(780,360),
            Vector2(640,300),Vector2(560,280),Vector2(1280,720),Vector2(560,280)]:
        host.size = dimensions
        if in_3d:
            layout.size = dimensions
        unit.bind_dossier(unit_data)
        unit_layout.call()
        await process_frame
        await process_frame
        var bounds := Rect2(Vector2.ZERO,dimensions)
        var unit_rect: Rect2 = unit.get_rect()
        assert(bounds.encloses(unit_rect), "Unit dossier outside overlay at %s: %s" % [dimensions,unit_rect])
        assert(unit.detail_scroll.size.y >= 44.0)
        assert(unit.close_button.size.x >= 44.0 and unit.close_button.size.y >= 44.0)
        assert(unit.get_global_rect().encloses(unit.close_button.get_global_rect()))
        assert(unit.detail_scroll.is_ancestor_of(unit.health))
        assert(unit.detail_scroll.is_ancestor_of(unit.subtitle_label))
        if dimensions == Vector2(560,280):
            # A refresh of the same selection must not jump the user's
            # reading position, while a different subject starts at the top.
            var unit_bar: VScrollBar = unit.detail_scroll.get_v_scroll_bar()
            assert(unit_bar.max_value-unit_bar.page >= 30.0)
            unit.detail_scroll.scroll_vertical = 30
            await process_frame
            unit.bind_dossier(unit_data)
            await process_frame
            await process_frame
            assert(unit.detail_scroll.scroll_vertical == 30)
            var other_unit: Dictionary = unit_data.duplicate(true)
            other_unit["unit_id"] = str(unit_data["unit_id"])+"-test"
            unit.bind_dossier(other_unit)
            await process_frame
            assert(unit.detail_scroll.scroll_vertical == 0)
            unit.bind_dossier(unit_data)
        unit.close_button.pressed.emit()
        assert(not unit.visible)
        building.bind_site(site_data,true)
        building_layout.call()
        await process_frame
        await process_frame
        var site_rect: Rect2 = building.get_rect()
        assert(bounds.encloses(site_rect), "Building dossier outside overlay at %s: %s" % [dimensions,site_rect])
        assert(building._info_scroll.size.y >= 44.0)
        assert(building._info_scroll.is_ancestor_of(building.owner_label))
        assert(building.close_button.size.x >= 44.0 and building.close_button.size.y >= 44.0)
        assert(building.get_global_rect().encloses(building.close_button.get_global_rect()))
        assert(building.production_button.visible and not building.production_button.disabled)
        assert(building.get_global_rect().encloses(building.production_button.get_global_rect()))
        assert(building.production_button.size.y >= 48.0)
        assert(not building.production_button.get_global_rect().intersects(building._info_scroll.get_global_rect()))
        if dimensions == Vector2(560,280):
            var site_bar: VScrollBar = building._info_scroll.get_v_scroll_bar()
            assert(site_bar.max_value-site_bar.page >= 30.0)
            building._info_scroll.scroll_vertical = 30
            await process_frame
            building.bind_site(site_data,true)
            await process_frame
            assert(building._info_scroll.scroll_vertical == 30)
            var other_site: Dictionary = site_data.duplicate(true)
            other_site["pos"] = Vector2i(site_data["pos"])+Vector2i(1,0)
            building.bind_site(other_site,true)
            await process_frame
            assert(building._info_scroll.scroll_vertical == 0)
            var old_request_count: int = requests.size()
            building.bind_site(site_data,false)
            assert(building.production_button.disabled)
            building.production_button.pressed.emit()
            assert(requests.size() == old_request_count)
            building.bind_site(site_data,true)
        building.production_button.pressed.emit()
        assert(requests.back() == site_data["pos"])
        building.close_button.pressed.emit()
        assert(not building.visible)
        print("PASS inspection cards %s viewport %s" % ["3D" if in_3d else "2D",dimensions])
    assert(requests.size() == 7)
    assert(unit_data == unit_before and site_data == site_before)
    host.free()
    layout.free()
    await process_frame

# Test the real container's resize contract without creating a battle or
# rendering a 3D scene. The stretched child is sized only by its parent.
func _check_3d_viewport_size_owner() -> void:
    var layout = BattleLayout3D.new()
    var holder := SubViewportContainer.new()
    holder.stretch = true
    holder.stretch_shrink = 2
    root.add_child(holder)
    var preview := SubViewport.new()
    preview.size = Vector2i(320,180)
    preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
    holder.add_child(preview)
    layout.holder = holder
    layout.preview = preview
    # Detached default has no live board and therefore uses the normal
    # profile, not the battery-saver cap. Exercise all three explicit
    # profiles with independent expected factors, not the helper under test.
    var board := TouchBoard.new()
    var dimensions_list: Array[Vector2] = [Vector2(1280,720),Vector2(1600,900),Vector2(560,280),Vector2(1280,720)]
    var profiles := [
        {"saver":false,"high":false,"factors":[1,2,1,1],"cap":Vector2i(1280,800)},
        {"saver":true,"high":false,"factors":[2,3,1,2],"cap":Vector2i(640,400)},
        {"saver":false,"high":true,"factors":[1,1,1,1],"cap":Vector2i(2560,1440)},
        {"saver":true,"high":true,"factors":[2,3,1,2],"cap":Vector2i(640,400)}
    ]
    for profile in profiles:
        layout._live_board = board
        board.battery_saver = profile["saver"]
        layout._high_quality_live = profile["high"]
        var cap: Vector2i = profile["cap"]
        for index in dimensions_list.size():
            var dimensions: Vector2 = dimensions_list[index]
            holder.size = dimensions
            layout._sync_viewport_size()
            await process_frame
            await process_frame
            assert(holder.stretch_shrink == profile["factors"][index],"Unexpected shrink for %s / %s" % [profile,dimensions])
            assert(preview.size.x > 0 and preview.size.y > 0)
            assert(preview.size.x <= cap.x and preview.size.y <= cap.y)
    layout._live_board = null
    layout._high_quality_live = false
    holder.size = Vector2(1280,720)
    layout._sync_viewport_size()
    await process_frame
    assert(holder.stretch_shrink==1,"Detached default profile")
    board.free()
    # A detached/manual viewport owns its pixel dimensions instead.
    holder.stretch = false
    preview.size = Vector2i(321,123)
    layout._sync_viewport_size()
    await process_frame
    assert(preview.size == Vector2i(321,123))
    holder.free()
    layout.free()
    print("PASS 3D viewport resize ownership and manual size preservation")
    print("PASS dossier viewport: normal, saver, high quality, saver priority and detached default")

func _run() -> void:
    _check_own_action_phase()
    _check_dossier_action_flags()
    _check_confirmed_dossier_identity()
    _check_compact_dossier_identity()
    var terrain: Array = Scenarios.terrain(3)
    var modern: Dictionary = Session.start(Roles.modern_armies(),terrain,0,false,false,true,true)
    var saved: Dictionary = modern.duplicate(true)
    var armor := Vector2i(0,1)
    var my_factory := Vector2i(0,3)
    var tank: Dictionary = Compare.candidate(modern,armor,"tank")
    assert(not tank.is_empty())
    assert(tank["name"] == Roles.label("tank"))
    assert(int(tank["price"]) == Economy.cost("tank"))
    assert(int(tank["attack"]) == 8 and int(tank["defense"]) == 2)
    assert(bool(tank["available"]))
    assert(Compare.candidate(modern,armor,"fighter").is_empty())
    assert(Compare.candidate(modern,Vector2i(9,1),"tank").is_empty())
    var against_ifv: Dictionary = Compare.compare(modern,armor,"tank","ifv")
    assert(int(against_ifv["left"]["hp"]) > int(against_ifv["right"]["hp"]))
    assert(int(against_ifv["left"]["price"]) > int(against_ifv["right"]["price"]))
    assert(against_ifv["rows"].size() == 8)
    assert(not bool(tank["can_capture"]))
    assert(bool(tank["road_fast"]))
    assert(int(tank["fuel_capacity"]) > 0)
    assert(bool(Compare.candidate(modern,my_factory,"scout")["can_capture"]))
    assert(Compare.candidate(modern,my_factory,"scout")["available"])
    assert(modern == saved) # Comparing doesn't buy.

    var spent: Dictionary = modern.duplicate(true)
    var used_site: Dictionary = Economy.site_at(spent["economy"],armor)
    used_site["produced_turn"] = int(spent["economy"]["turn"])
    assert(not Compare.candidate(spent,armor,"tank")["available"])
    assert(str(Compare.candidate(spent,armor,"tank")["reason"]).contains("ya produjo"))
    var broke: Dictionary = modern.duplicate(true)
    broke["economy"]["credits"][0] = 10
    assert(str(Compare.candidate(broke,armor,"tank")["reason"]).contains("Faltan"))
    var blocked: Dictionary = modern.duplicate(true)
    blocked["units"][0]["pos"] = armor
    assert(not bool(Compare.candidate(blocked,armor,"tank")["available"]))
    var enemy_turn: Dictionary = modern.duplicate(true)
    enemy_turn["faction"] = 1
    assert(not bool(Compare.candidate(enemy_turn,armor,"tank")["available"]))
    assert(str(Compare.candidate(enemy_turn,armor,"tank")["reason"]) == "No es tu turno")

    var ally := Roles.make_unit("A",0,Vector2i(1,2),"line")
    var opponent := Roles.make_unit("X",1,Vector2i(2,2),"tank")
    Logistics.equip(opponent)
    var visible: Dictionary = Session.start([ally,opponent],Scenarios.terrain(0),0,true,false,true,true)
    var visible_before: Dictionary = visible.duplicate(true)
    var own: Dictionary = Dossier.inspect(visible,"A","",Vector2i(-1,-1),Vector2i(-1,-1))
    assert(own["kind"] == "friendly")
    assert(own["stats"].size() == 6)
    assert(own["hp"] == 10)
    assert(str(own["name"]).contains("Guardia"))
    var opponent_card: Dictionary = Dossier.inspect(visible,"","X",Vector2i(-1,-1),Vector2i(-1,-1))
    assert(opponent_card["kind"] == "enemy")
    assert(opponent_card["role"] == "tank")
    assert(not opponent_card.has("ammo") and not opponent_card.has("fuel"))
    assert(not opponent_card.has("reacted") and not opponent_card.has("acted"))
    assert(not str(opponent_card).contains("combustible"))
    assert(visible == visible_before)
    var full_unit: Dictionary = FullUnit.inspect(visible,"A",0)
    var full_site: Dictionary = SiteData.describe(modern,armor)
    assert(not full_unit.is_empty() and not full_site.is_empty())
    await _check_short_inspection_cards(full_unit,full_site,false)
    await _check_short_inspection_cards(full_unit,full_site,true)
    await _check_3d_viewport_size_owner()
    assert(visible == visible_before and modern == saved)

    var distant: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,2),"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],Scenarios.terrain(0),0,true,false,true)
    var distant_before: Dictionary = distant.duplicate(true)
    assert(Dossier.inspect(distant,"","X",Vector2i(-1,-1),Vector2i(-1,-1)).is_empty())
    assert(Dossier.inspect(distant,"","",Vector2i(-1,-1),Vector2i(7,1)).is_empty())
    # An explored but unobserved hostile city reveals its function, not current owner.
    distant["explored"]["0"].append(Vector2i(7,1))
    var remembered: Dictionary = Dossier.inspect(distant,"","",Vector2i(-1,-1),Vector2i(7,1))
    assert(remembered["kind"] == "building")
    assert(remembered["owner"] == "Sin confirmar")
    assert(not str(remembered).contains("Rival"))
    var city: Dictionary = Dossier.inspect(distant,"","",Vector2i(-1,-1),Vector2i(2,1))
    assert(city["kind"] == "building")
    assert(city["owner"] == "Aliado")
    assert(str(city["stats"][0]["value"]).contains("+100"))
    assert(distant["units"] == distant_before["units"])

    var view: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(view)
    await process_frame
    assert(view.battle_hud_overlay.resized.is_connected(view._layout_unit_detail))
    assert(view.battle_hud_overlay.resized.is_connected(view._layout_building_info))
    var board = view.board
    board.new_game(0)
    var ui_snapshot: Dictionary = board.state.duplicate(true)
    board.selected_id = "A"
    view._process(0.0)
    assert(view.sidebar_dossier.visible and view.compact_dossier.visible)
    assert(view.sidebar_dossier._name.text.contains("HP"))
    assert(view.compact_dossier._stats.text.contains("MOV"))
    assert(not view.compact_info_body.visible) # Visual compact stats replace duplicate prose.
    assert(board.state == ui_snapshot)
    board.cancel_selection()
    board.inspected_cell = Vector2i(4,0)
    view._process(0.0)
    assert(not view.compact_dossier.visible)
    # Terrain now has a structured fact card rather than duplicate prose.
    # This tests the production UI users actually see in compact Android.
    assert(view.compact_tile_context.visible)
    assert(view.sidebar_tile_context.visible)
    assert(not view.compact_info_body.visible)
    assert(view.compact_tile_context.mobility_label.text.contains("INF"))
    assert(view.compact_tile_context.defense_label.text.contains("Cobertura"))
    assert(board.state == ui_snapshot)

    board.new_game(3,false,false,false,true,true,true)
    board.selected_factory_pos = armor
    var before_menu: Dictionary = board.state.duplicate(true)
    view._open_command_menu()
    var menu = view.command_menu
    assert(menu.tabs.current_tab == 2)
    assert(menu.comparison_preview != null and menu.comparison_preview.visible)
    assert(menu.selected_catalog_role == "bulwark" or menu.selected_catalog_role == "piercer" or menu.selected_catalog_role == "apc")
    menu._select_production_role("tank")
    assert(menu.selected_catalog_role == "tank")
    menu._compare_production_role("ifv")
    assert(menu.comparison_catalog_role == "ifv")
    assert(menu.comparison_preview._content.get_child_count() >= 5)
    assert(board.state == before_menu)
    menu.close_requested.emit()
    view.queue_free()
    for suffix in ["",".bak"]:
        var path: String = "user://tarvoka_autosave_v1.json" + suffix
        if FileAccess.file_exists(path):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
    print("PASS unit dossiers and production comparison: visual stats, city fog privacy, real cost/availability and zero state changes")
    quit(0)


# Exercise all three read-only presenters. The expected strings are
# independent of the shared phase helper, and neither state nor fog changes.
func _check_own_action_phase() -> void:
    var checks: int = 0
    var privacy: int = 0
    var invalid_cell := Vector2i(-1,-1)
    for side in [0,1]:
        for fog in [false,true]:
            var initial: Dictionary=Session.start([
                Roles.make_unit("OWN",side,Vector2i(1,2),"line"),
                Roles.make_unit("FOE",1-side,Vector2i(8,5),"tank")
            ],Scenarios.terrain(0),side,fog,false,true,true)
            for mode in range(12):
                var state: Dictionary=initial.duplicate(true)
                var expected: String="Lista"
                var body_text: String=""
                match mode:
                    1:
                        state["units"][0]["moved"]=true
                        expected="Movimiento agotado"
                        body_text="Movimiento usado; ataque disponible"
                    2:
                        state["units"][0]["acted"]=true
                        expected="Turno completado"
                        body_text=expected
                    3,4:
                        state["faction"]=1-side
                        state["units"][0]["acted"]=mode==4
                        expected="Esperando turno"
                        body_text=expected
                    5,6:
                        state["winner"]=side if mode==5 else 1-side
                        state["units"][0]["moved"]=true
                        expected="Partida finalizada · solo consulta"
                        body_text=expected
                    7,8,9,10,11:
                        match mode:
                            7: state["winner"]=2
                            8: state["winner"]="-1"
                            9: state["faction"]=-1
                            10: state["faction"]="0"
                            11: state["faction"]=false
                        expected="Acciones no disponibles"
                        body_text=expected
                var frozen: Dictionary=state.duplicate(true)
                var text_card: Dictionary=Inspection.inspect(state,"OWN","",invalid_cell,invalid_cell,side)
                var card: Dictionary=Dossier.inspect(state,"OWN","",invalid_cell,invalid_cell,side)
                var full: Dictionary=FullUnit.inspect(state,"OWN",side)
                assert(text_card["kind"]=="friendly" and card["kind"]=="friendly")
                assert(card["status"]==expected and full["status"]==expected)
                if not body_text.is_empty():
                    assert(str(text_card["body"]).contains(body_text))
                if mode>=3:
                    assert(not str(text_card["body"]).contains("ataque disponible"))
                    assert(not str(text_card["body"]).contains("Turno completado"))
                if fog:
                    assert(Dossier.inspect(state,"","FOE",invalid_cell,invalid_cell,side).is_empty())
                    privacy+=1
                assert(state==frozen)
                checks+=1
    assert(checks==48 and privacy==24)
    print("PASS own unit action phase: 48 status projections, 24 hidden enemies, three presenters and no mutation")


# The allegiance label is relative to the viewer, not an engine side or
# visual faction index. Validate all approved palettes and one retained
# native fill resource, even when health crosses both tint thresholds.
func _check_compact_dossier_identity() -> void:
    var host := Control.new()
    root.add_child(host)
    var compact = CompactDossier.new()
    compact.compact=true
    host.add_child(compact)
    var expanded = CompactDossier.new()
    host.add_child(expanded)
    var invalid:=Vector2i(-1,-1)
    var variants:int=0
    var refreshes:int=0
    for card in [compact,expanded]:
        var fill: StyleBoxFlat = card._health.get_theme_stylebox("fill") as StyleBoxFlat
        assert(fill != null)
        for index in range(Style.FACTIONS.size()):
            var state:Dictionary=Session.start([
                Roles.make_unit("A",0,Vector2i(1,2),"line"),
                Roles.make_unit("B",1,Vector2i(2,2),"line")
            ],Scenarios.terrain(0),0,false,false,true)
            state[Identity.STATE_FIELD]={"0":Style.FACTIONS[index]["key"],"1":Style.FACTIONS[(index+1)%Style.FACTIONS.size()]["key"]}
            var frozen:Dictionary=state.duplicate(true)
            for side in [0,1]:
                var uid:String="A" if side==0 else "B"
                for viewer in [0,1]:
                    var data:Dictionary=Dossier.inspect(state,uid if viewer==side else "",uid if viewer!=side else "",invalid,invalid,viewer)
                    assert(data["kind"]==("friendly" if viewer==side else "enemy"))
                    assert(data["faction"]==side)
                    var tint:Color=Identity.color_for(state,side)
                    card.bind_dossier(data,tint)
                    assert(card.visible and card._icon.visible and card._icon.faction_tint==tint)
                    assert(card._health.get_theme_stylebox("fill")==fill)
                    variants+=1
            assert(state==frozen)
        var sample:Dictionary={"kind":"friendly","faction":1,"role":"line","name":"Guardia","hp":10,"max_hp":10,"stats":[]}
        var snapshot:Dictionary=sample.duplicate(true)
        for hp in [10,9,6,5,4,3,2,1,0,10]:
            var changed:Dictionary=sample.duplicate(true)
            changed["hp"]=hp
            card.bind_dossier(changed)
            assert(card._icon.faction_tint==Style.faction_color(1))
            assert(card._health.get_theme_stylebox("fill")==fill and card._health.value==float(hp))
            var expected:Color=Color("#2DD793") if hp>5 else (Color("#F4C33C") if hp>2 else Color("#ED5963"))
            assert(fill.bg_color==expected)
            refreshes+=1
        card.bind_dossier({"kind":"building","name":"Ciudad","owner":"Neutral","stats":[]})
        assert(card.visible and not card._icon.visible and not card._health.visible)
        card.bind_dossier({})
        assert(not card.visible)
        card.bind_dossier(sample)
        assert(card.visible and card._icon.visible and card._health.visible)
        assert(card._health.get_theme_stylebox("fill")==fill and sample==snapshot)
    assert(variants==64 and refreshes==20)
    host.queue_free()
    print("PASS compact dossier identity: 64 faction/viewer/layout projections, 20 health transitions, retained fill identity, no mutation")

# All three unit presenters share the active phase; malformed persisted flags
# remain read-only in the summary, and the full private card declines them.
func _check_dossier_action_flags() -> void:
    var rejected: int=0
    var opening_denied: int=0
    var legal: int=0
    var invalid:=Vector2i(-1,-1)
    for side in [0,1]:
        for fog in [false,true]:
            var base: Dictionary=Session.start([
                Roles.make_unit("OWN",side,Vector2i(1,2),"line"),
                Roles.make_unit("FOE",1-side,Vector2i(8,5),"tank")
            ],Scenarios.terrain(0),side,fog,false,true,true)
            base.erase("opening")
            var initial: Dictionary=base.duplicate(true)
            for field in ["acted","moved"]:
                for index in range(8):
                    var bad: Dictionary=base.duplicate(true)
                    if index==7:
                        bad["units"][0].erase(field)
                    else:
                        bad["units"][0][field]=[null,0,1,"false","",{},[]][index]
                    var frozen: Dictionary=bad.duplicate(true)
                    var card: Dictionary=Inspection.inspect(bad,"OWN","",invalid,invalid,side)
                    var dossier: Dictionary=Dossier.inspect(bad,"OWN","",invalid,invalid,side)
                    assert(card["kind"]=="friendly" and dossier["kind"]=="friendly")
                    if field=="moved" and index==7:
                        assert(dossier["status"]=="Lista" and FullUnit.inspect(bad,"OWN",side)["status"]=="Lista")
                        legal+=1
                    else:
                        assert(card["body"].contains("Acciones no disponibles") and dossier["status"]=="Acciones no disponibles")
                        assert(not card["body"].contains("ataque disponible") and FullUnit.inspect(bad,"OWN",side).is_empty())
                        rejected+=1
                    assert(bad==frozen)
            for opening in [{"starter":side,"limit":1,"used":1},{"starter":1-side,"limit":1,"used":0},
                    {"starter":side,"limit":1,"used":"0"},null]:
                var bad: Dictionary=base.duplicate(true)
                bad["opening"]=opening
                var frozen: Dictionary=bad.duplicate(true)
                var text: Dictionary=Inspection.inspect(bad,"OWN","",invalid,invalid,side)
                var dossier: Dictionary=Dossier.inspect(bad,"OWN","",invalid,invalid,side)
                var full: Dictionary=FullUnit.inspect(bad,"OWN",side)
                assert(text["body"].contains("Acciones no disponibles") and dossier["status"]=="Acciones no disponibles" and full["status"]=="Acciones no disponibles")
                assert(bad==frozen)
                opening_denied+=1
            for moved in [false,true]:
                for acted in [false,true]:
                    var state: Dictionary=base.duplicate(true)
                    state["opening"]={"starter":side,"limit":1,"used":0}
                    state["units"][0]["moved"]=moved
                    state["units"][0]["acted"]=acted
                    var frozen: Dictionary=state.duplicate(true)
                    var expected: String="Turno completado" if acted else ("Movimiento agotado" if moved else "Lista")
                    assert(Dossier.inspect(state,"OWN","",invalid,invalid,side)["status"]==expected)
                    assert(FullUnit.inspect(state,"OWN",side)["status"]==expected and state==frozen)
                    legal+=1
            assert(base==initial)
    assert(rejected==60 and opening_denied==16 and legal==20)
    print("PASS dossier action flag parity: 60 malformed flags, 16 opening locks, 20 legal and legacy states, immutable battle")

# The same selected ID must not resolve to different records in the text,
# compact dossier and private detail. Enemy supplies are deliberately not
# part of the public identity contract, even when malformed.
func _check_confirmed_dossier_identity() -> void:
    var malformed:int=0
    var ambiguous:int=0
    var private_stock:int=0
    var legal:int=0
    var invalid:=Vector2i(-1,-1)
    for side in [0,1]:
        for fog in [false,true]:
            var base:Dictionary=Session.start([
                Roles.make_unit("OWN",side,Vector2i(3,3),"tank"),
                Roles.make_unit("FOE",1-side,Vector2i(4,3),"line")
            ],Scenarios.terrain(0),side,fog,false,true,true)
            var expected_own:Dictionary=Dossier.inspect(base,"OWN","",invalid,invalid,side)
            var expected_foe:Dictionary=Dossier.inspect(base,"","FOE",invalid,invalid,side)
            var expected_text:Dictionary=Inspection.inspect(base,"","FOE",invalid,invalid,side)
            assert(expected_own["kind"]=="friendly" and expected_foe["kind"]=="enemy")
            for index in [0,1]:
                var friendly:bool=index==0
                var uid:String="OWN" if friendly else "FOE"
                var own_id:String=uid if friendly else ""
                var foe_id:String="" if friendly else uid
                var owner:int=side if friendly else 1-side
                var patches:Array=[{"id":7},{"id":null},{"faction":str(owner)},{"faction":true},{"faction":2},
                    {"hp":"10"},{"hp":0},{"pos":Vector2(3,3)},{"pos":Vector2i(-1,3)},
                    {"role":null},{"domain":true},{"target_domains":{}},{"attack":[]},{"defense":null},{"vision":"3"},{"attack_range":false}]
                if friendly:
                    patches.append_array([{"ammo":{}},{"fuel":"3"}])
                for patch in patches:
                    var bad:Dictionary=base.duplicate(true)
                    bad["units"][index].merge(patch,true)
                    var frozen:Dictionary=bad.duplicate(true)
                    assert(Inspection.inspect(bad,own_id,foe_id,invalid,invalid,side)["kind"]=="none")
                    assert(Dossier.inspect(bad,own_id,foe_id,invalid,invalid,side).is_empty())
                    if friendly:
                        assert(FullUnit.inspect(bad,uid,side).is_empty())
                    assert(bad==frozen)
                    malformed+=1
                for mode in range(3):
                    var bad:Dictionary=base.duplicate(true)
                    var clone:Dictionary=bad["units"][index].duplicate(true)
                    if mode==1:
                        clone["faction"]=1-owner
                    elif mode==2:
                        clone["hp"]=0
                    bad["units"].append(clone)
                    for reverse in [false,true]:
                        if reverse:
                            bad["units"].reverse()
                        var frozen:Dictionary=bad.duplicate(true)
                        assert(Inspection.inspect(bad,own_id,foe_id,invalid,invalid,side)["kind"]=="none")
                        assert(Dossier.inspect(bad,own_id,foe_id,invalid,invalid,side).is_empty() and bad==frozen)
                        ambiguous+=1
            for patch in [{"ammo":0},{"fuel":-1},{"ammo":"private"},{"fuel":[]},{"acted":null},{"moved":{}}]:
                var state:Dictionary=base.duplicate(true)
                state["units"][1].merge(patch,true)
                var frozen:Dictionary=state.duplicate(true)
                assert(Dossier.inspect(state,"","FOE",invalid,invalid,side)==expected_foe)
                assert(Inspection.inspect(state,"","FOE",invalid,invalid,side)==expected_text and state==frozen)
                private_stock+=1
            assert(Dossier.inspect(base,"OWN","",invalid,invalid,side)==expected_own)
            assert(Dossier.inspect(base,"","FOE",invalid,invalid,side)==expected_foe)
            legal+=2
    assert(malformed==136 and ambiguous==48 and private_stock==24 and legal==8)
    print("PASS confirmed dossier identity: 136 malformed records, 48 ambiguous IDs denied, 24 private enemy fields ignored, 8 legal recoveries")
