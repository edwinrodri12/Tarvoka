extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const City = preload("res://scripts/core/CampaignNeutralCityMission.gd")
const Winter = preload("res://scripts/core/CampaignWinterMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter19.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c18() -> void:
    var state: Dictionary = City.start()
    for order in ["move:B:5:2","move:A:4:2","move:G1:5:1","move:G2:5:6","end",
            "move:B:6:2","move:G1:6:0","attack:B:N","attack:G1:N","attack:G2:S","end",
            "attack:A:D","move:G2:6:5","attack:G2:P","end"]:
        var action: Dictionary = City.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(18,state))

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    assert(not Access.can_start_scenario(19))
    _earn_c18()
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
    assert(screen.choices.visible and screen.mission["field"]["weather"] == "snow")
    screen.choices.get_child(0).pressed.emit()
    screen._apply("move:R:7:5")
    _tap(screen,Vector2i(7,5))
    screen.special_button.pressed.emit()
    _tap(screen,Vector2i(6,4))
    assert(screen.confirm.visible and screen.confirm.text == "ESCOLTAR CARGA")
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C19_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_winter.png")) == OK)
    screen.confirm.pressed.emit()
    screen.pass_turn.pressed.emit()
    for x in range(6,1,-1):
        screen._apply("move:R:%d:5" % x)
        screen._apply("escort:R:%d:4" % (x-1))
        if screen.mission["status"] == "active":
            screen.pass_turn.pressed.emit()
    var storage := Store.new(19)
    assert(Winter.completed(storage.load(storage.archive_path())))
    assert(Access.progress_snapshot()["earned"] == ["G13"])
    assert(Ledger.snapshot()["chapters"][19]["decision"]["route"] == "rail")
    viewport.queue_free()
    await process_frame
    print("PASS C19 playable: C18 gate, route control, snow escort input, six legs and preserved convoy evidence")
    quit()
