extends SceneTree
# QA-only native reference. Real Android must independently replay the
# same touch sequence on the unmodified, previously certified APK.
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Iso = preload("res://scripts/ui/IsoProjection.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const SafeRect = preload("res://scripts/ui/MobileSafeRect.gd")
const AUTO = "user://tarvoka_autosave_v1.json"
const MANUAL = "user://tarvoka_battle_v1.json"
const PREFS = "user://tarvoka_display_preferences_v1.cfg"
const A := Vector2i(1,2)
const AD := Vector2i(2,2)
const B := Vector2i(1,5)
const BD := Vector2i(2,5)
var phase := "initialization"

func _stage(name: String) -> void:
    phase = name
    print("QA pending stage: " + phase)

func _watchdog() -> void:
    push_error("Pending-order reference watchdog at " + phase)
    quit(1)

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(8):
        await process_frame
    await create_timer(0.45).timeout

func _normalized(p: Vector2) -> Array:
    var viewport: Rect2 = root.get_visible_rect()
    assert(viewport.has_point(p))
    var ratio: Vector2 = (p-viewport.position)/viewport.size
    return [ratio.x,ratio.y]

func _button(button: Button) -> Array:
    assert(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled)
    var bounds: Rect2 = button.get_global_rect()
    assert(root.get_visible_rect().encloses(bounds) and bounds.size.x>=44 and bounds.size.y>=44)
    return _normalized(bounds.get_center())

func _touch(screen: Control, cell: Vector2i) -> Array:
    var board: Control = screen.board
    assert(board.iso_enabled and board.is_visible_in_tree())
    var point: Vector2 = Iso.center(cell,board.size,board.iso_zoom,board.iso_pan,board.map_dimensions())
    assert(board.screen_cell(point)==cell)
    var normalized: Array = _normalized(board.get_global_transform_with_canvas()*point)
    for pressed in [true,false]:
        var event := InputEventScreenTouch.new()
        event.index=0
        event.position=point
        event.pressed=pressed
        board._gui_input(event)
    return normalized

func _unit(state: Dictionary, id: String) -> Dictionary:
    for unit in state["units"]:
        if unit["id"]==id:
            return unit
    return {}

func _expected_move(screen: Control, id: String, cell: Vector2i) -> Dictionary:
    var result: Dictionary=Session.move(screen.board.state,id,cell)
    assert(result.get("valid",false),"Expected legal move for "+id)
    return result["state"]

func _assert_committed(screen: Control, expected: Dictionary, id: String, cell: Vector2i) -> void:
    var unit: Dictionary=_unit(screen.board.state,id)
    print("QA committed unit: ",id," pos=",unit.get("pos")," moved=",unit.get("moved")," pending=",screen.board.pending_order," message=",screen.board.message)
    assert(not unit.is_empty() and unit["pos"]==cell and bool(unit.get("moved",false)),"Native move did not commit for "+id)
    assert(screen.board.pending_order.is_empty(),"Pending order survived commit")
    assert(screen.board.state==expected,"Native commit differs from authoritative move")
    assert(Codec.encode(screen.board.state)==Codec.encode(expected),"Portable state differs from authoritative move")

func _snapshot(screen: Control) -> Dictionary:
    var raw: String = Codec.encode(screen.board.state)
    var state: Variant = JSON.parse_string(raw)
    assert(state is Dictionary and state["winner"]==-1 and state["faction"]==0)
    return state

func _assert_save(screen: Control, expected: Dictionary, raw: String) -> void:
    assert(_snapshot(screen)==expected)
    assert(SaveStore.load(AUTO)==screen.board.state)
    assert(FileAccess.get_file_as_string(AUTO)==raw)
    assert(not FileAccess.file_exists(MANUAL))

func _slot_bytes() -> Dictionary:
    var snapshot := {}
    for path in [AUTO,AUTO+".bak",AUTO+".tmp",MANUAL,MANUAL+".bak",MANUAL+".tmp",PREFS]:
        snapshot[path] = {"exists":FileAccess.file_exists(path),
            "bytes":FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()}
    return snapshot

func _pending(screen: Control, id: String, dest: Vector2i) -> void:
    assert(screen.board.selected_id==id)
    assert(screen.board.pending_order=={"unit_id":id,"cell":dest,"kind":"move","target_id":""})
    assert(screen.immersive_battle_hud.order_panel.is_visible_in_tree())

func _setup(scene: PackedScene) -> Control:
    var screen: Control = scene.instantiate()
    root.add_child(screen)
    screen._set_compact_hud(true)
    screen.board.set_isometric(true)
    screen.board.set_ai_detailed(false)
    screen._show_home_menu()
    return screen

func _run() -> void:
    create_timer(45.0).timeout.connect(_watchdog)
    _stage("profile")
    assert(Profile.begin([AUTO,MANUAL,PREFS]))
    var target: String = OS.get_environment("TARVOKA_PENDING_REFERENCE")
    assert(target.is_absolute_path() and not FileAccess.file_exists(target))
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var scene: PackedScene=load("res://scenes/Main.tscn")
    _stage("setup")
    var screen: Control=_setup(scene)
    await _settle()
    assert(root.get_visible_rect().size.is_equal_approx(Vector2(1520,720)))
    var points := {}
    if OS.get_environment("TARVOKA_QA_SAFE_MENU") == "1":
        var safe: Rect2=SafeRect.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),root.get_visible_rect())
        assert(screen.apply_safe_menu_viewport_rect(safe))
        await _settle()
        assert(safe.encloses(screen.home_menu.primary_buttons["Continuar"].get_global_rect()))
    _stage("enter-battle")
    points["home"]=_button(screen.home_menu.primary_buttons["Continuar"])
    screen.home_menu.primary_buttons["Continuar"].pressed.emit()
    await _settle()
    if OS.get_environment("TARVOKA_QA_SAFE_HUD") == "1":
        var projected: Rect2 = SafeRect.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),root.get_visible_rect())
        assert(screen.immersive_battle_hud.apply_safe_viewport_rect(projected))
        await _settle()
        assert(projected.encloses(screen.immersive_battle_hud.end_turn_button.get_global_rect()))
    _stage("first-turn")
    points["end_initial"]=_button(screen.immersive_battle_hud.end_turn_button)
    screen.immersive_battle_hud.end_turn_button.pressed.emit()
    await _settle()
    var baseline: Dictionary=_snapshot(screen)
    var baseline_bytes: String=FileAccess.get_file_as_string(AUTO)
    _assert_save(screen,baseline,baseline_bytes)
    assert(screen.board.require_order_confirmation and screen.board.selected_id=="")
    _stage("select-a")
    points["select_a"]=_touch(screen,A)
    await _settle()
    assert(screen.board.selected_id=="A" and screen.board.pending_order.is_empty())
    _assert_save(screen,baseline,baseline_bytes)
    _stage("preview-a")
    points["preview_a"]=_touch(screen,AD)
    await _settle()
    _pending(screen,"A",AD)
    _assert_save(screen,baseline,baseline_bytes)
    _stage("cancel-a")
    points["cancel_a"]=_button(screen.immersive_battle_hud.order_cancel)
    screen.immersive_battle_hud.order_cancel.pressed.emit()
    await _settle()
    assert(screen.board.selected_id=="A" and screen.board.pending_order.is_empty())
    _assert_save(screen,baseline,baseline_bytes)
    # Exercise native Back with a real legal order as well as the legacy
    # on-screen cancel. Keep the exported touch reference schema unchanged.
    _stage("native-back-a")
    var slots_before: Dictionary = _slot_bytes()
    _touch(screen,AD)
    await _settle()
    _pending(screen,"A",AD)
    _assert_save(screen,baseline,baseline_bytes)
    var prior_quit: bool = quit_on_go_back
    screen._acquire_system_back()
    assert(not quit_on_go_back)
    screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    await _settle()
    assert(not screen._system_back_queued)
    assert(screen.board.selected_id=="A" and screen.board.pending_order.is_empty())
    assert(not screen.immersive_battle_hud.order_panel.is_visible_in_tree())
    assert(screen.board.is_visible_in_tree() and not screen.command_menu.visible)
    _assert_save(screen,baseline,baseline_bytes)
    assert(_slot_bytes()==slots_before,"Native Back changed a save or preference file")
    screen._release_system_back()
    assert(quit_on_go_back==prior_quit)
    print("PASS native Back legal order: single cancel, selection preserved, all save bytes unchanged")
    _stage("restage-a")
    points["restage_a"]=_touch(screen,AD)
    await _settle()
    _pending(screen,"A",AD)
    _assert_save(screen,baseline,baseline_bytes)
    # Host inserts an actual HOME/resume here; the reference only supplies
    # the expected committed state if the next tap confirms the exact order.
    _stage("confirm-a")
    var expected_a: Dictionary=_expected_move(screen,"A",AD)
    points["confirm_a"]=_touch(screen,AD)
    await _settle()
    _assert_committed(screen,expected_a,"A",AD)
    var after_a: Dictionary=_snapshot(screen)
    assert(after_a!=baseline,"Portable state unchanged after A")
    var a_bytes: String=FileAccess.get_file_as_string(AUTO)
    _assert_save(screen,after_a,a_bytes)
    _stage("select-b")
    points["select_b"]=_touch(screen,B)
    await _settle()
    assert(screen.board.selected_id=="B" and screen.board.pending_order.is_empty())
    _stage("preview-b")
    points["preview_b"]=_touch(screen,BD)
    await _settle()
    _pending(screen,"B",BD)
    _assert_save(screen,after_a,a_bytes)
    # Cold restore must discard the ephemeral selection and pending order.
    screen.queue_free()
    await process_frame
    _stage("cold-recreate")
    screen=_setup(scene)
    await _settle()
    _assert_save(screen,after_a,a_bytes)
    assert(screen.board.selected_id=="" and screen.board.pending_order.is_empty())
    if OS.get_environment("TARVOKA_QA_SAFE_MENU") == "1":
        var safe: Rect2=SafeRect.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),root.get_visible_rect())
        assert(screen.apply_safe_menu_viewport_rect(safe))
        await _settle()
        assert(safe.encloses(screen.home_menu.primary_buttons["Continuar"].get_global_rect()))
    _stage("cold-enter")
    points["home_cold"]=_button(screen.home_menu.primary_buttons["Continuar"])
    screen.home_menu.primary_buttons["Continuar"].pressed.emit()
    await _settle()
    if OS.get_environment("TARVOKA_QA_SAFE_HUD") == "1":
        var projected: Rect2 = SafeRect.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),root.get_visible_rect())
        assert(screen.immersive_battle_hud.apply_safe_viewport_rect(projected))
        await _settle()
    _stage("cold-unselected")
    points["unselected_b_dest"]=_touch(screen,BD)
    await _settle()
    assert(screen.board.selected_id=="" and screen.board.pending_order.is_empty())
    _assert_save(screen,after_a,a_bytes)
    _stage("cold-select-b")
    points["select_b_cold"]=_touch(screen,B)
    await _settle()
    assert(screen.board.selected_id=="B" and screen.board.pending_order.is_empty())
    _stage("cold-restage-b")
    points["restage_b"]=_touch(screen,BD)
    await _settle()
    _pending(screen,"B",BD)
    _assert_save(screen,after_a,a_bytes)
    _stage("cold-confirm-b")
    var expected_b: Dictionary=_expected_move(screen,"B",BD)
    points["confirm_b"]=_touch(screen,BD)
    await _settle()
    _assert_committed(screen,expected_b,"B",BD)
    var after_b: Dictionary=_snapshot(screen)
    assert(after_b!=after_a,"Portable state unchanged after B")
    assert(_unit(after_b,"A")==_unit(after_a,"A"),"B modified unit A")
    _assert_save(screen,after_b,FileAccess.get_file_as_string(AUTO))
    assert(screen.board.pending_order.is_empty())
    _stage("receipt")
    var file := FileAccess.open(target,FileAccess.WRITE)
    assert(file!=null)
    file.store_string(JSON.stringify({"schema":1,"canvas":[1520,720],"physical":[2280,1080],
        "points":points,"baseline":baseline,"after_a":after_a,"after_b":after_b}))
    file.close()
    screen.queue_free()
    await process_frame
    assert(Profile.finish())
    print("PASS pending order reference: cancellation, two real moves, uncommitted cold reset and save parity")
    quit(0)
