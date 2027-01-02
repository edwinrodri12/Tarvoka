extends RefCounted
class_name TarvokaOpeningBalance

# A deliberately SMALL, public, one-turn deployment constraint for the side
# choosing initiative. No HP/weapon/money/vision bonus for either faction.
# The same initial unit roster produces the same cap for Blue or Red.
const MAX_FIRST_ORDERS := 3
const MAX_VALID_LIMIT := 3
# Whoever replies in a duel also starts with this much more. Measured with the
# computer on both sides and no powers (90 duels each, 24-dic): the starter
# took 55 % of the points with 200, 50 % with 300 and 41 % with 400.
const REPLY_CREDITS := 300

# Relays on the smallest board without Conquest: whoever starts is first on
# them and, with the computer on both sides, won 73 % at every level (credits
# or fewer orders changed nothing). The reply begins with part of the signal:
# 2 of 5, 3 of 10 or 9 of 20 leave it between 42 % and 55 % (2-ene).
static func reply_signal(state: Dictionary) -> int:
    var control: Variant = state.get("control")
    var economy: Variant = state.get("economy")
    if not control is Dictionary or not control.get("fair_round",false) or not state.has("opening"):
        return 0
    if state["terrain"].size() != 8 or state["terrain"][0].size() != 10 or (economy is Dictionary and economy.get("conquest_opening",false)):
        return 0
    return signal_for(int(control["target"]))

static func signal_for(target: int) -> int:
    match target:
        5: return 2
        10: return 3
        20: return 9
    return 0

static func compensate(state: Dictionary) -> void:
    var signal_lead: int = reply_signal(state)
    if signal_lead > 0:
        state["control"]["scores"][1-int(state["faction"])] = signal_lead
    var economy: Variant = state.get("economy")
    if economy is Dictionary and state.has("opening") and not economy.has("commands"):
        economy["credits"][1-int(state["faction"])] += REPLY_CREDITS

static func create(units: Array, starter: int) -> Dictionary:
    if starter not in [0,1]:
        return {}
    var active: int = 0
    for unit in units:
        if unit is Dictionary and int(unit.get("faction",-1)) == starter and int(unit.get("hp",0)) > 0:
            active += 1
    if active < 1:
        return {}
    return {"starter":starter, "limit":mini(MAX_FIRST_ORDERS,active), "used":0}

static func valid(data: Dictionary) -> bool:
    return data.get("starter",null) is int and int(data["starter"]) in [0,1] and data.get("limit",null) is int and int(data["limit"]) >= 1 and int(data["limit"]) <= MAX_VALID_LIMIT and data.get("used",null) is int and int(data["used"]) >= 0 and int(data["used"]) <= int(data["limit"])

static func can_order(state: Dictionary) -> bool:
    if not state.has("opening"):
        return true
    var opening = state["opening"]
    if not opening is Dictionary or not valid(opening):
        return false
    return int(state.get("faction",-1)) == int(opening["starter"]) and int(opening["used"]) < int(opening["limit"])

static func record(next_state: Dictionary) -> void:
    if next_state.has("opening") and next_state["opening"] is Dictionary:
        next_state["opening"]["used"] = mini(int(next_state["opening"]["limit"]),int(next_state["opening"]["used"])+1)

static func remaining(state: Dictionary) -> int:
    if not state.has("opening") or not state["opening"] is Dictionary or not valid(state["opening"]):
        return -1
    return maxi(0,int(state["opening"]["limit"])-int(state["opening"]["used"]))
