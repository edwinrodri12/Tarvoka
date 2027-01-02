extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Screen = preload("res://scripts/ui/CampaignChapter02.gd")
const Mission = preload("res://scripts/core/CampaignReconMission.gd")
const Store = preload("res://scripts/core/CampaignReconStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const First = preload("res://scripts/core/CampaignMission.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")

const C01 := "user://tarvoka_campaign_c01_test_c02.json"
const C02 := "user://tarvoka_campaign_c02_test_ui.json"
const ARCHIVE := "user://tarvoka_campaign_c01_test_archive.json"
const COMPLETION := "user://tarvoka_campaign_c02_test_archive.json"
const SK := "user://tarvoka_battle_test_recon.json"

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_test")

func _cleanup() -> void:
    for path in [C01,C02,ARCHIVE,COMPLETION,SK]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func _open() -> Control:
    var screen := Screen.new()
    screen.checkpoint_path = C02
    screen.c01_path = C01
    screen.archive_path = ARCHIVE
    screen.completion_path = COMPLETION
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
    var before: Dictionary = screen.mission.duplicate(true)
    _tap(screen,from)
    assert(screen.reachable.has(to))
    _tap(screen,to)
    assert(screen.pending == to and not screen.confirm_button.disabled and screen.end_button.disabled)
    assert(screen.mission == before and Store.load(C02) == before)
    screen.confirm_button.pressed.emit()
    assert(screen.mission != before and Store.load(C02) == screen.mission)
    assert(screen.pending.x < 0 and screen.confirm_button.disabled)

func _test() -> void:
    _cleanup()
    var first: Dictionary = First.start_c01()
    assert(FirstStore.save(first,C01))
    assert(SaveStore.save(first["battle"],SK))
    var sk_before: String = FileAccess.get_file_as_string(SK)
    assert(not Access.can_start_c02(C01,C02,ARCHIVE))
    var locked: Control = _open()
    await process_frame
    assert(locked.begin_button.disabled and locked.mission.is_empty())
    locked._begin()
    assert(not FileAccess.file_exists(C02))
    locked.queue_free()
    await process_frame

    # Complete the actual C01 objective before archiving the unlock.
    var field: Dictionary = first["battle"].duplicate(true)
    field["units"][0]["pos"] = Vector2i(4,2)
    field["units"][1]["pos"] = Vector2i(5,5)
    var blue: Dictionary = Session.end_turn(field)
    assert(blue["valid"])
    var held: Dictionary = First.after_phase(first,blue["state"],0)
    var red: Dictionary = Session.end_turn(blue["state"])
    assert(red["valid"])
    var won: Dictionary = First.after_phase(held,red["state"],1)
    assert(First.available_unlocks(won) == ["G01"])
    assert(not Access.remember_c01(first,ARCHIVE))
    assert(FirstStore.save(won,C01) and Access.remember_c01(won,ARCHIVE))
    assert(Access.remember_c01(won,ARCHIVE))
    assert(FirstStore.save(first,C01))
    assert(Access.can_start_c02(C01,C02,ARCHIVE))
    var first_before: String = FileAccess.get_file_as_string(C01)
    var archive_before: String = FileAccess.get_file_as_string(ARCHIVE)
    var screen: Control = _open()
    await process_frame
    assert(screen.mission.is_empty() and not screen.begin_button.disabled)
    assert(screen.view["neutral"].is_empty() and not screen.board.interactive)
    assert(not FileAccess.file_exists(C02))
    # A file arriving after the preview must be reviewed, not overwritten.
    var malformed := "{}".to_utf8_buffer()
    var invalid_file := FileAccess.open(C02,FileAccess.WRITE)
    assert(invalid_file!=null)
    invalid_file.store_buffer(malformed)
    invalid_file.close()
    screen.begin_button.pressed.emit()
    assert(screen.mission.is_empty() and screen.begin_button.text=="INICIAR DE NUEVO")
    assert(FileAccess.get_file_as_bytes(C02)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending and screen.mission.is_empty())
    screen.recovery_dialog.hide()
    screen.recovery_dialog.canceled.emit()
    screen.recovery_dialog.confirmed.emit()
    assert(not screen.recovery_dialog.pending and screen.mission.is_empty())
    assert(FileAccess.get_file_as_bytes(C02)==malformed)
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending)
    # A different unreadable file can have the same decode report and size.
    var different := "[]".to_utf8_buffer()
    invalid_file = FileAccess.open(C02, FileAccess.WRITE)
    assert(invalid_file != null)
    invalid_file.store_buffer(different)
    invalid_file.close()
    screen.recovery_dialog.hide()
    screen.recovery_dialog.confirmed.emit()
    assert(screen.mission.is_empty() and FileAccess.get_file_as_bytes(C02) == different)
    assert(screen.notice_label.text.contains("guardado cambió"))
    screen.begin_button.pressed.emit()
    assert(screen.recovery_dialog.pending)
    # Confirm the same unreadable report explicitly.
    screen.recovery_dialog.hide()
    screen.recovery_dialog.confirmed.emit()
    assert(screen.mission==Mission.start() and Store.load(C02)==screen.mission)
    print("PASS C02 checkpoint review: stale preview, cancellation, guarded replacement and resume")
    assert(screen.board.interactive and Mission.valid(screen.mission))
    assert(Store.load(C02) == screen.mission)
    var initial: Dictionary = screen.mission.duplicate(true)
    _tap(screen,Vector2i(1,3))
    _tap(screen,Vector2i(9,5))
    assert(screen.pending.x < 0 and screen.mission == initial and screen.view["neutral"].is_empty())
    _tap(screen,Vector2i(4,3))
    assert(not screen.confirm_button.disabled)
    screen.cancel_button.pressed.emit()
    assert(screen.mission == initial and screen.selected.is_empty())
    _move(screen,Vector2i(1,3),Vector2i(4,3))
    assert(screen.view["neutral"].size() == 1)
    _move(screen,Vector2i(1,5),Vector2i(4,4))
    screen.end_button.pressed.emit()
    assert(screen.mission["turn"] == 2 and Store.load(C02) == screen.mission)
    _move(screen,Vector2i(4,3),Vector2i(5,2))
    var saved: Dictionary = screen.mission.duplicate(true)
    assert(saved["confirmed"] == ["R1"] and screen.extract_button.disabled)
    screen.queue_free()
    await process_frame
    screen = _open()
    await process_frame
    assert(screen.mission.is_empty() and screen.begin_button.text.contains("REANUDAR"))
    assert(Store.load(C02) == saved)
    screen.begin_button.pressed.emit()
    assert(screen.mission == saved and screen.dialogue_label.text.contains("Contactos"))
    _move(screen,Vector2i(4,4),Vector2i(7,4))
    assert(screen.mission["confirmed"] == ["R1","R2"] and screen.extract_button.disabled)
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(5,2),Vector2i(3,3))
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(3,3),Vector2i(1,4))
    assert(not screen.extract_button.disabled)
    screen.extract_button.pressed.emit()
    assert(screen.mission["status"] == "completed" and Mission.available_unlocks(screen.mission) == ["G03"])
    assert(Access.has_completed_c02(C02,COMPLETION))
    assert(Store.load(COMPLETION) == screen.mission)
    assert(screen.progress_label.text.contains("COMPLETADA") and screen.end_button.disabled and not screen.board.interactive)
    assert(Store.load(C02) == screen.mission)
    assert(screen.mission["events_seen"] == ["contact","records","extraction"])
    var completed: Dictionary = screen.mission.duplicate(true)
    screen.queue_free()
    await process_frame
    # Replay slot has backup of pre-extraction; preserve completion as backup
    # after one further save and recover it from a truncated primary.
    assert(Store.save(completed,C02))
    var corrupt := FileAccess.open(C02,FileAccess.WRITE)
    corrupt.store_string("{")
    corrupt.close()
    var report: Dictionary = Store.load_report(C02)
    assert(report["recovered"] and report["state"] == completed)
    screen = _open()
    await process_frame
    assert(screen.notice_label.text.contains("recuperable"))
    screen.begin_button.pressed.emit()
    assert(screen.mission == completed and screen.progress_label.text.contains("COMPLETADA"))
    screen._restart_confirmed()
    assert(screen.mission == initial and Store.load(C02) == initial)
    assert(Store.load(COMPLETION) == completed and Access.has_completed_c02(C02,COMPLETION))
    assert(not Access.remember_c02(initial,COMPLETION))
    var archive_c02_before: String = FileAccess.get_file_as_string(COMPLETION)
    assert(Access.remember_c02(completed,COMPLETION))
    assert(FileAccess.get_file_as_string(COMPLETION) == archive_c02_before)
    assert(Store.load(C02+".bak").is_empty()) # public path guard
    assert(not Store.save(completed,C01) and not Store.save(completed,SK))
    assert(not Store.save(completed,"user://tarvoka_campaign_c02_../other.json"))
    assert(not Store.save(completed,"user://tarvoka_campaign_c02_.json"))
    assert(FileAccess.get_file_as_string(C01) == first_before)
    assert(FileAccess.get_file_as_string(ARCHIVE) == archive_before)
    assert(FileAccess.get_file_as_string(SK) == sk_before)
    screen.queue_free()
    await process_frame
    # Test the actual menu guard in a clean CI profile. Never overwrite an
    # existing player's default checkpoints when this test is run manually.
    for path in [FirstStore.DEFAULT_PATH,Store.DEFAULT_PATH,Access.C01_ARCHIVE,Access.C02_ARCHIVE]:
        assert(not FileAccess.file_exists(path) and not FileAccess.file_exists(path+".bak"),"Use a fresh XDG_DATA_HOME for the menu test")
    var menu := Menu.new()
    root.add_child(menu)
    await process_frame
    menu._select_chapter(2)
    assert(menu._play.disabled and menu._status.text.contains("BLOQUEADO"))
    var requests: Array = []
    menu.play_chapter_requested.connect(func(id: int): requests.append(id))
    menu._launch_selected()
    assert(requests.is_empty())
    assert(Access.remember_c01(won))
    menu._select_chapter(2)
    assert(not menu._play.disabled and menu._rival_name.text == "CONTACTOS NEUTRALES")
    menu._launch_selected()
    assert(requests == [2] and not FileAccess.file_exists(Store.DEFAULT_PATH))
    menu._select_chapter(3)
    menu._launch_selected()
    assert(menu._play.disabled and requests == [2])
    menu.queue_free()
    await process_frame
    DirAccess.remove_absolute(ProjectSettings.globalize_path(Access.C01_ARCHIVE))
    _cleanup()
    print("PASS C02 completion archive: durable G03 after replay, invalid awards rejected, idempotent save")
    print("PASS C02 selector: locked before C01, unlocked after completion, C03 remains unavailable")
    print("PASS C02 playable UI: gated briefing, real taps, confirm/cancel, 4-turn extraction, resume, recovery and isolated saves")
    quit(0)
