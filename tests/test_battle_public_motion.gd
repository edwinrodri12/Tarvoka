extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const View = preload("res://scripts/ui/Battle3DMapView.gd")
const Route = preload("res://scripts/ui/BattleRouteMotion.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var map := []
    for y in range(8):
        var row := []
        for x in range(10):
            row.append("plain")
        map.append(row)
    var origin := Vector2i(1,2)
    var dest := Vector2i(3,2)
    var units := [Roles.make_unit("runner",0,origin,"scout"),Roles.make_unit("blocker",1,Vector2i(2,2),"line")]
    var before := Session.start(units,map)
    var result := Session.move(before,"runner",dest)
    assert(result.valid)
    var board := Board.new()
    board.autosave_enabled = false
    root.add_child(board)
    board.ai_enabled = false
    board.state = result.state
    board._record_move_effect(before,board.state,"runner")
    assert(board.motion_effects.size()==1)
    var cue: Dictionary = board.motion_effects[0]
    assert(cue.path.size()==5 and Vector2i(2,2) not in cue.path)
    var view := View.new()
    root.add_child(view)
    assert(view.open_from_board(board))
    var actor: Node3D = view._scene.get_node("Unidad3D_runner")
    var rest := actor.transform
    var frozen := board.state.duplicate(true)
    for i in range(5):
        cue.elapsed = cue.duration*i/4.0
        view._process(0.0)
        var cell: Vector2i = cue.path[i]
        var expected := View.Terrain.world_at(cell)
        assert(absf(actor.position.x-expected.x)<0.001 and absf(actor.position.z-expected.z)<0.001)
    assert(board.state==frozen)
    cue.elapsed = 0.0
    view._public_motion.step(view._scene,view._cells,board,1)
    assert(actor.transform==rest)
    var hit := Session.attack(board.state,"runner","blocker")
    assert(hit.valid)
    board._record_attack_effect(board.state,hit,"runner","blocker")
    assert(board.motion_effects.is_empty() and board.combat_effects.size()==1)
    board.state = hit.state
    view._refresh_from_board()
    board.combat_effects[0].elapsed = 0.4
    view._process(0.0)
    assert(view._public_motion._active.has("runner"))
    board.combat_effects.clear()
    view._process(0.0)
    assert(view._public_motion._active.is_empty())
    var far_enemy := Roles.make_unit("hidden",1,Vector2i(9,7),"line")
    var fog := Session.start([units[0],far_enemy],map,0,true)
    var unseen := Session.move(fog,"runner",dest)
    assert(unseen.valid and Route.record(fog,unseen.state,fog.units[0],dest,1,true).is_empty())
    view.close_view(false)
    view.queue_free()
    board.queue_free()
    await process_frame
    print("PASS public movement: real detour, four segments, viewpoint reset, attack transition and cleanup")
    quit()
