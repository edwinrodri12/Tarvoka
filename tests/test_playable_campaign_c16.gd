extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Sea = preload("res://scripts/core/CampaignLandfallMission.gd")
const Ridge = preload("res://scripts/core/CampaignRidgeMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter16.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c15() -> void:
    var state: Dictionary = Sea.start()
    for order in ["embark:G","move:R:1:4","embark:R","move:P1:4:5","move:P2:6:6","move:D:3:5","end",
            "attack:P1:C","move:P2:5:6","attack:P2:C","move:D:6:5","end","move:D:7:5","unload:8:5",
            "end","move:D:7:2","unload:8:2","attack:G:N","end","move:G:8:4","end"]:
        var action: Dictionary = Sea.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(15,state))

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    assert(not Access.can_start_scenario(16))
    _earn_c15()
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
    _tap(screen,Vector2i(2,4))
    assert(screen.board.attack_tiles.has(Vector2i(7,4)) and not screen.board.attack_tiles.has(Vector2i(4,4)))
    _tap(screen,Vector2i(7,4))
    assert(screen.confirm.visible and screen.confirm.text.contains("ATAQUE"))
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C16_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_ridges.png")) == OK)
    screen.confirm.pressed.emit()
    for order in ["end","attack:G2:E3","attack:B:E2","end","attack:L:E4","attack:G1:E1","attack:B:E2",
            "end","attack:G1:E1","end","end","end"]:
        screen._apply(order)
    var storage := Store.new(16)
    assert(Ridge.completed(storage.load(storage.archive_path())))
    assert(Access.progress_snapshot()["earned_profiles"] == ["G12"])
    assert(Ledger.snapshot()["chapters"][16]["flags"].has("c16_contraataque_g12"))
    viewport.queue_free()
    await process_frame
    print("PASS C16 playable: C15 gate, staged rocket attack, ridge defense and G12 profile")
    quit()
