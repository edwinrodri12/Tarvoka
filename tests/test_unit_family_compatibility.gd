extends SceneTree

const F = preload("res://scripts/core/UnitFamilies.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Domains = preload("res://scripts/core/Domains.gd")

# Independent expected table from CAMPAIGN_TECH_LEVELS_V1.md and
# UNIT_ROSTER_AUDIT_V02.md. Existing role identities are not rewritten.
const EXPECTED := {
    "G01":["line","G01","base"],"G02":["assault","G01","urbano"],
    "G03":["scout","G03","base"],"G04":["piercer","G04","base"],
    "G05":["engineer","G05","base"],"G06":["bulwark","G06","base"],
    "G07":["apc","G07","base"],"G08":["ifv","G07","vehiculo_combate"],
    "G09":["tank","G06","tanque_principal"],"G10":["spg","G11","autopropulsada"],
    "G11":["artillery","G11","base"],"G12":["mlrs","G11","cohetes"],
    "G13":["mobile_aa","G13","base"],"G14":["sam","G13","sam"],
    "G15":["ew","G15","base"],"G16":["logistics","G16","base"],
    "A01":["uav_recon","A01","base"],"A02":["fpv","A02","base"],
    "A03":["loitering","A02","merodeadora"],"A04":["ucav","A04","base"],
    "A05":["attack_heli","A05","base"],"A06":["transport_heli","A06","base"],
    "A07":["fighter","A07","base"],"A08":["bomber","A08","base"],
    "M01":["patrol","M01","base"],"M02":["missile_boat","M01","lancha_misilera"],
    "M03":["corvette","M03","base"],"M04":["frigate","M03","fragata"],
    "M05":["destroyer","M05","base"],"M06":["submarine","M06","base"],
    "M07":["landing_ship","M07","base"],"M08":["usv","M08","base"],
    "G17":["infantry_commando","G17","base"],"G18":["infantry_sniper","G18","base"],
    "G19":["infantry_logistic","G19","base"],"G20":["infantry_medic","G20","base"]
}

func _initialize() -> void:
    var all_roles: Array = Roles.ORDER.duplicate()
    all_roles.append_array(Arsenal.ORDER)
    assert(all_roles.size() == 36 and EXPECTED.size() == 36)
    var covered := {}
    var profiles := {}
    var aliases := 0
    for code in EXPECTED:
        var row: Array = EXPECTED[code]
        var role: String = row[0]
        assert(role in all_roles and not covered.has(role))
        covered[role] = true
        var expected := {"role":role,"legacy_id":code,"family_id":row[1],"profile_id":row[2],"is_base":code == row[1]}
        assert(F.describe_role(role) == expected)
        assert(F.describe_code(code) == expected)
        assert(F.legacy_code(role) == code and F.role_for_code(code) == role)
        if Arsenal.valid(role):
            assert(Arsenal.code(role) == code)
        assert(F.describe_role(role) == F.describe_role(F.role_for_code(code)))
        var key: String = "%s/%s" % [row[1],row[2]]
        assert(not profiles.has(key))
        profiles[key] = true
        aliases += int(code != row[1])
        var before: Dictionary = Roles.make_unit("P",0,Vector2i(1,1),role)
        Logistics.equip(before)
        var descriptor: Dictionary = F.describe_role(role)
        descriptor["family_id"] = "M09"
        descriptor["profile_id"] = "forged"
        var after: Dictionary = Roles.make_unit("P",0,Vector2i(1,1),role)
        Logistics.equip(after)
        assert(before == after and before["role"] == role and not after.has("family_id"))
        assert(F.describe_role(role) == expected and Economy.cost(role) > 0)
    assert(covered.size() == 36 and profiles.size() == 36 and aliases == 9)
    var families: Array = F.active_families()
    var domain_counts := {"ground":0,"air":0,"naval":0}
    var members := {}
    for family in families:
        var roster: Array = F.roles_for_family(family)
        assert(not roster.is_empty())
        assert(F.legacy_code(roster[0]) == family)
        var domain: String = Domains.domain(Roles.make_unit("P",0,Vector2i.ZERO,roster[0]))
        domain_counts[domain] += 1
        for role in roster:
            assert(not members.has(role))
            members[role] = true
            assert(F.describe_role(role)["family_id"] == family)
            assert(Domains.domain(Roles.make_unit("P",0,Vector2i.ZERO,role)) == domain)
        roster.clear()
        assert(not F.roles_for_family(family).is_empty())
    assert(families.size() == 27 and members.size() == 36)
    assert(domain_counts == {"ground":14,"air":7,"naval":6})
    assert(F.roles_for_family("G11") == ["artillery","spg","mlrs"])
    assert(F.roles_for_family("G01") == ["line","assault"])
    assert(F.roles_for_family("G06") == ["bulwark","tank"])
    assert(F.roles_for_family("M01") == ["patrol","missile_boat"])
    assert(F.roles_for_family("M03") == ["corvette","frigate"])
    for invalid in ["","M09","G99","a07","A00"]:
        assert(F.describe_code(invalid).is_empty() and F.role_for_code(invalid).is_empty())
        assert(F.roles_for_family(invalid).is_empty())
    for invalid in ["","M09","naval_logistics","tank_principal","unknown"]:
        assert(F.describe_role(invalid).is_empty() and F.legacy_code(invalid).is_empty())
    assert(F.is_proposed("M09") and not F.is_proposed("M08") and not F.is_proposed(""))
    families.clear()
    assert(F.active_families().size() == 27 and not "M09" in F.active_families())
    print("PASS unit family compatibility: 36 roles, 27 active families, 9 variants, M09 proposed only")
    quit(0)
