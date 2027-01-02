extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Rear = preload("res://scripts/core/CampaignRearGuardMission.gd")
const Air = preload("res://scripts/core/CampaignAirCorridorMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Scene = preload("res://scenes/CampaignChapter25.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    assert(not Access.can_start_scenario(25))
    var prior := Rear.start()
    for order in ["move:R:4:5","end","move:R:2:5","end","withdraw:R"]:
        var action := Rear.act(prior,order)
        assert(action["valid"],order)
        prior = action["state"]
    assert(prior["status"] == "lost" and Access.remember_scenario(24,prior))
    assert(Access.can_start_scenario(25))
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
    assert(screen.mission["kit"] == "standard")
    for order in ["move:H:4:4","attack:H:Q","end","move:H:2:4"]:
        screen._apply(order)
    _tap(screen,Vector2i(2,4))
    screen.special_button.pressed.emit()
    _tap(screen,Vector2i(2,3))
    assert(screen.confirm.visible and screen.confirm.text == "ABASTECER")
    screen.confirm.pressed.emit()
    assert(screen.mission["supplied"] == ["H"])
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C25_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_airborne.png")) == OK)
    for order in ["move:A:5:2","attack:A:N1","end","move:H:4:4","attack:H:Q","move:A:2:2","supply:A",
            "end","move:A:3:4","end","move:A:3:5","attack:A:N2","end"]:
        screen._apply(order)
    var storage := Store.new(25)
    var outcome: Dictionary = storage.load(storage.archive_path())
    assert(Air.completed(outcome) and outcome == screen.mission)
    assert(Access.progress_snapshot()["earned"] == ["A05"])
    viewport.queue_free()
    await process_frame
    print("PASS C25 playable: C24 loss continues, touch resupply, defended corridors and A05 archive")
    quit()
