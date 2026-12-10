extends SceneTree

const Storage = preload("res://tests/qa_isolated_user_data.gd")

const SiteData = preload("res://scripts/ui/SiteInteractionData.gd")
const SiteCard = preload("res://scripts/ui/BuildingInfoPanel.gd")
const SiteBar = preload("res://scripts/ui/SiteActionBar.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Review = preload("res://scripts/ui/BattleReviewVisibility.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Storage.begin("building_info"):
        push_error("building_info requires an isolated QA profile")
        quit(1)
        return
    _check_card_action_phase()
    _check_visual_resource_reuse()
    _check_close_authority()
    _check_site_turn_authority()
    _check_typed_building_card()
    var city := Vector2i(3,4)
    var factory := Vector2i(0,3)
    var enemy_factory := Vector2i(9,3)
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board = main.board
    board.new_game(0,false,false,false,true,true)
    board.set_isometric(false)
    var original: Dictionary = board.state.duplicate(true)
    var card: Control = main.building_info_panel as Control
    assert(card != null and card.get_script() == SiteCard)
    assert(card.get_parent() == main.battle_hud_overlay)
    assert(not card.visible)

    # Neutral city: show income, owner and capture information, NOT a shop.
    board.inspected_cell = city
    main._process(0.0)
    assert(card.visible)
    assert(card.site_pos == city)
    assert(card.title_label.text.contains("CIUDAD"))
    assert(card.owner_label.text.contains("NEUTRAL"))
    assert(card.income_label.visible)
    assert(card.income_label.text.contains("créditos/turno"))
    assert(not card.production_button.visible)
    assert(board.state == original)

    # Friendly factory: open real production catalog with NO automatic spend.
    board.inspected_cell = factory
    main._process(0.0)
    assert(card.visible and card.production_button.visible)
    assert(not card.production_button.disabled)
    assert(card.owner_label.text.contains("ALIADO"))
    main._set_compact_hud(true)
    assert(not main.sidebar.visible)
    assert(main.immersive_battle_hud.visible and card.visible)
    var emitted: Array = []
    card.production_requested.connect(func(pos: Vector2i): emitted.append(pos))
    card.production_button.pressed.emit()
    assert(emitted.size() == 1 and emitted[0] == factory)
    assert(main.command_menu.visible)
    assert(main.command_menu.tabs.current_tab == 2)
    assert(board.selected_factory_pos == factory)
    assert(board.state == original)
    assert(not card.visible)

    # An opponent's base may be inspected but never opens your shop.
    main.command_menu.hide()
    board.cancel_selection()
    board.inspected_cell = enemy_factory
    main._process(0.0)
    assert(card.visible)
    assert(card.owner_label.text.contains("ENEMIGO"))
    assert(not card.production_button.visible)
    card.close_button.pressed.emit()
    assert(not card.visible)
    main._process(0.0)
    assert(not card.visible) # Explicit X remains dismissed on this tile.
    assert(board.state == original)

    # A subsequent selection reopens the card. Turn/illegal orders cannot buy.
    board.inspected_cell = city
    main._process(0.0)
    assert(card.visible)
    board.inspected_cell = factory
    board.pending_order = {"kind":"attack","unit_id":"TEST"}
    main._process(0.0)
    assert(not card.visible)
    board.pending_order.clear()
    main._process(0.0)
    assert(card.visible and card.production_button.visible)
    board.state["faction"] = 1
    main._process(0.0)
    # An AI-controlled rival turn cannot open a human production catalog.
    assert(card.visible and card.production_button.visible)
    assert(card.production_button.disabled)

    # Enemy installations outside explored fog must never show a card,
    # ownership, production status or an actionable shop button.
    board.new_game(0,false,true,false,false,true)
    var far_site := Vector2i(7,1)
    assert(SiteData.describe(board.state,far_site,0).is_empty())
    board.inspected_cell = far_site
    main._process(0.0)
    assert(not card.visible)
    card.bind_site({},false)
    assert(not card.visible)
    main.queue_free()
    await process_frame
    if not Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_display_preferences_v1.cfg"]):
        push_error("building_info could not clean isolated QA profile")
        quit(1)
        return
    print("PASS building_info profile isolation: real Main and user data isolated")
    print("PASS BUILDING INFO MENU: city income, allied shop, Android HUD, enemy, close, turn and no automatic purchases")
    quit(0)

# The same native card is used by both Main and Battle3DMapView.
# Exercise actual button signals and public projections; a caller's stale
# allow-catalog flag must never override the closed battle phase.
func _check_card_action_phase() -> void:
    var host := Control.new()
    root.add_child(host)
    var card: Control = SiteCard.new()
    host.add_child(card)
    var requests: Array = []
    card.production_requested.connect(func(pos: Vector2i): requests.append(pos))
    var checks: int = 0
    var blocked: int = 0
    for side in [0,1]:
        var own := Vector2i(0 if side == 0 else 9,3)
        var rival := Vector2i(9 if side == 0 else 0,3)
        var city := Vector2i(3,4)
        for fog in [false,true]:
            var state: Dictionary = Session.start([
                Roles.make_unit("A",side,own+Vector2i(1 if side==0 else -1,0),"line"),
                Roles.make_unit("B",side,city,"line"),
                Roles.make_unit("C",side,rival,"line"),
                Roles.make_unit("X",1-side,Vector2i(5,6),"line")
            ],Scenarios.terrain(0),side,fog,false,true)
            state = Visibility.update_exploration(state)
            for winner in [-1,0,1,2,"-1"]:
                var snapshot: Dictionary = state.duplicate(true)
                snapshot["winner"] = winner
                var frozen: Dictionary = snapshot.duplicate(true)
                var active: bool = winner is int and winner == -1
                var review: bool = Review.finished(snapshot)
                for cell in [own,rival,city]:
                    var projection: Dictionary = SiteData.describe(snapshot,cell,side)
                    assert(projection["valid"])
                    assert(projection["action_phase"] == ("active" if active else ("review" if review else "unavailable")))
                    card.bind_site(projection,true)
                    assert(card.visible and card.site_pos == cell)
                    var allowed: bool = active and cell == own
                    assert(card.production_button.visible == allowed)
                    assert(card.production_button.disabled != allowed)
                    if not active:
                        assert(card.status_label.text.contains("Solo revisión") == review)
                        assert(not card.status_label.text.contains("Esperando turno"))
                        assert(not card.capture_label.text.contains("finalizar el turno"))
                    if cell == city:
                        assert(card.income_label.visible)
                    var previous: int = requests.size()
                    card.production_button.pressed.emit()
                    assert(requests.size()-previous == (1 if allowed else 0))
                    if not allowed:
                        blocked += 1
                    checks += 1
                assert(snapshot == frozen)
            card.bind_site(SiteData.describe(state,own,side),true)
            var previous: int = requests.size()
            card.hide()
            card.production_button.pressed.emit()
            assert(requests.size() == previous)
            card.show()
            host.hide()
            card.production_button.pressed.emit()
            assert(requests.size() == previous)
            host.show()
            card.bind_site({},true)
            card.production_button.pressed.emit()
            assert(requests.size() == previous and card.production_button.disabled)
            assert(not card.production_button.visible)
    assert(checks == 60 and blocked == 56 and requests.size() == 4)
    host.queue_free()
    print("PASS building card action phase: 60 projections, 56 closed actions, 12 hidden or invalid signals blocked")

# Repeated public projections must preserve actual resource identity, not just
# identical text. Different crests and concealed owners must invalidate it.
func _check_visual_resource_reuse() -> void:
    var card: Control = SiteCard.new()
    root.add_child(card)
    var state: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,3),"line"),
        Roles.make_unit("X",1,Vector2i(8,3),"line")
    ],Scenarios.terrain(0),0,false,false,true)
    var public_info: Dictionary = SiteData.describe(state,Vector2i(0,3),0)
    assert(public_info["valid"] and public_info["owner_known"] and public_info["friendly"])
    var frozen: Dictionary = public_info.duplicate(true)
    card.bind_site(public_info,true)
    var border: StyleBox = card.get_theme_stylebox("panel")
    var crest: Texture2D = card.emblem.texture
    assert(border != null and crest != null)
    var iterations: int = 0
    for index in range(8):
        var projection: Dictionary = public_info.duplicate(true)
        projection["owner_emblem"] = index
        card.bind_site(projection,true)
        var current: Texture2D = card.emblem.texture
        assert(current != null and card.emblem.visible)
        if index > 0:
            assert(current != crest)
        for frame in range(16):
            card.bind_site(projection.duplicate(true),frame%2==0)
            assert(card.get_theme_stylebox("panel") == border)
            assert(card.emblem.texture == current)
            assert(card.production_button.disabled == (frame%2!=0))
            iterations += 1
        crest = current
    var rival: Dictionary = SiteData.describe(state,Vector2i(9,3),0)
    card.bind_site(rival,false)
    var rival_border: StyleBox = card.get_theme_stylebox("panel")
    assert(rival_border != border and card.emblem.visible and not card.production_button.visible)
    var hidden: Dictionary = rival.duplicate(true)
    hidden["owner_known"] = false
    hidden["owner"] = -2
    hidden["owner_emblem"] = 7 # Deliberately stale presentation input.
    card.bind_site(hidden,false)
    var hidden_border: StyleBox = card.get_theme_stylebox("panel")
    assert(hidden_border != rival_border and not card.emblem.visible and card.emblem.texture == null)
    card.bind_site(hidden.duplicate(true),false)
    assert(card.get_theme_stylebox("panel") == hidden_border and card.emblem.texture == null)
    card.bind_site(public_info,true)
    assert(card.emblem.visible and card.emblem.texture != null and card.production_button.visible)
    assert(card.get_theme_stylebox("panel") != hidden_border)
    assert(public_info == frozen and iterations == 128)
    card.queue_free()
    print("PASS building card resources: 128 stable refreshes, 8 crest identities, ownership invalidation and hidden crest cleared")

# Close signals are presentation commands in both 2D and 3D: hidden or
# invalid cards cannot dismiss a later inspection, even without a purchase.
func _check_close_authority() -> void:
    var host := Control.new()
    root.add_child(host)
    var card: Control = SiteCard.new()
    host.add_child(card)
    var dismissed: Array = []
    card.close_requested.connect(func():
        dismissed.append(card.site_pos)
        card.hide()
    )
    var blocked: int = 0
    var accepted: int = 0
    for side in [0,1]:
        var own := Vector2i(0 if side==0 else 9,3)
        var state: Dictionary = Session.start([
            Roles.make_unit("A",side,own+Vector2i(1 if side==0 else -1,0),"line"),
            Roles.make_unit("X",1-side,Vector2i(5,6),"line")
        ],Scenarios.terrain(0),side,false,false,true)
        for winner in [-1,0,1]:
            var current: Dictionary = state.duplicate(true)
            current["winner"] = winner
            var frozen: Dictionary = current.duplicate(true)
            var projection: Dictionary = SiteData.describe(current,own,side)
            card.bind_site(projection,true)
            var count: int = dismissed.size()
            for hidden in [card,host,card.close_button]:
                hidden.hide()
                card.close_button.pressed.emit()
                assert(dismissed.size()==count)
                blocked += 1
                hidden.show()
            card.close_button.disabled = true
            card.close_button.pressed.emit()
            assert(dismissed.size()==count)
            blocked += 1
            card.close_button.disabled = false
            card.close_button.pressed.emit()
            assert(dismissed.size()==count+1 and dismissed.back()==own and not card.visible)
            accepted += 1
            card.close_button.pressed.emit()
            assert(dismissed.size()==count+1)
            blocked += 1
            card.bind_site({},true)
            card.close_button.pressed.emit()
            assert(dismissed.size()==count+1 and card.site_pos==Vector2i(-1,-1))
            blocked += 1
            assert(current==frozen)
    assert(blocked==36 and accepted==6)
    host.queue_free()
    print("PASS building card close authority: 36 hidden or invalid close signals blocked, 6 active or review closes")


# Invalid faction values must not reach UI callbacks even when the caller
# passes a stale catalog permission. Valid other-side turns retain the
# established inspect/locate behavior; Main owns actual purchase authority.
func _check_site_turn_authority() -> void:
    var host := Control.new()
    root.add_child(host)
    var card: Control = SiteCard.new()
    var bar: Control = SiteBar.new()
    host.add_child(card)
    host.add_child(bar)
    var requests: Array = []
    card.production_requested.connect(func(pos: Vector2i): requests.append(pos))
    bar.production_requested.connect(func(pos: Vector2i): requests.append(pos))
    bar.capturer_requested.connect(func(uid: String,pos: Vector2i): requests.append([uid,pos]))
    var checks: int = 0
    var blocked: int = 0
    var recovery: int = 0
    for side in [0,1]:
        var own := Vector2i(0 if side==0 else 9,3)
        var city := Vector2i(3,4)
        for fog in [false,true]:
            var base: Dictionary = Session.start([
                Roles.make_unit("A",side,own+Vector2i(1 if side==0 else -1,0),"line"),
                Roles.make_unit("B",side,city,"line"),
                Roles.make_unit("X",1-side,Vector2i(5,6),"line")
            ],Scenarios.terrain(0),side,fog,false,true)
            base=Visibility.update_exploration(base)
            for invalid in [-1,2,"0",false]:
                var state: Dictionary=base.duplicate(true)
                state["faction"]=invalid
                var frozen: Dictionary=state.duplicate(true)
                for cell in [own,city]:
                    var projection: Dictionary=SiteData.describe(state,cell,side)
                    assert(projection["valid"] and projection["action_phase"]=="unavailable")
                    assert(not projection["production"] and not projection["capture_pending"])
                    assert(projection["capturers"].is_empty() and projection["capturer_count"]==0)
                    assert(projection["status"]==("city" if cell==city else "wait"))
                    card.bind_site(projection,true)
                    bar.bind_site(projection)
                    assert(card.visible and bar.visible)
                    assert(not card.production_button.visible and card.production_button.disabled)
                    assert(not bar.production_button.visible and not bar.capturer_menu.visible)
                    assert(card.status_label.text.contains("Acciones no disponibles"))
                    if cell==city:
                        assert(card.income_label.text.contains("INGRESO BASE:"))
                        assert(card.income_label.text.contains("solo consulta"))
                        assert(str(projection["detail"]).contains("Ingreso base:"))
                        assert(not str(projection["detail"]).contains("al iniciar turno"))
                    var before: int=requests.size()
                    card.production_button.pressed.emit()
                    bar.production_button.pressed.emit()
                    bar.capturer_menu.get_popup().id_pressed.emit(0)
                    assert(requests.size()==before)
                    blocked+=3
                    checks+=1
                assert(state==frozen)
            var ended: Dictionary=base.duplicate(true)
            ended["winner"]=side
            var terminal: Dictionary=SiteData.describe(ended,city,side)
            card.bind_site(terminal,true)
            assert(terminal["action_phase"]=="review")
            assert(card.income_label.text.contains("INGRESO BASE:"))
            card.bind_site(SiteData.describe(base,city,side),true)
            assert(card.income_label.text.begins_with("INGRESOS:"))
            var legal: Dictionary=SiteData.describe(base,own,side)
            card.bind_site(legal,true)
            bar.bind_site(legal)
            var before: int=requests.size()
            card.production_button.pressed.emit()
            bar.production_button.pressed.emit()
            bar.capturer_menu.get_popup().id_pressed.emit(0)
            assert(requests.size()==before+3)
            recovery+=3
    assert(checks==32 and blocked==96 and recovery==12)
    host.queue_free()
    print("PASS site turn authority: 32 invalid projections, 96 blocked callbacks, 12 valid recoveries, read-only income and immutable state")

# The detailed card must enforce the same public authority as the quick bar,
# even if a stale button is forcibly shown and enabled after a bad bind.
func _check_typed_building_card() -> void:
    var card: Control=SiteCard.new()
    root.add_child(card)
    var requests: Array=[]
    card.production_requested.connect(func(pos: Vector2i): requests.append(pos))
    var invalid_cards: int=0
    var denied: int=0
    var recoveries: int=0
    for side in [0,1]:
        var own:=Vector2i(0 if side==0 else 9,3)
        var state: Dictionary=Session.start([
            Roles.make_unit("A",side,own+Vector2i(1 if side==0 else -1,0),"line"),
            Roles.make_unit("X",1-side,Vector2i(5,6),"line")
        ],Scenarios.terrain(0),side,false,false,true)
        var good: Dictionary=SiteData.describe(state,own,side)
        var frozen: Dictionary=good.duplicate(true)
        for patch in [{"valid":null},{"valid":"true"},{"valid":1},{"pos":null},{"pos":Vector2(-1,3)},{"pos":Vector2i(-1,3)},{"kind":null},{"kind":"unknown"}]:
            card.bind_site(good,true)
            assert(card.visible and card.emblem.visible and card.production_button.visible)
            var bad: Dictionary=good.duplicate(true)
            bad.merge(patch,true)
            var before: int=requests.size()
            card.bind_site(bad,true)
            assert(not card.visible and not card.emblem.visible and card.emblem.texture==null and card.site_pos==Vector2i(-1,-1))
            card.show()
            card.production_button.show()
            card.production_button.disabled=false
            card.production_button.pressed.emit()
            assert(requests.size()==before)
            invalid_cards+=1
        for patch in [{"owner":str(side)},{"owner":float(side)},{"owner":true},{"owner":-1},{"owner_known":false},{"owner_known":"true"},{"friendly":1},{"friendly":"true"},{"production":1},{"production":"true"},{"action_phase":true},{"action_phase":"review"}]:
            card.bind_site(good,true)
            var bad: Dictionary=good.duplicate(true)
            bad.merge(patch,true)
            var before: int=requests.size()
            card.bind_site(bad,true)
            assert(card.visible and not card.production_button.visible and card.production_button.disabled)
            if patch.has("owner") or patch.has("owner_known"):
                assert(not card.emblem.visible and card.emblem.texture==null and not card.owner_label.text.contains("ALIADO"))
            card.production_button.show()
            card.production_button.disabled=false
            card.production_button.pressed.emit()
            assert(requests.size()==before)
            denied+=1
            card.bind_site(good,true)
            card.production_button.pressed.emit()
            assert(requests.size()==before+1 and requests.back()==own)
            recoveries+=1
        card.bind_site(good,false)
        assert(card.production_button.visible and card.production_button.disabled)
        var before: int=requests.size()
        card.production_button.disabled=false
        card.production_button.pressed.emit()
        assert(requests.size()==before and good==frozen)
        denied+=1
    assert(invalid_cards==16 and denied==26 and recoveries==24)
    card.queue_free()
    print("PASS typed building card: 16 invalid cards, 26 blocked production signals, 24 legal recoveries, stale crest cleared")
