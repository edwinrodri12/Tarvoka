extends SceneTree

const Rules = preload("res://scripts/core/Rules.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Orders = preload("res://scripts/ui/Battle3DOrders.gd")
const Authority = preload("res://scripts/online/MatchAuthorityV1.gd")
const ORIGIN := Vector2i(2,3)
const DEST := Vector2i(3,3)
const PALETTE := ["plain","road","forest","mountain","water"]
var checked := 0
var shared := 0
var blocked := 0

func _initialize() -> void:
    call_deferred("_run")

func _scenario(role: String, kind: String, climate: String, occupant := "", side := 0) -> Dictionary:
    var mover := Roles.make_unit("M",0,ORIGIN,role)
    Logistics.equip(mover)
    var units := [mover,Roles.make_unit("X",1,Vector2i(9,7),"line")]
    var terrain: Array = []
    for y in range(8):
        var row := []
        row.resize(10)
        row.fill("plain")
        terrain.append(row)
    if Domains.domain(mover)==Domains.NAVAL:
        terrain[ORIGIN.y][ORIGIN.x]="water"
    terrain[DEST.y][DEST.x]=kind
    if not occupant.is_empty():
        units.append(Roles.make_unit("O",side,DEST,occupant))
    return Session.start(units,terrain,0,false,false,false,false,false,climate)

func _run() -> void:
    var board = Board.new()
    board.ai_enabled=false
    board.require_order_confirmation=true
    board.autosave_enabled=false
    var roster := Roles.ORDER + Roles.Arsenal.ORDER
    assert(roster.size()==36)
    for climate in Weather.TYPES:
        for kind in PALETTE:
            # Omitted traction and stale ground hints must never change flight.
            for chassis in Weather.TRACTIONS:
                assert(Rules.entry_cost_half(kind,"air",true,climate,chassis)==2)
            assert(Rules.entry_cost_half(kind,"air",false,climate)==2)
            for role in roster:
                _check_cell(board,role,kind,climate)
    assert(checked==540 and shared>0 and blocked>0)
    _check_flight()
    _check_taps(board)
    board.free()
    print("PASS domain matrix: %d role/weather/terrain cases, %d free layers, %d occupied layers, 2D, 3D, saves, authority and fuel" % [checked,shared,blocked])
    quit(0)

func _check_cell(board: Control, role: String, kind: String, climate: String) -> void:
    var state := _scenario(role,kind,climate)
    var mover: Dictionary = state.units[0]
    var domain := Domains.domain(mover)
    var points := Logistics.movement_budget(mover)
    var expected := 1
    if domain == Domains.GROUND:
        expected = Rules.TERRAIN_COST[kind]
        if expected>0:
            expected += Weather.penalty(climate,kind,Weather.traction(mover))
            if kind=="mountain":
                expected=mini(points,expected)
    elif domain == Domains.NAVAL and kind!="water":
        expected=-1
    var legal := expected>0 and expected<=points
    var moves: Dictionary=Hints.for_unit(state,"M").moves
    var actual:=Session.move(state,"M",DEST)
    assert(actual.valid==legal and moves.has(DEST)==legal)
    var intent:=Orders.legal_intent(state,"M",DEST)
    assert((intent.get("kind")=="move")==legal)
    var server:=Authority.new()
    assert(server.restore(Codec.encode(state)))
    var command:=JSON.stringify({"version":1,"revision":0,"kind":"move","args":{"unit":"M","x":DEST.x,"y":DEST.y}})
    assert(server.submit(0,command).ok==legal)
    assert(Codec.decode(server.checkpoint().snapshot)==actual.state)
    checked+=1
    if legal:
        assert(moves[DEST]==expected and intent.cost==expected)
        if mover.has("fuel"):
            assert(actual.state.units[0].fuel==mover.fuel-expected)
    var surface := "patrol" if kind=="water" else "line"
    for occupant in ["uav_recon",surface]:
        var occupied := _scenario(role,kind,climate,occupant)
        var other_layer := Domains.layer(occupied.units[2])!=Domains.layer(mover)
        var can_share := legal and other_layer
        var outcome := Session.move(occupied,"M",DEST)
        assert(outcome.valid==can_share)
        assert(Hints.for_unit(occupied,"M").moves.has(DEST)==can_share)
        assert((Orders.legal_intent(occupied,"M",DEST).get("kind")=="move")==can_share)
        board.cancel_selection()
        board.state=occupied
        board.tap_tactical_cell(ORIGIN)
        board.tap_tactical_cell(DEST)
        assert(board.state==occupied and (board.pending_order.get("kind")=="move")==can_share)
        if can_share:
            shared+=1
            assert(board.selected_id=="M" and board.pending_order.target_id=="")
        elif not other_layer:
            blocked+=1
            assert(board.selected_id=="O")

func _check_flight() -> void:
    var state:=_scenario("fighter","forest","snow","line",1)
    var goal:=ORIGIN+Vector2i(3,0)
    state.terrain[3][4]="mountain"
    state.terrain[3][5]="water"
    state.units[0].fuel=3
    var route: Dictionary={Vector2i(-9,-9):Vector2i.ZERO}
    var reaches := Rules.reachable(ORIGIN,3,state.terrain,[],"air",false,[],"snow","foot",route)
    assert(reaches[goal]==3 and not route.has(Vector2i(-9,-9)))
    assert(route[goal]==Vector2i(4,3) and route[Vector2i(4,3)]==DEST and route[DEST]==ORIGIN)
    assert(Hints.for_unit(state,"M").moves[goal]==3)
    var flight := Session.move(state,"M",goal)
    assert(flight.valid and flight.state.units[0].fuel==0)
    assert(Codec.decode(Codec.encode(flight.state))==flight.state)
    state.units[0].fuel=2
    assert(not Hints.for_unit(state,"M").moves.has(goal) and not Session.move(state,"M",goal).valid)
    assert(Rules.reachable(ORIGIN,-1,state.terrain,[],"air",false,[],"snow","foot",route).is_empty() and route.is_empty())

func _check_taps(board: Control) -> void:
    board.cancel_selection()
    board.state=_scenario("uav_recon","forest","snow","line",1)
    var before: Dictionary=board.state.duplicate(true)
    board.tap_tactical_cell(ORIGIN)
    board.tap_tactical_cell(DEST)
    assert(board.pending_order.kind=="move" and board.state==before)
    board.tap_tactical_cell(DEST)
    assert(board.state==Session.move(before,"M",DEST).state)
    board.cancel_selection()
    board.state=_scenario("mobile_aa","plain","clear","uav_recon",1)
    assert(Orders.legal_intent(board.state,"M",DEST).kind=="attack")
    board.tap_tactical_cell(ORIGIN)
    board.tap_tactical_cell(DEST)
    assert(board.pending_order.kind=="attack" and board.pending_order.target_id=="O")
    board.cancel_selection()
    board.state=_scenario("line","plain","clear","uav_recon")
    board.tap_tactical_cell(ORIGIN)
    board.tap_tactical_cell(DEST)
    assert(board.pending_order.kind=="move")
    board.state.units.append(Roles.make_unit("intruder",1,DEST,"line"))
    var changed: Dictionary=board.state.duplicate(true)
    board.tap_tactical_cell(DEST)
    assert(board.pending_order.is_empty() and board.state==changed)
