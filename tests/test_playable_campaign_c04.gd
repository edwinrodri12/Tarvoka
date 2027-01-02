extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignConvoyMission.gd")
const Store = preload("res://scripts/core/CampaignConvoyStore.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const RescueStore = preload("res://scripts/core/CampaignRescueStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const ReconStore = preload("res://scripts/core/CampaignReconStore.gd")
const C03 := "user://tarvoka_campaign_c03_test_c04_ui.json"
const C03_ARCHIVE := "user://tarvoka_campaign_c03_test_c04_archive.json"
const C04 := "user://tarvoka_campaign_c04_test_ui.json"
const C04_ARCHIVE := "user://tarvoka_campaign_c04_test_archive.json"

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_test")

func _cleanup() -> void:
    for path in [C03,C03_ARCHIVE,C04,C04_ARCHIVE]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

static func _rescue_step(result: Dictionary) -> Dictionary:
    assert(result["valid"])
    return result["state"]

static func _complete_c03() -> Dictionary:
    var s: Dictionary = Rescue.start()
    s = _rescue_step(Rescue.move(s,"C03_E1",Vector2i(3,3)))
    s = _rescue_step(Rescue.move(s,"C03_E2",Vector2i(4,5)))
    s = _rescue_step(Rescue.move(s,"C03_G1",Vector2i(3,5)))
    s = _rescue_step(Rescue.end_turn(s))
    s = _rescue_step(Rescue.move(s,"C03_E1",Rescue.SUBSTATION))
    s = _rescue_step(Rescue.repair_site(s,"C03_E1","substation"))
    s = _rescue_step(Rescue.move(s,"C03_E2",Rescue.HOSPITAL))
    s = _rescue_step(Rescue.repair_site(s,"C03_E2","hospital"))
    s = _rescue_step(Rescue.move(s,"C03_G1",Vector2i(5,5)))
    s = _rescue_step(Rescue.end_turn(s))
    s = _rescue_step(Rescue.move(s,"C03_G1",Rescue.EVACUATION))
    s = _rescue_step(Rescue.verify_evacuation(s,"C03_G1"))
    assert(Rescue.available_unlocks(s) == ["G05"])
    return s

func _open() -> Control:
    var packed := load("res://scenes/CampaignChapter04.tscn") as PackedScene
    assert(packed != null)
    var screen: Control = packed.instantiate()
    screen.checkpoint_path = C04
    screen.c03_path = C03
    screen.archive_path = C03_ARCHIVE
    screen.completion_path = C04_ARCHIVE
    root.add_child(screen)
    return screen

func _tap(screen: Control,cell: Vector2i) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    event.position = screen.board._center(cell)
    assert(screen.board.cell_at(event.position) == cell)
    screen.board._gui_input(event)

func _move(screen: Control,from: Vector2i,to: Vector2i) -> void:
    var prior: Dictionary = screen.mission.duplicate(true)
    _tap(screen,from)
    assert(screen.reachable.has(to) and not screen.escort_mode)
    _tap(screen,to)
    assert(screen.pending == to and not screen.confirm_button.disabled and screen.end_button.disabled)
    assert(screen.mission == prior and Store.load(C04) == prior)
    screen.confirm_button.pressed.emit()
    assert(screen.pending.x < 0 and not screen.selected.is_empty() and Store.load(C04) == screen.mission)

func _inspect(screen: Control,cell: Vector2i,caption: String) -> void:
    _tap(screen,cell)
    assert(not screen.inspect_button.disabled and screen.inspect_button.text.contains(caption))
    var prior: Dictionary = screen.mission.duplicate(true)
    screen.inspect_button.pressed.emit()
    assert(screen.mission != prior and Store.load(C04) == screen.mission)

func _escort(screen: Control,from: Vector2i,to: Vector2i) -> void:
    _tap(screen,from)
    assert(not screen.mode_button.disabled)
    screen.mode_button.pressed.emit()
    assert(screen.escort_mode and screen.board.escort_mode and screen.reachable.has(to))
    var prior: Dictionary = screen.mission.duplicate(true)
    _tap(screen,to)
    assert(screen.pending == to and screen.confirm_button.text == "ESCOLTAR" and not screen.confirm_button.disabled)
    assert(Store.load(C04) == prior and screen.mission == prior)
    screen.confirm_button.pressed.emit()
    assert(screen.mission["convoy"]["pos"] == to and not screen.escort_mode and Store.load(C04) == screen.mission)

func _test() -> void:
    _cleanup()
    assert(RescueStore.save(Rescue.start(),C03))
    var screen: Control = _open()
    await process_frame
    assert(screen.begin_button.disabled and screen.mission.is_empty())
    screen._begin()
    assert(not FileAccess.file_exists(C04))
    screen.queue_free()
    await process_frame
    assert(RescueStore.save(_complete_c03(),C03_ARCHIVE))
    var before_c03: String = FileAccess.get_file_as_string(C03)
    var before_archive: String = FileAccess.get_file_as_string(C03_ARCHIVE)
    screen = _open()
    await process_frame
    assert(not screen.begin_button.disabled and screen.mission.is_empty() and not screen.board.interactive)
    assert(screen.view["contacts"].size() == 2 and screen.view["field"]["units"].size() == 3)
    # A file arriving after the preview must be reviewed, not overwritten.
    var malformed := "{}".to_utf8_buffer()
    var invalid_file := FileAccess.open(C04,FileAccess.WRITE)
    assert(invalid_file!=null)
    invalid_file.store_buffer(malformed)
    invalid_file.close()
    screen.begin_button.pressed.emit()
    assert(screen.mission.is_empty() and screen.begin_button.text=="INICIAR DE NUEVO")
    assert(FileAccess.get_file_as_bytes(C04)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending and screen.mission.is_empty())
    screen.recovery_dialog.hide()
    screen.recovery_dialog.canceled.emit()
    screen.recovery_dialog.confirmed.emit()
    assert(not screen.recovery_dialog.pending and screen.mission.is_empty())
    assert(FileAccess.get_file_as_bytes(C04)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending)
    # Confirm the same unreadable report explicitly.
    screen.recovery_dialog.hide()
    screen.recovery_dialog.confirmed.emit()
    assert(screen.mission==M.start() and Store.load(C04)==screen.mission)
    print("PASS C04 checkpoint review: stale preview, cancellation, guarded replacement and resume")
    var initial: Dictionary = screen.mission.duplicate(true)
    assert(initial == M.start() and Store.load(C04) == initial)
    _tap(screen,Vector2i(1,3))
    _tap(screen,Vector2i(6,5))
    assert(not screen.pending_attack and screen.confirm_button.disabled)
    _tap(screen,Vector2i(3,3))
    screen.cancel_button.pressed.emit()
    assert(screen.mission == initial and Store.load(C04) == initial)
    _move(screen,Vector2i(1,3),Vector2i(3,3))
    _inspect(screen,Vector2i(3,3),"C1")
    _move(screen,Vector2i(2,2),Vector2i(5,2))
    _move(screen,Vector2i(1,5),Vector2i(3,5))
    _inspect(screen,Vector2i(3,5),"PUESTO")
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(3,3),Vector2i(6,3))
    _move(screen,Vector2i(5,2),Vector2i(7,3))
    assert(screen.inspect_button.disabled)
    _inspect(screen,Vector2i(6,3),"C2")
    _inspect(screen,Vector2i(7,3),"REGISTRO")
    screen.end_button.pressed.emit()
    var before_combat: Dictionary = screen.mission.duplicate(true)
    _move(screen,Vector2i(6,3),Vector2i(6,4))
    var after_move: Dictionary = screen.mission.duplicate(true)
    _tap(screen,Vector2i(6,5))
    assert(screen.pending_attack and screen.confirm_button.text == "ATACAR" and not screen.confirm_button.disabled)
    assert(screen.selection_label.text.contains("Contraataque máximo") and screen.end_button.disabled)
    assert(screen.mission == after_move and Store.load(C04) == after_move)
    screen.cancel_button.pressed.emit()
    assert(screen.mission == after_move)
    _tap(screen,Vector2i(6,4))
    _tap(screen,Vector2i(6,5))
    screen.confirm_button.pressed.emit()
    assert(screen.mission["field"]["units"][0]["ammo"] == after_move["field"]["units"][0]["ammo"]-1)
    assert(Store.load(C04) == screen.mission)
    # Reopen a real checkpoint before the optional combat to exercise the
    # alternative noncombat rescue path, not an in-memory state mutation.
    assert(Store.save(before_combat,C04))
    screen.queue_free()
    await process_frame
    screen = _open()
    await process_frame
    screen.begin_button.pressed.emit()
    assert(screen.mission == before_combat)
    _move(screen,Vector2i(6,3),Vector2i(6,2))
    var route: Array = [
        [Vector2i(6,4),Vector2i(6,3)],[Vector2i(6,4),Vector2i(5,3)],
        [Vector2i(6,3),Vector2i(4,3)],[Vector2i(4,2),Vector2i(3,2)],
        [Vector2i(3,3),Vector2i(2,3)],[Vector2i(2,4),Vector2i(1,4)]
    ]
    for i in range(route.size()):
        if i > 0:
            screen.end_button.pressed.emit()
        var current: Vector2i = screen.mission["field"]["units"][2]["pos"]
        if current != route[i][0]:
            _move(screen,current,route[i][0])
        _escort(screen,route[i][0],route[i][1])
    var completed: Dictionary = screen.mission.duplicate(true)
    assert(completed["turn"] == 8 and completed["status"] == "completed")
    assert(M.available_unlocks(completed) == ["G04"] and M.narrative_flags(completed).size() == 2)
    assert(screen.progress_label.text.contains("COMPLETADA") and Store.load(C04_ARCHIVE) == completed)
    screen._restart_confirmed()
    assert(screen.mission == initial and Store.load(C04_ARCHIVE) == completed)
    assert(FileAccess.get_file_as_string(C03) == before_c03)
    assert(FileAccess.get_file_as_string(C03_ARCHIVE) == before_archive)
    screen.queue_free()
    await process_frame
    assert(Access.has_completed_c04(C04,C04_ARCHIVE))
    assert(not Access.remember_c04(initial,C04_ARCHIVE))
    assert(Access.remember_c04(completed,C04_ARCHIVE))
    assert(Store.load(C04_ARCHIVE) == completed)
    # Real selector must not create or overwrite a mission before deployment.
    for path in [FirstStore.DEFAULT_PATH,ReconStore.DEFAULT_PATH,RescueStore.DEFAULT_PATH,Store.DEFAULT_PATH,
            Access.C01_ARCHIVE,Access.C02_ARCHIVE,Access.C03_ARCHIVE,Access.C04_ARCHIVE]:
        assert(not FileAccess.file_exists(path) and not FileAccess.file_exists(path+".bak"),"Use a fresh isolated profile")
    var menu := Menu.new()
    root.add_child(menu)
    await process_frame
    var requests: Array = []
    menu.play_chapter_requested.connect(func(id: int): requests.append(id))
    menu._select_chapter(4)
    assert(menu._play.disabled and menu._status.text.contains("COMPLETA CAPÍTULO 03"))
    menu._launch_selected()
    assert(requests.is_empty())
    var empty_progress: Dictionary = Access.progress_snapshot()
    assert(empty_progress["completed"].is_empty() and empty_progress["earned"].is_empty())
    assert(empty_progress["status"][1] == "available" and empty_progress["status"][4] == "locked")
    for chapter in range(2,51):
        assert(empty_progress["status"][chapter] == "locked")
    assert(Access.remember_c03(_complete_c03()))
    var progress: Dictionary = Access.progress_snapshot()
    assert(progress["completed"] == [3] and progress["earned"] == ["G05"])
    assert(progress["status"][3] == "completed" and progress["status"][4] == "available")
    menu._select_chapter(3)
    assert(menu._status.text.contains("COMPLETADO") and menu._map._buttons[2].tooltip_text.contains("completado"))
    menu._select_chapter(4)
    assert(not menu._play.disabled and menu._rival_name.text.contains("SIN IDENTIFICAR"))
    menu._launch_selected()
    assert(requests == [4] and not FileAccess.file_exists(Store.DEFAULT_PATH))
    menu._select_chapter(5)
    menu._launch_selected()
    assert(menu._play.disabled and requests == [4])
    assert(Access.remember_c04(completed))
    assert(Store.save(initial))
    progress = Access.progress_snapshot()
    assert(progress["completed"] == [3,4] and progress["earned"] == ["G05","G04"] and progress["status"][5] == "available")
    menu._select_chapter(5)
    assert(not menu._play.disabled and progress["earned_profiles"].is_empty())
    menu._launch_selected()
    assert(requests == [4,5])
    menu._select_chapter(6)
    menu._launch_selected()
    assert(menu._play.disabled and requests == [4,5])
    menu._select_chapter(4)
    assert(menu._status.text.contains("COMPLETADO") and menu._play.text.contains("REPETIR") and menu._map._buttons[3].tooltip_text.contains("completado"))
    menu.queue_free()
    await process_frame
    for path in [Access.C03_ARCHIVE,Access.C04_ARCHIVE,Store.DEFAULT_PATH]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    _cleanup()
    print("PASS campaign earned progress: archived completion survives replay; planned awards never granted")
    print("PASS C04 selector: completed C03 required, no implicit save, C05 unlocked only after C04 completion")
    print("PASS C04 native scene: earned C03 access, staged inspection/movement/combat/escort, 8-turn rescue and preserved completion")
    quit(0)
