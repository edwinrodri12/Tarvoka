extends RefCounted

# Candidate policy bundles for offline evaluation, not public difficulty
# levels. No resources, damage, visibility or action budgets are configured.
const BASELINE := "baseline"
const COMPOSITION := "composition"
const COMBINED := "combined"
const COMBINED_RISK := "combined_risk"
const CANDIDATES := [COMPOSITION,COMBINED,COMBINED_RISK]

static func options(profile: String, previous_plan: Dictionary = {}) -> Dictionary:
    if profile not in CANDIDATES:
        return {}
    var result := {"adaptive_composition":true}
    if profile in [COMBINED,COMBINED_RISK]:
        result["adaptive_lethal_retreat"] = true
        result["coordinate_objectives"] = true
        result["coordinate_fire"] = true
        result["objective_plan"] = previous_plan.duplicate(true)
    if profile == COMBINED_RISK:
        result["tactical_influence"] = true
    return result
