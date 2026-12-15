extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Combat = preload("res://scripts/core/BattleActions.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

# A controlled one-exchange fixture, not a claim that a duel measures
# a platform's full strategic value (mobility, supply, capture, cost, recon).
static func _probe(attacker_role: String, defender_role: String, distance: int, side: int, fog: bool, cover: bool) -> Dictionary:
    var attacker_pos := Vector2i(1 if side == 0 else 8,3)
    var defender_pos := attacker_pos+Vector2i(distance if side == 0 else -distance,0)
    var attacker: Dictionary = Roles.make_unit("A",side,attacker_pos,attacker_role)
    var defender: Dictionary = Roles.make_unit("D",1-side,defender_pos,defender_role)
    var terrain: Array = Scenarios.terrain(0)
    if Domains.domain(attacker) == Domains.NAVAL:
        terrain[attacker_pos.y][attacker_pos.x] = "water"
    if Domains.domain(defender) == Domains.NAVAL:
        terrain[defender_pos.y][defender_pos.x] = "water"
    elif cover and Domains.domain(defender) == Domains.GROUND:
        terrain[defender_pos.y][defender_pos.x] = "forest"
    Logistics.equip(attacker)
    Logistics.equip(defender)
    var state: Dictionary = Session.start([attacker,defender],terrain,side,fog)
    var snapshot: Dictionary = state.duplicate(true)
    var encoded: String = Codec.encode(state)
    assert(not encoded.is_empty() and Codec.decode(encoded) == state)
    attacker = state["units"][0]
    defender = state["units"][1]
    var visible: bool = not fog or Visibility.is_unit_visible(state,side,"D")
    var counter_visible: bool = not fog or Visibility.is_unit_visible(state,1-side,"A")
    var legal: bool = visible and Turns.in_attack_range(attacker,defender) and Logistics.can_fire(attacker)
    var expected: Dictionary = Combat.preview_exchange(attacker,defender,counter_visible,terrain,{},state["units"])
    var order: Dictionary = Session.attack(state,"A","D")
    assert(state == snapshot and order.get("valid",false) == legal)
    if not legal:
        assert(order["state"] == state)
        return {"legal":false,"visible":visible,"damage":0,"counter_damage":0,"loss_hp":0,"consumed":false,"winner":-1}
    assert(expected.get("valid",false))
    var next: Dictionary = order["state"]
    var consumed: bool = attacker_role in Combat.ONE_WAY_ROLES
    assert(int(order["damage"]) == int(expected["damage"]))
    assert(int(order["counter_damage"]) == int(expected["counter_damage"]))
    assert(bool(order["counter_spent"]) == bool(expected["counter_spent"]))
    assert(next["units"][1]["hp"] == expected["defender_hp"])
    assert(next["units"][0]["hp"] == (0 if consumed else expected["attacker_hp"]))
    assert(next["units"][0]["acted"] and str(order.get("consumed_unit_id","")) == ("A" if consumed else ""))
    assert(int(next["winner"]) == Turns.winner(next["units"]))
    if attacker.has("ammo"):
        assert(int(next["units"][0]["ammo"]) == int(attacker["ammo"])-1)
    if defender.has("ammo"):
        assert(int(next["units"][1]["ammo"]) == int(defender["ammo"])-(1 if expected["counter_spent"] else 0))
    var result_bytes: String = Codec.encode(next)
    assert(not result_bytes.is_empty() and Codec.decode(result_bytes) == next)
    # Public threat preview cannot depend on private defender ammunition or
    # reaction readiness, even when the unit itself is visible.
    var altered: Dictionary = defender.duplicate(true)
    if altered.has("ammo"):
        altered["ammo"] = 0
    altered["reacted"] = not bool(defender.get("reacted",false))
    assert(Combat.public_preview_exchange(attacker,defender,terrain,{},state["units"]) == Combat.public_preview_exchange(attacker,altered,terrain,{},[attacker,altered]))
    var winner: int = next["winner"]
    return {"legal":true,"visible":visible,"damage":order["damage"],"counter_damage":order["counter_damage"],
        "loss_hp":int(attacker["hp"])-int(next["units"][0]["hp"]),"consumed":consumed,
        "winner":-1 if winner == -1 else (0 if winner == side else 1)}

func _initialize() -> void:
    var roles: Array = Roles.ORDER.duplicate()
    roles.append_array(Arsenal.ORDER)
    assert(roles.size() == 32)
    var shard_text: String = OS.get_environment("TARVOKA_MATCHUP_SHARD")
    var shard: int = -1
    if not shard_text.is_empty():
        assert(shard_text.is_valid_int())
        shard = int(shard_text)
        assert(shard >= 0 and shard < 8)
    var exchanges := 0
    var valid_exchanges := 0
    var rows := 0
    for index in range(roles.size()):
        if shard >= 0 and int(index/4) != shard:
            continue
        var attacker_role: String = roles[index]
        var profile: Dictionary = Roles.make_unit("A",0,Vector2i(1,3),attacker_role)
        var min_range: int = profile["attack_min_range"]
        var max_range: int = profile["attack_range"]
        var distances: Array[int] = []
        for distance in [1,min_range,max_range,max_range+1]:
            if not distance in distances:
                distances.append(distance)
        for defender_role in roles:
            var defender: Dictionary = Roles.make_unit("D",1,Vector2i(2,3),str(defender_role))
            for distance in distances:
                for fog in [false,true]:
                    for cover in [false,true]:
                        # A forest cannot change naval/aerial defender cover;
                        # don't repeat an identical terrain fixture.
                        if cover and Domains.domain(defender) != Domains.GROUND:
                            continue
                        var left: Dictionary = _probe(attacker_role,str(defender_role),distance,0,fog,cover)
                        var right: Dictionary = _probe(attacker_role,str(defender_role),distance,1,fog,cover)
                        assert(left == right)
                        exchanges += 2
                        if left["legal"]:
                            valid_exchanges += 2
                        if distance == min_range and not fog and not cover:
                            var attacker_cost: int = Economy.cost(attacker_role)
                            var defender_cost: int = Economy.cost(str(defender_role))
                            var damage_value: float = float(defender_cost)*float(left["damage"])/float(defender["hp"])
                            var loss_value: float = float(attacker_cost)*float(left["loss_hp"])/float(profile["hp"])
                            print("MATCHUP_ROW " + JSON.stringify({"attacker":attacker_role,"defender":defender_role,
                                "attacker_domain":Domains.domain(profile),"defender_domain":Domains.domain(defender),
                                "distance":distance,"attacker_cost":attacker_cost,"defender_cost":defender_cost,
                                "exchange":left,"hp_weighted_value_dealt":damage_value,"hp_weighted_value_lost":loss_value}))
                            rows += 1
    assert(rows == (1024 if shard == -1 else 128))
    assert(exchanges > rows and valid_exchanges >= 0)
    print("MATCHUP_TOTAL " + JSON.stringify({"shard":shard,"rows":rows,"exchanges":exchanges,"legal":valid_exchanges}))
    print("PASS competitive matchup matrix: mirrored range/domain/cover/fog contracts and legal exchange accounting")
    quit(0)
