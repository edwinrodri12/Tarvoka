extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Bridge = preload("res://scripts/core/CampaignBridgeMission.gd")
const Store = preload("res://scripts/core/CampaignValleyStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter12.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func _earn_c11_cut() -> void:
    var state: Dictionary = Bridge.start()
    for order in ["embark:G","move:A:4:3","unload:5:3","cut","move:R:3:3","end",
            "move:G:2:3","move:A:1:3","cut_bridge:R","end"]:
        var result: Dictionary = Bridge.act(state,order)
        assert(result["valid"],order)
        state = result["state"]
    assert(Access.remember_c11(state))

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
    _earn_c11_cut()
    screen = await _open(viewport)
    assert(not screen.begin.disabled)
    screen.begin.pressed.emit()
    assert(screen.mission["route"] == "ford" and screen.mission["reserves"] == 0)
    _tap(screen,Vector2i(1,3))
    _tap(screen,Vector2i(1,4))
    screen.confirm.pressed.emit()
    screen.special_button.pressed.emit()
    _tap(screen,Vector2i(1,4))
    assert(screen.confirm.text == "RECOGER RESERVAS" and screen.confirm.visible)
    screen.confirm.pressed.emit()
    assert(screen.mission["reserves"] == 2)
    for order in ["move:V:4:5","end","attack:V:S","end","attack:V:S","attack:G1:N","end",
            "attack:G1:N","end","attack:G2:P","end","end"]:
        screen._apply(order)
    assert(screen.status_label.text.contains("INFANTERÍA") and Store.load(Access.C12_ARCHIVE) == screen.mission)
    var progress: Dictionary = Access.progress_snapshot()
    assert(progress["earned"] == ["G07"] and progress["earned_profiles"] == ["G08"])
    assert(Ledger.snapshot()["chapters"][12]["decision"] == {"used_town_reserves":true,"supply_route":"ford"})
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C12_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_valley.png")) == OK)
    viewport.queue_free()
    await process_frame
    print("PASS C12 playable: archived bridge outcome, town controls, shipment victory and separate G08 profile")
    quit()
