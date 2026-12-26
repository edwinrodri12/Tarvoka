extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Crossing = preload("res://scripts/core/CampaignCrossingMission.gd")
const Depot = preload("res://scripts/core/CampaignDepotMission.gd")
const Store = preload("res://scripts/core/CampaignCrossingStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter10.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c09() -> void:
    var state: Dictionary = Depot.start()
    for order in ["move:G:3:4","move:L:0:4","end","withdraw","end","move:R:3:3","end","end","end","move:B:3:4","end"]:
        var result: Dictionary = Depot.act(state,order)
        assert(result["valid"],order)
        state = result["state"]
    assert(Access.remember_c09(state))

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
    assert(not FileAccess.file_exists(Store.DEFAULT_PATH))
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := await _open(viewport)
    assert(screen.begin.disabled)
    screen.queue_free()
    await process_frame
    _earn_c09()
    screen = await _open(viewport)
    assert(not screen.begin.disabled and screen.radio.text.contains("retiró el Lanzador"))
    screen.begin.pressed.emit()
    _tap(screen,Vector2i(2,2))
    _tap(screen,Vector2i(6,2))
    assert(screen.confirm.visible)
    screen.confirm.pressed.emit()
    for order in ["move:G:6:5","move:T:5:5","end","move:R:6:3","end"]:
        screen._apply(order)
    assert(screen.mission["held"] == 1 and screen.mission["status"] == "active")
    var pending: Dictionary = screen.mission
    screen.queue_free()
    await process_frame
    screen = await _open(viewport)
    screen.begin.pressed.emit()
    assert(screen.mission == pending)
    screen.pass_turn.pressed.emit()
    assert(screen.status_label.text.contains("FIN DEL ACTO I"))
    assert(screen.radio.text.contains("otro sector") and screen.radio.text.contains("Nudo Siete"))
    assert(Crossing.completed(Store.load(Access.C10_ARCHIVE)))
    var progress: Dictionary = Access.progress_snapshot()
    assert(progress["completed"] == [9,10] and progress["earned"] == ["G11"])
    assert(Ledger.snapshot()["chapters"][10]["decision"] == {"local_shot":false,"bridge_intact":true})
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C10_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_act_one.png")) == OK)
    viewport.queue_free()
    await process_frame
    print("PASS C10 playable: C09 gate, conquest resume, Act I ending, bridge evidence and no extra family")
    quit()
