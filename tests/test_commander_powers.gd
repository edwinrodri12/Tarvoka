extends SceneTree

const Codec = preload("res://scripts/core/SaveCodec.gd")
const Powers = preload("res://scripts/core/CommanderPowers.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Maps = preload("res://scripts/core/Scenarios.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Actions = preload("res://scripts/core/BattleActions.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

func _initialize() -> void:
    call_deferred("_run")

func _battle(side: int, key: String) -> Dictionary:
    var rival := 1 - side
    var army := [
        Roles.make_unit("a",side,Vector2i(2,2),"line"),
        Roles.make_unit("b",side,Vector2i(1,3),"tank"),
        Roles.make_unit("c",side,Vector2i(2,3),"logistics"),
        Roles.make_unit("d",side,Vector2i(3,4),"tank"),
        Roles.make_unit("e",rival,Vector2i(3,2),"line"),
        Roles.make_unit("f",rival,Vector2i(3,3),"tank"),
        Roles.make_unit("g",rival,Vector2i(5,7),"tank"),
    ]
    army[3].hp = 0
    var state := Session.start(army,Maps.terrain(),side,true,false,true,true,false,"clear",false,true)
    state.visual_factions = {}
    state.visual_factions[str(side)] = key
    state.visual_factions[str(rival)] = "union_verde" if key != "union_verde" else "alianza_norte"
    state.economy.turn = 4
    return state

func _run() -> void:
    for side in [0,1]:
        for key in Powers.POWERS:
            _verify(side,key)
        _cooldown(side)
    _edge_cases()
    _priority()
    _live_attack()
    print("PASS commander powers: 8 factions × 2 sides, cooldown, fog, counterfire, caps and no-op rejection")
    quit(0)

func _verify(side: int, key: String) -> void:
    var state := _battle(side,key)
    var army: Array = state.units
    assert(not Session.Visibility.is_unit_visible(state,side,"g"))
    army[0].acted = true
    army[0].volley_spent = true
    army[0].hp = 9
    army[1].moved = true
    army[1].hp = 1
    army[1].ammo = 0
    army[1].fuel = 1
    army[2].supply_ammo = 0
    army[2].supply_used = true
    var initial := state.duplicate(true)
    var quote := Powers.describe(state)
    var result := Powers.activate(state)
    assert(quote.key == key and quote.ready and result.valid and result.summary == quote.summary and not result.summary.is_empty())
    assert(state == initial and Powers.activate(state) == result)
    assert(Session.activate_power(state).state == result.state)
    assert(Codec.decode(Codec.encode(result.state)) == result.state)
    var after: Array = result.state.units
    assert(after[3] == army[3] and after[6] == army[6])
    assert(result.state.economy.command_ready[side] == 12 and result.state.economy.command_ready[1-side] == 4)
    assert(not Powers.activate(result.state).valid and Powers.describe(result.state).remaining == 4)
    for unit in after:
        assert(Logistics.valid_unit(unit))
    match key:
        "alianza_norte":
            assert(after[1].ammo == Logistics.ammo_capacity("tank") and after[1].fuel == Logistics.fuel_capacity("tank"))
            assert(after[0].hp == 10 and after[1].hp == 3)
            assert(after[2].supply_ammo == Logistics.TRUCK_AMMO_CAP and after[2].supply_used)
        "pacto_escarlata":
            assert(not after[0].acted and after[0].moved and not after[0].has("volley_spent") and after[0].hp == 10)
            assert(after[1].hp == 3 and after[1].acted == army[1].acted and after[4] == army[4])
            assert(Session.attack(result.state,"a","e").valid)
        "union_verde":
            assert(after[0].hp == 10 and after[1].hp == 5)
        "confederacion_solar":
            assert(result.state.economy.credits[side] == state.economy.credits[side] + 300)
            assert(result.state.economy.credits[1-side] == state.economy.credits[1-side])
        "sindicato_violeta":
            assert(Actions.preview_exchange(army[0],army[4]).counter_damage > 0)
            assert(Actions.preview_exchange(after[0],after[4]).counter_damage == 0)
            assert(not Session.end_turn(result.state).state.units[4].reacted and after[4].hp == army[4].hp-1)
        "legion_ambar":
            assert(after[4].hp == army[4].hp - 2 and after[5].hp == army[5].hp - 2)
        "dominio_turquesa":
            assert(not after[1].moved and after[1].fuel == 1 and after[0].acted and after[1].hp == 3 and after[0].hp == 10)
            assert(Session.move(result.state,"b",Vector2i(1,4)).valid)
        "orden_onix":
            assert(after[4] == army[4] and after[5].hp == maxi(1,army[5].hp-4))
        _: assert(false)

func _cooldown(side: int) -> void:
    var state := _battle(side,"confederacion_solar")
    state.economy.turn = 0
    for i in range(4):
        assert(not Powers.activate(state).valid and Powers.describe(state).remaining == 2 - int(i/2))
        state = Session.end_turn(state).state
    assert(Powers.describe(state).ready)
    state = Powers.activate(state).state
    for i in range(8):
        if i % 2 == 0:
            assert(not Powers.activate(state).valid)
        elif i == 1:
            state.units[4].hp -= 1
            assert(Powers.describe(state).ready)
            state = Powers.activate(state).state
        assert(Powers.valid(state.economy))
        state = Session.end_turn(state).state
    assert(Powers.describe(state).ready and Powers.activate(state).valid)

func _edge_cases() -> void:
    var state := _battle(0,"confederacion_solar")
    state.economy.credits[0] = Economy.MAX_CREDITS - 1
    assert(Powers.activate(state).state.economy.credits[0] == Economy.MAX_CREDITS)
    state.economy.credits[0] += 1
    assert(not Powers.activate(state).valid)
    state.economy.credits[0] = 0
    for bad in [null,{},[4],[4,4,4],[4.0,4],[-1,4],[11,4],[13,4],[12,12]]:
        state.economy.command_ready = bad
        assert(not Powers.valid(state.economy) and not Powers.activate(state).valid)
    state.economy.erase("command_ready")
    state.economy.erase("facility_progression")
    assert(not Powers.activate(state).valid)
    for key in Powers.POWERS:
        if key == "confederacion_solar":
            continue
        state = _battle(0,key)
        state.units[4].hp = 0
        state.units[5].hp = 0
        var blocked := Powers.activate(state)
        assert(not blocked.valid and blocked.state == state and Powers.describe(state).charged)
    for key in ["legion_ambar","orden_onix"]:
        state = _battle(0,key)
        state.units[4].hp = 1
        state.units[5].hp = 2
        assert(Powers.activate(state).state.units[5].hp == 1)

    state = _battle(0,"pacto_escarlata")
    state.units[0].acted = true
    state.units[0].moved = true
    assert(not Powers.activate(state).valid)
    state = _battle(0,"sindicato_violeta")
    var expected := Powers.describe(state)
    state.units[4].reacted = true
    state.units[5].ammo = 0
    assert(Powers.describe(state) == expected)

func _priority() -> void:
    var state := _battle(0,"legion_ambar")
    state.erase("fog_enabled")
    state.erase("explored")
    for i in range(5):
        var unit := Roles.make_unit("u%d" % i,1,Vector2i(i+1,6),"line")
        Logistics.equip(unit)
        state.units.append(unit)
    var result := Powers.activate(state)
    var changes := {}
    for i in range(state.units.size()):
        if result.state.units[i].hp < state.units[i].hp:
            changes[state.units[i].id] = result.state.units[i].hp
    assert(changes.size() == 3)
    state.units.reverse()
    for unit in Powers.activate(state).state.units:
        if changes.has(unit.id):
            assert(changes[unit.id] == unit.hp)
    state.visual_factions["0"] = "union_verde"
    assert(not Powers.activate(state).valid)
    state.erase("visual_factions")
    assert(Powers.describe(state).key == "alianza_norte")
    state.winner = 1
    state.units[0].ammo = 0
    assert(not Powers.activate(state).valid)

func _live_attack() -> void:
    var state := _battle(1,"pacto_escarlata")
    assert(not Session.activate_power(state).valid)
    var first := Session.attack(state,"a","e")
    assert(first.valid and first.state.units[0].volley_spent)
    var saved := Codec.decode(Codec.encode(first.state))
    assert(saved == first.state)
    var rearmed := Session.activate_power(saved)
    assert(rearmed.valid and not Session.move(rearmed.state,"a",Vector2i(2,1)).valid)
    var second := Session.attack(rearmed.state,"a","e")
    assert(second.valid and second.state.units[0].ammo == state.units[0].ammo - 2)
    assert(not Session.activate_power(second.state).valid)
    assert(Codec.decode(Codec.encode(second.state)) == second.state)
