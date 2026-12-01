extends SceneTree

const M = preload("res://scripts/core/CampaignLogisticsMission.gd")
const Store = preload("res://scripts/core/CampaignLogisticsStore.gd")
const Evac = preload("res://scripts/core/CampaignEvacuationMission.gd")
const EvacStore = preload("res://scripts/core/CampaignEvacuationStore.gd")
const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")
const C05 := "user://tarvoka_campaign_c05_test_c06_ui.json"
const C05_ARCHIVE := "user://tarvoka_campaign_c05_test_c06_archive.json"
const C06 := "user://tarvoka_campaign_c06_test_ui.json"
const C06_ARCHIVE := "user://tarvoka_campaign_c06_test_archive.json"

func _initialize() -> void:
    call_deferred("_test")

func _cleanup() -> void:
    for path in [C05,C05_ARCHIVE,C06,C06_ARCHIVE]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func _step(result: Dictionary) -> Dictionary:
    assert(result["valid"])
    return result["state"]

func _complete_c05() -> Dictionary:
    var s: Dictionary = Evac.start()
    s = _step(Evac.move(s,"C05_N",Evac.POSTS["north"]))
    s = _step(Evac.capture(s,"C05_N","north"))
    s = _step(Evac.move(s,"C05_S",Evac.POSTS["south"]))
    s = _step(Evac.capture(s,"C05_S","south"))
    s = _step(Evac.choose_route(s,"road"))
    s = _step(Evac.escort(s,Civil.IDS[0],"C05_G",Vector2i(2,4)))
    s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",Vector2i(3,4)))
    s = _step(Evac.end_turn(s))
    s = _step(Evac.escort(s,Civil.IDS[0],"C05_G",Evac.EXIT))
    s = _step(Evac.move(s,"C05_R",Vector2i(3,5)))
    s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",Vector2i(2,4)))
    s = _step(Evac.end_turn(s))
    s = _step(Evac.move(s,"C05_R",Vector2i(2,5)))
    s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",Evac.EXIT))
    assert(Evac.earned_profiles(s) == ["G02"])
    return s

func _open() -> Control:
    var packed := load("res://scenes/CampaignChapter06.tscn") as PackedScene
    assert(packed != null)
    var screen: Control = packed.instantiate()
    screen.checkpoint_path = C06
    screen.c05_path = C05
    screen.archive_path = C05_ARCHIVE
    screen.completion_path = C06_ARCHIVE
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
    assert(screen.reachable.has(to) and not screen.supply_mode)
    _tap(screen,to)
    assert(screen.pending == to and not screen.confirm_button.disabled and screen.end_button.disabled)
    assert(screen.mission == prior and Store.load(C06) == prior)
    if screen.selected == M.TRUCK:
        assert(screen.selection_label.text.contains("Regreso mín."))
    screen.confirm_button.pressed.emit()
    assert(screen.pending.x < 0 and Store.load(C06) == screen.mission)

func _stage_delivery(screen: Control,from: Vector2i,to: Vector2i,id: String) -> void:
    _tap(screen,from)
    assert(not screen.mode_button.disabled)
    screen.mode_button.pressed.emit()
    assert(screen.supply_mode and screen.board.supply_mode and screen.reachable.has(to))
    var prior: Dictionary = screen.mission.duplicate(true)
    _tap(screen,to)
    assert(screen.pending_supply == id and screen.pending == to and screen.confirm_button.text == "ENTREGAR")
    assert(not screen.confirm_button.disabled and screen.end_button.disabled)
    assert(screen.selection_label.text.contains("Transferir:"))
    assert(screen.mission == prior and Store.load(C06) == prior)

func _deliver(screen: Control,from: Vector2i,to: Vector2i,id: String) -> void:
    _stage_delivery(screen,from,to,id)
    screen.confirm_button.pressed.emit()
    assert(id in screen.mission["delivered"] and Store.load(C06) == screen.mission and not screen.supply_mode)

func _test() -> void:
    _cleanup()
    assert(EvacStore.save(Evac.start(),C05))
    var screen: Control = _open()
    await process_frame
    assert(screen.begin_button.disabled and screen.mission.is_empty())
    screen._begin()
    assert(not FileAccess.file_exists(C06))
    screen.queue_free()
    await process_frame
    assert(EvacStore.save(_complete_c05(),C05_ARCHIVE))
    var before_c05: String = FileAccess.get_file_as_string(C05)
    var before_archive: String = FileAccess.get_file_as_string(C05_ARCHIVE)
    screen = _open()
    await process_frame
    assert(not screen.begin_button.disabled and screen.mission.is_empty() and not screen.board.interactive)
    assert(screen.prior_context_label.visible and screen.prior_context_label.text.contains("quedó abierta"))
    screen.begin_button.pressed.emit()
    var initial: Dictionary = screen.mission.duplicate(true)
    assert(initial == M.start() and Store.load(C06) == initial)
    assert(screen.progress_label.text.contains("26") and screen.objective_label.text.contains("Carga: 7"))
    _tap(screen,M.BASE)
    _tap(screen,Vector2i(5,4))
    assert(screen.selection_label.text.contains("alcance rival") and screen.pending == Vector2i(5,4))
    screen.cancel_button.pressed.emit()
    assert(screen.mission == initial and Store.load(C06) == initial)
    _move(screen,Vector2i(2,4),Vector2i(5,4))
    _tap(screen,Vector2i(6,4))
    assert(screen.pending_attack and screen.confirm_button.text == "ATACAR" and not screen.confirm_button.disabled)
    var before: Dictionary = screen.mission.duplicate(true)
    screen.cancel_button.pressed.emit()
    assert(screen.mission == before and Store.load(C06) == before)
    screen._restart_confirmed()
    assert(screen.mission == initial)
    _move(screen,M.BASE,Vector2i(4,3))
    _stage_delivery(screen,Vector2i(4,3),M.SITES[M.RECIPIENTS[0]],M.RECIPIENTS[0])
    screen.cancel_button.pressed.emit()
    assert(screen.mission["delivered"].is_empty())
    _deliver(screen,Vector2i(4,3),M.SITES[M.RECIPIENTS[0]],M.RECIPIENTS[0])
    assert(screen.copy_button.disabled and not screen.priority_button.disabled and screen.copy_button.is_visible_in_tree())
    screen.end_button.pressed.emit()
    assert(not screen.copy_button.disabled)
    screen.copy_button.pressed.emit()
    assert(screen.mission["decision"] == "copied" and screen.mission["field"]["units"][0]["acted"])
    var saved: Dictionary = screen.mission.duplicate(true)
    assert(Store.save(saved,C06))
    var corrupt := FileAccess.open(C06,FileAccess.WRITE)
    corrupt.store_string("{")
    corrupt.close()
    screen.queue_free()
    await process_frame
    screen = _open()
    await process_frame
    assert(screen.notice_label.text.contains("recuperada") and screen.mission.is_empty())
    screen.begin_button.pressed.emit()
    assert(screen.mission == saved)
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(4,3),Vector2i(7,3))
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(7,3),Vector2i(8,4))
    _deliver(screen,Vector2i(8,4),M.SITES[M.RECIPIENTS[1]],M.RECIPIENTS[1])
    assert(screen.mission["status"] == "active" and screen.objective_label.text.contains("Entregas: 2/2"))
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(8,4),Vector2i(5,5))
    screen.end_button.pressed.emit()
    _move(screen,Vector2i(5,5),M.BASE)
    var completed: Dictionary = screen.mission.duplicate(true)
    assert(completed["status"] == "completed" and completed["turn"] == 6)
    assert(completed["field"]["units"][0]["fuel"] == 12 and M.available_unlocks(completed) == ["G16"])
    assert(M.narrative_flags(completed) == ["c06_entregas_completadas","c06_documentos_duplicados"])
    assert(screen.progress_label.text.contains("G16") and Store.load(C06_ARCHIVE) == completed)
    screen._restart_confirmed()
    assert(screen.mission == initial and Store.load(C06_ARCHIVE) == completed)
    assert(FileAccess.get_file_as_string(C05) == before_c05)
    assert(FileAccess.get_file_as_string(C05_ARCHIVE) == before_archive)
    screen.queue_free()
    await process_frame
    _cleanup()
    print("PASS C06 native scene: earned C05 access, fuel and hostile warnings, staged service/combat, document decision, recovery and G16 archive")
    quit(0)
