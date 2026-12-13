extends RefCounted
class_name TarvokaCombatPreviewData

const Hints = preload("res://scripts/core/TacticalHints.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const Terrain = preload("res://scripts/core/TerrainTactics.gd")
const Domains = preload("res://scripts/core/Domains.gd")

# Public, pure, confirmation-time forecast. All numbers come from
# TacticalHints.attack_options: the same exact-ID forecast used to confirm attacks.
# Enemy ammunition and 'reacted' status are intentionally never read.
static func estimate(state: Dictionary, pending: Dictionary) -> Dictionary:
    var none: Dictionary = {"valid":false,"reason":"Sin ataque preparado"}
    if not pending.get("kind") is String or pending["kind"] != "attack" or not pending.get("unit_id") is String or not pending.get("target_id") is String:
        return none
    var attacker_id: String = pending["unit_id"]
    var defender_id: String = pending["target_id"]
    var cell: Variant = pending.get("cell")
    if attacker_id.is_empty() or defender_id.is_empty() or attacker_id == defender_id or not cell is Vector2i:
        return none
    if not state.get("faction") is int or state["faction"] not in [0,1] or not state.get("winner") is int or state["winner"] != -1 or not state.get("units") is Array or not state.get("terrain") is Array:
        return none
    var faction: int = state["faction"]
    var own: Dictionary = {}
    for unit in state["units"]:
        if _public_actor(unit,attacker_id,faction):
            own = unit
            break
    if own.is_empty():
        return none
    # Cheap identity rejection before any combat query. This prefilter
    # never publishes target data: unseen/absent/malformed all deny alike.
    var unavailable: Dictionary = {"valid":false,"reason":"Objetivo fuera de alcance. Cancela la orden."}
    var found:bool=false
    for enemy in state["units"]:
        if _public_actor(enemy,defender_id,1-faction) and enemy["pos"]==cell:
            found=true
            break
    if not found:
        return unavailable
    # The exact legal attack query owns its fresh observed roster. Reuse
    # only the detached public identity attached to a successful option.
    var quote:Dictionary=Hints.attack_options_with_public_targets(state,attacker_id,cell)
    var opponent:Dictionary=quote["targets"].get(defender_id,{})
    var entry:Dictionary=quote["options"].get(defender_id,{})
    if not _public_actor(opponent,defender_id,1-faction) or entry.is_empty():
        return unavailable
    var dealt: int = maxi(0,int(entry.get("damage",0)))
    var possible_counter: int = maxi(0,int(entry.get("counter_damage",0)))
    var own_hp: int = maxi(0,int(own.get("hp",0)))
    var enemy_hp: int = maxi(0,int(opponent.get("hp",0)))
    var own_role: String = str(own.get("role",""))
    var is_consumable: bool = own_role in BattleActions.ONE_WAY_ROLES
    var enemy_role: String = str(opponent.get("role",""))
    var attack_bonus: int = int(entry.get("terrain_attack_bonus",0))
    var defender_cover: int = int(entry.get("terrain_defense_cover",0))
    var flank: bool = bool(entry.get("flanked",false))
    var notes: Array[String] = []
    if Domains.domain(own) == Domains.GROUND and Domains.domain(opponent) == Domains.GROUND:
        var own_ground: String = Terrain.tile_at(state["terrain"],own["pos"])
        var enemy_ground: String = Terrain.tile_at(state["terrain"],opponent["pos"])
        var height_advantage: int = Terrain.height_of(own_ground) - Terrain.height_of(enemy_ground)
        if height_advantage > 0:
            notes.append("Ataque desde altura: +1")
        elif height_advantage < 0:
            notes.append("Ataque cuesta arriba: -1")
    if attack_bonus != 0:
        notes.append("Posición: ataque %+d" % attack_bonus)
    if defender_cover > 0:
        notes.append("Cobertura enemiga: +%d" % defender_cover)
    if flank:
        notes.append("Flanqueo activo")
    if notes.is_empty():
        notes.append("Sin modificadores de terreno")
    if is_consumable:
        notes.append("Munición de un solo uso: el atacante se consume al impactar")
    return {
        "valid":true,
        "attacker":Roles.label(own_role),"defender":Roles.label(enemy_role),
        "attacker_id":attacker_id,"defender_id":defender_id,
        "attacker_hp":own_hp,"defender_hp":enemy_hp,
        "enemy_loss":mini(enemy_hp,dealt),
        "counter_max":mini(own_hp,possible_counter),
        "attacker_after_min":0 if is_consumable else maxi(0,own_hp-possible_counter),
        "consumed":is_consumable,
        "defender_after":maxi(0,enemy_hp-dealt),
        "lethal":bool(entry.get("defeated",false)),
        "explanation":"  ·  ".join(notes),
        "counter_note":"Respuesta enemiga MAXIMA estimada. La municion y reaccion rival no son visibles."
    }


# Pure presentation contract shared by the compact notice and both cards.
# No new battle calculation or authority is created by binding a quote.
static func valid_public_quote(value: Dictionary) -> bool:
    if not value.get("valid") is bool or not value["valid"]:
        return false
    for field in ["attacker","defender","attacker_id","defender_id","explanation","counter_note"]:
        if not value.get(field) is String or value[field].is_empty():
            return false
    if value["attacker_id"] == value["defender_id"]:
        return false
    for field in ["attacker_hp","defender_hp","enemy_loss","counter_max","attacker_after_min","defender_after"]:
        if not value.get(field) is int or value[field]<0:
            return false
    if value["attacker_hp"]<=0 or value["defender_hp"]<=0 or value["enemy_loss"]>value["defender_hp"] or value["counter_max"]>value["attacker_hp"]:
        return false
    if not value.get("consumed") is bool or not value.get("lethal") is bool:
        return false
    # The public lethal flag is derived from remaining HP, not a second
    # source of truth. Destroyed defenders and one-way attackers cannot
    # produce a counterattack under BattleActions.preview_exchange.
    if value["lethal"]!=(value["defender_after"]==0):
        return false
    if (value["lethal"] or value["consumed"]) and value["counter_max"]!=0:
        return false
    var own_after: int = 0 if value["consumed"] else value["attacker_hp"]-value["counter_max"]
    return value["attacker_after_min"]==own_after and value["defender_after"]==value["defender_hp"]-value["enemy_loss"]

# Public identity fields only. Enemy logistics and action flags remain
# outside this presentation contract, including when fog is disabled.
static func _public_actor(value: Variant, uid: String, side: int) -> bool:
    return value is Dictionary and value.get("id") is String and value["id"] == uid and value.get("faction") is int and value["faction"] == side and value.get("hp") is int and value["hp"] > 0 and value.get("pos") is Vector2i and (not value.has("role") or (value["role"] is String and Roles.valid(value["role"])))
