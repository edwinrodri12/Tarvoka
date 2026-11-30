extends RefCounted

# Candidate policies for the laboratory, NOT the player-facing difficulty
# selector. Names describe behavior, not an unverified strength ranking.
const CANDIDATES := ["cautious","normal","direct","direct_relay"]

static func known(id: String) -> bool:
    return id in CANDIDATES

static func options(id: String) -> Dictionary:
    match id:
        "cautious":
            return {"guarded_finish":true}
        "direct":
            return {"shallow_tactics":true}
        "direct_relay":
            return {"shallow_tactics":true,"relay_urgency":true}
        _:
            return {}
