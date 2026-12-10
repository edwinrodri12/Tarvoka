extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Readout = preload("res://scripts/ui/BattleTurnReadout.gd")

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
    assert(board.message.contains("formacion experimental"))
    view._confirm_new_game()
    assert(board.state == previous)

    roster_picker.select(1)
    view.balance_picker.select(1)
    view._new_game()
    assert(board.state == previous)
    assert(dialog.dialog_text.contains("ciudades/talleres"))
    view._confirm_new_game()
    assert(board.state.has("economy"))
    assert(board.specialized_roster)
    assert(Economy.valid(board.state["economy"],board.state["terrain"]))
    assert(board.state["units"].size() == 10)
    view._process(0.0)
    assert(buy.visible and status.visible and factory.visible)
    assert(status.text.contains("300 creditos"))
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
    assert(factory.text.contains("Taller"))
    assert(board.state["economy"]["credits"][0] == 300)
    assert(board.state["units"].size() == 10)

    # The first unit picker entry is the guard; it costs 200.
    assert(unit_picker.get_item_text(0).contains("200 creditos"))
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
    assert(status.text.contains("100 creditos"))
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
    assert(status.text.contains("100 creditos"))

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
    board.finish_turn()
    assert(board.state["economy"]["sites"][2]["owner"] == 0)
    board.finish_turn()
    assert(board.state["economy"]["credits"][0] == 500)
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

    _check_confirmed_legacy_ledger(view)

    for path in [Store.DEFAULT_PATH,board.autosave_path]:
        for suffix in ["",".bak",".tmp"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
    view.queue_free()
    print("PASS urban economy UI: opt-in, factory selection, purchase, price, restore, income and classic isolation")
    quit(0)

# Native legacy controls retire the catalogue when a ledger is malformed,
# independently of whether the last visible purchase was enabled.
func _check_confirmed_legacy_ledger(view: Control) -> void:
    var board: Control = view.board
    var old: Dictionary = board.state.duplicate(true)
    var old_ai: bool = board.ai_enabled
    board.ai_enabled = false
    board.autosave_enabled = false
    var cases: int = 0
    var selections: int = 0
    for side in [0,1]:
        var base: Dictionary = Session.start([
            Roles.make_unit("A",0,Vector2i(1,1),"line"),
            Roles.make_unit("X",1,Vector2i(8,5),"line")
        ],Scenarios.terrain(0),side,false,false,true)
        base["economy"]["credits"] = [400,500]
        var own_factory := Vector2i(-1,-1)
        var rival_factory := Vector2i(-1,-1)
        var own_city := Vector2i(-1,-1)
        for site in base["economy"]["sites"]:
            if site["owner"] == side and site["kind"] == "factory":
                own_factory = site["pos"]
            elif site["owner"] == 1-side and site["kind"] == "factory":
                rival_factory = site["pos"]
            elif site["owner"] == side and site["kind"] == "city":
                own_city = site["pos"]
        assert(own_factory.x>=0 and rival_factory.x>=0 and own_city.x>=0)
        var canonical: Dictionary = Readout.legacy_economy(base,side,own_factory)
        assert(canonical["valid"] and canonical["kind"] == "factory" and canonical["income"] == Economy.income_for(base["economy"],side))
        assert(canonical["credits"] == Readout.strategic_header(base,false)["credits"])
        for mode in range(10):
            board.state = base.duplicate(true)
            board.cancel_selection()
            board.selected_factory_pos = own_factory
            view._refresh_legacy_economy()
            view._refresh_legacy_purchase(view._battle_summary_key())
            assert(view.economy_status.visible and view.production_picker.item_count == 5 and not view.produce_button.disabled)
            var state: Dictionary = base.duplicate(true)
            match mode:
                0: state["economy"]["credits"][side] = str(base["economy"]["credits"][side])
                1: state["economy"]["credits"][side] = Economy.MAX_CREDITS+1
                2: state["economy"]["credits"][1-side] = false
                3: state["economy"]["modern"] = "false"
                4: state["economy"]["sites"][0]["owner"] = str(state["economy"]["sites"][0]["owner"])
                5: state["economy"]["sites"].append(state["economy"]["sites"][0].duplicate(true))
                6: state["economy"]["sites"] = null
                7: state["economy"]["turn"] = "0"
                8: state["economy"] = []
                9: state["economy"].erase("next_unit")
            board.state = state
            var frozen: Dictionary = state.duplicate(true)
            # Force the previously enabled signal BEFORE its redraw.
            view.produce_button.pressed.emit()
            assert(board.state == frozen)
            view._refresh_legacy_economy()
            view._refresh_legacy_purchase(view._battle_summary_key())
            var denied: Dictionary = Readout.legacy_economy(state,side,own_factory)
            assert(not denied["valid"])
            assert(not view.production_picker.visible and not view.produce_button.visible and view.produce_button.disabled)
            assert(view.production_picker.item_count == 0 and view.factory_status.text.is_empty())
            if mode == 8:
                assert(not view.economy_status.visible and view.economy_status.text.is_empty())
            else:
                assert(view.economy_status.visible and view.economy_status.text.contains("economía sin confirmar"))
                assert(not view.economy_status.text.contains("/turno"))
                assert(view.economy_status.text.contains("— creditos" if mode in [0,1] else "%d creditos" % canonical["credits"]))
            view.produce_button.pressed.emit()
            assert(board.state == frozen)
            board.state = base.duplicate(true)
            view._refresh_legacy_economy()
            view._refresh_legacy_purchase(view._battle_summary_key())
            assert(view.production_picker.item_count == 5 and view.produce_button.visible and not view.produce_button.disabled)
            assert(view.economy_status.text.contains("%d creditos" % canonical["credits"]))
            assert(view.economy_status.text.contains("+%d/turno" % canonical["income"]))
            cases += 1
        for pos in [rival_factory,own_city,Vector2i(99,99)]:
            board.selected_factory_pos = pos
            view._refresh_legacy_economy()
            view._refresh_legacy_purchase(view._battle_summary_key())
            assert(view.production_picker.item_count == 0 and not view.produce_button.visible and view.produce_button.disabled)
            assert(view.factory_status.text.begins_with("Toca una base propia"))
            assert(board.state == base)
            selections += 1
        board.selected_factory_pos = own_factory
        view._refresh_legacy_economy()
        view._refresh_legacy_purchase(view._battle_summary_key())
        assert(view.production_picker.item_count == 5 and not view.produce_button.disabled)
    board.cancel_selection()
    board.state = old
    board.ai_enabled = old_ai
    view._process(0.0)
    assert(cases == 20 and selections == 6)
    print("PASS legacy economy ledger: 20 malformed ledgers, six stale factory selections, native catalogue retirement and exact recoveries, no purchases")
