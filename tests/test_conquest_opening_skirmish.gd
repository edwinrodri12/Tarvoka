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
    setup.select_army(Conquest.ROSTER_ID)
    setup.scenario_picker.select(0)
    setup._select_size(1)
    setup._changed(true)
    # 23-dic: larger and generated maps get their own towns (ConquestLayout).
    assert(not setup.start_button.disabled and setup.summary.text.contains("28 ciudades"))
    setup._select_size(0)
    setup.scenario_picker.select(Scenarios.RANDOM_SCENARIO_ID)
    setup._changed(true)
    assert(not setup.start_button.disabled and setup.summary.text.contains("12 ciudades"))
    setup.scenario_picker.select(0)
    setup.objective_picker.select(0)
    setup.first_picker.select(0)
    setup.fog_picker.select(0)
    setup._changed(true)
    assert(not setup.start_button.disabled and setup.summary.text.contains("+80"))
    assert(setup.options()["economy"] == 1 and setup.options()["balance"] == 1)
    setup.start_button.pressed.emit()
    assert(app.new_game_dialog.ok_button_text == "EMPEZAR" and not app.new_game_dialog.dialog_text.contains("a medias"))
    app.new_game_dialog.hide()
    app.new_game_dialog.confirmed.emit()
    var state: Dictionary = app.board.state
    assert(Saves.load(Slots.AUTO_PATH) == state and app._load_game(Slots.AUTO_PATH))
    app._warn_about_replacing()
    assert(app.new_game_dialog.ok_button_text == "ABANDONAR Y EMPEZAR" and app.new_game_dialog.dialog_text.contains("a medias"))
    assert(state["units"].size() == 4 and state["opening"]["limit"] == 2)
    for unit in state["units"]:
        assert(unit["role"] == "line")
    assert(state["economy"]["credits"] == [400,700]) # Whoever replies starts with 300 more.
    assert(Economy.city_income(state["economy"]) == 80 and Economy.income_for(state["economy"],0) == 80)
    var owned_cities := 0
    var neutral_cities := 0
    var neutral_producers := 0
    for site in state["economy"]["sites"]:
        if site["kind"] == "city":
            owned_cities += int(site["owner"] >= 0)
            neutral_cities += int(site["owner"] == -1)
        elif site["owner"] == -1:
            neutral_producers += 1
    assert([owned_cities,neutral_cities,neutral_producers] == [2,10,4])
    var city_marker: Dictionary = Markers.inspection_at(state,Vector2i(2,3),0)
    assert(city_marker["marker"]["income"] == 80)
    assert(Economy.site_at(state["economy"],Vector2i(1,3))["owner"] == 0)
    assert(Economy.site_at(state["economy"],Vector2i(0,3))["owner"] == 0)
    var depot := Vector2i(3,2)
    assert(not Economy.can_purchase(state,depot,"artillery"))
    var moved: Dictionary = Session.move(state,"P0_2",depot)
    assert(moved["valid"])
    moved = Session.move(moved["state"],"P0_4",Vector2i(2,3))
    assert(moved["valid"])
    var ended: Dictionary = Session.end_turn(moved["state"])
    assert(ended["valid"])
    state = ended["state"]
    assert(Economy.site_at(state.economy,depot).capture.left==10 and state.economy.credits==[400,700])
    assert(state["opening"]["limit"] == 2 and state["opening"]["starter"] == 1)
    assert(Codec.decode(Codec.encode(state)) == state)
    state = Session.end_turn(state)["state"]
    assert(state.economy.credits==[480,700] and not state.has("opening"))
    state = Session.end_turn(state).state
    assert(Economy.site_at(state.economy,depot).owner==0)
    state = Session.end_turn(state).state
    assert(state.economy.credits==[640,780])
    moved = Session.move(state,"P0_2",Vector2i(3,1))
    assert(moved["valid"] and Economy.can_purchase(moved["state"],depot,"artillery"))
    var produced: Dictionary = Session.purchase(moved["state"],depot,"artillery")
    assert(produced["valid"] and produced["state"]["economy"]["credits"][0] == 240)
    assert(Codec.decode(Codec.encode(produced["state"])) == produced["state"])
    var corrupt: Dictionary = state.duplicate(true)
    corrupt["economy"][Economy.CONQUEST_FIELD] = "true"
    assert(Codec.encode(corrupt).is_empty())
    corrupt = state.duplicate(true)
    corrupt["economy"][Economy.PROFILE_FIELD] = "unknown"
    assert(Codec.encode(corrupt).is_empty())
    corrupt["economy"].erase(Economy.PROFILE_FIELD)
    assert(Codec.encode(corrupt).is_empty()) # legacy 16-site limit still applies
    var legacy: Dictionary = Economy.create(state["terrain"],true)
    legacy[Economy.CONQUEST_FIELD] = true
    assert(Economy.city_income(legacy) == 125)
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
