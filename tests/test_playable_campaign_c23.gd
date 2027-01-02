extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const City = preload("res://scripts/core/CampaignSurrenderMission.gd")
const Dam = preload("res://scripts/core/CampaignDamMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter23.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c22() -> void:
    var state: Dictionary = City.start()
    for order in ["move:G1:4:2","move:G2:4:6","move:R:3:4","end","negotiate","end"]:
        var action: Dictionary = City.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(22,state))

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    assert(not Access.can_start_scenario(23))
    _earn_c22()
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
    screen._apply("move:R:2:6")
    _tap(screen,Dam.CONTACT)
    screen.special_button.pressed.emit()
    _tap(screen,Dam.CONTACT)
    assert(screen.confirm.visible and screen.confirm.text == "ABRIR NEGOCIACIÓN")
    screen.confirm.pressed.emit()
    assert(screen.choices.visible)
    screen.choices.get_child(0).pressed.emit()
    assert(screen.mission["water"] == 2)
    for order in ["move:A:7:4","end","attack:G:N","move:A:7:3","embark:T1","embark:T2","end","attack:G:N"]:
        screen._apply(order)
    _tap(screen,Dam.PICKUP)
    screen.special_button.pressed.emit()
    _tap(screen,Dam.PICKUP)
    assert(screen.confirm.visible and screen.confirm.text == "REPOSTAR")
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C23_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_dam.png")) == OK)
    screen.confirm.pressed.emit()
    for order in ["end","move:A:2:4","end","move:A:2:5","unload:1:5","end","unload:3:5"]:
        screen._apply(order)
    var storage := Store.new(23)
    assert(Dam.completed(storage.load(storage.archive_path())))
    assert(Access.progress_snapshot()["earned"] == ["A02","A06"])
    assert(Ledger.snapshot()["chapters"][23]["decision"]["water_reserves"] == 2)
    viewport.queue_free()
    await process_frame
    print("PASS C23 playable: C22 gate, trade input, refuel controls, intact dam and A06 archive")
    quit()
