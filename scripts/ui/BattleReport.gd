extends RefCounted
class_name TarvokaBattleReport

const Visibility = preload("res://scripts/core/Visibility.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const TacticalHints = preload("res://scripts/core/TacticalHints.gd")
const CampOverlay = preload("res://scripts/ui/CampMapOverlay.gd")

# Faction-aware facts for the landscape command dashboard. This is a
# display-only observer: the owning side can see its full army, while enemy
# numbers under fog count VISIBLE contacts only. Never calculate opponent
# total HP or covert unit readiness from the authoritative state.
static func operational_snapshot(state: Dictionary, viewer: int) -> Dictionary:
    var summary := {
        "allies":0, "move_ready":0, "attack_ready":0,
        "hp":0, "contacts":0, "fog":Visibility.enabled(state)
    }
    if viewer not in [0,1] or not state.get("units") is Array or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return summary
    var turn: Variant = state.get("faction")
    var winner: Variant = state.get("winner")
    var can_order: bool = turn is int and turn == viewer and winner is int and winner == -1 and Opening.can_order(state)
    var fog: bool = summary["fog"]
    var visible: Dictionary = Visibility.visible_cells(state,viewer) if fog else {}
    for unit in state["units"]:
        if not unit is Dictionary or not unit.get("id") is String or unit["id"].is_empty() or not unit.get("hp") is int or unit["hp"] <= 0 or not unit.get("faction") is int or unit["faction"] not in [0,1] or not unit.get("pos") is Vector2i or not Rules.inside(unit["pos"],state["terrain"]):
            continue
        var side: int = unit["faction"]
        if side == viewer:
            summary["allies"] += 1
            summary["hp"] += unit["hp"]
            # Ready means a remaining action and the necessary supplies,
            # not a guarantee that a particular destination/target is legal.
            var moved: Variant = unit.get("moved",false)
            var acted: Variant = unit.get("acted")
            if can_order and moved is bool and acted is bool and not acted:
                if not unit.has("ammo") or (unit["ammo"] is int and unit["ammo"] > 0):
                    summary["attack_ready"] += 1
                if not moved and unit.get("move_points") is int and unit["move_points"] > 0 and (not unit.has("fuel") or unit["fuel"] is int) and Logistics.movement_budget(unit) > 0:
                    summary["move_ready"] += 1
        elif not fog or visible.has(unit["pos"]):
            summary["contacts"] += 1
    return summary

# Both the battlefield rail and the command dashboard read the same
# typed public facts. No second interpretation of flags or fog.
static func field_summary(state: Dictionary, viewer: int = 0) -> String:
    if viewer not in [0,1]:
        return ""
    var facts: Dictionary = operational_snapshot(state,viewer)
    var friendly := "%s: unidades %d | mover %d | atacar %d | HP %d" % ["AZUL" if viewer == 0 else "ROJO",facts["allies"],facts["move_ready"],facts["attack_ready"],facts["hp"]]
    if facts["fog"]:
        return friendly + "\nContactos enemigos visibles: %d (otros pueden estar ocultos)" % facts["contacts"]
    return friendly + "\n%s: %d unidades activas" % ["ROJO" if viewer == 0 else "AZUL",facts["contacts"]]

static func terminal_summary(state: Dictionary, viewer: int = 0) -> String:
    if viewer not in [0,1]:
        return ""
    var alive := [0, 0]
    var losses := [0, 0]
    var hp := [0, 0]
    for unit in state.get("units", []):
        if not (unit is Dictionary):
            continue
        var faction := int(unit.get("faction", -1))
        if faction not in [0, 1]:
            continue
        if int(unit.get("hp", 0)) > 0:
            alive[faction] += 1
            hp[faction] += int(unit["hp"])
        else:
            losses[faction] += 1
    var report := "Aliadas: %d activas, %d bajas. Enemigas: %d activas, %d bajas." % [
        alive[viewer], losses[viewer], alive[1-viewer], losses[1-viewer]
    ]
    report += "\nHP restante: aliadas %d | enemigas %d." % [hp[viewer], hp[1-viewer]]
    if state.has("control"):
        var objective: Dictionary = state["control"]
        report += "\nSenal final: Azul %d | Rojo %d (meta %d)." % [
            int(objective["scores"][0]), int(objective["scores"][1]), int(objective["target"])
        ]
    return report

# Read only the structure on an explicitly inspected public tile. A
# hidden hostile marker must not expose even its existence or HP.
# Prefilter the cell before calculating a visibility snapshot.
static func camp_inspection(state:Dictionary,viewer:int,cell:Vector2i)->Dictionary:
    if viewer not in [0,1] or not state.get("camps",[]) is Array or cell.x<0 or cell.y<0:
        return {}
    var found:Dictionary={}
    for camp in state.get("camps",[]):
        if not camp is Dictionary or not camp.get("pos") is Vector2i or camp["pos"]!=cell:
            continue
        if not found.is_empty():
            return {} # Ambiguous structural target.
        found=camp
    if found.is_empty():
        return {}
    for marker in CampOverlay.snapshots(state,viewer):
        if marker["pos"]==cell:
            return {"kind":marker["kind"],"owner":marker["owner"],
                "hp":found["hp"],"max_hp":found["max_hp"]}
    return {}

static func camp_inspection_label(info:Dictionary,viewer:int)->String:
    if info.is_empty():
        return ""
    return "%s %s · %d/%d PV" % [str(info["kind"]).capitalize(),
        "aliado" if info["owner"]==viewer else "rival",info["hp"],info["max_hp"]]

# Use the very same legal structural quote as the real action. The
# remaining HP is not inferred from a stale scene or hidden unit.
static func camp_attack_readout(intent:Dictionary)->String:
    if intent.get("kind")!="attack_camp" or not intent.get("details") is Dictionary:
        return ""
    var detail:Dictionary=intent["details"]
    if not detail.get("valid",false):
        return ""
    return "%s · %d→%d PV%s" % [intent["target_id"],
        int(detail["remaining_hp"])+int(detail["damage"]),int(detail["remaining_hp"]),
        " · destrucción" if detail["destroyed"] else ""]

static func pending_preview(state: Dictionary, pending: Dictionary) -> String:
    if pending.is_empty():
        return ""
    var unit_id := str(pending.get("unit_id", ""))
    var cell = pending.get("cell", null)
    if unit_id.is_empty() or not (cell is Vector2i):
        return "Orden invalida. Cancela la seleccion."
    var kind:String=str(pending.get("kind",""))
    if kind in ["deploy_camp","attack_camp"]:
        var intent:Dictionary=TacticalHints.camp_intent(state,unit_id,cell)
        if intent.is_empty() or intent.get("kind")!=kind or intent.get("target_id")!=pending.get("target_id"):
            return "Orden de campamento no disponible. Cancela la selección."
        var details:Dictionary=intent["details"]
        if kind=="deploy_camp":
            return "CONSTRUCCIÓN PREPARADA: %s · %d créditos. Confirma o cancela." % [intent["target_id"],int(details["cost"])]
        return "ATAQUE ESTRUCTURAL PREPARADO: %s · -%d PV previstos. Confirma o cancela." % [camp_attack_readout(intent),int(details["damage"])]
    if kind=="attack":
        var target:Dictionary=TacticalHints.attack_options(state,unit_id,cell).get(str(pending.get("target_id","")),{})
        if target.is_empty():
            return "El objetivo ya no esta disponible. Cancela la seleccion."
        var bonus: int = int(target.get("terrain_attack_bonus",0))
        var cover: int = int(target.get("terrain_defense_cover",0))
        var position_note := " | terreno ATQ %+d, cobertura +%d%s" % [bonus, cover, ", flanqueo" if bool(target.get("flanked",false)) else ""]
        return "ATAQUE PREPARADO: %s contra %s | dano previsto %d HP al enemigo | respuesta posible hasta -%d HP propios%s.\nConfirma o toca el objetivo otra vez." % [
            unit_id, str(target["id"]), int(target["damage"]), int(target.get("counter_damage",0)), position_note
        ]
    var hints:Dictionary=TacticalHints.for_unit(state,unit_id)
    if kind=="move" and hints["moves"].has(cell):
        return "MOVIMIENTO PREPARADO: %s a (%d,%d) | costo %d.\nConfirma o toca el destino otra vez." % [
            unit_id, cell.x + 1, cell.y + 1, int(hints["moves"][cell])
        ]
    return "El destino ya no esta disponible. Cancela la seleccion."
