extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Winter = preload("res://scripts/core/CampaignWinterMission.gd")
const Strait = preload("res://scripts/core/CampaignStraitMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter20.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c19() -> void:
    var state: Dictionary = Winter.start()
    var orders: Array = ["rail","move:R:7:5","escort:R:6:4","end"]
    for x in range(6,1,-1):
        orders.append("move:R:%d:5" % x)
        orders.append("escort:R:%d:4" % (x-1))
        if x > 2:
            orders.append("end")
    for order in orders:
        var action: Dictionary = Winter.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(19,state))

func _click(board: Control, mouse: Vector2, pressed: bool) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = pressed
    event.position = mouse
    board._gui_input(event)

func _drag(board: Control, start: Vector2, offset: Vector2) -> void:
    _click(board,start,true)
    var motion := InputEventMouseMotion.new()
    motion.position = start+offset
    motion.relative = offset
    board._gui_input(motion)
    _click(board,motion.position,false)

func _run() -> void:
    assert(not Access.can_start_scenario(20))
    _earn_c19()
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := Scene.instantiate()
    viewport.add_child(screen)
    await process_frame
    await process_frame
    assert(not screen.begin.disabled and screen.zoom_button.visible)
    screen.begin.pressed.emit()
    var board: Control = screen.board
    assert(board.grid() == Vector2i(24,18))
    var base_size: float = board._tile_size()
    var own: Vector2i = Vector2i(5,12)
    _click(board,board._center(own),true)
    assert(screen.selected == Strait.SHIP)
    screen.zoom_button.pressed.emit()
    assert(board._tile_size() > base_size and board.cell_at(board._center(own)) == own)
    var taps: Array = []
    board.cell_pressed.connect(func(cell: Vector2i): taps.append(cell))
    var point: Vector2 = board._center(own)
    _click(board,point,true)
    _click(board,point+Vector2(40,0),false)
    _click(board,point,true)
    board.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    _click(board,point,false)
    _click(board,point,true)
    var cancel := InputEventMouseButton.new()
    cancel.button_index = MOUSE_BUTTON_LEFT
    cancel.position = point
    cancel.canceled = true
    board._gui_input(cancel)
    _click(board,point,false)
    assert(taps.is_empty())
    _click(board,point,true)
    _click(board,point,false)
    assert(taps == [own])
    var before: Vector2 = board.pan
    _drag(board,board.size*0.5,Vector2(-100,0))
    assert(board.pan.x < before.x and screen.selected == Strait.SHIP and not screen.confirm.visible)
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C20_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_zoomed_strait.png")) == OK)
    screen.zoom_button.pressed.emit()
    assert(is_equal_approx(board._tile_size(),base_size))
    for order in ["move:C:10:11","move:M:11:13","move:D:8:12","end","attack:M:E","attack:C:E","move:D:11:12","end",
            "move:C:14:11","move:M:16:13","move:D:14:12","end","move:C:17:10","attack:C:F","move:M:17:11",
            "attack:M:F","move:D:17:12","end","move:D:18:12","unload:19:12","end","move:G:19:10","attack:G:N",
            "move:D:18:9","end","move:D:18:8","unload:19:8","move:G:19:9","end"]:
        screen._apply(order)
    var storage := Store.new(20)
    assert(Strait.completed(storage.load(storage.archive_path())))
    assert(Access.progress_snapshot()["earned"] == ["M03"] and Access.progress_snapshot()["earned_profiles"] == ["M02"])
    assert(Ledger.snapshot()["chapters"][20]["flags"].has("c20_crisis_abastecimiento"))
    assert(screen.radio.text.contains("combustible civil escasea"))
    viewport.queue_free()
    await process_frame
    print("PASS C20 playable: C19 gate, large-board zoom and drag, landing, M03 and M02 archive and Act II epilogue")
    quit()
