extends RefCounted

# Exercise the same validated routes as the individual playable tests in
# one isolated profile. Preserve the bridge, then take the C24 loss.
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Opponent = preload("res://scripts/core/BasicAI.gd")
const Battle = preload("res://scripts/core/BattleSession.gd")
const First = preload("res://scripts/core/CampaignMission.gd")
const Bridge = preload("res://scripts/core/CampaignBridgeMission.gd")
const Rear = preload("res://scripts/core/CampaignRearGuardMission.gd")
const Sea = preload("res://scripts/core/CampaignMissingConvoyMission.gd")
const Orders = preload("res://scripts/core/CampaignDividedOrdersMission.gd")
const SearchRoute = preload("res://tests/test_campaign_missing_convoy.gd")
const RelayRoute = preload("res://tests/test_campaign_divided_orders.gd")
const C03 = preload("res://tests/test_playable_campaign_c03.gd")
const C04 = preload("res://tests/test_playable_campaign_c04.gd")
const C05 = preload("res://tests/test_playable_campaign_c05.gd")
const C06 = preload("res://tests/test_playable_campaign_c06.gd")
const C07 = preload("res://tests/test_playable_campaign_c07.gd")
const C08 = preload("res://tests/test_playable_campaign_c08.gd")
const C09 = preload("res://tests/test_playable_campaign_c09.gd")
const C10 = preload("res://tests/test_playable_campaign_c10.gd")
const C11 = preload("res://tests/test_playable_campaign_c11.gd")
const C13 = preload("res://tests/test_playable_campaign_c13.gd")
const C14 = preload("res://tests/test_playable_campaign_c14.gd")
const C15 = preload("res://tests/test_playable_campaign_c15.gd")
const C16 = preload("res://tests/test_playable_campaign_c16.gd")
const C17 = preload("res://tests/test_playable_campaign_c17.gd")
const C18 = preload("res://tests/test_playable_campaign_c18.gd")
const C19 = preload("res://tests/test_playable_campaign_c19.gd")
const C20 = preload("res://tests/test_playable_campaign_c20.gd")
const C21 = preload("res://tests/test_playable_campaign_c21.gd")
const C22 = preload("res://tests/test_playable_campaign_c22.gd")
const C23 = preload("res://tests/test_playable_campaign_c23.gd")
const C24 = preload("res://tests/test_playable_campaign_c24.gd")
const C26 = preload("res://tests/test_playable_campaign_c26.gd")
const C27 = preload("res://tests/test_playable_campaign_c27.gd")

# The chapter with its tank and the vehicle of the rival is another fight.
const EXERCISE := [["move:C01_N1:3:3","move:C01_N2:4:4","move:C01_N3:4:6"],["move:C01_N1:4:2","move:C01_N2:5:5","move:C01_N3:5:4"]]
const REINFORCED := [["move:C01_N1:3:3","move:C01_N3:3:4","move:V1:5:4","move:C01_N2:4:4"],
    ["attack:V1:W1","move:C01_N1:4:2","attack:C01_N1:C01_R1","move:C01_N2:5:5","move:C01_N3:3:2"]]

static func exercise() -> Dictionary:
    var mission := First.start_c01()
    # The two exposed guards cannot both survive the normal AI response
    # without the third guard. Match TouchBoard's action budget and policy.
    for orders in REINFORCED if First.Maps.edition_of(mission) == First.Maps.LATEST else EXERCISE:
        var battle: Dictionary = mission["battle"]
        for order in orders:
            var words: PackedStringArray = order.split(":")
            var done: Dictionary = Battle.attack(battle,words[1],words[2]) if words[0] == "attack" else Battle.move(battle,words[1],First.Maps.at(battle,Vector2i(words[2].to_int(),words[3].to_int())))
            assert(done["valid"])
            battle = done["state"]
        for side in [0,1]:
            if side == 1:
                var actions := 0
                for _step in range(battle["units"].size()*2):
                    var response := Opponent.step(battle)
                    if not response["valid"]:
                        break
                    battle = response["state"]
                    actions += 1
                assert(actions > 0)
            var phase := Battle.end_turn(battle)
            assert(phase["valid"])
            battle = phase["state"]
            mission = First.after_phase(mission,battle,side)
    assert(mission["status"] == "completed" and mission["phase_count"] == 4)
    return mission
static func _route(rules: GDScript, path: Array) -> Dictionary:
    var state: Dictionary = rules.start()
    for order in path:
        var result: Dictionary = rules.act(state,order)
        assert(result["valid"],order)
        state = result["state"]
    return state

static func through_orders() -> void:
    assert(Access.remember_c01(exercise()))
    assert(Access.can_start_c02() and Access.remember_c02(C03._complete_recon()))
    assert(Access.can_start_c03() and Access.remember_c03(C04._complete_c03()))
    assert(Access.can_start_c04() and Access.remember_c04(C05._complete_c04()))
    assert(Access.can_start_c05() and Access.remember_c05(C06._complete_c05()))
    assert(Access.can_start_c06() and Access.remember_c06(C07._completed_supply()))
    assert(Access.can_start_c07())
    C08._earn_c07()
    assert(Access.can_start_c08())
    C09._earn_c08()
    assert(Access.can_start_c09())
    C10._earn_c09()
    assert(Access.can_start_c10())
    C11._earn_c10()
    assert(Access.can_start_c11())
    var crossing := _route(Bridge,["embark:G","embark:R","move:A:4:3","unload:5:3","hold","end"])
    assert(Access.remember_c11(crossing))
    assert(Access.can_start_c12())
    C13._earn_c12()
    assert(Access.can_start_c13())
    C14._earn_c13()
    var actions := [
        C15._earn_c14,
        C16._earn_c15,
        C17._earn_c16,
        C18._earn_c17,
        C19._earn_c18,
        C20._earn_c19,
        C21._earn_c20,
        C22._earn_c21,
        C23._earn_c22,
        C24._earn_c23
    ]
    for index in range(actions.size()):
        assert(Access.can_start_scenario(index+14))
        actions[index].call()
    assert(Access.can_start_scenario(24))
    var loss := _route(Rear,["move:R:4:5","end","move:R:2:5","end","withdraw:R"])
    assert(loss["status"] == "lost" and Access.remember_scenario(24,loss))
    assert(Access.can_start_scenario(25))
    C26._earn_c25()
    assert(Access.can_start_scenario(26))
    C27._earn_c26()
    assert(Access.can_start_scenario(27))
    assert(Access.remember_scenario(27,_route(Sea,SearchRoute.WINNING)))
    assert(Access.can_start_scenario(28))
    assert(Access.remember_scenario(28,_route(Orders,RelayRoute.RELAY)))
    assert(Access.can_start_scenario(29))
