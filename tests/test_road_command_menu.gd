extends SceneTree

const Storage = preload("res://tests/qa_isolated_user_data.gd")

const Rules = preload("res://scripts/core/Rules.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Inspector = preload("res://scripts/ui/InspectionData.gd")
const Command = preload("res://scripts/ui/CommandMenu.gd")
const Orders = preload("res://scripts/ui/Battle3DOrders.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Storage.begin("road_command"):
        push_error("road_command requires an isolated QA profile")
        quit(1)
        return
    var field: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        field.append(row)
    for x in range(1,9):
        field[3][x] = "road"
    var origin := Vector2i(1,3)
    var end := Vector2i(5,3)
    var too_far := Vector2i(6,3)
    var vehicle_path: Dictionary = Rules.reachable(origin,2,field,[],"ground",true)
    var infantry_path: Dictionary = Rules.reachable(origin,2,field,[],"ground",false)
    assert(vehicle_path.has(end) and int(vehicle_path[end]) == 2)
    assert(not vehicle_path.has(too_far))
    assert(infantry_path.has(Vector2i(3,3)) and not infantry_path.has(end))
    assert(not Rules.reachable(origin,2,field,[],"air",true).has(end))
    assert(Rules.reachable(origin,2,field,[],"naval",true).is_empty())
    assert(Rules.movement_cost_for("road") == 1)

    var apc: Dictionary = Roles.make_unit("APC",0,origin,"apc")
    var defender: Dictionary = Roles.make_unit("X",1,Vector2i(8,6),"line")
    apc["move_points"] = 2
    Logistics.equip(apc)
    assert(Logistics.road_fast(apc))
    assert(not Logistics.road_fast(defender))
    var battle: Dictionary = Session.start([apc,defender],field)
    var before: Dictionary = battle.duplicate(true)
    var hints: Dictionary = Hints.for_unit(battle,"APC")
    assert(Hints.unit_summary(battle,"APC").contains("entrar cuesta 0.5"))
    assert(hints["moves"].has(end))
    assert(not hints["moves"].has(too_far))
    var moved: Dictionary = Session.move(battle,"APC",end)
    assert(moved["valid"])
    assert(moved["state"]["units"][0]["pos"] == end)
    assert(int(moved["state"]["units"][0]["fuel"]) == int(apc["fuel"]) - 2)
    assert(battle == before)
    var card: Dictionary = Inspector.inspect(before,"APC","",Vector2i(-1,-1),origin)
    assert(str(card["body"]).contains("2 casillas por punto"))
    var terrain_card: Dictionary = Inspector.inspect(before,"","",Vector2i(-1,-1),origin)
    assert(str(terrain_card["body"]).contains("0.5 cada una"))

    # A player opening a read-only command screen must not change a match.
    var scene: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    var board = scene.board
    var snapshot: Dictionary = board.state.duplicate(true)
    assert(scene.command_menu != null)
    assert(scene.command_menu_button != null)
    assert(scene.compact_menu_button != null)
    assert(scene.home_menu != null)
    scene._show_home_menu()
    var home: Control = scene.home_menu
    assert(home.visible)
    assert(not home.primary_buttons["Multijugador"].disabled)
    assert(board.state == snapshot)
    home.primary_buttons["Continuar"].pressed.emit()
    assert(not home.visible and board.state == snapshot)
    scene._show_home_menu()
    home.primary_buttons["Ajustes"].pressed.emit()
    assert(not home.visible and scene.home_settings_menu.visible)
    assert(not scene.command_menu.visible)
    assert(scene.home_settings_menu.setting_buttons.size() == 6 and scene.home_settings_menu.setting_buttons.has_all(["full_screen","minimap_enabled","ranges","battery_saver","fps","ai_detailed"]))
    assert(scene.home_settings_menu.setting_buttons.has("ai_detailed"))
    scene.home_settings_menu.close_requested.emit()
    assert(home.visible and not scene.home_settings_menu.visible)
    assert(board.state == snapshot)
    scene._open_command_menu()
    var menu: Control = scene.command_menu
    assert(menu.visible)
    assert(menu.tabs.get_tab_count() == 4)
    assert(menu.tabs.get_tab_title(0) == "Batalla")
    assert(board.state == snapshot)
    menu.close_requested.emit()
    assert(not menu.visible)
    assert(board.state == snapshot)
    board.selected_id = "A"
    scene._open_command_menu()
    assert(menu.tabs.current_tab == 1)
    menu.inspect_unit_requested.emit("A")
    assert(not menu.visible and board.selected_id == "A")
    assert(board.state == snapshot)
    board.cancel_selection()

    board.new_game(0,false,false,false,true,true,true)
    board.selected_factory_pos = Vector2i(0,3)
    var state_before: Dictionary = board.state.duplicate(true)
    scene._open_command_menu()
    assert(menu.tabs.current_tab == 2)
    # Production is now one two-column dashboard instead of a long list of
    # direct children. Validate its real catalog and purchase permissions.
    assert(menu.production_body.get_child_count() == 2) # Base selector + dashboard
    assert(menu.production_site_picker.item_count >= 2)
    assert(menu.production_filter_picker.item_count == 3)
    assert(menu.production_columns != null and menu.production_columns.get_child_count() == 2)
    assert(not menu.production_columns.vertical)
    # Edwin (21-dic): the general Produccion tab is the simple catalog too.
    assert(menu.simple_catalog and menu.comparison_preview == null)
    assert(not menu.production_purchase_buttons.is_empty())
    assert(board.state == state_before)
    menu.close_requested.emit()
    _check_production_confirmation(scene,menu)
    _check_catalog_callback_identity(scene,menu)
    _check_dossier_callback_identity(scene,menu)
    await _check_dialog_visibility(scene,menu)
    _check_command_navigation(scene,menu)
    # In Android's full-map HUD, a playable supply order is visible without
    # opening the desktop sidebar and reaches the authoritative session.
    var tank: Dictionary = Roles.make_unit("T",0,Vector2i(0,1),"tank")
    var foe: Dictionary = Roles.make_unit("X",1,Vector2i(8,4),"line")
    board.state = Session.start([tank,foe],Scenarios.terrain(0),0,false,false,true,true)
    board.state["units"][0]["ammo"] = 0
    board.state["units"][0]["fuel"] = 1
    board.selected_id = "T"
    scene._set_compact_hud(true)
    scene._process(0.0)
    assert(scene.compact_resupply.visible and not scene.compact_resupply.disabled)
    scene.compact_resupply.pressed.emit()
    assert(board.state["units"][0]["fuel"] > 1 and board.state["units"][0]["ammo"] > 0)
    scene.queue_free()
    await process_frame
    if not Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_display_preferences_v1.cfg"]):
        push_error("road_command could not clean isolated QA profile")
        quit(1)
        return
    print("PASS road_command profile isolation: real Main and user data isolated")
    print("PASS motorized roads and command menu: vehicle bonus, infantry separation, fuel, AI preview, battle navigation, production and compact mobile resupply")
    quit(0)

# Both installations are genuinely legal for the same role. Reject a stale
# quote even if a different base could have produced the requested unit.
func _check_production_confirmation(scene:Control,menu:Control)->void:
    var board:Control=scene.board
    board.autosave_enabled=false
    board.ai_enabled=false
    var original:Dictionary=board.state
    var original_factory:Vector2i=board.selected_factory_pos
    var fixture:Dictionary=original.duplicate(true)
    var first:=Vector2i(0,3)
    var second:=Vector2i(9,3)
    for site in fixture["economy"]["sites"]:
        if site.get("kind")=="factory":
            site["owner"]=0
    assert(Economy.valid(fixture["economy"],fixture["terrain"]))
    assert(Economy.can_purchase(fixture,first,"line") and Economy.can_purchase(fixture,second,"line"))
    var signals:Array=[]
    var listener:Callable=func(role:String): signals.append(role)
    menu.purchase_requested.connect(listener)
    var denied:=0
    for mode in ["site","site_roundtrip","equal_replacement","mutated","campaign","ai","pending","cancel","hide","reopen"]:
        board.state=fixture.duplicate(true)
        board.cancel_selection()
        board.selected_factory_pos=first
        board.campaign_locked=false
        board._ai_running=false
        scene._open_command_menu()
        assert(menu.visible and menu.production_purchase_buttons.has("line"))
        assert(not menu.production_purchase_buttons["line"].disabled and board.can_purchase_selected("line"))
        menu.production_purchase_buttons["line"].pressed.emit()
        assert(menu.pending_production_role=="line" and not menu._production_quote.is_empty())
        if mode=="site":
            board.selected_factory_pos=second
            assert(board.can_purchase_selected("line"))
        elif mode=="site_roundtrip":
            var index:int=menu.production_site_positions.find(second)
            assert(index>=0)
            menu._change_production_site(index)
            menu._change_production_site(menu.production_site_positions.find(first))
            assert(menu._production_quote.is_empty() and board.can_purchase_selected("line"))
        elif mode=="equal_replacement":
            var old:Dictionary=board.state
            board.state=old.duplicate(true)
            assert(board.state==old and not is_same(board.state,old))
        elif mode=="mutated":
            board.state["economy"]["credits"][0]+=1
            assert(board.can_purchase_selected("line"))
        elif mode=="campaign":
            board.campaign_locked=true
        elif mode=="ai":
            board._ai_running=true
        elif mode=="pending":
            board.selected_id="A"
            var moves:Dictionary=Hints.for_unit(board.state,"A")["moves"]
            assert(not moves.is_empty())
            var intent:Dictionary=Orders.legal_intent(board.state,"A",moves.keys()[0])
            var pending:Dictionary=Orders.request_preview(board,intent)
            assert(Orders.owns_preview(board,pending))
        elif mode=="cancel":
            menu.production_confirm_dialog.canceled.emit()
            assert(menu._production_quote.is_empty())
        elif mode=="hide":
            menu.hide()
            assert(menu._production_quote.is_empty())
        elif mode=="reopen":
            menu.open_for(board,"Produccion")
            assert(menu._production_quote.is_empty())
        var ref:Dictionary=board.state
        var baseline:Dictionary=ref.duplicate(true)
        var pending_ref:Dictionary=board.pending_order
        var pending_before:Dictionary=pending_ref.duplicate(true)
        menu.production_confirm_dialog.confirmed.emit()
        assert(signals.is_empty() and is_same(board.state,ref) and board.state==baseline)
        assert(is_same(board.pending_order,pending_ref) and board.pending_order==pending_before)
        assert(menu.pending_production_role.is_empty() and menu._production_quote.is_empty())
        if mode in ["campaign","ai"]:
            assert(menu.production_purchase_buttons["line"].disabled)
            assert(not menu.production_candidates["line"]["available"])
        denied+=1
        menu.hide()
    board.campaign_locked=false
    board._ai_running=false
    board.state=fixture.duplicate(true)
    board.cancel_selection()
    board.selected_factory_pos=first
    scene._open_command_menu()
    var expected:Dictionary=Session.purchase(board.state,first,"line")
    assert(expected["valid"] and board.can_purchase_selected("line"))
    menu.production_purchase_buttons["line"].pressed.emit()
    assert(menu.production_confirm_dialog.visible and not menu.production_confirm_dialog.dialog_hide_on_ok)
    menu.production_confirm_dialog.get_ok_button().pressed.emit()
    assert(signals==["line"] and board.state==expected["state"] and not menu.visible and not menu.production_confirm_dialog.visible)
    var bought:Dictionary=board.state
    menu.production_confirm_dialog.confirmed.emit()
    assert(signals==["line"] and is_same(board.state,bought))
    assert(menu._production_quote.is_empty() and menu.pending_production_role.is_empty())
    menu.purchase_requested.disconnect(listener)
    board.state=original
    board.cancel_selection()
    board.selected_factory_pos=original_factory
    assert(denied==10)
    print("PASS command production identity: ten denied stale confirmations, exact legal purchase and replay isolation")

# The command center may inspect a dossier but a map-navigation action
# cannot silently clear a staged order, select a dead unit or a rival.
func _check_command_navigation(scene:Control,menu:Control)->void:
    var board:Control=scene.board
    var original:Dictionary=board.state
    var original_factory:Vector2i=board.selected_factory_pos
    board.cancel_selection()
    board.selected_id="A"
    var moves:Dictionary=Hints.for_unit(board.state,"A")["moves"]
    assert(not moves.is_empty())
    var quote:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,"A",moves.keys()[0]))
    assert(Orders.owns_preview(board,quote))
    var pending_ref:Dictionary=board.pending_order
    var before:Dictionary=board.state.duplicate(true)
    var pan:Vector2=board.view_pan
    var iso_pan:Vector2=board.iso_pan
    var inspected:Vector2i=board.inspected_cell
    scene._open_command_menu()
    assert(menu.visible and menu.production_site_picker.disabled)
    var row:Control=menu.army_row_nodes["B"]
    var locate:Button=null
    for button in row.find_children("*","Button",true,false):
        if button.text=="Mapa":
            locate=button
    assert(locate!=null and locate.disabled)
    assert(board.selected_factory_pos==Vector2i(-1,-1))
    menu.inspect_unit_requested.emit("B")
    menu._change_production_site(0)
    assert(menu.visible and board.selected_id=="A" and board.selected_factory_pos==Vector2i(-1,-1))
    assert(Orders.owns_preview(board,quote) and is_same(board.pending_order,pending_ref))
    assert(board.state==before and board.view_pan==pan and board.iso_pan==iso_pan and board.inspected_cell==inspected)
    menu.close_requested.emit()
    Orders.cancel_preview(board,quote)
    assert(board.pending_order.is_empty())
    board.state=original.duplicate(true)
    for unit in board.state["units"]:
        if unit.get("id")=="B":
            unit["hp"]=0
    var altered:Dictionary=board.state.duplicate(true)
    scene._open_command_menu()
    var factory:Vector2i=board.selected_factory_pos
    menu.inspect_unit_requested.emit("B")
    menu.inspect_unit_requested.emit("X")
    menu.inspect_unit_requested.emit("__unknown__")
    # A terminal review may show dossiers, but it must not restore an
    # actionable map selection from an old button callback.
    board.state["winner"]=0
    var terminal:Dictionary=board.state.duplicate(true)
    menu.inspect_unit_requested.emit("A")
    assert(menu.visible and board.state==terminal and board.selected_id=="A")
    board.state["winner"]=-1
    assert(menu.visible and board.selected_id=="A" and board.selected_factory_pos==factory)
    assert(board.state==altered and board.view_pan==pan and board.iso_pan==iso_pan and board.inspected_cell==inspected)
    menu.inspect_unit_requested.emit("A")
    assert(not menu.visible and board.selected_id=="A" and board.state==altered)
    board.state=original
    board.cancel_selection()
    # Unknown stale data must be cancellable even without an actor or site
    # in all legacy/expanded controls as well as the shared HUD.
    var clean:Dictionary=board.state.duplicate(true)
    board.pending_order={"kind":"unknown","cell":"malformed"}
    scene._process(0.0)
    assert(not scene.cancel_button.disabled and not scene.compact_cancel.disabled and not scene.expanded_cancel.disabled)
    assert(scene.end_button.disabled and scene.compact_end_turn.disabled and scene.expanded_end_turn.disabled)
    assert(scene.immersive_battle_hud.order_panel.visible and not scene.immersive_battle_hud.order_cancel.disabled)
    scene.cancel_button.pressed.emit()
    assert(board.pending_order.is_empty() and board.state==clean)
    scene._process(0.0)
    assert(scene.cancel_button.disabled and scene.compact_cancel.disabled and scene.expanded_cancel.disabled)
    assert(not scene.end_button.disabled and not scene.compact_end_turn.disabled and not scene.expanded_end_turn.disabled)
    board.selected_factory_pos=original_factory
    print("PASS command map navigation: exact pending ticket, disabled map button, three invalid targets, terminal denial and valid recovery")
    print("PASS legacy stale order cancellation: three cancel controls recover without an actor or site")

# In addition to the native OK path in the previous test, exercise native
# Cancel and programmatic dismissal without a transaction.
func _check_dialog_visibility(scene:Control,menu:Control)->void:
    var board:Control=scene.board
    var original:Dictionary=board.state
    var original_factory:Vector2i=board.selected_factory_pos
    var site:=Vector2i(0,3)
    board.cancel_selection()
    board.selected_factory_pos=site
    scene._open_command_menu()
    assert(board.can_purchase_selected("line"))
    var baseline:Dictionary=board.state.duplicate(true)
    var state_ref:Dictionary=board.state
    var signals:Array=[]
    var listener:Callable=func(role:String): signals.append(role)
    menu.purchase_requested.connect(listener)
    menu._request_production("line")
    assert(menu.production_confirm_dialog.visible and not menu._production_quote.is_empty())
    menu.production_confirm_dialog.hide()
    assert(menu._production_quote.is_empty() and menu.pending_production_role.is_empty())
    menu.production_confirm_dialog.confirmed.emit()
    assert(signals.is_empty() and is_same(board.state,state_ref) and board.state==baseline)
    for mode in ["tab_roundtrip","refresh"]:
        menu._request_production("line")
        assert(menu.production_confirm_dialog.visible)
        if mode=="tab_roundtrip":
            menu.tabs.current_tab=0
            menu.tabs.current_tab=2
        else:
            menu.refresh()
        assert(menu._production_quote.is_empty() and not menu.production_confirm_dialog.visible)
        menu.production_confirm_dialog.confirmed.emit()
        assert(signals.is_empty() and board.state==baseline and is_same(board.state,state_ref))
    menu._request_production("line")
    assert(menu.production_confirm_dialog.visible)
    menu.production_confirm_dialog.get_cancel_button().pressed.emit()
    assert(not menu.production_confirm_dialog.visible and menu._production_quote.is_empty())
    menu.production_confirm_dialog.confirmed.emit()
    assert(signals.is_empty() and is_same(board.state,state_ref) and board.state==baseline)
    # AcceptDialog cancellation schedules a deferred hide. Let it run,
    # then verify the quote cannot be replayed after the frame boundary.
    await process_frame
    assert(not menu.production_confirm_dialog.visible and menu._production_quote.is_empty())
    menu.production_confirm_dialog.confirmed.emit()
    assert(signals.is_empty() and board.state==baseline and is_same(board.state,state_ref))
    # Native Back must cancel this live single-use quote without closing
    # the command center or consuming a purchase authorization.
    menu._request_production("line")
    assert(menu.production_confirm_dialog.visible and not menu._production_quote.is_empty())
    scene._route_system_back()
    assert(menu.visible and not menu.production_confirm_dialog.visible and menu._production_quote.is_empty())
    menu.production_confirm_dialog.confirmed.emit()
    await process_frame
    assert(signals.is_empty() and board.state==baseline and is_same(board.state,state_ref))
    print("PASS system Back cancels actual production quote only; stale confirmation denied")
    menu.purchase_requested.disconnect(listener)
    menu.close_requested.emit()
    board.state=original
    board.cancel_selection()
    board.selected_factory_pos=original_factory
    print("PASS production dialog dismissals: hidden window, tab roundtrip, refresh and native Cancel retire quote")

# Use real buttons and the native picker signal while detached nodes are
# still alive. Both factories are legally eligible for the same model.
func _check_catalog_callback_identity(scene:Control,menu:Control)->void:
    var board:Control=scene.board
    var original:Dictionary=board.state
    var original_site:Vector2i=board.selected_factory_pos
    var fixture:Dictionary=original.duplicate(true)
    var first:=Vector2i(0,3)
    var second:=Vector2i(9,3)
    for site in fixture["economy"]["sites"]:
        if site.get("kind")=="factory":
            site["owner"]=0
    board.state=fixture
    board.cancel_selection()
    board.selected_factory_pos=first
    scene._open_command_menu()
    assert(menu.tabs.current_tab==2 and board.can_purchase_selected("line"))
    assert(Economy.can_purchase(board.state,second,"line"))
    var old_buy:Button=menu.production_purchase_buttons["line"]
    var old_picker:OptionButton=menu.production_site_picker
    var first_index:int=menu.production_site_positions.find(first)
    var second_index:int=menu.production_site_positions.find(second)
    assert(first_index>=0 and second_index>=0)
    # A site changes before Main's next frame; the old row must not quote it.
    board.selected_factory_pos=second
    old_buy.pressed.emit()
    old_picker.item_selected.emit(first_index)
    assert(board.selected_factory_pos==second and menu._production_quote.is_empty())
    scene._process(0.0)
    assert(is_instance_valid(old_buy) and is_instance_valid(old_picker))
    assert(not old_buy.is_inside_tree() and not old_picker.is_inside_tree())
    assert(menu.production_purchase_buttons["line"]!=old_buy)
    old_buy.pressed.emit()
    old_picker.item_selected.emit(first_index)
    assert(board.selected_factory_pos==second and menu._production_quote.is_empty())
    var fresh:Button=menu.production_purchase_buttons["line"]
    # Same content but another state identity, before synchronization.
    var old_state:Dictionary=board.state
    board.state=old_state.duplicate(true)
    assert(board.state==old_state and not is_same(board.state,old_state))
    fresh.pressed.emit()
    assert(menu._production_quote.is_empty())
    scene._process(0.0)
    fresh=menu.production_purchase_buttons["line"]
    menu._filter_production(2)
    assert(not menu.production_list_rows["line"].visible and not fresh.disabled)
    fresh.pressed.emit()
    assert(menu._production_quote.is_empty())
    menu._filter_production(0)
    menu.tabs.current_tab=0
    fresh.pressed.emit()
    assert(menu._production_quote.is_empty())
    menu.tabs.current_tab=2
    fresh.pressed.emit()
    assert(menu.production_confirm_dialog.visible and menu._production_quote["site"]==second)
    menu.production_confirm_dialog.get_cancel_button().pressed.emit()
    assert(menu._production_quote.is_empty())
    # The current picker still works and rebuilds only the current catalog.
    menu.production_site_picker.item_selected.emit(menu.production_site_positions.find(first))
    assert(board.selected_factory_pos==first and board.can_purchase_selected("line"))
    assert(board.state==fixture)
    menu.hide()
    board.state=original
    board.cancel_selection()
    board.selected_factory_pos=original_site
    print("PASS command catalog callbacks: seven stale or hidden dispatches denied, current purchase and picker recover")

func _check_dossier_callback_identity(scene:Control,menu:Control)->void:
    var board:Control=scene.board
    var original:Dictionary=board.state
    var site:Vector2i=board.selected_factory_pos
    board.cancel_selection()
    board.selected_id="A"
    scene._open_command_menu()
    assert(menu.tabs.current_tab==1 and menu.army_row_nodes.has("A") and menu.army_row_nodes.has("B"))
    menu._select_army_unit("A")
    var old_locate:Button=null
    for node in menu.army_details_body.find_children("*","Button",true,false):
        if node.text=="LOCALIZAR EN EL MAPA":
            old_locate=node
    assert(old_locate!=null and not old_locate.disabled)
    menu._select_army_unit("B")
    assert(is_instance_valid(old_locate) and not old_locate.is_inside_tree())
    var snapshot:Dictionary=board.state.duplicate(true)
    old_locate.pressed.emit()
    assert(menu.visible and board.selected_id=="A" and menu.army_selected_id=="B" and board.state==snapshot)
    var old_picker:OptionButton=menu.army_filter_picker
    menu.refresh()
    assert(is_instance_valid(old_picker) and not old_picker.is_inside_tree())
    old_picker.item_selected.emit(2)
    assert(menu.army_filter_index==0)
    menu.army_filter_picker.item_selected.emit(1)
    assert(menu.army_filter_index==1)
    menu.army_filter_picker.item_selected.emit(0)
    menu._select_army_unit("B")
    var fresh:Button=null
    for node in menu.army_details_body.find_children("*","Button",true,false):
        if node.text=="LOCALIZAR EN EL MAPA":
            fresh=node
    assert(fresh!=null and not fresh.disabled)
    menu.tabs.current_tab=0
    fresh.pressed.emit()
    assert(menu.visible and board.selected_id=="A" and board.state==snapshot)
    menu.tabs.current_tab=1
    fresh.pressed.emit()
    assert(not menu.visible and board.selected_id=="B" and board.state==snapshot)
    board.state=original
    board.cancel_selection()
    board.selected_factory_pos=site
    print("PASS command dossier callbacks: retired detail and filter, hidden tab denial and current map recovery")
