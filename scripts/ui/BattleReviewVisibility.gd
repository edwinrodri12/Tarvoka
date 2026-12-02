extends RefCounted

const Visibility = preload("res://scripts/core/Visibility.gd")

# Presentation boundary only. A terminal authoritative winner allows a
# read-only battlefield review; never erase fog or update exploration.
static func finished(state: Dictionary) -> bool:
    var winner = state.get("winner",-1)
    return winner is int and winner in [0,1]

static func fog_active(state: Dictionary) -> bool:
    return Visibility.enabled(state) and not finished(state)
