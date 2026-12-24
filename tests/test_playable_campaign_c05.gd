extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const ReconStore = preload("res://scripts/core/CampaignReconStore.gd")
const RescueStore = preload("res://scripts/core/CampaignRescueStore.gd")
const M = preload("res://scripts/core/CampaignEvacuationMission.gd")
const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")
const Store = preload("res://scripts/core/CampaignEvacuationStore.gd")
const Convoy = preload("res://scripts/core/CampaignConvoyMission.gd")
const ConvoyStore = preload("res://scripts/core/CampaignConvoyStore.gd")
const C04 := "user://tarvoka_campaign_c04_test_c05_ui.json"
const C04_ARCHIVE := "user://tarvoka_campaign_c04_test_c05_archive.json"
const C05 := "user://tarvoka_campaign_c05_test_ui.json"
const C05_ARCHIVE := "user://tarvoka_campaign_c05_test_archive.json"

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_test")

func _cleanup() -> void:
    for path in [C04,C04_ARCHIVE,C05,C05_ARCHIVE]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

static func _step(result: Dictionary) -> Dictionary:
    assert(result["valid"])
    return result["state"]

static func _complete_c04() -> Dictionary:
    var s: Dictionary = Convoy.start()
    s = _step(Convoy.move(s,"C04_P1",Vector2i(3,3)))
    s = _step(Convoy.inspect(s,"C04_P1","truck"))
    s = _step(Convoy.move(s,"C04_G2",Vector2i(5,2)))
    s = _step(Convoy.move(s,"C04_G1",Vector2i(3,5)))
    s = _step(Convoy.end_turn(s))
    s = _step(Convoy.move(s,"C04_P1",Vector2i(6,3)))
    s = _step(Convoy.move(s,"C04_G2",Vector2i(7,3)))
    s = _step(Convoy.inspect(s,"C04_P1","last_signal"))
    s = _step(Convoy.inspect(s,"C04_G2","record"))
    s = _step(Convoy.end_turn(s))
    s = _step(Convoy.move(s,"C04_P1",Vector2i(6,2)))
    var route: Array = [
        [Vector2i(6,4),Vector2i(6,3)],[Vector2i(6,4),Vector2i(5,3)],
        [Vector2i(6,3),Vector2i(4,3)],[Vector2i(4,2),Vector2i(3,2)],
        [Vector2i(3,3),Vector2i(2,3)],[Vector2i(2,4),Vector2i(1,4)]
    ]
    for i in range(route.size()):
        if i > 0:
            s = _step(Convoy.end_turn(s))
        if s["field"]["units"][2]["pos"] != route[i][0]:
            s = _step(Convoy.move(s,"C04_G2",route[i][0]))
        s = _step(Convoy.escort(s,"C04_G2",route[i][1]))
    assert(Convoy.available_unlocks(s) == ["G04"])
    return s

func _open() -> Control:
    var packed := load("res://scenes/CampaignChapter05.tscn") as PackedScene
    assert(packed != null)
    var screen: Control = packed.instantiate()
    screen.checkpoint_path = C05
    screen.c04_path = C04
    screen.archive_path = C04_ARCHIVE
    screen.completion_path = C05_ARCHIVE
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
    assert(screen.reachable.has(to) and screen.escort_group.is_empty())
    _tap(screen,to)
    assert(screen.pending == to and not screen.confirm_button.disabled and screen.end_button.disabled)
    assert(screen.mission == prior and Store.load(C05) == prior)
    screen.confirm_button.pressed.emit()
    assert(screen.pending.x < 0 and Store.load(C05) == screen.mission)

func _capture(screen: Control,cell: Vector2i,caption: String) -> void:
    _tap(screen,cell)
    assert(not screen.site_button.disabled and screen.site_button.text.contains(caption))
    screen.site_button.pressed.emit()
    assert(Store.load(C05) == screen.mission)

func _escort(screen: Control,group: int,from: Vector2i,to: Vector2i) -> void:
    _tap(screen,from)
    var button: Button = screen.group1_button if group == 0 else screen.group2_button
    assert(not button.disabled and button.text == "CIVILES %d" % (group+1))
    button.pressed.emit()
    assert(screen.escort_group == Civil.IDS[group] and screen.board.escort_group == Civil.IDS[group])
    assert(screen.reachable.has(to))
    var before: Dictionary = screen.mission.duplicate(true)
    _tap(screen,to)
    assert(screen.pending == to and screen.confirm_button.text == "ESCOLTAR" and not screen.confirm_button.disabled)
    assert(screen.mission == before and Store.load(C05) == before)
    screen.confirm_button.pressed.emit()
    assert(screen.mission["groups"][group]["pos"] == to and screen.escort_group.is_empty() and Store.load(C05) == screen.mission)

func _test() -> void:
    _cleanup()
    assert(ConvoyStore.save(Convoy.start(),C04))
    var screen: Control = _open()
    await process_frame
    assert(screen.begin_button.disabled and screen.mission.is_empty())
    screen._begin()
    assert(not FileAccess.file_exists(C05))
    screen.queue_free()
    await process_frame
    assert(ConvoyStore.save(_complete_c04(),C04_ARCHIVE))
    var before_c04: String = FileAccess.get_file_as_string(C04)
    var before_archive: String = FileAccess.get_file_as_string(C04_ARCHIVE)
    screen = _open()
    await process_frame
    assert(not screen.begin_button.disabled and screen.mission.is_empty() and not screen.board.interactive)
    # A file arriving after the preview must be reviewed, not overwritten.
    var malformed := "{}".to_utf8_buffer()
    var invalid_file := FileAccess.open(C05,FileAccess.WRITE)
    assert(invalid_file!=null)
    invalid_file.store_buffer(malformed)
    invalid_file.close()
    screen.begin_button.pressed.emit()
    assert(screen.mission.is_empty() and screen.begin_button.text=="INICIAR DE NUEVO")
    assert(FileAccess.get_file_as_bytes(C05)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending and screen.mission.is_empty())
    screen.recovery_dialog.hide()
    screen.recovery_dialog.canceled.emit()
    screen.recovery_dialog.confirmed.emit()
    assert(not screen.recovery_dialog.pending and screen.mission.is_empty())
    assert(FileAccess.get_file_as_bytes(C05)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending)
    # A repaired checkpoint invalidates the earlier confirmation.
    assert(Store.save(M.start(),C05))
    screen.recovery_dialog.hide()
    screen.recovery_dialog.confirmed.emit()
    assert(screen.mission.is_empty() and screen.begin_button.text.contains("REANUDAR"))
    screen.begin_button.pressed.emit()
    assert(screen.mission==M.start() and Store.load(C05)==screen.mission)
    print("PASS C05 checkpoint review: stale preview, cancellation, guarded replacement and resume")
    var initial: Dictionary = screen.mission.duplicate(true)
    assert(initial == M.start() and Store.load(C05) == initial)
    assert(screen.group1_button.disabled and screen.group2_button.disabled)
    _tap(screen,Vector2i(2,3))
    _tap(screen,Vector2i(3,3))
    assert(screen.pending.x < 0 and screen.confirm_button.disabled)
    _move(screen,Vector2i(5,2),M.POSTS["north"])
    _capture(screen,M.POSTS["north"],"NORTE")
    assert(screen.group1_button.disabled and screen.group2_button.disabled)
    _move(screen,Vector2i(5,6),M.POSTS["south"])
    _capture(screen,M.POSTS["south"],"SUR")
    assert(not screen.group1_button.disabled and not screen.group2_button.disabled)
    screen.group2_button.pressed.emit()
    assert(screen.mission["route"] == "forest" and screen.objective_label.text.contains("Pausa rival"))
    assert(screen.view["obstructions"].has(Vector2i(2,4)))
    _move(screen,Vector2i(2,3),Vector2i(3,2))
    _move(screen,Vector2i(2,5),Vector2i(3,6))
    _escort(screen,0,Vector2i(3,2),Vector2i(2,3))
    _escort(screen,1,Vector2i(3,6),Vector2i(2,5))
    screen.end_button.pressed.emit()
    assert(screen.mission["pause_turn"] == 1 and screen.mission["enemy_steps"] == 0)
    var saved: Dictionary = screen.mission.duplicate(true)
    assert(Store.save(saved,C05))
    var corrupt := FileAccess.open(C05,FileAccess.WRITE)
    corrupt.store_string("{")
    corrupt.close()
    screen.queue_free()
    await process_frame
    screen = _open()
    await process_frame
    assert(screen.notice_label.text.contains("recuperable") and screen.mission.is_empty())
    screen.begin_button.pressed.emit()
    assert(screen.mission == saved)
    _move(screen,Vector2i(3,2),Vector2i(2,2))
    _move(screen,Vector2i(3,6),Vector2i(2,6))
    _escort(screen,0,Vector2i(2,2),Vector2i(1,3))
    _escort(screen,1,Vector2i(2,6),Vector2i(1,5))
    screen.end_button.pressed.emit()
    assert(screen.mission["enemy_steps"] == 1)
    _move(screen,Vector2i(2,2),Vector2i(1,2))
    _move(screen,Vector2i(2,6),Vector2i(1,6))
    _escort(screen,0,Vector2i(1,2),M.EXIT)
    assert(screen.mission["status"] == "active" and screen.progress_label.text.contains("1/2"))
    _escort(screen,1,Vector2i(1,6),M.EXIT)
    var completed: Dictionary = screen.mission.duplicate(true)
    assert(completed["status"] == "completed" and completed["turn"] == 3)
    assert(M.earned_profiles(completed) == ["G02"] and M.available_unlocks(completed).is_empty())
    assert(M.narrative_flags(completed) == ["c05_evacuacion_completa"])
    assert(screen.progress_label.text.contains("PERFIL G02") and Store.load(C05_ARCHIVE) == completed)
    screen._restart_confirmed()
    assert(screen.mission == initial and Store.load(C05_ARCHIVE) == completed)
    assert(FileAccess.get_file_as_string(C04) == before_c04)
    assert(FileAccess.get_file_as_string(C04_ARCHIVE) == before_archive)
    screen.queue_free()
    await process_frame
    assert(Access.has_completed_c05(C05,C05_ARCHIVE))
    assert(not Access.remember_c05(initial,C05_ARCHIVE))
    assert(Access.remember_c05(completed,C05_ARCHIVE))
    assert(Store.load(C05_ARCHIVE) == completed)
    for path in [FirstStore.DEFAULT_PATH,ReconStore.DEFAULT_PATH,RescueStore.DEFAULT_PATH,ConvoyStore.DEFAULT_PATH,Store.DEFAULT_PATH,
            Access.C01_ARCHIVE,Access.C02_ARCHIVE,Access.C03_ARCHIVE,Access.C04_ARCHIVE,Access.C05_ARCHIVE]:
        assert(not FileAccess.file_exists(path) and not FileAccess.file_exists(path+".bak"),"Use a fresh isolated profile")
    var menu := Menu.new()
    root.add_child(menu)
    await process_frame
    var requests: Array = []
    menu.play_chapter_requested.connect(func(id: int): requests.append(id))
    menu._select_chapter(5)
    assert(menu._play.disabled and menu._status.text.contains("COMPLETA CAPÍTULO 04"))
    menu._launch_selected()
    assert(requests.is_empty())
    assert(Access.remember_c04(_complete_c04()))
    menu._select_chapter(5)
    assert(not menu._play.disabled and menu._rival_name.text.contains("EVACUACIÓN"))
    menu._launch_selected()
    assert(requests == [5] and not FileAccess.file_exists(Store.DEFAULT_PATH))
    var progress: Dictionary = Access.progress_snapshot()
    assert(progress["completed"] == [4] and progress["earned"] == ["G04"] and progress["earned_profiles"].is_empty())
    assert(progress["status"][5] == "available" and progress["status"][6] == "locked")
    assert(Access.remember_c05(completed))
    assert(Store.save(initial))
    progress = Access.progress_snapshot()
    assert(progress["completed"] == [4,5] and progress["earned"] == ["G04"] and progress["earned_profiles"] == ["G02"])
    menu._select_chapter(5)
    assert(menu._status.text.contains("COMPLETADO") and menu._map._buttons[4].tooltip_text.contains("completado"))
    menu._select_chapter(6)
    assert(not menu._play.disabled and progress["status"][6] == "available")
    menu._launch_selected()
    assert(requests == [5,6])
    menu._select_chapter(7)
    menu._launch_selected()
    assert(menu._play.disabled and requests == [5,6])
    menu.queue_free()
    await process_frame
    for path in [Access.C04_ARCHIVE,Access.C05_ARCHIVE,Store.DEFAULT_PATH]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    _cleanup()
    print("PASS C05 selector: earned C04 gate, G02 profile separate from families, replay archive, C06 unlocked only after C05 completion")
    print("PASS C05 native scene: earned C04 access, two captures, forest decision, separate escorts, announced pause, recovery and durable urban profile")
    quit(0)
