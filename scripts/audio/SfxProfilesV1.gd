extends RefCounted
class_name TarvokaSfxProfilesV1

# Movement, default weapon, target impact, optional special action.
# Art/engine aliases remain distinct keys; don't change the gameplay roster.
const PROFILES := {
    "line": [
        "step_grass",
        "rifle",
        "impact_soft"
    ],
    "scout": [
        "step_grass",
        "rifle",
        "impact_soft"
    ],
    "bulwark": [
        "engine_tracked",
        "tank_cannon",
        "impact_metal"
    ],
    "piercer": [
        "step_grass",
        "rocket",
        "impact_soft"
    ],
    "artillery": [
        "engine_tracked",
        "artillery",
        "impact_metal"
    ],
    "assault": [
        "step_grass",
        "rifle",
        "impact_soft"
    ],
    "engineer": [
        "step_grass",
        "rifle",
        "impact_soft",
        "repair"
    ],
    "apc": [
        "engine_wheeled",
        "mounted_mg",
        "impact_metal",
        "ramp"
    ],
    "ifv": [
        "engine_tracked",
        "autocannon",
        "impact_metal",
        "ramp"
    ],
    "tank": [
        "engine_tracked",
        "tank_cannon",
        "impact_metal"
    ],
    "spg": [
        "engine_tracked",
        "artillery",
        "impact_metal"
    ],
    "mlrs": [
        "engine_tracked",
        "rocket_salvo",
        "impact_metal"
    ],
    "mobile_aa": [
        "engine_wheeled",
        "autocannon",
        "impact_metal",
        "radar"
    ],
    "sam": [
        "engine_wheeled",
        "missile",
        "impact_metal",
        "radar"
    ],
    "ew": [
        "engine_wheeled",
        "",
        "impact_metal",
        "ew"
    ],
    "logistics": [
        "engine_wheeled",
        "",
        "impact_metal",
        "supply"
    ],
    "uav_recon": [
        "drone_rotor",
        "",
        "impact_airframe",
        "radar"
    ],
    "fpv": [
        "drone_rotor",
        "",
        "impact_airframe"
    ],
    "loitering": [
        "drone_rotor",
        "",
        "impact_airframe"
    ],
    "ucav": [
        "jet_light",
        "missile",
        "impact_airframe"
    ],
    "attack_heli": [
        "rotor_heavy",
        "autocannon",
        "impact_airframe"
    ],
    "transport_heli": [
        "rotor_heavy",
        "",
        "impact_airframe",
        "ramp"
    ],
    "fighter": [
        "jet_light",
        "missile",
        "impact_airframe"
    ],
    "bomber": [
        "jet_heavy",
        "bomb_release",
        "impact_airframe"
    ],
    "patrol": [
        "boat_light",
        "mounted_mg",
        "impact_metal"
    ],
    "missile_boat": [
        "boat_light",
        "missile",
        "impact_metal"
    ],
    "corvette": [
        "ship_heavy",
        "naval_cannon",
        "impact_metal"
    ],
    "frigate": [
        "ship_heavy",
        "naval_cannon",
        "impact_metal",
        "sonar"
    ],
    "destroyer": [
        "ship_heavy",
        "naval_cannon",
        "impact_metal",
        "sonar"
    ],
    "submarine": [
        "submarine",
        "torpedo",
        "impact_water",
        "sonar"
    ],
    "landing_ship": [
        "ship_heavy",
        "",
        "impact_metal",
        "ramp"
    ],
    "usv": [
        "boat_light",
        "",
        "impact_water"
    ],
    "infantry_urban": [
        "step_urban",
        "rifle",
        "impact_soft"
    ],
    "infantry_defense": [
        "step_grass",
        "rifle",
        "impact_soft"
    ],
    "infantry_antitank": [
        "step_grass",
        "rocket",
        "impact_soft"
    ],
    "infantry_engineer": [
        "step_grass",
        "",
        "impact_soft",
        "repair"
    ],
    "infantry_sniper": [
        "step_grass",
        "sniper",
        "impact_soft"
    ],
    "infantry_logistic": [
        "step_grass",
        "",
        "impact_soft",
        "supply"
    ],
    "infantry_medic": [
        "step_grass",
        "",
        "impact_soft",
        "medical"
    ],
    "infantry_commando": [
        "step_grass",
        "rifle",
        "impact_soft"
    ],
    "aa_mobile": [
        "engine_wheeled",
        "autocannon",
        "impact_metal",
        "radar"
    ],
    "ew_mobile": [
        "engine_wheeled",
        "",
        "impact_metal",
        "ew"
    ],
    "logistics_mobile": [
        "engine_wheeled",
        "",
        "impact_metal",
        "supply"
    ]
}
const CONSUMABLE := ["fpv","loitering","usv"]

static func cue(role: String, event: String) -> String:
    var p: Array = PROFILES.get(role,[])
    if p.is_empty():
        return ""
    match event:
        "move": return str(p[0])
        "attack": return str(p[1])
        "impact": return str(p[2])
        "special": return str(p[3]) if p.size()>3 else ""
        "destroy":
            if p[2]=="impact_soft": return "body_fall"
            if p[2]=="impact_airframe": return "airframe_crash"
            if role in ["patrol","missile_boat","corvette","frigate","destroyer","submarine","landing_ship","usv"]: return "sinking_hull"
            return "explosion_heavy"
        "capture": return "capture" if str(p[0]).begins_with("step_") else ""
        "fire_missiles": return "missile" if role=="attack_heli" else ""
        "reload": return "reload" if not str(p[1]).is_empty() else ""
        "hit_explosive": return "explosion_light" if p[2]=="impact_soft" else "explosion_heavy"
        "damage_fire": return "fire_loop" if p[2]!="impact_soft" else ""
    return ""

# These are candidate mappings, not a claim that every native rig is wired.
static func preview_cue(role: String, action: String) -> String:
    if action in ["stop","damage_0","damage_1","damage_2","damage_3","aim","turn_turret"]:
        return ""
    if action=="damage_4" or action=="heli_destroy_slow":
        return cue(role,"destroy")
    if action.begins_with("hit_bullet") or action in ["fighter_hit","damaged","heli_bullet_slow"]:
        return cue(role,"impact")
    if action in ["hit_explosion","hit_explosive","fighter_hit_explosive","heli_missile_slow"]:
        return cue(role,"hit_explosive")
    if action in ["move","move_turn","hover","fighter_move","p06_fleet_move","g11_battle_move","g11_turn_left","g11_turn_right","g11_slope"]:
        return cue(role,"move")
    if action in ["attack","fighter_attack","g11_attack_slow","g11_battle_attack","g13_attack_air","g13_attack_ground","p06_fleet_attack"]:
        return cue(role,"attack")
    if action in ["fire_missiles","capture"]:
        return cue(role,action)
    if action in ["open_ramp","close_ramp","work","engineer_v6_pack","engineer_v6_inspect","g13_scan"]:
        return cue(role,"special")
    if action=="cooldown":
        return cue(role,"reload")
    return ""
