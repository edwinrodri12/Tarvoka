extends RefCounted
class_name TarvokaDomains

# A unit's battlefield domain is independent from its combat role. Existing
# unit saves omit both new fields and must stay ground-only for targeting.
const GROUND := "ground"
const AIR := "air"
const NAVAL := "naval"
const TYPES := [GROUND, AIR, NAVAL]

static func valid_domain(value: Variant) -> bool:
    return value is String and value in TYPES

static func domain(unit: Dictionary) -> String:
    var value: Variant = unit.get("domain", GROUND)
    return str(value) if valid_domain(value) else ""

static func targets(unit: Dictionary) -> Array:
    # Empty means a noncombat role; legacy attackers can hit ground only.
    return unit.get("target_domains", [GROUND]) if unit.get("target_domains", [GROUND]) is Array else []

# Three registered domains fit in three bits. Validate every element,
# including duplicates, without allocating a temporary Dictionary.
static func _domain_bit(value: Variant) -> int:
    if not value is String:
        return 0
    match value:
        GROUND:
            return 1
        AIR:
            return 2
        NAVAL:
            return 4
    return 0

# Negative means malformed; zero is a legal noncombat target list.
static func _target_mask(value: Variant) -> int:
    if not value is Array or value.size() > TYPES.size():
        return -1
    var mask := 0
    for target in value:
        var bit: int = _domain_bit(target)
        if bit == 0 or (mask & bit) != 0:
            return -1
        mask |= bit
    return mask

static func valid_targets(value: Variant) -> bool:
    return _target_mask(value) >= 0

static func can_attack(attacker: Dictionary, defender: Dictionary) -> bool:
    if _domain_bit(attacker.get("domain",GROUND)) == 0:
        return false
    var destination: int = _domain_bit(defender.get("domain",GROUND))
    if destination == 0:
        return false
    var mask: int = _target_mask(attacker.get("target_domains",[GROUND]))
    return mask >= 0 and (mask & destination) != 0

static func layer(unit: Dictionary) -> String:
    # Aircraft fly above the surface; ships and soldiers share the surface
    # occupancy plane but have different terrain passability.
    return AIR if domain(unit) == AIR else "surface"
