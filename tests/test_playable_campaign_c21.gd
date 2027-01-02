extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Strait = preload("res://scripts/core/CampaignStraitMission.gd")
const Contracts = preload("res://scripts/core/CampaignContractsMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter21.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c20() -> void:
    var state: Dictionary = Strait.start()
    for order in ["move:C:10:11","move:M:11:13","move:D:8:12","end","attack:M:E","attack:C:E","move:D:11:12","end",
            "move:C:14:11","move:M:16:13","move:D:14:12","end","move:C:17:10","attack:C:F","move:M:17:11",
            "attack:M:F","move:D:17:12","end","move:D:18:12","unload:19:12","end","move:G:19:10","attack:G:N",
            "move:D:18:9","end","move:D:18:8","unload:19:8","move:G:19:9","end"]:
        var action: Dictionary = Strait.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(20,state))

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    assert(not Access.can_start_scenario(21))
    _earn_c20()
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
    _tap(screen,Vector2i(7,3))
    screen.special_button.pressed.emit()
    _tap(screen,Contracts.STATIONS["north"])
    assert(screen.confirm.visible and screen.confirm.text == "LEER CONTRATO")
    screen.confirm.pressed.emit()
    for order in ["move:G:6:3","escort:R:7:4","end"]:
        screen._apply(order)
    screen.special_button.pressed.emit()
    assert(screen.switch_button.visible)
    screen.switch_button.pressed.emit()
    _tap(screen,Contracts.STATIONS["north"])
    assert(screen.confirm.visible and screen.confirm.text == "INTERFERIR ESTACIÓN")
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C21_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_contracts.png")) == OK)
    screen.confirm.pressed.emit()
    for order in ["move:G:5:3","move:R:7:5","escort:R:6:4","end","move:E:6:5","jam:south","move:G:4:4",
            "move:R:6:3","escort:R:5:4","end","move:G:4:5","move:R:5:3","escort:R:4:4","end","escort:G:3:4",
            "end","move:G:3:5","escort:G:2:4","end","move:G:2:5","escort:G:1:4"]:
        screen._apply(order)
    assert(screen.choices.visible)
    screen.choices.get_child(0).pressed.emit()
    var storage := Store.new(21)
    assert(Contracts.completed(storage.load(storage.archive_path())))
    assert(Access.progress_snapshot()["earned"] == ["M03","G15"])
    assert(Ledger.snapshot()["chapters"][21]["decision"]["publication"] == "publish")
    viewport.queue_free()
    await process_frame
    print("PASS C21 playable: Act III gate, two electronics inputs, convoy exit, public archive and G15")
    quit()
