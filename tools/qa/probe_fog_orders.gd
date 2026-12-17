extends SceneTree

# Diagnostic for the Android report. Run with -- --require-fixed after changing the rules.
const Session = preload("res://scripts/core/BattleSession.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Orders = preload("res://scripts/ui/Battle3DOrders.gd")

func _initialize() -> void:
    var terrain := []
    for y in range(8):
        var row := []
        row.resize(10)
        row.fill("plain")
        terrain.append(row)
    var units := [Roles.make_unit("F",0,Vector2i(1,3),"fighter"),
        Roles.make_unit("X",1,Vector2i(9,7),"line")]
    var dest := Vector2i(7,3)
    var failures := 0
    for fog in [false,true]:
        var state := Session.start(units,terrain,0,fog,false,false,true)
        var original := state.duplicate(true)
        var visible := Vision.visible_cells(state,0).has(dest)
        var hint: bool = Hints.for_unit(state,"F").moves.has(dest)
        var order: bool = Orders.legal_intent(state,"F",dest).get("kind","")=="move"
        var result := Session.move(state,"F",dest)
        print("A07 fog=",fog," visible=",visible," hint=",hint," order3D=",order," move=",result.valid)
        if state!=original or visible==fog or (not fog and not (hint and order and result.valid)):
            push_error("Invalid movement control")
            quit(2)
            return
        if not (hint and order and result.valid and result.state.units[0].pos==dest):
            failures+=1
    var garrison := [Roles.make_unit("A",0,Vector2i(0,7),"line"),
        Roles.make_unit("B",1,Vector2i(9,7),"line")]
    var city_state := Session.start(garrison,terrain,0,true,false,true,false)
    var sight := Vision.visible_cells(city_state,0)
    var city := Vector2i(2,1)
    var adjacent := Vector2i(3,1)
    print("City owner=0 center=",sight.has(city)," neighbor=",sight.has(adjacent))
    if not (sight.has(city) and sight.has(adjacent)):
        failures+=1
    if failures>0:
        print("OPEN fog cases=",failures)
    else:
        print("PASS fog sample only")
    quit(1 if failures>0 and "--require-fixed" in OS.get_cmdline_user_args() else 0)
