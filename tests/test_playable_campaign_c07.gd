extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Harbor = preload("res://scripts/core/CampaignHarborMission.gd")
const Supply = preload("res://scripts/core/CampaignLogisticsMission.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Store = preload("res://scripts/core/CampaignHarborStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const Scene = preload("res://scenes/CampaignChapter07.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _completed_supply() -> Dictionary:
    var state: Dictionary = Supply.start()
    state = Supply.move(state,Supply.TRUCK,Vector2i(4,3))["state"]
    state = Supply.supply(state,Supply.RECIPIENTS[0])["state"]
    state = Supply.decide(state,"priority")["state"]
    state = Supply.end_turn(state)["state"]
    state = Supply.move(state,Supply.TRUCK,Vector2i(7,3))["state"]
    state = Supply.end_turn(state)["state"]
    state = Supply.move(state,Supply.TRUCK,Vector2i(8,4))["state"]
    state = Supply.supply(state,Supply.RECIPIENTS[1])["state"]
    state = Supply.end_turn(state)["state"]
    state = Supply.move(state,Supply.TRUCK,Vector2i(5,5))["state"]
    state = Supply.end_turn(state)["state"]
    return Supply.move(state,Supply.TRUCK,Supply.BASE)["state"]

func _tap(screen: Control, at: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(at)
    screen.board._gui_input(click)

func _move(screen: Control, origin: Vector2i, target: Vector2i) -> void:
    _tap(screen,origin)
    _tap(screen,target)
    assert(screen.action_buttons[0].text == "NAVEGAR" and screen.action_buttons[0].visible)
    assert(screen.end_button.disabled)
    screen.action_buttons[0].pressed.emit()

func _open(parent: Node) -> Control:
    var screen := Scene.instantiate()
    parent.add_child(screen)
    await process_frame
    await process_frame
    return screen

func _visible_inside(control: Control, viewport: SubViewport) -> bool:
    var rect: Rect2 = control.get_global_rect()
    return Rect2(Vector2.ZERO,Vector2(viewport.size)).encloses(rect) and rect.size.y >= 44

func _frame(viewport: SubViewport, screen: Control, name: String) -> void:
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C07_RENDER_DIR")
    if directory.is_empty():
        return
    var image: Image = viewport.get_texture().get_image()
    assert(image != null and image.get_size() == viewport.size)
    assert(image.save_png(directory.path_join("%dx%d_%s.png" % [viewport.size.x,viewport.size.y,name])) == OK)
    assert(screen.board.get_global_rect().size.x >= 300)

func _run() -> void:
    assert(not FileAccess.file_exists(Store.DEFAULT_PATH) and not FileAccess.file_exists(Access.C06_ARCHIVE))
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var menu := Menu.new()
    viewport.add_child(menu)
    await process_frame
    menu._select_chapter(7)
    assert(menu._play.disabled and menu._status.text.contains("COMPLETA CAPÍTULO 06"))
    var screen := await _open(viewport)
    assert(screen.begin_button.disabled and not FileAccess.file_exists(Store.DEFAULT_PATH))
    screen.queue_free()
    await process_frame
    assert(Access.remember_c06(_completed_supply()))
    menu._select_chapter(7)
    var requested: Array[int] = []
    menu.play_chapter_requested.connect(func(chapter: int): requested.append(chapter))
    menu._play.pressed.emit()
    assert(requested == [7] and not FileAccess.file_exists(Store.DEFAULT_PATH))
    menu.queue_free()
    await process_frame
    screen = await _open(viewport)
    assert(not screen.begin_button.disabled and _visible_inside(screen.begin_button,viewport))
    await _frame(viewport,screen,"briefing")
    # A file arriving after the preview must be reviewed, not overwritten.
    var malformed := "{}".to_utf8_buffer()
    var invalid_file := FileAccess.open(Store.DEFAULT_PATH,FileAccess.WRITE)
    assert(invalid_file!=null)
    invalid_file.store_buffer(malformed)
    invalid_file.close()
    screen.begin_button.pressed.emit()
    assert(screen.mission.is_empty() and screen.begin_button.text=="INICIAR DE NUEVO")
    assert(FileAccess.get_file_as_bytes(Store.DEFAULT_PATH)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending and screen.mission.is_empty())
    screen.recovery_dialog.hide()
    screen.recovery_dialog.canceled.emit()
    screen.recovery_dialog.confirmed.emit()
    assert(not screen.recovery_dialog.pending and screen.mission.is_empty())
    assert(FileAccess.get_file_as_bytes(Store.DEFAULT_PATH)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending)
    # A repaired checkpoint invalidates the earlier confirmation.
    assert(Store.save(Harbor.start(),Store.DEFAULT_PATH))
    screen.recovery_dialog.hide()
    screen.recovery_dialog.confirmed.emit()
    assert(screen.mission.is_empty() and screen.begin_button.text.contains("REANUDAR"))
    screen.begin_button.pressed.emit()
    assert(screen.mission==Harbor.start() and Store.load(Store.DEFAULT_PATH)==screen.mission)
    print("PASS C07 checkpoint review: stale preview, cancellation, guarded replacement and resume")
    _move(screen,Vector2i(2,2),Vector2i(7,2))
    _tap(screen,Vector2i(8,2))
    assert(screen.action_buttons[0].text == "IDENTIFICAR")
    screen.action_buttons[0].pressed.emit()
    _move(screen,Vector2i(3,5),Vector2i(7,6))
    _tap(screen,Vector2i(7,5))
    assert(screen.action_buttons[0].text == "INSPECCIONAR")
    screen.action_buttons[0].pressed.emit()
    assert(screen.policy.visible)
    await _frame(viewport,screen,"policy")
    screen.policy.get_child(1).pressed.emit()
    screen.end_button.pressed.emit()
    var checkpoint: Dictionary = screen.mission
    screen.queue_free()
    await process_frame
    screen = await _open(viewport)
    screen.begin_button.pressed.emit()
    assert(screen.mission == checkpoint)
    _move(screen,Vector2i(7,6),Vector2i(8,3))
    _tap(screen,Vector2i(8,2))
    assert(screen.action_buttons[0].text == "INTERCEPTAR" and screen.action_buttons[1].text == "ABRIR FUEGO")
    await _frame(viewport,screen,"interception")
    assert(_visible_inside(screen.action_buttons[1],viewport))
    screen.action_buttons[0].pressed.emit()
    _move(screen,Vector2i(7,2),Vector2i(6,4))
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(6,4),Vector2i(5,6))
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(5,6),Vector2i(2,5))
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(2,5),Vector2i(2,3))
    screen.end_button.pressed.emit()
    assert(screen.progress.text.contains("VICTORIA") and Store.load(Access.C07_ARCHIVE) == screen.mission)
    assert(_visible_inside(screen.reset_button,viewport))
    await _frame(viewport,screen,"victory")
    var completion: Dictionary = screen.mission
    viewport.size = Vector2i(1280,720)
    await _frame(viewport,screen,"victory")
    screen._restart()
    assert(Store.load() == Harbor.start() and Store.load(Access.C07_ARCHIVE) == completion)
    assert(Access.progress_snapshot()["earned"] == ["G16","M01"])
    assert(Access.progress_snapshot()["status"][8] == "available")
    assert(Ledger.snapshot()["chapters"][7]["decision"] == {"inspection_policy":"escort","interception":"intercepted"})
    var file := FileAccess.open(Store.DEFAULT_PATH,FileAccess.WRITE)
    file.store_string("broken")
    file.close()
    var recovered: Dictionary = Store.load_report()
    assert(recovered["recovered"] and recovered["state"] == completion)
    viewport.queue_free()
    await process_frame
    print("PASS C07 playable: C06 gate, port UI, both contacts, policy, resume, victory, M01 archive and backup recovery")
    quit()
