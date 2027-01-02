extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Screen = preload("res://scripts/ui/CampaignChapter03.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const Store = preload("res://scripts/core/CampaignRescueStore.gd")
const Recon = preload("res://scripts/core/CampaignReconMission.gd")
const ReconStore = preload("res://scripts/core/CampaignReconStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const C02 := "user://tarvoka_campaign_c02_test_c03.json"
const C02_ARCHIVE := "user://tarvoka_campaign_c02_test_c03_archive.json"
const C03 := "user://tarvoka_campaign_c03_test_ui.json"
const C03_ARCHIVE := "user://tarvoka_campaign_c03_test_archive.json"

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_test")

func _cleanup() -> void:
    for path in [C02,C02_ARCHIVE,C03,C03_ARCHIVE]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

static func _recon_step(result: Dictionary) -> Dictionary:
    assert(result["valid"])
    return result["state"]

static func _complete_recon() -> Dictionary:
    var s: Dictionary = Recon.start()
    s = _recon_step(Recon.move(s,"C02_S1",Vector2i(4,3)))
    s = _recon_step(Recon.move(s,"C02_S2",Vector2i(4,4)))
    s = _recon_step(Recon.end_turn(s))
    s = _recon_step(Recon.move(s,"C02_S1",Vector2i(5,2)))
    s = _recon_step(Recon.move(s,"C02_S2",Vector2i(7,4)))
    s = _recon_step(Recon.end_turn(s))
    s = _recon_step(Recon.move(s,"C02_S1",Vector2i(3,3)))
    s = _recon_step(Recon.end_turn(s))
    s = _recon_step(Recon.move(s,"C02_S1",Vector2i(1,4)))
    s = _recon_step(Recon.extract(s))
    assert(Recon.available_unlocks(s) == ["G03"])
    return s

func _open() -> Control:
    var packed := load("res://scenes/CampaignChapter03.tscn") as PackedScene
    assert(packed != null)
    var screen: Control = packed.instantiate()
    screen.checkpoint_path = C03
    screen.c02_path = C02
    screen.archive_path = C02_ARCHIVE
    screen.completion_path = C03_ARCHIVE
    root.add_child(screen)
    return screen

func _tap(screen: Control, cell: Vector2i) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    event.position = screen.board._center(cell)
    assert(screen.board.cell_at(event.position) == cell)
    screen.board._gui_input(event)

func _move(screen: Control, from: Vector2i, to: Vector2i) -> void:
    var prior: Dictionary = screen.mission.duplicate(true)
    _tap(screen,from)
    assert(screen.reachable.has(to))
    _tap(screen,to)
    assert(screen.pending == to and not screen.confirm_button.disabled and screen.site_button.disabled and screen.end_button.disabled)
    assert(screen.mission == prior and Store.load(C03) == prior)
    screen.confirm_button.pressed.emit()
    assert(screen.pending.x < 0 and Store.load(C03) == screen.mission and screen.mission != prior)
    assert(not screen.selected.is_empty())

func _site(screen: Control, cell: Vector2i, expected: String) -> void:
    _tap(screen,cell)
    assert(not screen.site_button.disabled and screen.site_button.text.contains(expected))
    var prior: Dictionary = screen.mission.duplicate(true)
    screen.site_button.pressed.emit()
    assert(screen.mission != prior and Store.load(C03) == screen.mission)

func _test() -> void:
    _cleanup()
    assert(ReconStore.save(Recon.start(),C02))
    var screen: Control = _open()
    await process_frame
    assert(screen.begin_button.disabled and screen.mission.is_empty())
    screen._begin()
    assert(not FileAccess.file_exists(C03))
    screen.queue_free()
    await process_frame
    var won: Dictionary = _complete_recon()
    assert(Access.remember_c02(won,C02_ARCHIVE))
    assert(Access.can_start_c03(C02,C02_ARCHIVE,C03,C03_ARCHIVE))
    var prior_recon: String = FileAccess.get_file_as_string(C02)
    var prior_archive: String = FileAccess.get_file_as_string(C02_ARCHIVE)
    screen = _open()
    await process_frame
    assert(not screen.begin_button.disabled and screen.mission.is_empty() and not screen.board.interactive)
    assert(screen.view["rubble"] == [Vector2i(5,3),Vector2i(5,4)])
    assert(not FileAccess.file_exists(C03))
    # A file arriving after the preview must be reviewed, not overwritten.
    var malformed := "{}".to_utf8_buffer()
    var invalid_file := FileAccess.open(C03,FileAccess.WRITE)
    assert(invalid_file!=null)
    invalid_file.store_buffer(malformed)
    invalid_file.close()
    screen.begin_button.pressed.emit()
    assert(screen.mission.is_empty() and screen.begin_button.text=="INICIAR DE NUEVO")
    assert(FileAccess.get_file_as_bytes(C03)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending and screen.mission.is_empty())
    screen.recovery_dialog.hide()
    screen.recovery_dialog.canceled.emit()
    screen.recovery_dialog.confirmed.emit()
    assert(not screen.recovery_dialog.pending and screen.mission.is_empty())
    assert(FileAccess.get_file_as_bytes(C03)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending)
    # A repaired checkpoint invalidates the earlier confirmation.
    assert(Store.save(Rescue.start(),C03))
    screen.recovery_dialog.hide()
    screen.recovery_dialog.confirmed.emit()
    assert(screen.mission.is_empty() and screen.begin_button.text.contains("REANUDAR"))
    screen.begin_button.pressed.emit()
    assert(screen.mission==Rescue.start() and Store.load(C03)==screen.mission)
    print("PASS C03 checkpoint review: stale preview, cancellation, guarded replacement and resume")
    var initial: Dictionary = screen.mission.duplicate(true)
    assert(initial == Rescue.start() and Store.load(C03) == initial)
    _tap(screen,Vector2i(1,3))
    _tap(screen,Vector2i(5,3))
    assert(screen.pending.x < 0 and screen.confirm_button.disabled and screen.mission == initial)
    _tap(screen,Vector2i(3,3))
    screen.cancel_button.pressed.emit()
    assert(screen.mission == initial and Store.load(C03) == initial)
    _move(screen,Vector2i(1,3),Vector2i(3,3))
    _move(screen,Vector2i(2,5),Vector2i(4,5))
    _move(screen,Vector2i(1,5),Vector2i(3,5))
    _move(screen,Vector2i(2,2),Vector2i(5,2))
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(3,3),Rescue.SUBSTATION)
    _move(screen,Vector2i(4,5),Rescue.HOSPITAL)
    assert(screen.site_button.disabled) # Hospital before substation.
    _site(screen,Rescue.SUBSTATION,"SUBESTACIÓN")
    assert(screen.mission["repaired"] == ["substation"])
    var saved: Dictionary = screen.mission.duplicate(true)
    assert(Store.save(saved,C03))
    var corrupt := FileAccess.open(C03,FileAccess.WRITE)
    corrupt.store_string("{")
    corrupt.close()
    screen.queue_free()
    await process_frame
    screen = _open()
    await process_frame
    assert(screen.notice_label.text.contains("recuperable") and screen.mission.is_empty())
    screen.begin_button.pressed.emit()
    assert(screen.mission == saved and screen.dialogue_label.text.contains("Potencia auxiliar"))
    _site(screen,Rescue.HOSPITAL,"HOSPITAL")
    _move(screen,Vector2i(3,5),Vector2i(5,5))
    _move(screen,Vector2i(5,2),Rescue.ARCHIVE)
    _site(screen,Rescue.ARCHIVE,"ARCHIVO")
    assert(screen.mission["archive_recovered"])
    screen.end_button.pressed.emit()
    _tap(screen,Rescue.SUBSTATION)
    assert(not screen.reachable.has(Vector2i(6,3)) and not screen.reachable.has(Vector2i(5,3)))
    _move(screen,Vector2i(5,5),Rescue.EVACUATION)
    _site(screen,Rescue.EVACUATION,"EVACUACIÓN")
    var completed: Dictionary = screen.mission.duplicate(true)
    assert(completed["status"] == "completed" and completed["turn"] == 3)
    assert(Rescue.available_unlocks(completed) == ["G05"] and Rescue.narrative_flags(completed).size() == 3)
    assert(screen.progress_label.text.contains("COMPLETADA") and screen.end_button.disabled and not screen.board.interactive)
    assert(Store.load(C03_ARCHIVE) == completed and Access.has_completed_c03(C03,C03_ARCHIVE))
    screen._restart_confirmed()
    assert(screen.mission == initial and Store.load(C03_ARCHIVE) == completed)
    assert(not Access.remember_c03(initial,C03_ARCHIVE))
    assert(Access.remember_c03(completed,C03_ARCHIVE))
    assert(FileAccess.get_file_as_string(C02) == prior_recon)
    assert(FileAccess.get_file_as_string(C02_ARCHIVE) == prior_archive)
    screen.queue_free()
    await process_frame
    # Menu uses default production paths; CI provides a fresh user profile.
    for path in [FirstStore.DEFAULT_PATH,ReconStore.DEFAULT_PATH,Store.DEFAULT_PATH,Access.C01_ARCHIVE,Access.C02_ARCHIVE,Access.C03_ARCHIVE]:
        assert(not FileAccess.file_exists(path) and not FileAccess.file_exists(path+".bak"))
    var menu := Menu.new()
    root.add_child(menu)
    await process_frame
    var requests: Array = []
    menu.play_chapter_requested.connect(func(id: int): requests.append(id))
    menu._select_chapter(3)
    assert(menu._play.disabled and menu._status.text.contains("COMPLETA CAPÍTULO 02"))
    menu._launch_selected()
    assert(requests.is_empty())
    assert(Access.remember_c02(won))
    menu._select_chapter(3)
    assert(not menu._play.disabled and menu._rival_name.text.contains("SIN ENEMIGOS"))
    menu._launch_selected()
    assert(requests == [3] and not FileAccess.file_exists(Store.DEFAULT_PATH))
    menu._select_chapter(4)
    menu._launch_selected()
    assert(menu._play.disabled and requests == [3])
    menu.queue_free()
    await process_frame
    DirAccess.remove_absolute(ProjectSettings.globalize_path(Access.C02_ARCHIVE))
    _cleanup()
    print("PASS C03 native rescue: real taps, physical rubble, repair order, 3-turn evacuation, optional archive, recovery and replay isolation")
    print("PASS C03 selector: gated by completed C02, C04 remains unavailable")
    quit(0)
