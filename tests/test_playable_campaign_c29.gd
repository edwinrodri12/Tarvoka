extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Orders = preload("res://scripts/core/CampaignDividedOrdersMission.gd")
const PriorTest = preload("res://tests/test_campaign_divided_orders.gd")
const Mission = preload("res://scripts/core/CampaignEnemyFiguresMission.gd")
const Route = preload("res://tests/test_campaign_enemy_figures.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Scene = preload("res://scenes/CampaignChapter29.tscn")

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
    assert(not Access.can_start_scenario(29))
    var prior := Orders.start()
    for order in PriorTest.RELAY:
        var result := Orders.act(prior,order)
        assert(result["valid"],order)
        prior = result["state"]
    assert(Access.remember_scenario(28,prior))
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := Scene.instantiate()
    viewport.add_child(screen)
    await process_frame
    await process_frame
    screen.begin.pressed.emit()
    assert(screen.mission["dataset"] == "correlated")
    for order in Route.ROUTE:
        if order != "extract":
            screen._apply(order)
    _tap(screen,Mission.ARCHIVE)
    screen.special_button.pressed.emit()
    _tap(screen,Mission.WITNESSES)
    assert(screen.confirm.visible and screen.confirm.text == "CERTIFICAR INFORME")
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C29_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_report.png")) == OK)
    screen.confirm.pressed.emit()
    var storage := Store.new(29)
    assert(Mission.completed(storage.load(storage.archive_path())))
    assert("A04" in Access.progress_snapshot()["earned"])
    viewport.queue_free()
    await process_frame
    print("PASS C29 playable: C28 relay, witness certification and A04 archive")
    quit()
