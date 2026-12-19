extends SceneTree

const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Saves = preload("res://scripts/core/SaveStore.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Markers = preload("res://scripts/ui/SiteOverlayData.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Profile.begin([Slots.AUTO_PATH,Slots.MANUAL_PATH,"user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    var app = load("res://scenes/Main.tscn").instantiate()
    root.add_child(app)
    await process_frame
    app.board.ai_enabled = false
    app.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    var setup = app.skirmish_setup
    setup.roster_picker.select(Conquest.ROSTER_ID)
    setup.scenario_picker.select(0)
    setup.size_picker.select(1)
    setup._changed(true)
    assert(setup.start_button.disabled and setup.summary.text.contains("mapa fijo"))
    setup.size_picker.select(0)
    setup.scenario_picker.select(Scenarios.RANDOM_SCENARIO_ID)
    setup._changed(true)
    assert(setup.start_button.disabled)
    setup.scenario_picker.select(0)
    setup.objective_picker.select(0)
    setup.first_picker.select(0)
    setup.fog_picker.select(0)
    setup._changed(true)
    assert(not setup.start_button.disabled and setup.summary.text.contains("+125"))
    assert(setup.options()["economy"] == 1 and setup.options()["balance"] == 1)
    setup.start_button.pressed.emit()
    app.new_game_dialog.hide()
    app.new_game_dialog.confirmed.emit()
    var state: Dictionary = app.board.state
    assert(Saves.load(Slots.AUTO_PATH) == state and app._load_game(Slots.AUTO_PATH))
    assert(state["units"].size() == 4 and state["opening"]["limit"] == 2)
    for unit in state["units"]:
        assert(unit["role"] == "line")
    assert(state["economy"]["credits"] == [400,400])
    assert(Economy.city_income(state["economy"]) == 125 and Economy.income_for(state["economy"],0) == 125)
    var owned_cities := 0
    var neutral_cities := 0
    var neutral_producers := 0
    for site in state["economy"]["sites"]:
        if site["kind"] == "city":
            owned_cities += int(site["owner"] >= 0)
            neutral_cities += int(site["owner"] == -1)
        elif site["owner"] == -1:
            neutral_producers += 1
    assert([owned_cities,neutral_cities,neutral_producers] == [2,6,4])
    var city_marker: Dictionary = Markers.inspection_at(state,Vector2i(2,3),0)
    assert(city_marker["marker"]["income"] == 125)
    var depot := Vector2i(3,2)
    assert(not Economy.can_purchase(state,depot,"artillery"))
    var moved: Dictionary = Session.move(state,"P0_2",depot)
    assert(moved["valid"])
    moved = Session.move(moved["state"],"P0_4",Vector2i(2,3))
    assert(moved["valid"])
    var ended: Dictionary = Session.end_turn(moved["state"])
    assert(ended["valid"])
    state = ended["state"]
    assert(Economy.site_at(state["economy"],depot)["owner"] == 0 and state["economy"]["credits"] == [400,525])
    state = Session.end_turn(state)["state"]
    assert(state["economy"]["credits"] == [650,525])
    moved = Session.move(state,"P0_2",Vector2i(3,1))
    assert(moved["valid"] and Economy.can_purchase(moved["state"],depot,"artillery"))
    var produced: Dictionary = Session.purchase(moved["state"],depot,"artillery")
    assert(produced["valid"] and produced["state"]["economy"]["credits"][0] == 250)
    assert(Codec.decode(Codec.encode(produced["state"])) == produced["state"])
    var corrupt: Dictionary = state.duplicate(true)
    corrupt["economy"][Economy.CONQUEST_FIELD] = "true"
    assert(Codec.encode(corrupt).is_empty())
    for id in range(4):
        for starter in [0,1]:
            app.board.new_game(id,true,true,false,true,true,true,starter,0,Vector2i(10,8),{},"clear",false,"temperate",true)
            assert(app.board.state["units"].size() == 4 and app.board.state["faction"] == starter)
            assert(Codec.decode(Codec.encode(app.board.state)) == app.board.state)
    app.board.new_game(0,true,false,false,true,true,true)
    assert(app.board.state["units"].size() == 12 and not app.board.state["economy"].has(Economy.CONQUEST_FIELD))
    assert(Economy.city_income(app.board.state["economy"]) == 250)
    app.queue_free()
    await process_frame
    print("PASS conquest skirmish: real selector, autosave, four maps, captures, income, production and legacy")
    quit(0 if Profile.finish() else 1)
