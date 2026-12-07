extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Action = preload("res://scripts/core/BattleActions.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Doctrine = preload("res://scripts/core/CombatDoctrine.gd")

static func setup(attacker: Dictionary, defender: Dictionary, field: Array, city: bool = false, support: Array = []) -> Dictionary:
    var units: Array = [attacker,defender]
    units.append_array(support)
    var state: Dictionary = Session.start(units,field,0,false,false,city,true)
    return state

static func actual(state: Dictionary) -> Dictionary:
    return Session.attack(state,"A","X")

static func check_preview(state: Dictionary, attack: int, response: int, cover: int, altitude: int, flank: bool = false) -> void:
    var units: Array = state["units"]
    var guess: Dictionary = Action.public_preview_exchange(units[0],units[1],state["terrain"],state.get("economy",{}),units)
    assert(guess["valid"])
    assert(guess["damage"] == attack)
    assert(guess["counter_damage"] == response)
    assert(guess["terrain_defense_cover"] == cover)
    assert(guess["height_delta"] == altitude)
    assert(guess["flanked"] == flank)
    var hint: Dictionary = Hints.for_unit(state,"A")["attacks"]
    assert(hint.has(units[1]["pos"]))
    assert(hint[units[1]["pos"]]["damage"] == attack)
    assert(hint[units[1]["pos"]]["counter_damage"] == response)
    var before: Dictionary = state.duplicate(true)
    var executed: Dictionary = actual(state)
    assert(executed["valid"])
    assert(executed["damage"] == attack)
    assert(executed["counter_damage"] == response)
    assert(executed["state"]["units"][1]["hp"] == int(before["units"][1]["hp"])-attack)
    assert(executed["state"]["units"][0]["hp"] == int(before["units"][0]["hp"])-response)
    assert(Codec.decode(Codec.encode(executed["state"])) == executed["state"])
    assert(before == state)

func _initialize() -> void:
    var tank_a: Dictionary = Roles.make_unit("A",0,Vector2i(1,2),"tank")
    var tank_x: Dictionary = Roles.make_unit("X",1,Vector2i(2,2),"tank")
    var plain: Dictionary = setup(tank_a,tank_x,Scenarios.terrain(0))
    check_preview(plain,6,3,0,0)

    # Forest protects ground defenders by one point; both factions can use
    # the same cell and no role / faction stats are changed.
    var forest_a: Dictionary = Roles.make_unit("A",0,Vector2i(1,1),"tank")
    var forest_x: Dictionary = Roles.make_unit("X",1,Vector2i(2,1),"tank")
    var forest: Dictionary = setup(forest_a,forest_x,Scenarios.terrain(1))
    assert(Terrain.tile_at(forest["terrain"],forest_x["pos"]) == "forest")
    check_preview(forest,5,3,1,0)
    assert(Terrain.defensive_description(forest_x,forest["terrain"]).contains("+1 cobertura"))

    # Cities protect a ground occupant regardless of owning it; no free
    # benefits for aircraft flying over the same urban tile.
    var town: Dictionary = setup(forest_a,forest_x,Scenarios.terrain(0),true)
    check_preview(town,5,3,1,0)
    var no_city: Dictionary = setup(forest_a,forest_x,Scenarios.terrain(0))
    check_preview(no_city,6,3,0,0)
    var air_a: Dictionary = Roles.make_unit("A",0,Vector2i(1,1),"fighter")
    var air_x: Dictionary = Roles.make_unit("X",1,Vector2i(2,1),"fighter")
    var skies: Dictionary = setup(air_a,air_x,Scenarios.terrain(0),true)
    assert(Terrain.modifiers(air_a,air_x,skies["terrain"],skies["economy"])["defense_cover"] == 0)
    assert(Terrain.defensive_description(air_x,skies["terrain"],skies["economy"]).contains("Sin cobertura terrestre"))
    assert(actual(skies)["valid"])

    # Up-hill and down-hill are asymmetric by battlefield position, not by
    # which faction goes first. Mountain cover 2 and height +/-1.
    var uphill_a: Dictionary = Roles.make_unit("A",0,Vector2i(3,0),"tank")
    var uphill_x: Dictionary = Roles.make_unit("X",1,Vector2i(4,0),"tank")
    var uphill: Dictionary = setup(uphill_a,uphill_x,Scenarios.terrain(1))
    check_preview(uphill,3,4,2,-1)
    var downhill_a: Dictionary = Roles.make_unit("A",0,Vector2i(4,0),"tank")
    var downhill_x: Dictionary = Roles.make_unit("X",1,Vector2i(3,0),"tank")
    var downhill: Dictionary = setup(downhill_a,downhill_x,Scenarios.terrain(1))
    check_preview(downhill,7,1,0,1)

    # Two soldiers from the same side must stand on genuinely opposite
    # sides of the target. Merely being adjacent is not a flank.
    var ally: Dictionary = Roles.make_unit("B",0,Vector2i(3,2),"line")
    var encircled: Dictionary = setup(tank_a,tank_x,Scenarios.terrain(0),false,[ally])
    check_preview(encircled,7,2,0,0,true)
    var unrelated: Dictionary = ally.duplicate(true)
    unrelated["pos"] = Vector2i(3,3)
    var no_flank: Dictionary = setup(tank_a,tank_x,Scenarios.terrain(0),false,[unrelated])
    check_preview(no_flank,6,3,0,0)
    var other_side: Dictionary = setup(tank_x,Roles.make_unit("Z",0,Vector2i(1,2),"tank"),Scenarios.terrain(0))
    assert(Terrain.modifiers(tank_x,other_side["units"][1],other_side["terrain"])["attack_bonus"] == 0)

    # Indirect long-range artillery never gets the near-target flank perk.
    var artillery: Dictionary = Roles.make_unit("A",0,Vector2i(1,2),"spg")
    var far_target: Dictionary = Roles.make_unit("X",1,Vector2i(3,2),"tank")
    var indirect: Dictionary = setup(artillery,far_target,Scenarios.terrain(0))
    var indirect_mod: Dictionary = Terrain.modifiers(artillery,far_target,indirect["terrain"],{},[ally])
    assert(not indirect_mod["flanked"] and indirect_mod["attack_bonus"] == 0)
    assert(actual(indirect)["valid"])

    # Shore tile does not grant a mountain/forest buff to naval platforms.
    var ship: Dictionary = Roles.make_unit("A",0,Vector2i(0,0),"patrol")
    var enemy_ship: Dictionary = Roles.make_unit("X",1,Vector2i(1,0),"patrol")
    var ships: Dictionary = setup(ship,enemy_ship,Scenarios.terrain(3))
    assert(Terrain.modifiers(ship,enemy_ship,ships["terrain"])["defense_cover"] == 0)
    assert(actual(ships)["valid"])

    # Fault-tolerant: invalid or missing terrain inputs retain prior pure
    # role-vs-role combat, never read beyond board boundaries.
    assert(Terrain.tile_at([],Vector2i(2,2)) == "")
    assert(Terrain.tile_at([["plain"],[]],Vector2i(0,1)) == "")
    assert(Terrain.tile_at([["plain"],null],Vector2i(0,1)) == "")
    assert(Terrain.tile_at([["plain"]],Vector2i(0,1)) == "")
    assert(Terrain.tile_at([["plain"]],Vector2i(-1,0)) == "")
    assert(Terrain.defensive_description(tank_a,[]) == "")
    assert(Terrain.modifiers(tank_a,tank_x,[])["attack_bonus"] == 0)
    assert(Terrain.modifiers(tank_a,tank_x,[])["defense_cover"] == 0)
    _check_positional_lookup_parity()
    print("PASS terrain combat: mountain uphill/downhill, city and forest cover, mirrored flanks, air/naval immunity, previews, counterfire, save")
    quit(0)

# Frozen pre-1403 reference; only function names changed.
func _city_reference(economy: Dictionary, cell: Vector2i) -> bool:
    for site in economy.get("sites",[]):
        if site is Dictionary and str(site.get("kind","")) == "city" and site.get("pos",null) == cell:
            return true
    return false

func _flanks_reference(attacker: Dictionary, defender: Dictionary, units: Array) -> bool:
    if Domains.domain(attacker) != Domains.GROUND or Domains.domain(defender) != Domains.GROUND:
        return false
    var attacking_role: String = str(attacker.get("role",""))
    if Doctrine.valid(attacking_role) and str(Doctrine.profile(attacking_role).get("style","")) not in ["direct","guided"]:
        return false
    var attack_pos = attacker.get("pos",null)
    var defender_pos = defender.get("pos",null)
    if not attack_pos is Vector2i or not defender_pos is Vector2i:
        return false
    var side: Vector2i = attack_pos - defender_pos
    if absi(side.x)+absi(side.y) != 1:
        return false
    var opposite: Vector2i = defender_pos - side
    for other in units:
        if not other is Dictionary or str(other.get("id","")) == str(attacker.get("id","")):
            continue
        if int(other.get("hp",0)) > 0 and int(other.get("faction",-1)) == int(attacker.get("faction",-2)) and Domains.domain(other) == Domains.GROUND and other.get("pos",null) == opposite:
            return true
    return false

func _flank_roster(dims:Vector2i,attacker:Dictionary,defender:Dictionary,opposite:Vector2i,side:int)->Array:
    var count:int=48 if dims.x==10 else (128 if dims.x==24 else 256)
    var army:Array=[attacker,defender]
    for y in range(dims.y):
        for x in range(dims.x):
            var cell:=Vector2i(x,y)
            if cell in [attacker["pos"],defender["pos"],opposite] or army.size()>=count:
                continue
            var index:int=army.size()
            army.append(Roles.make_unit("filler-%d"%index,side if index%2==0 else 1-side,cell,["line","tank","fighter"][index%3]))
        if army.size()>=count:
            break
    assert(army.size()==count)
    return army

func _check_positional_lookup_parity()->void:
    var flanks:=0
    var cities:=0
    var measured:=0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var center:=Vector2i(dims.x/2,dims.y/2)
        for side in [0,1]:
            for direction in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
                for role in ["line","tank","spg","fighter","patrol","mobile_aa"]:
                    var attacker:Dictionary=Roles.make_unit("A",side,center+direction,role)
                    var defender:Dictionary=Roles.make_unit("D",1-side,center,"tank")
                    var opposite:Vector2i=center-direction
                    var base:Array=_flank_roster(dims,attacker,defender,opposite,side)
                    for support in ["ally","enemy","dead","air","naval","same_id","missing","wrong_pos"]:
                        var army:Array=base.duplicate(true)
                        var candidate:Dictionary=Roles.make_unit("S",1-side if support=="enemy" else side,opposite,
                            "fighter" if support=="air" else ("patrol" if support=="naval" else "line"))
                        if support=="dead":
                            candidate["hp"]=0
                        elif support=="same_id":
                            candidate["id"]="A"
                        elif support=="missing":
                            candidate.erase("pos")
                        elif support=="wrong_pos":
                            candidate["pos"]=center+direction+Vector2i.ONE
                        army.append(candidate)
                        army.append(null)
                        army.append({"pos":opposite,"id":"malformed"})
                        for reverse in [false,true]:
                            if reverse:
                                army.reverse()
                            var before:Array=army.duplicate(true)
                            var a:Dictionary=attacker.duplicate(true)
                            var d:Dictionary=defender.duplicate(true)
                            assert(Terrain.flanks(attacker,defender,army)==_flanks_reference(attacker,defender,army))
                            assert(army==before and attacker==a and defender==d)
                            flanks+=1
        var sites:Array=[]
        for y in range(dims.y):
            for x in range(dims.x):
                if (x+y)%3==0:
                    sites.append({"pos":Vector2i(x,y),"kind":"city" if (x*3+y)%2==0 else "factory","owner":x%2})
        sites.append(null)
        sites.append({"kind":"city"})
        sites.append({"pos":Vector2i.ZERO,"kind":"factory"})
        for reverse in [false,true]:
            if reverse:
                sites.reverse()
            var economy:Dictionary={"sites":sites}
            var before:Dictionary=economy.duplicate(true)
            for y in range(dims.y):
                for x in range(dims.x):
                    var cell:=Vector2i(x,y)
                    assert(Terrain.city_at(economy,cell)==_city_reference(economy,cell))
                    cities+=1
            assert(economy==before)
        var attacker:Dictionary=Roles.make_unit("A",0,center+Vector2i.LEFT,"tank")
        var defender:Dictionary=Roles.make_unit("D",1,center,"tank")
        var opposite:Vector2i=center+Vector2i.RIGHT
        var base:Array=_flank_roster(dims,attacker,defender,opposite,0)
        var support:Dictionary=Roles.make_unit("S",0,opposite,"line")
        for mode in ["none","early","late"]:
            var army:Array=base.duplicate(true)
            if mode=="early":
                army.push_front(support)
            elif mode=="late":
                army.append(support)
            var before:Array=army.duplicate(true)
            var expected:bool=_flanks_reference(attacker,defender,army)
            assert(expected==(mode!="none"))
            var old_times:Array[float]=[]
            var new_times:Array[float]=[]
            for sample in range(12):
                var ticks:=[0,0]
                for arm in ([0,1,1,0] if sample%2==0 else [1,0,0,1]):
                    var began:int=Time.get_ticks_usec()
                    for repeat in range(16):
                        var result:bool=Terrain.flanks(attacker,defender,army) if arm==1 else _flanks_reference(attacker,defender,army)
                        assert(result==expected)
                    ticks[arm]+=Time.get_ticks_usec()-began
                old_times.append(ticks[0]/32.0)
                new_times.append(ticks[1]/32.0)
                measured+=1
            old_times.sort()
            new_times.sort()
            assert(army==before)
            print("FLANK_POSITION_AB "+JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"mode":mode,
                "units":army.size(),"samples":12,"repetitions":16,"order":"ABBA/BAAB",
                "reference_median_us":(old_times[5]+old_times[6])/2.0,
                "position_median_us":(new_times[5]+new_times[6])/2.0,
                "reference_p95_us":old_times[11],"position_p95_us":new_times[11]}))
    assert(flanks==2304 and cities==3424 and measured==108)
    print("PASS combat positional lookups: 2304 flank decisions, 3424 city queries, exact parity and 108 paired samples")
