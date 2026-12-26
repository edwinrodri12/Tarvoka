extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Night = preload("res://scripts/core/CampaignNightShiftMission.gd")
const Refine = preload("res://scripts/core/CampaignRefineryMission.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter14.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c13() -> void:
    var state: Dictionary = Refine.start()
    for order in ["fabricate","move:R:3:2","move:G:5:4","aa:R","end","move:N1:6:4","attack:N1:N",
            "end","move:N1:7:3","attack:N1:N","move:G:6:4","end","end"]:
        var result: Dictionary = Refine.act(state,order)
        assert(result["valid"],order)
        state = result["state"]
    assert(Access.remember_c13(state))

func _open(parent: Node) -> Control:
    var screen := Scene.instantiate()
    parent.add_child(screen)
    await process_frame
    await process_frame
    return screen

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := await _open(viewport)
    assert(screen.begin.disabled and Access.scenario_scene(14).is_empty())
    assert(Access.scenario_scene(50).is_empty() and not Store.new(50).save(Night.start()))
    screen.queue_free()
    await process_frame
    _earn_c13()
    assert(Access.scenario_scene(14) == Catalog.entry(14)["scene"])
    screen = await _open(viewport)
    screen.begin.pressed.emit()
    assert(screen.board.night)
    for order in ["move:B:5:3","move:G:5:4","end","attack:B:N","end"]:
        screen._apply(order)
    _tap(screen,Vector2i(5,4))
    screen.special_button.pressed.emit()
    _tap(screen,Night.DEPOT)
    assert(screen.confirm.visible and screen.confirm.text == "FABRICAR ARTILLERÍA")
    screen.confirm.pressed.emit()
    screen.special_button.pressed.emit()
    _tap(screen,Vector2i(3,4))
    assert(screen.confirm.visible and screen.confirm.text == "ESCOLTAR CUADRILLA")
    screen.confirm.pressed.emit()
    assert(screen.board.markers[Vector2i(3,4)] == "CUADRILLA")
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C14_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_night_shift.png")) == OK)
    for order in ["attack:B:N","end","attack:N1:P","escort:R:2:4","end","move:R:2:3",
            "escort:R:1:4","end","move:R:1:3","escort:R:0:4"]:
        screen._apply(order)
    var storage := Store.new(14)
    assert(screen.status_label.text.contains("ARTILLERÍA") and storage.load(storage.archive_path()) == screen.mission)
    assert(Access.progress_snapshot()["earned_profiles"] == ["G09","G10"])
    assert(Ledger.snapshot()["chapters"][14]["flags"] == ["c14_produccion_completa","c14_cuadrilla_evacuada"])
    viewport.queue_free()
    await process_frame
    print("PASS C14 playable: registered gate, nighttime controls, paid artillery, escort and G10 archive")
    quit()
