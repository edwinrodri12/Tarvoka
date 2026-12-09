extends RefCounted
class_name TarvokaResultsData

const Review = preload("res://scripts/ui/BattleReviewVisibility.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")

# Read-only end-of-battle facts. No fabricated accuracy, damage dealt or
# "units produced": older saved matches have no historical action ledger.
# Do not mutate battle state or the SaveCodec format to make a prettier card.
static func report(state: Dictionary) -> Dictionary:
    # Only a real terminal phase authorizes the unredacted end report.
    if not Review.finished(state) or not state.get("units") is Array:
        return {"valid":false}
    var winner: int = state["winner"]
    var survivors := [0,0]
    var remaining_hp := [0,0]
    var recorded_losses := [0,0]
    var surviving_roles: Array = [{},{}]
    var recorded_ids: Dictionary = {}
    for unit in state["units"]:
        # Incomplete army records cannot support exact totals. Reject the
        # report rather than counting malformed HP as a destroyed unit.
        if not unit is Dictionary or not unit.get("id") is String or unit["id"].is_empty() or recorded_ids.has(unit["id"]) or not unit.get("faction") is int or unit["faction"] not in [0,1] or not unit.get("hp") is int or unit["hp"] < 0:
            return {"valid":false}
        recorded_ids[unit["id"]] = true
        var side: int = unit["faction"]
        var hp: int = unit["hp"]
        if hp <= 0:
            recorded_losses[side] += 1
            continue
        survivors[side] += 1
        remaining_hp[side] += hp
        var role: String = unit["role"] if unit.get("role") is String else ""
        if not role.is_empty():
            surviving_roles[side][role] = int(surviving_roles[side].get(role,0))+1
    var terrain: Array = state["terrain"] if state.get("terrain") is Array else []
    var control: Variant = state.get("control")
    var has_relay: bool = control is Dictionary and Relays.valid(control,terrain)
    var win_by_relay := false
    var signal_scores := [0,0]
    var signal_target := 0
    if has_relay:
        signal_scores = control["scores"].duplicate()
        signal_target = control["target"]
        win_by_relay = signal_scores[winner] >= signal_target
    var city_counts := [0,0]
    var base_counts := [0,0]
    var credits := [0,0]
    var income := [0,0]
    var economy: Variant = state.get("economy")
    var has_economy: bool = economy is Dictionary and Economy.valid(economy,terrain)
    # Omit an unconfirmed optional ledger, not a fabricated zero balance.
    # Valid legacy ledgers retain their original metrics and prices.
    if has_economy:
        credits = economy["credits"].duplicate()
        var city_income: int = Economy.MODERN_CITY_INCOME if economy.get("modern",false) else Economy.CITY_INCOME
        for site in economy["sites"]:
            var owner: int = site["owner"]
            if owner not in [0,1]:
                continue
            if site["kind"] == "city":
                city_counts[owner] += 1
                income[owner] += city_income
            else:
                base_counts[owner] += 1
    var title := "VICTORIA" if winner == 0 else "DERROTA"
    var cause := ("Victoria por control de relés" if win_by_relay else "Victoria por eliminación")
    if not win_by_relay and (survivors[1-winner] > 0 or (state.has("control") and not has_relay)):
        # A legacy terminal save may have a different victory source;
        # never claim a total rout while the loser still has active units.
        cause = "Victoria registrada por el motor de batalla"
    return {
        "valid":true, "winner":winner,"title":title,"cause":cause,
        "survivors":survivors,"hp":remaining_hp,
        "recorded_losses":recorded_losses,
        "surviving_roles":surviving_roles,
        "signal":signal_scores,"signal_target":signal_target,"relay_victory":win_by_relay,
        "has_relay":has_relay,"has_economy":has_economy,
        "cities":city_counts,"bases":base_counts,"credits":credits,"income":income
    }
