extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Night = preload("res://scripts/core/CampaignNightShiftMission.gd")
const Landfall = preload("res://scripts/core/CampaignLandfallMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter15.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c14() -> void:
    var state: Dictionary = Night.start()
    for order in ["move:B:5:3","move:G:5:4","end","attack:B:N","end","fabricate","escort:G:3:4",
            "attack:B:N","end","attack:N1:P","escort:R:2:4","end","move:R:2:3","escort:R:1:4",
            "end","move:R:1:3","escort:R:0:4"]:
        var action: Dictionary = Night.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(14,state))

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

func _frame(viewport: SubViewport) -> void:
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C15_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_landfall.png")) == OK)

func _run() -> void:
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := await _open(viewport)
    assert(screen.begin.disabled)
    screen.queue_free()
    await process_frame
    _earn_c14()
    screen = await _open(viewport)
    assert(not screen.begin.disabled)
    screen.begin.pressed.emit()
    _tap(screen,Vector2i(1,4))
    screen.special_button.pressed.emit()
    _tap(screen,Vector2i(2,4))
    assert(screen.confirm.text == "EMBARCAR" and screen.confirm.visible)
    screen.confirm.pressed.emit()
    for order in ["move:R:1:4","embark:R","move:P1:4:5","move:P2:6:6","move:D:3:5","end",
            "attack:P1:C","move:P2:5:6","attack:P2:C","move:D:6:5","end","move:D:7:5"]:
        screen._apply(order)
    var saved: Dictionary = screen.mission
    screen.queue_free()
    await process_frame
    screen = await _open(viewport)
    screen.begin.pressed.emit()
    assert(screen.mission == saved and screen.mission["cargo"].size() == 2)
    _tap(screen,Vector2i(7,5))
    screen.special_button.pressed.emit()
    _tap(screen,Landfall.SOUTH_BEACH)
    assert(screen.confirm.text == "DESEMBARCAR" and screen.confirm.visible)
    await _frame(viewport)
    screen.confirm.pressed.emit()
    for order in ["end","move:D:7:2","unload:8:2","attack:G:N","end","move:G:8:4","end"]:
        screen._apply(order)
    var storage := Store.new(15)
    assert(Landfall.completed(storage.load(storage.archive_path())))
    assert(Access.progress_snapshot()["earned"] == ["M07"])
    assert(Ledger.snapshot()["chapters"][15]["flags"].has("c15_escolta_intacta"))
    viewport.queue_free()
    await process_frame
    print("PASS C15 playable: C14 gate, embarked resume, tactical landing, marine escort and M07 award")
    quit()
