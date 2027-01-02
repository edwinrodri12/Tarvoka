extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Detail = preload("res://scripts/ui/UnitDetailData.gd")

func _initialize()->void:
    var terrain:Array=Scenarios.terrain(3)
    for role in Roles.ORDER + Arsenal.ORDER:
        var cell:=Vector2i(-1,-1)
        for site in Economy.create(terrain,true).sites:
            if site.owner==0 and site.kind==Economy.producer_for(role,true):
                cell=site.pos
        assert(cell.x==0 or Economy.producer_for(role,true)=="shipyard")
        var unit:Dictionary=Roles.make_unit("B",0,cell,role)
        var army:Array=[unit,Roles.make_unit("R",1,Vector2i(8,2),"line")]
        var state:Dictionary=Session.start(army,terrain,0,false,false,true,true,false,"clear",false,true)
        state.economy.credits[0]=9000
        assert(not Session.refit_unit(state,"B","II").valid)
        var installation:Dictionary=Economy.site_at(state.economy,cell)
        installation.facility_tier="III"
        assert(not Session.refit_unit(state,"B","guard").valid)
        assert(not Session.refit_unit(state,"R","II").valid)
        var original:Dictionary=state.duplicate(true)
        var ii:Dictionary=Session.refit_unit(state,"B","II")
        assert(ii.valid and state==original and ii.state.units[0].defense==unit.defense+1)
        assert(ii.state.units[0].acted and ii.state.economy.credits[0]==9000-ii.cost)
        assert(not Session.refit_unit(ii.state,"B","guard").valid)
        assert(Codec.decode(Codec.encode(ii.state))==ii.state)
        var again:Dictionary=Session.end_turn(Session.end_turn(ii.state).state).state
        for kit in ["fire" if unit.attack>0 else "swift","guard"]:
            var iii:Dictionary=Session.refit_unit(again,"B",kit)
            assert(iii.valid and not Session.refit_unit(iii.state,"B","II").valid)
            var improved:Dictionary=iii.state.units[0]
            assert(improved.hp==again.units[0].hp and improved.get("fuel")==again.units[0].get("fuel"))
            assert(improved.attack==unit.attack+(2 if kit=="fire" else 0))
            assert(improved.defense==unit.defense+(3 if kit=="guard" else 0))
            assert(improved.move_points==unit.move_points+{"guard":-1,"swift":2,"fire":0}[kit])
            assert(Codec.decode(Codec.encode(iii.state))==iii.state)
            assert(Detail.inspect(iii.state,"B",0).level_label.contains("III"))
            improved.attack+=40
            assert(Codec.encode(iii.state).is_empty() and not Session.end_turn(iii.state).valid)
        if role=="line":
            state.economy.turn=2
            assert(AI.step(state).action=="refit")
    var duel:Array=[Roles.make_unit("A",0,Vector2i(3,2),"line"),Roles.make_unit("B",1,Vector2i(4,2),"line"),Roles.make_unit("C",1,Vector2i(3,3),"line")]
    var fight:Dictionary=Session.start(duel,Scenarios.terrain(0),0,false,false,true,true,false,"clear",false,true)
    var shot:Dictionary=Session.attack(fight,"A","B")
    assert(shot.valid and not fight.units[0].has("merit") and shot.state.units[0].merit==shot.damage)
    assert(shot.counter_damage>0 and shot.state.units[1].merit==shot.counter_damage)
    var veteran:Dictionary=fight.duplicate(true)
    veteran.units[1].hp=1
    for i in range(9):
        var hit:Dictionary=Session.attack(veteran,"A",veteran.units[1].id)
        assert(hit.valid)
        veteran=Codec.decode(Codec.encode(hit.state))
        assert(not veteran.is_empty())
        var unit:Dictionary=veteran.units[0]
        assert(unit.merit==mini((i+1)*9,80))
        assert(unit.attack==(5 if i==0 else (6 if i<4 else 7)))
        if i<8:
            veteran=Session.end_turn(Session.end_turn(veteran).state).state
            var fresh:Dictionary=Roles.make_unit("reserve%d"%i,1,Vector2i(4,2),"line")
            fresh.hp=1
            veteran.units.insert(1,fresh)
            veteran.units[0].ammo=fight.units[0].ammo
    assert(veteran.units[0].defense==1)
    var bad:Dictionary=JSON.parse_string(Codec.encode(veteran))
    bad.units[0].merit=2.5
    assert(Codec.decode(JSON.stringify(bad)).is_empty())
    bad=JSON.parse_string(Codec.encode(veteran))
    bad.units[0].xp_sources["hit/B"]=99
    assert(Codec.decode(JSON.stringify(bad)).is_empty())
    var supply:Array=[Roles.make_unit("a",0,Vector2i(7,1),"line"),Roles.make_unit("t",0,Vector2i(6,1),"logistics"),Roles.make_unit("r",1,Vector2i(8,6),"line")]
    var city:Dictionary=Session.start(supply,Scenarios.terrain(0),0,true,false,true,true,false,"clear",false,true)
    city.units[0].ammo=0
    var service:Dictionary=Session.resupply(city,"a")
    assert(service.valid and service.state.units[1].merit==4)
    var partial:Dictionary=Session.end_turn(service.state).state
    assert(not partial.units[0].has("merit"))
    var captured:Dictionary=Session.end_turn(Session.end_turn(partial).state).state
    assert(captured.units[0].merit==6 and Codec.decode(Codec.encode(captured))==captured)
    var renewed:Dictionary=Session.end_turn(captured).state
    Economy.site_at(renewed.economy,Vector2i(7,1)).owner=1
    assert(Session.end_turn(renewed).state.units[0].merit==6)
    print("PASS refits: 36 roles, 72 tier III choices, AI, saves, forged stats, attack I–III, elite, counterfire, capture and supply")
    quit()
