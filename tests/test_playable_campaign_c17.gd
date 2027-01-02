extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Recon = preload("res://scripts/core/CampaignSignalMission.gd")
const Ridge = preload("res://scripts/core/CampaignRidgeMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter17.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c16() -> void:
    var state: Dictionary = Ridge.start()
    for order in ["attack:L:E2","end","attack:G2:E3","attack:B:E2","end","attack:L:E4","attack:G1:E1",
            "attack:B:E2","end","attack:G1:E1","end","end","end"]:
        var action: Dictionary = Ridge.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(16,state))

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    assert(not Access.can_start_scenario(17))
    _earn_c16()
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
    assert(screen.board.view.has("explored") and not screen.board.view["explored"].has(Recon.FRAGMENTS["south"]))
    for order in ["move:D:4:2","move:R:3:2","end","move:R:5:2"]:
        screen._apply(order)
    _tap(screen,Recon.RELAY)
    screen.special_button.pressed.emit()
    _tap(screen,Recon.RELAY)
    assert(screen.confirm.visible and screen.confirm.text == "REPARAR REPETIDOR")
    screen.confirm.pressed.emit()
    screen._apply("move:D:7:2")
    _tap(screen,Vector2i(7,2))
    screen.special_button.pressed.emit()
    _tap(screen,Recon.FRAGMENTS["north"])
    assert(screen.confirm.visible and screen.confirm.text == "LEER REGISTRO")
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C17_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_signals.png")) == OK)
    screen.confirm.pressed.emit()
    for order in ["end","move:D:7:4","scan:south","move:R:1:2","end","move:D:4:2","move:R:1:5","end","move:D:1:2","extract"]:
        screen._apply(order)
    var storage := Store.new(17)
    assert(Recon.completed(storage.load(storage.archive_path())))
    assert(Access.progress_snapshot()["earned"] == ["A01"])
    assert(Ledger.snapshot()["chapters"][17]["flags"].has("c17_fragmentos_recuperados"))
    viewport.queue_free()
    await process_frame
    print("PASS C17 playable: C16 gate, fog board, repeater and scan input, retreat and A01 archive")
    quit()
