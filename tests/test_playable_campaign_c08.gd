extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Pass = preload("res://scripts/core/CampaignPassMission.gd")
const Store = preload("res://scripts/core/CampaignPassStore.gd")
const Harbor = preload("res://scripts/core/CampaignHarborMission.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter08.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c07() -> void:
    var state: Dictionary = Harbor.start()
    for order in ["move:P1:7:2","inspect:P1","move:P2:7:6","relief:P2","rigorous","end",
            "move:P2:8:3","intercept:P2","move:P1:7:4","relief:P1","end","end","end","end","end","end","end"]:
        var result: Dictionary = Harbor.act(state,order)
        assert(result["valid"],order)
        state = result["state"]
    assert(Access.remember_c07(state))

func _screen(parent: Node) -> Control:
    var screen := Scene.instantiate()
    parent.add_child(screen)
    await process_frame
    await process_frame
    return screen

func _tap(screen: Control, cell: Vector2i) -> void:
    var touch := InputEventMouseButton.new()
    touch.button_index = MOUSE_BUTTON_LEFT
    touch.pressed = true
    touch.position = screen.board._center(cell)
    screen.board._gui_input(touch)

func _render(viewport: SubViewport, name: String) -> void:
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C08_RENDER_DIR")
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
    var screen := await _screen(viewport)
    assert(screen.begin.disabled and not FileAccess.file_exists(Access.C07_ARCHIVE))
    screen.queue_free()
    await process_frame
    _earn_c07()
    screen = await _screen(viewport)
    assert(not screen.begin.disabled)
    # External file arrival after the preview must not create a fresh
    # checkpoint on top of it. A second press is an explicit review.
    var malformed := "not a campaign checkpoint".to_utf8_buffer()
    var file := FileAccess.open(Store.DEFAULT_PATH,FileAccess.WRITE)
    assert(file!=null)
    file.store_buffer(malformed)
    file.close()
    screen.begin.pressed.emit()
    assert(screen.mission.is_empty() and screen.begin.text=="INICIAR DE NUEVO")
    assert(screen.notice.text.contains("cambió") and FileAccess.get_file_as_bytes(Store.DEFAULT_PATH)==malformed)
    screen.begin.pressed.emit()
    assert(screen.recovery_dialog.pending and screen.mission.is_empty())
    screen.recovery_dialog.hide()
    screen.recovery_dialog.canceled.emit()
    assert(not screen.recovery_dialog.pending and screen.mission.is_empty())
    assert(FileAccess.get_file_as_bytes(Store.DEFAULT_PATH)==malformed)
    # A confirmation signal with no pending review cannot replace a file.
    screen.recovery_dialog.confirmed.emit()
    assert(screen.mission.is_empty() and FileAccess.get_file_as_bytes(Store.DEFAULT_PATH)==malformed)
    # An explicit, still-current confirmation starts the real mission.
    screen.begin.pressed.emit()
    assert(screen.recovery_dialog.pending)
    screen.recovery_dialog.hide()
    screen.recovery_dialog.confirmed.emit()
    assert(screen.mission==Pass.start() and Store.load()==screen.mission)
    screen.queue_free()
    await process_frame
    file=FileAccess.open(Store.DEFAULT_PATH,FileAccess.WRITE)
    assert(file!=null)
    file.store_buffer(malformed)
    file.close()
    screen=await _screen(viewport)
    assert(screen.begin.text=="INICIAR DE NUEVO")
    # If a valid checkpoint appears while the confirmation is open,
    # replacing it is forbidden. The next button press resumes it.
    screen.begin.pressed.emit()
    assert(screen.recovery_dialog.pending)
    assert(Store.save(Pass.start()))
    screen.recovery_dialog.hide()
    screen.recovery_dialog.confirmed.emit()
    assert(screen.mission.is_empty() and screen.begin.text=="REANUDAR MISIÓN")
    assert(Store.load()==Pass.start())
    screen.begin.pressed.emit()
    assert(screen.mission==Pass.start())
    print("PASS C08 checkpoint review: invalid consent, cancellation, external repair and safe resume")
    _tap(screen,Vector2i(4,4))
    _tap(screen,Pass.SOUTH)
    assert(screen.confirm.visible and screen.pass_turn.disabled)
    screen.cancel.pressed.emit()
    assert(not screen.confirm.visible and not screen.pass_turn.disabled)
    _tap(screen,Pass.SOUTH)
    screen.confirm.pressed.emit()
    for order in ["move:G2:4:4","end","move:G2:4:3","attack:B:R2","end"]:
        screen._apply(order)
    assert(screen.choices.visible and not screen.pass_turn.visible)
    await _render(viewport,"960x540_order")
    var button: Button = screen.choices.get_child(0)
    assert(Rect2(Vector2.ZERO,Vector2(viewport.size)).encloses(button.get_global_rect()))
    var checkpoint: Dictionary = screen.mission
    screen.queue_free()
    await process_frame
    screen = await _screen(viewport)
    screen.begin.pressed.emit()
    assert(screen.mission == checkpoint and screen.choices.visible)
    screen.choices.get_child(0).pressed.emit()
    for order in ["attack:G2:R1","attack:G1:R1","attack:B:R2","end","attack:G2:R3","attack:G1:R4","end","move:G2:4:4","end","end","end"]:
        screen._apply(order)
    assert(screen.status_label.text.contains("VICTORIA") and Store.load(Access.C08_ARCHIVE) == screen.mission)
    assert(Access.progress_snapshot()["earned"] == ["M01","G06"])
    assert(Ledger.snapshot()["chapters"][8]["decision"] == {"order":"hold","valley_deployed":false})
    viewport.size = Vector2i(1280,720)
    await _render(viewport,"1280x720_victory")
    screen._restart()
    assert(Store.load() == Pass.start() and Store.load(Access.C08_ARCHIVE)["status"] == "won")
    viewport.queue_free()
    await process_frame
    print("PASS C08 playable: C07 gate, touch confirmation, saved order, victory, G06 archive and replay")
    quit()
