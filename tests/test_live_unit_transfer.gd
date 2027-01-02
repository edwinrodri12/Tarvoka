extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const View = preload("res://scripts/ui/Battle3DMapView.gd")
const Transfer = preload("res://scripts/ui/BattleUnitTransfer3D.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _model(view: Control, id: String) -> Node3D:
    return view._scene.get_node_or_null("Unidad3D_"+id)

func _run() -> void:
    var board := Board.new()
    board.autosave_enabled = false
    board.ai_enabled = false
    root.add_child(board)
    var view := View.new()
    root.add_child(view)
    var terrain: Array = Scenarios.terrain(0)
    for row in terrain:
        row.fill("plain")
    var army: Array = []
    var slot := 0
    for role in Transfer.ROLES:
        if role == "engineer":
            continue
        army.append(Roles.make_unit(role,0,Vector2i(slot/6,slot%6+1),role))
        slot += 1
    army.insert(2,Roles.make_unit("E",0,Vector2i(5,5),"engineer"))
    army.append(Roles.make_unit("X",1,Vector2i(9,7),"tank"))
    board.state = Session.start(army,terrain)
    board.selected_id = ""
    board.battery_saver = true
    assert(view.open_from_board(board,false))
    var roots := {}
    for unit in army:
        roots[unit.id] = _model(view,unit.id)
        assert(roots[unit.id]!=null)
    var guard: Node3D = roots.line
    var guard_pose: Transform3D = guard.transform
    var guard_parts := {}
    for part in guard.find_children("*","MeshInstance3D",true,false):
        if part.mesh == null: # In the ready-made ones it is drawn by the body.
            continue
        guard_parts[guard.get_path_to(part)] = {
            "geometry":part.mesh.get_aabb(), "pose":part.transform, "visible":part.visible,
            "material":part.get_active_material(0)
        }
    assert(not guard_parts.is_empty() and not Transfer.Cache._templates.keys().any(func(key): return str(key).begins_with("line|"))) # Battery saver: never cached.
    var original: Transform3D = roots.scout.transform
    var engineer: Node3D = roots.E
    var snapshot: Dictionary = board.state.duplicate(true)
    var before: Dictionary = view._scene.get_meta("render_stats").units
    board.selected_id = "scout"
    view._refresh_from_board()
    assert(snapshot == board.state and is_instance_valid(engineer))
    var after: Dictionary = view._scene.get_meta("render_stats").units
    assert(after.visible == before.visible and after.native_models == before.native_models)
    assert(after.reused_models == Transfer.ROLES.size()+1)
    print("TRANSFER warm=",after.reused_models," cold_us=",before.role_build_us," warm_us=",after.role_build_us)
    assert(_model(view,"E") == engineer)
    for role in Transfer.ROLES:
        if role != "engineer":
            assert(_model(view,role) == roots[role])
    assert(roots.scout.transform.is_equal_approx(original) and roots.scout.get_meta("selected"))
    assert(guard == _model(view,"line") and guard.transform.is_equal_approx(guard_pose))
    for path in guard_parts:
        var part: MeshInstance3D = guard.get_node(path)
        var snapshot_part: Dictionary = guard_parts[path]
        assert(part.mesh.get_aabb() == snapshot_part.geometry and part.visible == snapshot_part.visible)
        assert(part.transform.is_equal_approx(snapshot_part.pose))
        assert(part.get_active_material(0) == snapshot_part.material)
    assert(_model(view,"E").get_meta("tarvoka_infantry_ground_contact",false))
    for id in ["attack_heli","uav_recon"]:
        assert(roots[id].find_children("SombraAereaEnCasilla*","Sprite3D",true,false).size()==1)
    assert(roots.bulwark.get_meta("equipment_role")=="bulwark")
    var aa: Node3D = roots.mobile_aa
    var aa_actions := view._scene.get_node("G13V70_AccionesBatalla") as Transfer.G13Actions
    assert(aa.get_meta("tarvoka_g13_game_role") == "mobile_aa")
    assert(aa_actions.play("mobile_aa", "attack", aa.position, Vector2i(1,0)))
    aa_actions.set_process(false)
    aa_actions.advance(0.33)
    assert(aa.has_meta(Transfer.G13Actions.FLAG) and aa_actions.active())
    # Movement, damage, an active rig and newly hidden actors must not
    # keep stale models. A surviving unchanged unit should still reuse.
    board.state.units[0].pos = Vector2i(4,5)
    board.state.units[1].hp -= 1
    board.state.fog_enabled = true
    board.state = Session.Visibility.update_exploration(board.state)
    var active: Node3D = roots.tank
    view._public_motion._actor(view._scene,"tank",active.get_meta("cell"),"tank")
    view._refresh_from_board()
    assert(not is_instance_valid(active))
    assert(not is_instance_valid(aa) and not is_instance_valid(aa_actions))
    var replacement := _model(view, "mobile_aa")
    assert(replacement != null and not replacement.has_meta(Transfer.G13Actions.FLAG))
    assert(replacement.get_meta("tarvoka_g13_game_role") == "mobile_aa")
    assert(not is_instance_valid(roots.scout) and not is_instance_valid(roots.assault))
    assert(not is_instance_valid(roots.X) and _model(view,"X") == null)
    assert(_model(view,"scout").get_meta("cell") == Vector2i(4,5))
    assert(_model(view,"ew") == roots.ew)
    # A hot-seat viewer must get a clean set of models.
    board.state = Session.end_turn(board.state).state
    assert(board.state.faction == 1)
    view._refresh_from_board()
    assert(view._scene.get_meta("render_stats").units.reused_models==0)
    assert(not is_instance_valid(roots.ew) and not is_instance_valid(guard))
    view.close_view()
    view.free()
    board.free()
    print("PASS live transfer: nineteen roles, Guard pose and materials, separate active G13, contact, shadows, equipment, engineer, movement, damage, animation, fog and hot-seat")
    quit()
