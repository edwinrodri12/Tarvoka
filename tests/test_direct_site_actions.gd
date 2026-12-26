extends SceneTree

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const SiteData = preload("res://scripts/ui/SiteInteractionData.gd")
const SiteBar = preload("res://scripts/ui/SiteActionBar.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Review = preload("res://scripts/ui/BattleReviewVisibility.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var city := Vector2i(3,4)
    var factory := Vector2i(0,3)
    var rival_factory := Vector2i(9,3)
    var terrain: Array = Scenarios.terrain(0)
    var state: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(3,3),"line"),
        Roles.make_unit("B",0,Vector2i(0,0),"scout"),
        Roles.make_unit("T",0,Vector2i(1,2),"tank"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],terrain,0,false,false,true)
    var before: Dictionary = state.duplicate(true)
    var details: Dictionary = SiteData.describe(state,city)
    assert(details["valid"])
    assert(details["kind"] == "city")
    assert(details["owner"] == -1)
    assert(details["income"] == Economy.CITY_INCOME)
    assert(str(details["detail"]).contains("100"))
    assert(not bool(details["production"]))
    assert(int(details["capturer_count"]) == 2) # No tank capture capability.
    assert(str(details["capturers"][0]["id"]) == "A")
    assert(bool(details["capturers"][0]["reachable_now"])) # Same movement rules as tapping.
    assert(int(details["capturers"][0]["distance"]) == 1)
    assert(not bool(details["capturers"][1]["reachable_now"]))
    assert(state == before)

    var own: Dictionary = SiteData.describe(state,factory)
    assert(bool(own["production"]))
    assert(own["owner"] == 0)
    var hostile: Dictionary = SiteData.describe(state,rival_factory)
    assert(not bool(hostile["production"]))
    assert(hostile["owner"] == 1)

    var used: Dictionary = state.duplicate(true)
    used["units"][0]["moved"] = true
    assert(not bool(SiteData.describe(used,city)["capturers"][0]["reachable_now"]))
    var enemy_turn: Dictionary = state.duplicate(true)
    enemy_turn["faction"] = 1
    assert(not bool(SiteData.describe(enemy_turn,city)["capturers"][0]["reachable_now"]))

    var fog: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,2),"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],terrain,0,true,false,true)
    var far_city := Vector2i(7,1)
    assert(SiteData.describe(fog,far_city).is_empty())
    fog["explored"]["0"].append(far_city)
    var explored: Dictionary = SiteData.describe(fog,far_city)
    assert(explored["valid"])
    assert(explored["owner"] == -2)
    assert(not explored["owner_known"])
    assert(not str(explored["detail"]).contains("enemigo"))
    var altered: Dictionary = fog.duplicate(true)
    var alter_site: Dictionary = Economy.site_at(altered["economy"],far_city)
    alter_site["owner"] = -1
    assert(SiteData.describe(altered,far_city) == explored) # No enemy owner leaks.
    var inside_fog: Dictionary = SiteData.describe(fog,factory)
    assert(inside_fog["production"]) # Own base remains recognized.

    var widget: Control = SiteBar.new()
    root.add_child(widget)
    widget.bind_site(details)
    assert(widget.visible)
    assert(widget.capturer_menu.get_popup().item_count == 2)
    assert(widget.production_button.visible == false)
    var picks: Array = []
    widget.capturer_requested.connect(func(uid: String, pos: Vector2i): picks.append([uid,pos]))
    widget.capturer_menu.get_popup().id_pressed.emit(0)
    assert(picks.size() == 1 and picks[0][0] == "A" and picks[0][1] == city)
    widget.bind_site(own)
    assert(widget.production_button.visible)
    var production_requests: Array = []
    widget.production_requested.connect(func(pos: Vector2i): production_requests.append(pos))
    widget.production_button.pressed.emit()
    assert(production_requests.size() == 1 and production_requests[0] == factory)
    _check_review_actions(widget)
    _check_stable_popup(widget,details,own)
    _check_spent_capture_routes()
    _check_movement_batch()
    _check_tree_visibility(own)
    _check_projection_authority(widget,own)
    _check_typed_popup_rows(widget,own)
    widget.bind_site({})
    assert(not widget.visible)
    widget.queue_free()

    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board = main.board
    board.new_game(0,false,false,false,true,true)
    # The old compact bar is deliberately hidden in the current immersive
    # HUD. Exercise the actual expanded bar and the native mobile card.
    main._continue_from_home()
    main._set_compact_hud(false)
    var saved_state: Dictionary = board.state.duplicate(true)
    board.inspected_cell = city
    main._process(0.0)
    assert(main.compact_site_actions.visible and main.sidebar_site_actions.visible)
    assert(not main.compact_site_actions.capturer_menu.is_visible_in_tree())
    assert(main.sidebar_site_actions.capturer_menu.is_visible_in_tree())
    assert(not main.compact_site_actions.production_button.visible)
    assert(main.compact_info_panel.mouse_filter == Control.MOUSE_FILTER_PASS)
    assert(board.state == saved_state)
    main.compact_site_actions.capturer_menu.get_popup().id_pressed.emit(0)
    assert(board.selected_id.is_empty() and board.state == saved_state)
    main.sidebar_site_actions.capturer_menu.get_popup().id_pressed.emit(0)
    assert(not board.selected_id.is_empty())
    assert(board.state == saved_state)
    assert(board.pending_order.is_empty())
    assert(board.inspected_cell != city) # Unit is now the inspected subject.
    main._process(0.0)
    assert(not main.compact_site_actions.visible)
    assert(main.compact_info_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE)

    board.cancel_selection()
    board.inspected_cell = factory
    main._process(0.0)
    assert(main.compact_site_actions.visible)
    assert(not main.compact_site_actions.production_button.is_visible_in_tree())
    main.compact_site_actions.production_button.pressed.emit()
    assert(not main.command_menu.visible and board.state == saved_state)
    main._set_compact_hud(true)
    assert(main.building_info_panel.production_button.is_visible_in_tree())
    main.building_info_panel.production_button.pressed.emit()
    assert(main.command_menu.visible)
    assert(main.command_menu.tabs.current_tab == 2)
    assert(board.selected_factory_pos == factory)
    assert(board.state == saved_state) # Opening catalog is not a purchase.
    # Direct purchase from a building (Edwin, 20-dic): no top tabs, no A/B
    # comparator; the general menu keeps its tabs. 23-dic: only the building
    # in use is on sale, one row per model and the chosen one in full.
    var menu = main.command_menu
    assert(menu.site_mode and not menu.tabs.tabs_visible)
    assert(menu.comparison_preview == null and menu.production_selection_label == null)
    assert(not menu.production_list_rows.is_empty())
    assert(not menu.production_site_picker.is_visible_in_tree() and menu.production_air_link == null)
    for role in menu.production_list_rows:
        menu.production_list_rows[role].pressed.emit()
        var sheet: Control = menu.shop_sheet
        assert(sheet.is_visible_in_tree() and sheet.role == role)
        assert(menu.production_purchase_buttons.keys() == [role] and menu.production_purchase_buttons[role] == sheet.produce_button)
        assert(sheet.produce_button.disabled != bool(menu.production_candidates[role]["available"]))
        for target in preload("res://scripts/core/UnitTacticalProfile.gd").for_role(role,true)["targets"]:
            assert(sheet.domain_tiles[target["domain"]].allowed == bool(target["allowed"]))
        assert(board.state == saved_state)
    main.command_menu.hide()
    assert(not menu.site_mode and menu.tabs.tabs_visible)
    menu.open_for(board,"Producción")
    # The general menu keeps its tabs; Produccion is the same simple catalog.
    assert(not menu.site_mode and menu.tabs.tabs_visible and menu.comparison_preview == null)
    assert(menu.shop_sheet.is_visible_in_tree() and menu.production_site_picker.is_visible_in_tree())
    menu.simple_catalog = false
    menu.open_for(board,"Producción")
    assert(menu.comparison_preview != null) # comparator kept behind its flag
    menu.simple_catalog = true
    menu.hide()

    board.pending_order = {"kind":"attack","unit_id":"A"}
    main._open_site_production(factory)
    assert(not main.command_menu.visible)
    assert(board.state == saved_state)
    board.pending_order.clear()
    main._open_site_production(rival_factory)
    assert(not main.command_menu.visible)
    main._locate_capture_unit("T",city) # Tank is not a valid capturer.
    assert(board.state == saved_state)

    main.queue_free()
    for suffix in ["",".bak"]:
        var path: String = "user://tarvoka_autosave_v1.json" + suffix
        if FileAccess.file_exists(path):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
    print("PASS direct site interactions: benefits, legal capturers, fog privacy, Android controls, no implicit moves/purchases")
    quit(0)

# Review retains the public owner and site but cannot emit stale actions.
func _check_review_actions(widget:Control)->void:
    var checks:int=0
    var blocked:int=0
    var picks:Array=[]
    var purchases:Array=[]
    widget.capturer_requested.connect(func(uid:String,pos:Vector2i): picks.append([uid,pos]))
    widget.production_requested.connect(func(pos:Vector2i): purchases.append(pos))
    var terrain:Array=Scenarios.terrain(0)
    for side in [0,1]:
        var own:=Vector2i(0 if side==0 else 9,3)
        var rival:=Vector2i(9 if side==0 else 0,3)
        for fog in [false,true]:
            var base:Dictionary=Session.start([
                Roles.make_unit("A",side,own+Vector2i(1 if side==0 else -1,0),"line"),
                Roles.make_unit("X",1-side,rival+Vector2i(-1 if side==0 else 1,0),"line")
            ],terrain,side,fog,false,true)
            for winner in [-1,0,1,2,"-1"]:
                var state:Dictionary=base.duplicate(true)
                state["winner"]=winner
                var before:Dictionary=state.duplicate(true)
                var active:bool=winner is int and winner==-1
                var info:Dictionary=SiteData.describe(state,own,side)
                assert(info["valid"] and info["owner"]==side)
                assert(info["production"]==active)
                assert(info["capturer_count"]==(1 if active else 0))
                assert(str(info["detail"]).contains("Solo revisión.")==Review.finished(state))
                widget.bind_site(SiteData.describe(base,own,side))
                assert(widget.production_button.visible and widget.capturer_menu.visible)
                widget.bind_site(info)
                assert(widget.production_button.visible==active and widget.capturer_menu.visible==active)
                assert(widget.production_button.disabled!=active)
                var old_picks:int=picks.size()
                var old_purchases:int=purchases.size()
                widget.production_button.pressed.emit()
                widget.capturer_menu.get_popup().id_pressed.emit(0)
                assert(picks.size()-old_picks==(1 if active else 0))
                assert(purchases.size()-old_purchases==(1 if active else 0))
                if not active:
                    blocked+=2
                if fog:
                    assert(not Visibility.visible_cells(state,side).has(rival))
                    var remote:Dictionary=SiteData.describe(state,rival,side)
                    if Review.finished(state):
                        assert(remote["owner"]==1-side and not remote["production"])
                    else:
                        assert(remote.is_empty())
                assert(state==before)
                checks+=1
            # A physically occupying friendly unit must not advertise a
            # future capture if the order phase is already invalid/closed.
            var occupying:Dictionary=base.duplicate(true)
            occupying["units"][0]["pos"]=rival
            occupying=Visibility.update_exploration(occupying)
            assert(SiteData.describe(occupying,rival,side)["capture_pending"])
            for invalid_winner in [0,1,2,"-1"]:
                var ended:Dictionary=occupying.duplicate(true)
                ended["winner"]=invalid_winner
                var frozen:Dictionary=ended.duplicate(true)
                var captured:Dictionary=SiteData.describe(ended,rival,side)
                assert(captured["valid"] and not captured["capture_pending"])
                assert(not str(captured["detail"]).contains("Captura pendiente"))
                assert(ended==frozen)
    assert(checks==20 and blocked==32)
    widget.bind_site({})
    var count:int=purchases.size()
    widget.production_button.pressed.emit()
    assert(purchases.size()==count)
    print("PASS read-only site review: 20 projections, 32 blocked stale actions, 16 closed captures, no battle mutation")

# Retain the actual menu items on an identical frame refresh; changes in
# site, IDs, or labels must replace the old menu, not repurpose a stale row.
func _check_stable_popup(widget:Control,city:Dictionary,factory:Dictionary)->void:
    var popup:PopupMenu=widget.capturer_menu.get_popup()
    var picks:Array=[]
    widget.capturer_requested.connect(func(uid:String,pos:Vector2i): picks.append([uid,pos]))
    var frozen:Dictionary=city.duplicate(true)
    var repeats:int=0
    widget.bind_site(city)
    assert(popup.item_count==2)
    var first_text:String=popup.get_item_text(0)
    popup.set_item_metadata(0,"unchanged-frame")
    for frame in range(32):
        widget.bind_site(city.duplicate(true))
        assert(popup.get_item_metadata(0)=="unchanged-frame")
        assert(popup.item_count==2 and popup.get_item_text(0)==first_text)
        repeats+=1
    var changed:Dictionary=city.duplicate(true)
    changed["capturers"][0]["reachable_now"]=false
    widget.bind_site(changed)
    assert(popup.get_item_metadata(0)==null and popup.get_item_text(0)!=first_text)
    popup.set_item_metadata(0,"old-target")
    var switched:Dictionary=changed.duplicate(true)
    switched["pos"]=factory["pos"]
    widget.bind_site(switched)
    assert(popup.get_item_metadata(0)==null)
    popup.id_pressed.emit(0)
    assert(picks.back()==["A",factory["pos"]])
    popup.set_item_metadata(0,"old-roster")
    switched["capturers"].reverse()
    widget.bind_site(switched)
    assert(popup.get_item_metadata(0)==null)
    popup.id_pressed.emit(0)
    assert(picks.back()==["B",factory["pos"]])
    widget.bind_site({})
    var count:int=picks.size()
    popup.id_pressed.emit(0)
    assert(picks.size()==count and popup.item_count==0)
    assert(city==frozen and repeats==32)
    print("PASS stable site popup: 32 identical refreshes, 3 invalidations, cleared selection and exact signals")

# Compare the optimized rows to the former unconditional full hint query.
# A spent unit remains locatable but must never promise a legal move.
func _check_spent_capture_routes()->void:
    var projections:int=0
    var skipped:int=0
    for side in [0,1]:
        var own:=Vector2i(0 if side==0 else 9,3)
        var forward:int=1 if side==0 else -1
        for fog in [false,true]:
            var state:Dictionary=Session.start([
                Roles.make_unit("A",side,own+Vector2i(forward,0),"line"),
                Roles.make_unit("B",side,own+Vector2i(forward,1),"scout"),
                Roles.make_unit("C",side,own+Vector2i(forward,-1),"engineer"),
                Roles.make_unit("D",side,own+Vector2i(2*forward,0),"line"),
                Roles.make_unit("X",1-side,Vector2i(8 if side==0 else 1,6),"line")
            ],Scenarios.terrain(0),side,fog,false,true)
            for mask in range(16):
                var current:Dictionary=state.duplicate(true)
                for index in range(4):
                    if mask & (1<<index):
                        if index%2==0:
                            current["units"][index]["moved"]=true
                        else:
                            current["units"][index]["acted"]=true
                var frozen:Dictionary=current.duplicate(true)
                var info:Dictionary=SiteData.describe(current,own,side)
                assert(info["capturer_count"]==4)
                for row in info["capturers"]:
                    var reference:bool=Hints.for_unit(current,str(row["id"])).get("moves",{}).has(own)
                    assert(bool(row["reachable_now"])==reference)
                    if not bool(row["ready"]):
                        assert(not reference)
                        skipped+=1
                    projections+=1
                assert(current==frozen)
    assert(projections==256 and skipped==128)
    print("PASS spent capture routes: 256 exact movement rows, 128 redundant hint queries avoided, immutable states")

# The same site projection may be bound to compact and expanded HUDs.
# Hidden ancestors and manually emitted stale signals must not activate either.
func _check_tree_visibility(own: Dictionary) -> void:
    var outer := Control.new()
    root.add_child(outer)
    var inner := Control.new()
    outer.add_child(inner)
    var widget: Control = SiteBar.new()
    inner.add_child(widget)
    var picks: Array = []
    var production: Array = []
    widget.capturer_requested.connect(func(uid: String,pos: Vector2i): picks.append([uid,pos]))
    widget.production_requested.connect(func(pos: Vector2i): production.append(pos))
    var frozen: Dictionary = own.duplicate(true)
    widget.bind_site(own)
    var popup: PopupMenu = widget.capturer_menu.get_popup()
    assert(widget.is_visible_in_tree() and popup.item_count>0)
    popup.set_item_metadata(0,"stable-across-hide")
    var first: String = str(own["capturers"][0]["id"])
    var target: Vector2i = own["pos"]
    var blocks: int = 0
    var recoveries: int = 0
    for hidden in [widget,inner,outer]:
        popup.popup()
        assert(popup.visible)
        var count: int = picks.size()
        var bought: int = production.size()
        hidden.hide()
        assert(not widget.is_visible_in_tree())
        assert(not popup.visible)
        popup.id_pressed.emit(0)
        widget.production_button.pressed.emit()
        assert(picks.size()==count and production.size()==bought)
        blocks+=2
        # A refresh of a locally visible bar must still respect its hidden
        # parent. Do not rebind while the bar itself is explicitly hidden.
        if hidden != widget:
            widget.bind_site(own.duplicate(true))
            popup.id_pressed.emit(0)
            widget.production_button.pressed.emit()
            assert(picks.size()==count and production.size()==bought)
            blocks+=2
        hidden.show()
        assert(widget.is_visible_in_tree() and popup.get_item_metadata(0)=="stable-across-hide")
        popup.id_pressed.emit(0)
        widget.production_button.pressed.emit()
        assert(picks.size()==count+1 and picks.back()==[first,target])
        assert(production.size()==bought+1 and production.back()==target)
        recoveries+=2
    var count: int = picks.size()
    var bought: int = production.size()
    widget.bind_site({})
    popup.id_pressed.emit(0)
    widget.production_button.pressed.emit()
    assert(picks.size()==count and production.size()==bought and popup.item_count==0)
    blocks+=2
    assert(blocks==12 and recoveries==6 and own==frozen)
    outer.queue_free()
    print("PASS site tree visibility: 12 hidden or invalid signals blocked, 6 recovered actions, 3 popups closed, stable rows")

# Match the original authoritative hints, including ordered endpoint costs,
# visible enemies, spent units and denied phases. Never accept stale sight.
func _check_movement_batch() -> void:
    var compared: int = 0
    var combat_witnesses: int = 0
    var denied: int = 0
    var privacy: int = 0
    for side in [0,1]:
        var own := Vector2i(0 if side==0 else 9,3)
        var forward: int = 1 if side==0 else -1
        for fog in [false,true]:
            for weather in ["clear","rain","snow"]:
                var state: Dictionary = Session.start([
                    Roles.make_unit("A",side,own+Vector2i(forward,0),"line"),
                    Roles.make_unit("B",side,own+Vector2i(forward,1),"scout"),
                    Roles.make_unit("C",side,own+Vector2i(forward,-1),"engineer"),
                    Roles.make_unit("D",side,own+Vector2i(2*forward,1),"line"),
                    Roles.make_unit("X",1-side,own+Vector2i(2*forward,0),"line")
                ],Scenarios.terrain(0),side,fog,false,true,false,false,weather)
                var ids: Array[String] = ["A","B","C","D","X","absent","A",""]
                for mask in range(4):
                    var current: Dictionary = state.duplicate(true)
                    if mask & 1:
                        current["units"][1]["moved"] = true
                    if mask & 2:
                        current["units"][2]["acted"] = true
                    var frozen: Dictionary = current.duplicate(true)
                    var batch: Dictionary = Hints.movement_for_units(current,ids)
                    assert(batch.keys()==["A","B","C","D","X","absent"])
                    for uid in batch:
                        var previous: Dictionary = Hints.for_unit(current,uid)
                        assert(batch[uid]==previous["moves"])
                        assert(batch[uid].keys()==previous["moves"].keys())
                        if not previous["attacks"].is_empty():
                            combat_witnesses += 1
                        compared += 1
                    assert(current==frozen)
                if fog:
                    var distant: Dictionary = state.duplicate(true)
                    distant["units"].append(Roles.make_unit("H",1-side,Vector2i(8 if side==0 else 1,7),"line"))
                    var alternate: Dictionary = distant.duplicate(true)
                    alternate["units"].back()["pos"] = Vector2i(9 if side==0 else 0,7)
                    alternate["units"].back()["hp"] = 1
                    var sight: Dictionary = Visibility.visible_cells(distant,side)
                    assert(not sight.has(distant["units"].back()["pos"]))
                    assert(not sight.has(alternate["units"].back()["pos"]))
                    var own_ids: Array[String] = ["A","B","C","D"]
                    assert(Hints.movement_for_units(distant,own_ids)==Hints.movement_for_units(alternate,own_ids))
                    assert(SiteData.describe(distant,own,side)==SiteData.describe(alternate,own,side))
                    privacy += 1
                for invalid in [0,1,2,"-1"]:
                    var closed: Dictionary = state.duplicate(true)
                    closed["winner"] = invalid
                    assert(Hints.movement_for_units(closed,ids).is_empty())
                    denied += 1
                var bad: Dictionary = state.duplicate(true)
                bad["units"].append(bad["units"][0].duplicate(true))
                var invalid_batch: Dictionary = Hints.movement_for_units(bad,ids)
                for uid in invalid_batch:
                    assert(invalid_batch[uid].is_empty() and Hints.for_unit(bad,uid)["moves"].is_empty())
                denied += 1
    assert(compared==288 and denied==60 and privacy==6 and combat_witnesses>0)
    print("PASS capture movement batch: 288 exact ordered movement projections, 60 denied states, 6 fog privacy pairs, combat forecasts omitted")


# A stale read-only view may still carry active flags and rows. The
# receiving native control must retire both, not rely on caller cleanup.
func _check_projection_authority(widget: Control,own: Dictionary) -> void:
    var picks: Array = []
    var purchases: Array = []
    widget.capturer_requested.connect(func(uid: String,pos: Vector2i): picks.append([uid,pos]))
    widget.production_requested.connect(func(pos: Vector2i): purchases.append(pos))
    var popup: PopupMenu=widget.capturer_menu.get_popup()
    var frozen: Dictionary=own.duplicate(true)
    var blocked: int=0
    var recovered: int=0
    for mode in range(7):
        widget.bind_site(own)
        assert(widget.production_button.visible and widget.capturer_menu.visible)
        popup.popup()
        assert(popup.visible)
        var stale: Dictionary=own.duplicate(true)
        match mode:
            0: stale["action_phase"]="review"
            1: stale["action_phase"]="unavailable"
            2: stale.erase("action_phase")
            3: stale["action_phase"]=true
            4: stale["pos"]=null
            5: stale["pos"]=Vector2i(-1,3)
            6: stale.erase("pos")
        widget.bind_site(stale)
        assert(not popup.visible and popup.item_count==0)
        assert(not widget.capturer_menu.visible and not widget.production_button.visible)
        assert(widget.capturer_menu.disabled and widget.production_button.disabled)
        var before: int=picks.size()+purchases.size()
        popup.id_pressed.emit(0)
        widget.production_button.pressed.emit()
        assert(picks.size()+purchases.size()==before)
        blocked+=2
        # Even forcibly revived controls must not gain dispatch authority.
        widget.show()
        widget.capturer_menu.show()
        widget.capturer_menu.disabled=false
        widget.production_button.show()
        widget.production_button.disabled=false
        popup.id_pressed.emit(0)
        widget.production_button.pressed.emit()
        assert(picks.size()+purchases.size()==before)
        blocked+=2
        widget.bind_site(own)
        popup.id_pressed.emit(0)
        widget.production_button.pressed.emit()
        assert(picks.size()+purchases.size()==before+2)
        assert(picks.back()==[str(own["capturers"][0]["id"]),own["pos"]])
        assert(purchases.back()==own["pos"])
        recovered+=2
    for mode in range(6):
        var stale: Dictionary=own.duplicate(true)
        match mode:
            0: stale["friendly"]=false
            1: stale["owner_known"]=false
            2: stale["kind"]="city"
            3: stale["kind"]="unknown"
            4: stale["production"]="true"
            5: stale.erase("friendly")
        widget.bind_site(stale)
        assert(not widget.production_button.visible and widget.production_button.disabled)
        var before: int=purchases.size()
        widget.production_button.pressed.emit()
        widget.production_button.show()
        widget.production_button.disabled=false
        widget.production_button.pressed.emit()
        assert(purchases.size()==before)
        blocked+=2
    var malformed: Dictionary=own.duplicate(true)
    malformed["capturers"]=true
    widget.bind_site(malformed)
    assert(popup.item_count==0 and not widget.capturer_menu.visible)
    var duplicate: Dictionary=own.duplicate(true)
    duplicate["capturers"]=[own["capturers"][0],own["capturers"][0],{"id":""}]
    duplicate["capturer_count"]=0
    widget.bind_site(duplicate)
    assert(popup.item_count==1 and widget.capturer_menu.visible)
    assert(widget.capturer_menu.text=="Ubicar tropa (1)")
    widget.bind_site(own)
    assert(own==frozen and blocked==40 and recovered==14)
    print("PASS site projection authority: 40 contradictory or invalid callbacks blocked, 14 legal recoveries, malformed rows retired")

# Native callbacks must never turn malformed presentation rows into unit
# identifiers or actionable controls; the underlying battle is untouched.
func _check_typed_popup_rows(widget: Control,own: Dictionary) -> void:
    var picks: Array=[]
    var purchases: Array=[]
    widget.capturer_requested.connect(func(uid: String,pos: Vector2i): picks.append([uid,pos]))
    widget.production_requested.connect(func(pos: Vector2i): purchases.append(pos))
    var popup: PopupMenu=widget.capturer_menu.get_popup()
    var original: Dictionary=own.duplicate(true)
    var invalid_projections: int=0
    var invalid_rows: int=0
    var restored: int=0
    for value in [null,false,1,0,"true",{},[]]:
        widget.bind_site(own)
        popup.popup()
        assert(popup.visible)
        var bad: Dictionary=own.duplicate(true)
        bad["valid"]=value
        var frozen: Dictionary=bad.duplicate(true)
        var before: int=picks.size()+purchases.size()
        widget.bind_site(bad)
        assert(not popup.visible and popup.item_count==0 and not widget.visible)
        popup.id_pressed.emit(0)
        widget.production_button.pressed.emit()
        assert(picks.size()+purchases.size()==before and bad==frozen)
        invalid_projections+=1
    var seed: Dictionary=own["capturers"][0].duplicate(true)
    for patch in [{"id":null},{"id":42},{"id":true},{"id":""},{"id":"X".repeat(65)},
            {"label":null},{"label":17},{"at_site":"true"},{"at_site":null},
            {"reachable_now":1},{"reachable_now":"false"},{"distance":"2"},
            {"distance":-1},{"distance":2.0},{"distance":null},
            {"distance":0,"at_site":false},{"distance":2,"at_site":true},
            {"distance":0,"at_site":true,"reachable_now":true}]:
        widget.bind_site(own)
        popup.popup()
        assert(popup.visible)
        var bad: Dictionary=own.duplicate(true)
        var row: Dictionary=seed.duplicate(true)
        row.merge(patch,true)
        bad["capturers"]=[row]
        bad["capturer_count"]=1
        var frozen: Dictionary=bad.duplicate(true)
        var before: int=picks.size()
        widget.bind_site(bad)
        assert(not popup.visible and popup.item_count==0 and widget.capturer_menu.disabled and not widget.capturer_menu.visible)
        popup.id_pressed.emit(0)
        assert(picks.size()==before and bad==frozen)
        # The independent legal production action is preserved.
        assert(widget.production_button.visible and not widget.production_button.disabled)
        widget.bind_site(own)
        popup.id_pressed.emit(0)
        assert(picks.size()==before+1 and picks.back()==[seed["id"],own["pos"]])
        restored+=1
        invalid_rows+=1
    assert(own==original and invalid_projections==7 and invalid_rows==18 and restored==18)
    print("PASS typed site popup rows: 7 invalid projections, 18 malformed rows, 18 legal recoveries, independent production preserved")
