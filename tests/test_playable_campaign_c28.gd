extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Convoy = preload("res://scripts/core/CampaignMissingConvoyMission.gd")
const SearchTest = preload("res://tests/test_campaign_missing_convoy.gd")
const Orders = preload("res://scripts/core/CampaignDividedOrdersMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter28.tscn")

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
    assert(not Access.can_start_scenario(28))
    var prior := Convoy.start()
    for order in SearchTest.WINNING:
        var result := Convoy.act(prior,order)
        assert(result["valid"],order)
        prior = result["state"]
    assert(Access.remember_scenario(27,prior))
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
    assert(screen.choices.visible)
    screen.choices.get_child(0).pressed.emit()
    screen._apply("move:G:2:2")
    screen._apply("move:E:3:3")
    _tap(screen,Vector2i(3,3))
    screen.special_button.pressed.emit()
    _tap(screen,Orders.GRID)
    assert(screen.confirm.visible and screen.confirm.text == "PROTEGER SUBESTACIÓN")
    screen.confirm.pressed.emit()
    assert(screen.mission["electronic"] == "shield" and screen.mission["charge"] == 2)
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C28_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_grid.png")) == OK)
    for order in ["end","attack:G:N","shield","end","shield","end"]:
        screen._apply(order)
    var storage := Store.new(28)
    var outcome: Dictionary = storage.load(storage.archive_path())
    assert(Orders.completed(outcome) and outcome == screen.mission)
    assert(Ledger.snapshot()["chapters"][28]["decision"]["electronic_branch"] == "protection")
    viewport.queue_free()
    await process_frame
    print("PASS C28 playable: C27 gate, order choice, protection control and infrastructure archive")
    quit()
