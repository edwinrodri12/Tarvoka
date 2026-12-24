extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Bridge = preload("res://scripts/core/CampaignBridgeMission.gd")
const Crossing = preload("res://scripts/core/CampaignCrossingMission.gd")
const Store = preload("res://scripts/core/CampaignBridgeStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const Scene = preload("res://scenes/CampaignChapter11.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c10() -> void:
    var state: Dictionary = Crossing.start()
    for order in ["move:R:6:2","move:G:6:5","move:T:5:5","end","move:R:6:3","end","end"]:
        var result: Dictionary = Crossing.act(state,order)
        assert(result["valid"],order)
        state = result["state"]
    assert(Access.remember_c10(state))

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
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := await _open(viewport)
    assert(screen.begin.disabled)
    screen.queue_free()
    await process_frame
    _earn_c10()
    var menu := Menu.new()
    viewport.add_child(menu)
    await process_frame
    menu.focus_chapter(11)
    assert(menu.active_act == 1 and menu.selected_chapter == 11 and not menu._play.disabled)
    menu.queue_free()
    await process_frame
    screen = await _open(viewport)
    screen.begin.pressed.emit()
    _tap(screen,Vector2i(1,2))
    screen.special_button.pressed.emit()
    _tap(screen,Vector2i(1,3))
    assert(screen.confirm.text == "EMBARCAR" and screen.confirm.visible)
    screen.confirm.pressed.emit()
    assert(screen.mission["cargo"].size() == 1)
    _tap(screen,Vector2i(1,3))
    _tap(screen,Bridge.BRIDGE)
    screen.confirm.pressed.emit()
    screen.special_button.pressed.emit()
    _tap(screen,Bridge.CONTROL)
    assert(screen.confirm.text == "DESEMBARCAR" and screen.confirm.visible)
    screen.confirm.pressed.emit()
    assert(screen.choices.visible and screen.mission["cargo"].is_empty())
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C11_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_bridge_order.png")) == OK)
    screen.choices.get_child(0).pressed.emit()
    screen.pass_turn.pressed.emit()
    assert(screen.status_label.text.contains("VICTORIA") and Store.load(Access.C11_ARCHIVE) == screen.mission)
    assert(Access.progress_snapshot()["earned"] == ["G07"])
    assert(Ledger.snapshot()["chapters"][11]["decision"] == {"bridge_intact":true})
    viewport.queue_free()
    await process_frame
    print("PASS C11 playable: Act II gate, boarding controls, unloading, bridge decision and persistent G07")
    quit()
