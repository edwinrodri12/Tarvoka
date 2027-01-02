extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Pass = preload("res://scripts/core/CampaignPassMission.gd")
const Depot = preload("res://scripts/core/CampaignDepotMission.gd")
const Store = preload("res://scripts/core/CampaignDepotStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter09.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c08() -> void:
    var state: Dictionary = Pass.start()
    for order in ["move:B:4:5","move:G2:4:4","end","move:G2:4:3","attack:B:R2","end","hold",
            "attack:G2:R1","attack:G1:R1","attack:B:R2","end","attack:G2:R3","attack:G1:R4",
            "end","move:G2:4:4","end","end","end"]:
        var result: Dictionary = Pass.act(state,order)
        assert(result["valid"],order)
        state = result["state"]
    assert(Access.remember_c08(state))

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

func _frame(viewport: SubViewport, name: String) -> void:
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C09_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join(name+".png")) == OK)

func _run() -> void:
    assert(not FileAccess.file_exists(Store.DEFAULT_PATH))
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := await _open(viewport)
    assert(screen.begin.disabled)
    screen.queue_free()
    await process_frame
    _earn_c08()
    screen = await _open(viewport)
    assert(not screen.begin.disabled)
    screen.begin.pressed.emit()
    _tap(screen,Vector2i(2,4))
    _tap(screen,Depot.DEPOT)
    assert(screen.confirm.visible and screen.board.attack_tiles.has(Vector2i(5,4)))
    assert(not screen.board.attack_tiles.has(Vector2i(4,4)))
    await _frame(viewport,"960x540_range")
    assert(Rect2(Vector2.ZERO,Vector2(viewport.size)).encloses(screen.confirm.get_global_rect()))
    screen.cancel.pressed.emit()
    screen._apply("move:G:3:4")
    screen.pass_turn.pressed.emit()
    assert(screen.choices.visible)
    screen.choices.get_child(0).pressed.emit()
    for order in ["move:L:0:4","end","move:R:3:3","end","end","end","move:B:3:4","end"]:
        screen._apply(order)
    assert(screen.status_label.text.contains("VICTORIA") and Store.load(Access.C09_ARCHIVE) == screen.mission)
    assert(Access.progress_snapshot()["earned"] == ["G06","G11"])
    assert(Ledger.snapshot()["chapters"][9]["decision"] == {"order":"withdraw"})
    viewport.size = Vector2i(1280,720)
    await _frame(viewport,"1280x720_victory")
    viewport.queue_free()
    await process_frame
    print("PASS C09 playable: C08 gate, moved-origin range, no-fire path, G11 archive and chapter ledger")
    quit()
