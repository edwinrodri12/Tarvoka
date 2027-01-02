extends RefCounted
class_name TarvokaUnitFamilies

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")

# Identity only: the approved family design does not yet define balanced
# technology costs or effects. Existing role IDs remain authoritative for
# combat, production, saves, AI and art. Never use this registry to grant
# unlocks or replace a physical unit.
const BASE_CODES := {"line":"G01","scout":"G03","piercer":"G04","bulwark":"G06","artillery":"G11"}
const VARIANTS := {
    "G02":["G01","urbano"],
    "G08":["G07","vehiculo_combate"],
    "G09":["G06","tanque_principal"],
    "G10":["G11","autopropulsada"],
    "G12":["G11","cohetes"],
    "G14":["G13","sam"],
    "A03":["A02","merodeadora"],
    "M02":["M01","lancha_misilera"],
    "M04":["M03","fragata"]
}
const ACTIVE := ["G01","G03","G04","G05","G06","G07","G11","G13","G15","G16",
    "G17","G18","G19","G20",
    "A01","A02","A04","A05","A06","A07","A08",
    "M01","M03","M05","M06","M07","M08"]
const PROPOSED_NAVAL_LOGISTICS := "M09"

static func active_families() -> Array:
    return ACTIVE.duplicate()

static func legacy_code(role: String) -> String:
    return str(BASE_CODES[role]) if BASE_CODES.has(role) else Arsenal.code(role)

static func role_for_code(code: String) -> String:
    for role in Roles.ORDER:
        if legacy_code(role) == code:
            return role
    for role in Arsenal.ORDER:
        if legacy_code(role) == code:
            return role
    return ""

static func describe_role(role: String) -> Dictionary:
    var code: String = legacy_code(role)
    if code.is_empty() or not Roles.valid(role):
        return {}
    var family: String = code
    var profile := "base"
    if VARIANTS.has(code):
        family = str(VARIANTS[code][0])
        profile = str(VARIANTS[code][1])
    if not family in ACTIVE:
        return {}
    return {"role":role,"legacy_id":code,"family_id":family,"profile_id":profile,"is_base":code == family}

static func describe_code(code: String) -> Dictionary:
    return describe_role(role_for_code(code))

static func roles_for_family(family: String) -> Array:
    if not family in ACTIVE:
        return []
    # Base first, then stable original catalog order. Return detached data.
    var result: Array = [role_for_code(family)]
    for role in Arsenal.ORDER:
        var info: Dictionary = describe_role(role)
        if info.get("family_id","") == family and not info.get("is_base",false):
            result.append(role)
    return result

static func is_proposed(family: String) -> bool:
    return family == PROPOSED_NAVAL_LOGISTICS
