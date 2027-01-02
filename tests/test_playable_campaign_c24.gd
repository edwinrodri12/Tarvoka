extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Dam = preload("res://scripts/core/CampaignDamMission.gd")
const Rear = preload("res://scripts/core/CampaignRearGuardMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter24.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c23() -> void:
    var state: Dictionary = Dam.start()
    for order in ["move:R:2:6","contact","reserve","move:A:7:4","end","attack:G:N","move:A:7:3","embark:T1",
            "embark:T2","end","attack:G:N","move:A:2:4","end","move:A:2:5","unload:1:5","end","unload:3:5"]:
        var action: Dictionary = Dam.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(23,state))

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
    assert(not Access.can_start_scenario(24))
    _earn_c23()
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := await _open(viewport)
    assert(not screen.begin.disabled)
    screen.begin.pressed.emit()
    for order in ["move:R:4:5","end","move:R:2:5","end"]:
        screen._apply(order)
    _tap(screen,Vector2i(2,5))
    screen.special_button.pressed.emit()
    _tap(screen,Rear.EXIT)
    assert(screen.confirm.visible and screen.confirm.text == "REPLEGAR COLUMNA")
    screen.confirm.pressed.emit()
    assert(screen.mission["status"] == "lost" and screen.status_label.text.contains("La campaña continúa"))
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C24_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_retreat.png")) == OK)
    var storage := Store.new(24)
    var outcome: Dictionary = storage.load(storage.archive_path())
    assert(Rear.completed(outcome) and outcome["status"] == "lost")
    assert(Access.progress_snapshot()["earned_profiles"] == ["G14"])
    assert(Ledger.snapshot()["chapters"][24]["decision"]["tactical_result"] == "lost")
    screen.queue_free()
    await process_frame
    screen = await _open(viewport)
    screen.begin.pressed.emit()
    assert(screen._campaign_resolved() and screen.mission == outcome)
    screen._restart()
    assert(storage.load()["status"] == "active" and storage.load(storage.archive_path()) == outcome)
    viewport.queue_free()
    await process_frame
    print("PASS C24 playable: C23 gate, tactical defeat archive, campaign continuation, review and G14")
    quit()
