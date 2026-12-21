extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
var failed := 0

func _check(value: bool, message: String) -> void:
    if not value:
        failed += 1
        push_error(message)

func _cell(x: int, y: int, side: int) -> Vector2i:
    return Vector2i(x if side == 0 else 9-x,y)

func _city(side: int, fog: bool, holder: String, acted: bool) -> void:
    var destination := _cell(3,4,side)
    var army := [
        Roles.make_unit("guard",side,_cell(1,5,side),"line"),
        Roles.make_unit("leader",side,_cell(3,3,side),holder),
        Roles.make_unit("rival",1-side,_cell(8,6,side),"line")]
    var terrain := Scenarios.terrain(0)
    if fog and holder=="line":
        # A mountain obscures the second neutral city from the holder.
        terrain[4][_cell(4,4,side).x] = "mountain"
    var start := Session.start(army,terrain,side,fog,false,true)
    var state: Dictionary = Session.move(start,"leader",destination)["state"]
    if acted:
        state.units[1].acted = true
    var before := state.duplicate(true)
    var order := AI.step(state)
    _check(state==before,"planner mutated city state")
    _check(order.get("valid",false),"expected an order")
    if not order.get("valid",false):
        return
    var captures := Economy.can_capture(state.units[1])
    # A covering vehicle cannot capture. Its location remains a valid
    # approach for infantry. A scout, even after acting, already claims it.
    if not captures:
        _check(order.get("reason")=="capture_city" and order.get("destination")==_cell(3,5,side),"non-capturer reserved town")
    elif fog and holder=="line":
        _check(order.get("reason")!="capture_city","redundant approach to only known town")
    else:
        _check(order.get("reason")=="capture_city" and order.get("destination")==_cell(4,5,side),"failed to advance toward free town")
    _check(Economy.site_at(order.state.economy,destination).owner==-1,"premature transfer")
    # Capture by points (Edwin, 21-dic): half after the first phase, the
    # owner changes at the end of the holder's second phase.
    var ended: Dictionary = Session.end_turn(order.state)["state"]
    _check(Economy.site_at(ended.economy,destination).owner==-1,"capture took more than half")
    _check(Economy.site_at(ended.economy,destination).has("capture")==captures,"capture progress diverged")
    var second: Dictionary = Session.end_turn(Session.end_turn(ended)["state"])["state"]
    _check(Economy.site_at(second.economy,destination).owner==(side if captures else -1),"real ownership diverged")
    var restored := Codec.decode(Codec.encode(state))
    _check(state==restored and order==AI.step(restored),"city replay diverged")

func _relays(side: int, fog: bool) -> void:
    var army := [
        Roles.make_unit("guard",side,_cell(1,4,side),"line"),
        Roles.make_unit("one",side,Vector2i(4,2),"line"),
        Roles.make_unit("two",side,Vector2i(5,5),"bulwark"),
        Roles.make_unit("rival",1-side,_cell(9,7,side),"line")]
    var state := Session.start(army,Scenarios.terrain(0),side,fog,true)
    state.units[1].acted = true
    var before := state.duplicate(true)
    var order := AI.step(state)
    _check(state==before,"planner mutated relay state")
    _check(order.get("reason")!="relay","redundant approach to already claimed relay")
    _check(order.get("unit_id","guard")=="guard","guard deserted pending capture")
    var after: Dictionary = order.get("state",state)
    _check(after.control==state.control,"premature relay transfer")
    var ended: Dictionary = Session.end_turn(after)["state"]
    _check(ended.control.scores[side]==2,"both relays must score at end turn")

func _initialize() -> void:
    for side in [0,1]:
        for fog in [false,true]:
            _city(side,fog,"line",false)
            _city(side,fog,"scout",false)
            _city(side,fog,"scout",true)
            _city(side,fog,"bulwark",false)
            _relays(side,fog)
    if not failed:
        print("PASS AI assignment: 20 mirrored/fog fixtures, pending city and relay claims, vehicle exception, immutable replay")
    quit(int(failed>0))
