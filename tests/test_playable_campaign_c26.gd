extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Air = preload("res://scripts/core/CampaignAirCorridorMission.gd")
const Aid = preload("res://scripts/core/CampaignHumanitarianMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter26.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c25() -> void:
    var state := Air.begin(false)
    for order in ["move:H:4:4","attack:H:Q","end","move:H:2:4","supply:H","move:A:5:2","attack:A:N1","end",
            "move:H:4:4","attack:H:Q","move:A:2:2","supply:A","end","move:A:3:4","end","move:A:3:5","attack:A:N2","end"]:
        var action := Air.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(25,state))

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    assert(not Access.can_start_scenario(26))
    _earn_c25()
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := Scene.instantiate()
    viewport.add_child(screen)
    await process_frame
    await process_frame
    assert(not screen.begin.disabled)
    screen.begin.pressed.emit()
    _tap(screen,Vector2i(2,3))
    screen.special_button.pressed.emit()
    _tap(screen,Aid.WEST)
    assert(screen.confirm.visible and screen.confirm.text == "HABLAR CON ENLACE")
    screen.confirm.pressed.emit()
    _tap(screen,Vector2i(2,5))
    screen.special_button.pressed.emit()
    _tap(screen,Vector2i(3,4))
    assert(screen.confirm.visible and screen.confirm.text == "ESCOLTAR FAMILIAS")
    screen.confirm.pressed.emit()
    for order in ["end","move:R:5:3","contact:east"]:
        screen._apply(order)
    assert(screen.choices.visible)
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C26_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_corridor.png")) == OK)
    screen.choices.get_child(0).pressed.emit()
    for order in ["move:G:3:5","escort:G:4:4","end","move:G:4:3","escort:G:5:4","end","escort:R:6:4","end",
            "move:G:6:3","escort:G:7:4","end","move:G:7:3","escort:G:8:4","end","move:G:8:3","escort:G:9:4"]:
        screen._apply(order)
    var storage := Store.new(26)
    var outcome: Dictionary = storage.load(storage.archive_path())
    assert(Aid.completed(outcome) and outcome == screen.mission)
    assert(Ledger.snapshot()["chapters"][26]["decision"]["corridor"] == "truce")
    assert(Access.progress_snapshot()["earned_profiles"] == ["A03"])
    viewport.queue_free()
    await process_frame
    print("PASS C26 playable: C25 gate, liaison and escort controls, ceasefire archive and A03")
    quit()
