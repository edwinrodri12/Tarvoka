extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Store = preload("res://scripts/core/SaveStore.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var view: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(view)
    var board = view.board
    var economy_picker: OptionButton = view.economy_picker
    var roster_picker: OptionButton = view.roster_picker
    var status: Label = view.economy_status
    var factory: Label = view.factory_status
    var unit_picker: OptionButton = view.production_picker
    var buy: Button = view.produce_button
    var dialog: ConfirmationDialog = view.new_game_dialog
    assert(economy_picker != null and economy_picker.item_count == 2)
    assert(unit_picker != null and unit_picker.item_count == 5)
    assert(buy != null and status != null and factory != null)
    view._process(0.0)
    assert(not board.state.has("economy"))
    assert(not buy.visible and not status.visible)
    assert(economy_picker.get_selected_id() == 0)

    # Economic mode requires the experimental unit set. A mistaken menu
    # combination cannot erase an existing autosave.
    var previous: Dictionary = board.state.duplicate(true)
    economy_picker.select(1)
    roster_picker.select(0)
    view._new_game()
    assert(board.state == previous)
    assert(board.message.contains("formación experimental"))
    view._confirm_new_game()
    assert(board.state == previous)

    roster_picker.select(1)
    view.balance_picker.select(1)
    view._new_game()
    assert(board.state == previous)
    assert(dialog.dialog_text.contains("ciudades e instalaciones"))
    view._confirm_new_game()
    assert(board.state.has("economy"))
    assert(board.specialized_roster)
    assert(Economy.valid(board.state["economy"],board.state["terrain"]))
    assert(board.state["units"].size() == 10)
    view._process(0.0)
    assert(buy.visible and status.visible and factory.visible)
    assert(status.text.contains("300 créditos"))
    assert(status.text.contains("1 ciudades (+100/turno)"))
    assert(buy.disabled)
    assert(Codec.decode(Codec.encode(board.state)) == board.state)

    # Tapping a free friendly workshop selects it, never produces a unit
    # until the dedicated button is pressed and eligibility is checked.
    board.size = Vector2(800,640)
    var at_factory: Vector2 = board._board_origin() + (Vector2(0,3) + Vector2(0.5,0.5)) * board._cell_size()
    board._tap(at_factory)
    assert(board.selected_factory_pos == Vector2i(0,3))
    assert(board.selected_id == "")
    view._process(0.0)
    assert(not buy.disabled)
    assert(factory.text.contains("Cuartel"))
    assert(board.state["economy"]["credits"][0] == 300)
    assert(board.state["units"].size() == 10)

    # The first unit picker entry is the guard; it costs 200.
    assert(unit_picker.get_item_text(0).contains("200 créditos"))
    unit_picker.select(0)
    var baseline: Dictionary = board.state.duplicate(true)
    view._process(0.0)
    assert(not buy.disabled)
    # A different role changes affordability without changing the battle key.
    var economic_refresh: int = view.legacy_economy_refresh_count
    var purchase_refresh: int = view.legacy_purchase_refresh_count
    var initial_summary: int = view.unit_summary_refresh_count
    var expensive_index: int = -1
    for index in range(unit_picker.item_count):
        if str(unit_picker.get_item_metadata(index)) == "bulwark":
            expensive_index = index
            break
    assert(expensive_index >= 0)
    for frame in range(180):
        view._process(0.0)
    assert(view.legacy_economy_refresh_count == economic_refresh)
    assert(view.legacy_purchase_refresh_count == purchase_refresh)
    unit_picker.select(expensive_index)
    view._process(0.0)
    assert(buy.disabled and not board.can_purchase_selected("bulwark"))
    assert(view.legacy_economy_refresh_count == economic_refresh)
    assert(view.unit_summary_refresh_count == initial_summary)
    assert(view.legacy_purchase_refresh_count == purchase_refresh+1)
    # Force a signal from the unaffordable control; engine authority remains
    # fresh even if presentation has not caught up to an external change.
    buy.pressed.emit()
    assert(board.state == baseline)
    unit_picker.select(0)
    view._process(0.0)
    assert(not buy.disabled and view.legacy_purchase_refresh_count == purchase_refresh+2)
    assert(view.legacy_economy_refresh_count == economic_refresh)
    board.message = "Solo cambia la presentación"
    board.view_pan += Vector2(2,0)
    view._process(0.0)
    assert(view.legacy_purchase_refresh_count == purchase_refresh+2)
    assert(view.legacy_economy_refresh_count == economic_refresh)
    assert(board.state == baseline)
    print("PASS legacy economy HUD cache: 180 idle frames, 2 role-only invalidations, unaffordable signal blocked, immutable state")
    # The economy is genuinely eligible before each lock. A disabled
    # button is not authority: force both the real signal and direct API.
    var locked_ref:Dictionary=board.state
    var blocked:=0
    for lock in ["campaign","ai"]:
        var old_key:int=view._battle_summary_key()
        var old_refreshes:int=view.unit_summary_refresh_count
        board.campaign_locked=lock=="campaign"
        board._ai_running=lock=="ai"
        assert(view._battle_summary_key()!=old_key)
        view._process(0.0)
        assert(view.unit_summary_refresh_count==old_refreshes+1)
        view._process(0.0)
        assert(view.unit_summary_refresh_count==old_refreshes+1)
        assert(buy.disabled and not board.can_purchase_selected("line"))
        assert(view.end_button.disabled and view.compact_end_turn.disabled and view.expanded_end_turn.disabled)
        assert(view.immersive_battle_hud.end_turn_button.disabled)
        assert(view.immersive_battle_hud.end_turn_button.tooltip_text.contains("campaña" if lock=="campaign" else "rival"))
        buy.pressed.emit()
        assert(not board.buy_selected("line"))
        assert(board.state==baseline and is_same(board.state,locked_ref))
        assert(board.selected_factory_pos==Vector2i(0,3))
        blocked+=1
    board.campaign_locked=false
    board._ai_running=false
    view._process(0.0)
    assert(blocked==2 and not buy.disabled and board.can_purchase_selected("line"))
    assert(not view.end_button.disabled and not view.immersive_battle_hud.end_turn_button.disabled)
    var active_key:int=view._battle_summary_key()
    var previous_confirmation:bool=board.require_order_confirmation
    board.require_order_confirmation=not previous_confirmation
    assert(view._battle_summary_key()!=active_key)
    board.require_order_confirmation=previous_confirmation
    assert(view._battle_summary_key()==active_key and board.state==baseline)
    print("PASS economy UI summary key: both locks invalidate once, stable frames cached and confirmation flag included")
    print("PASS economy UI command locks: two forced purchase denials, four turn controls and recovery")
    buy.pressed.emit()
    assert(board.state["economy"]["credits"][0] == 100)
    assert(board.state["units"].size() == 11)
    var recruit: Dictionary = board.state["units"].back()
    assert(recruit["role"] == "line" and recruit["acted"] and recruit["moved"])
    assert(recruit["pos"] == Vector2i(0,3))
    assert(board.selected_factory_pos == Vector2i(-1,-1))
    assert(baseline["units"].size() == 10)
    assert(not board.buy_selected("line")) # no active factory selection
    view._process(0.0)
    assert(buy.disabled)
    assert(status.text.contains("100 créditos"))
    assert(Codec.decode(Codec.encode(board.state)) == board.state)

    # The UI must restore the mode and treasury without charging twice,
    # including the workshop's once-per-turn production guard.
    assert(board.save_game())
    board.new_game(0,false,false,false,false,false)
    economy_picker.select(0)
    roster_picker.select(0)
    view._load_game()
    assert(economy_picker.get_selected_id() == 1)
    assert(roster_picker.get_selected_id() == 1)
    assert(board.state.has("economy"))
    assert(board.state["economy"]["credits"][0] == 100)
    assert(board.state["units"].size() == 11)
    view._process(0.0)
    assert(status.visible)
    assert(status.text.contains("100 créditos"))

    # After the next two faction changes the existing city pays +100
    # exactly once. Purchased troops become available only on our turn.
    board.ai_enabled = false
    board.finish_turn()
    assert(board.state["faction"] == 1)
    board.finish_turn()
    assert(board.state["faction"] == 0)
    assert(board.state["economy"]["credits"][0] == 200)
    assert(board.state["units"].back()["acted"] == false)
    assert(board.state["units"].back()["moved"] == false)

    # City capture appears in HUD income after the owning faction returns.
    var infantry: Array = [
        Roles.make_unit("A",0,Vector2i(3,4),"scout"),
        Roles.make_unit("X",1,Vector2i(8,3),"line")
    ]
    board.state = Session.start(infantry, Scenarios.terrain(0),0,false,false,true)
    # Capture by points (Edwin, 21-dic): owned after the scout's 2nd phase.
    board.finish_turn()
    assert(board.state["economy"]["sites"][2]["owner"] == -1)
    board.finish_turn()
    board.finish_turn()
    assert(board.state["economy"]["sites"][2]["owner"] == 0)
    board.finish_turn()
    assert(board.state["economy"]["credits"][0] == 600)
    view._process(0.0)
    assert(status.text.contains("+200/turno"))
    assert(status.text.contains("2 ciudades"))

    # Explicitly switch back to classic; no city/treasury artefacts remain.
    roster_picker.select(0)
    economy_picker.select(0)
    view._confirm_new_game()
    assert(not board.state.has("economy"))
    assert(not board.specialized_roster)
    view._process(0.0)
    assert(not status.visible and not buy.visible)
    assert(Codec.decode(Codec.encode(board.state)) == board.state)

    for path in [Store.DEFAULT_PATH,board.autosave_path]:
        for suffix in ["",".bak",".tmp"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
    view.queue_free()
    print("PASS urban economy UI: opt-in, factory selection, purchase, price, restore, income and classic isolation")
    quit(0)
