extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var scene: PackedScene = load("res://scenes/Main.tscn")
    var main: Control = scene.instantiate()
    root.add_child(main)
    var board = main.get("board")
    var detail: Label = main.get("unit_label")
    var status: Label = main.get("status_label")

    var previous: int = main.unit_summary_refresh_count
    assert(previous >= 1)
    for i in range(120):
        main._process(0.0) # Simulate 2 seconds at 60 fps, unchanged.
    assert(main.unit_summary_refresh_count == previous)

    # Selection requires fresh tactical hints once, not every frame.
    board.selected_id = "A"
    main._process(0.0)
    assert(main.unit_summary_refresh_count == previous + 1)
    assert(detail.text.contains("Vida 10"))
    previous = main.unit_summary_refresh_count
    for i in range(60):
        main._process(0.0)
    assert(main.unit_summary_refresh_count == previous)

    # Mutating a unit through a direct state API must invalidate the cache.
    board.state["units"][0]["hp"] = 7
    main._process(0.0)
    assert(main.unit_summary_refresh_count == previous + 1)
    assert(detail.text.contains("Vida 7"))
    previous = main.unit_summary_refresh_count

    # Text feedback alone should update the status, not re-run pathfinding.
    board.message = "Orden preparada; espera confirmacion."
    main._process(0.0)
    assert(status.text.contains("Orden preparada"))
    assert(main.unit_summary_refresh_count == previous)

    # Terminal state and new scenario always cause an actual refresh.
    board.state["winner"] = 1
    main._process(0.0)
    assert(main.unit_summary_refresh_count == previous + 1)
    assert(main.get("result_banner").visible)
    previous = main.unit_summary_refresh_count
    board.new_game(2)
    main._process(0.0)
    assert(main.unit_summary_refresh_count == previous + 1)
    assert(not main.get("result_banner").visible)

    _check_legacy_supply_refresh(main)

    for suffix in ["", ".bak", ".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(board.autosave_path + suffix))
    main.queue_free()
    print("PASS HUD performance: 180 idle frames without duplicate tactical pathfinding")
    quit(0)

# Exercise the actual Main controls, not a mocked quote. A depleted tank
# on the approved friendly base is the same fixture used by logistics QA.
func _check_legacy_supply_refresh(main: Control) -> void:
    var board: Control = main.board
    board.autosave_enabled = false
    board.ai_enabled = false
    board.state = Session.start([
        Roles.make_unit("T",0,Vector2i(0,1),"tank"),
        Roles.make_unit("E",1,Vector2i(8,4),"line")
    ],Scenarios.terrain(0),0,false,false,true,true)
    board.state["units"][0]["ammo"] = 1
    board.state["units"][0]["fuel"] = 2
    board.selected_id = "T"
    board.inspected_enemy_id = ""
    board.selected_factory_pos = Vector2i(-1,-1)
    board.pending_order.clear()
    main._process(0.0)
    var quote: Dictionary = Logistics.quote(board.state,"T")
    assert(quote["valid"])
    var full_label: String = "Recargar M+%d F+%d (%d cr.)" % [quote["ammo"],quote["fuel"],quote["cost"]]
    assert(main.resupply_button.visible and not main.resupply_button.disabled)
    assert(main.resupply_button.text == full_label and main.compact_resupply.text == "Cargar M/F")
    assert(main.compact_resupply.visible and not main.compact_resupply.disabled)
    var frozen: Dictionary = board.state.duplicate(true)
    var refresh: int = main.legacy_supply_refresh_count
    for i in range(180):
        main._process(0.0)
    assert(main.legacy_supply_refresh_count == refresh and board.state == frozen)
    board.message = "Solo cambia el mensaje"
    board.view_pan += Vector2(4,0)
    main._process(0.0)
    assert(main.legacy_supply_refresh_count == refresh)
    # A stale enabled button must not bypass a newly applied campaign lock.
    board.campaign_locked = true
    main.resupply_button.pressed.emit()
    assert(board.state == frozen)
    main._process(0.0)
    assert(main.legacy_supply_refresh_count == refresh+1)
    assert(main.resupply_button.disabled and main.compact_resupply.disabled)
    board.campaign_locked = false
    main._process(0.0)
    assert(main.legacy_supply_refresh_count == refresh+2)
    assert(not main.resupply_button.disabled and main.resupply_button.text == full_label)
    # Credits, stock, selection and AI activity must invalidate the quote.
    var denied: int = 1
    for mode in ["credits","stock","selection","ai"]:
        if mode == "credits":
            board.state["economy"]["credits"][0] = 0
        elif mode == "stock":
            board.state["units"][0]["ammo"] = Logistics.ammo_capacity("tank")
            board.state["units"][0]["fuel"] = Logistics.fuel_capacity("tank")
        elif mode == "selection":
            board.selected_id = ""
        else:
            board._ai_running = true
        var before: Dictionary = board.state.duplicate(true)
        var count: int = main.legacy_supply_refresh_count
        main._process(0.0)
        assert(main.legacy_supply_refresh_count == count+1)
        assert(main.resupply_button.disabled and main.compact_resupply.disabled)
        assert(main.resupply_button.text == "Reabastecer unidad")
        assert(main.compact_resupply.text == "Cargar")
        assert(board.state == before)
        board.state = frozen.duplicate(true)
        board.selected_id = "T"
        board._ai_running = false
        main._process(0.0)
        assert(main.legacy_supply_refresh_count == count+2)
        assert(not main.resupply_button.disabled and not main.compact_resupply.disabled)
        assert(main.resupply_button.text == full_label and main.compact_resupply.text == "Cargar M/F")
        denied += 1
    assert(denied == 5 and board.state == frozen)
    print("PASS legacy supply HUD cache: 180 idle frames, 5 denied contexts and exact recoveries, stale action blocked, immutable state")
