extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Recon = preload("res://scripts/core/CampaignSignalMission.gd")
const City = preload("res://scripts/core/CampaignNeutralCityMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter18.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c17() -> void:
    var state: Dictionary = Recon.start()
    for order in ["move:D:4:2","move:R:3:2","end","move:R:5:2","restore","move:D:7:2","scan:north","end",
            "move:D:7:4","scan:south","move:R:1:2","end","move:D:4:2","move:R:1:5","end","move:D:1:2","extract"]:
        var action: Dictionary = Recon.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(17,state))

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    assert(not Access.can_start_scenario(18))
    _earn_c17()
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
    for order in ["move:B:5:2","move:A:4:2","move:G1:5:1","move:G2:5:6","end",
            "move:B:6:2","move:G1:6:0","attack:B:N","attack:G1:N","attack:G2:S","end"]:
        screen._apply(order)
    _tap(screen,Vector2i(4,2))
    assert(screen.board.attack_tiles.has(Vector2i(6,2)) and not screen.board.attack_tiles.has(Vector2i(4,3)))
    _tap(screen,Vector2i(6,2))
    assert(screen.confirm.visible and screen.pending_order == "attack:A:D")
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C18_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_city.png")) == OK)
    screen.confirm.pressed.emit()
    for order in ["move:G2:6:5","attack:G2:P","end"]:
        screen._apply(order)
    var storage := Store.new(18)
    assert(City.completed(storage.load(storage.archive_path())))
    assert(Access.progress_snapshot()["earned"] == ["A01","G13"])
    assert(not Ledger.snapshot()["chapters"][18]["decision"]["entered_city"])
    viewport.queue_free()
    await process_frame
    print("PASS C18 playable: C17 gate, clear air target above allies, protective range and G13 archive")
    quit()
