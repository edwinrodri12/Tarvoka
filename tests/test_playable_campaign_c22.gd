extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Contracts = preload("res://scripts/core/CampaignContractsMission.gd")
const City = preload("res://scripts/core/CampaignSurrenderMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter22.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c21() -> void:
    var state: Dictionary = Contracts.start()
    for order in ["listen:north","move:G:6:3","escort:R:7:4","end","jam:north","move:G:5:3","move:R:7:5","escort:R:6:4","end",
            "move:E:6:5","jam:south","move:G:4:4","move:R:6:3","escort:R:5:4","end","move:G:4:5","move:R:5:3",
            "escort:R:4:4","end","escort:G:3:4","end","move:G:3:5","escort:G:2:4","end","move:G:2:5",
            "escort:G:1:4","publish"]:
        var action: Dictionary = Contracts.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(21,state))

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    assert(not Access.can_start_scenario(22))
    _earn_c21()
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := Scene.instantiate()
    viewport.add_child(screen)
    await process_frame
    await process_frame
    assert(not screen.begin.disabled and screen.radio.text.contains("publicados por el Sindicato"))
    screen.begin.pressed.emit()
    for order in ["move:G1:4:2","move:G2:4:6","move:R:3:4","end"]:
        screen._apply(order)
    _tap(screen,City.GATE)
    screen.special_button.pressed.emit()
    _tap(screen,City.GATE)
    assert(screen.confirm.visible and screen.confirm.text == "NEGOCIAR RENDICIÓN")
    screen.confirm.pressed.emit()
    assert(screen.status_label.text.contains("Respuesta") and screen.mission["waiting"] == 1)
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C22_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_surrender.png")) == OK)
    screen.pass_turn.pressed.emit()
    var storage := Store.new(22)
    assert(City.completed(storage.load(storage.archive_path())))
    assert(Access.progress_snapshot()["earned"] == ["G15","A02"])
    assert(not Ledger.snapshot()["chapters"][22]["decision"]["fpv_used"])
    viewport.queue_free()
    await process_frame
    print("PASS C22 playable: C21 evidence, protected city, delegate command, ceasefire and A02 archive")
    quit()
