extends RefCounted
class_name TarvokaBattleTurnReadout

# This is presentation only: it neither grants movement nor simulates attacks.
# All ready flags come from the actual turn and logistics rules. In single
# player, opponent counts and selected enemy internals are never inspected.
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Commands = Identity.Commands
const RoundLimit = preload("res://scripts/core/RoundLimit.gd")

const GOLD := Color("#F8D078")
const GREEN := Color("#75DFB0")
const RED := Color("#FF978B")
const MUTED := Color("#A5BBCB")

static func snapshot(state: Dictionary, selected_id: String,
        pending: Dictionary, vs_ai: bool) -> Dictionary:
    var side: Variant = state.get("faction")
    var winner: Variant = state.get("winner")
    var result := {
        "title":"ESPERANDO PARTIDA", "detail":"", "turn_text":"", "tint":MUTED,
        "ready":0, "total":0, "selected":"", "state":"inactive"
    }
    if not side is int or side not in [0,1] or not winner is int or winner not in [-1,0,1] or not state.get("units") is Array:
        return result
    if winner in [0,1]:
        result["title"] = "BATALLA FINALIZADA"
        result["turn_text"] = "Victoria: %s" % Identity.name_for(state,winner)
        result["detail"] = "Abre resultados para ver el informe."
        result["tint"] = GOLD
        result["state"] = "finished"
        return result
    var several: bool = Commands.present(state.get("economy"))
    if several and vs_ai and not Commands.at_the_controls(state,vs_ai):
        # An ally or a rival of the computer; same discretion for both.
        result["title"] = "TURNO ALIADO" if side == 0 else "TURNO RIVAL"
        result["turn_text"] = "%s está actuando" % Identity.name_for(state,side)
        result["detail"] = "%s. Espera a que termine." % result["turn_text"]
        result["tint"] = Identity.color_for(state,side).lightened(0.26)
        result["state"] = "ally" if side == 0 else "enemy"
        return result
    if vs_ai and side == 1:
        # No enemy army totals, supply states, selected-unit stats or
        # "ready" counts: those may be concealed by fog of war.
        result["title"] = "TURNO DEL RIVAL"
        result["turn_text"] = "El rival está actuando"
        result["detail"] = "Espera a que termine el turno enemigo."
        result["tint"] = RED
        result["state"] = "enemy"
        return result

    var faction_name: String = Identity.name_for(state,side)
    result["title"] = "TU TURNO" if vs_ai or side == 0 else "TURNO JUGADOR 2"
    if several and Commands.people(state["economy"]) > 1:
        result["title"] = "TURNO JUGADOR %d" % Commands.player_number(state["economy"])
    if state.has(RoundLimit.FIELD):
        result["title"] += " · RONDA %d/%d" % [mini(RoundLimit.current(state),state[RoundLimit.FIELD]),state[RoundLimit.FIELD]]
    result["turn_text"] = faction_name
    result["tint"] = Identity.color_for(state,side).lightened(0.26)
    result["state"] = "active"
    var can_order: bool = Opening.can_order(state)
    var chosen: Dictionary = {}
    for candidate in Navigation.public_friendly_rows(state,side):
        result["total"] = int(result["total"]) + 1
        if can_order and _valid_action_flags(candidate) and Turns.can_act(candidate,side):
            result["ready"] = int(result["ready"]) + 1
        if not selected_id.is_empty() and candidate["id"] == selected_id:
            chosen = candidate
    var count_text := "%d/%d unidades listas" % [int(result["ready"]),int(result["total"])]
    if not can_order:
        result["detail"] = "APERTURA COMPLETADA · Termina el turno."
        result["tint"] = GOLD
        result["state"] = "opening_finished"
    elif not pending.is_empty():
        var kind:String=str(pending.get("kind",""))
        var order_type:String=str({"attack":"ATAQUE","move":"MOVIMIENTO","deploy_camp":"CONSTRUCCIÓN","attack_camp":"ATAQUE ESTRUCTURAL"}.get(kind,"ORDEN"))
        result["detail"] = "%s SIN CONFIRMAR · Confirma o cancela." % order_type
        result["tint"] = GOLD
        result["state"] = "pending"
    elif chosen.is_empty():
        result["detail"] = "%s · Selecciona una unidad." % count_text
        if RoundLimit.last(state):
            result["detail"] = "ÚLTIMA RONDA · Gana quien conserve más ejército y edificios."
            result["tint"] = GOLD
    else:
        var unit_id: String = str(chosen.get("id",""))
        var role: String = str(chosen.get("role",""))
        var role_label: String = Roles.label(role) if Roles.valid(role) else "Unidad"
        result["selected"] = unit_id
        if not _valid_action_flags(chosen):
            result["detail"] = "%s %s · ACCIONES NO DISPONIBLES · %s" % [role_label,unit_id,count_text]
            result["state"] = "unavailable"
            result["tint"] = MUTED
        elif not Turns.can_act(chosen,side):
            result["detail"] = "%s %s · ACCIONES TERMINADAS · %s" % [role_label,unit_id,count_text]
            result["state"] = "used"
            result["tint"] = MUTED
        else:
            var ability: String = "MOVIMIENTO SIN USAR" if Turns.can_move(chosen,side) and Logistics.movement_budget(chosen) > 0 else "MOVIMIENTO AGOTADO"
            var fire: String = "ARMA PREPARADA" if Logistics.can_fire(chosen) else "SIN DISPARO"
            result["detail"] = "%s %s · %s · %s" % [role_label,unit_id,ability,fire]
            result["state"] = "selected"
            result["tint"] = GREEN
    return result

# Older role saves omit moved; acted is an explicit required flag.
static func _valid_action_flags(unit: Dictionary) -> bool:
    return unit.get("moved",false) is bool and unit.get("acted") is bool

# Public score/credit facts for the two strategic rails. No owner lookup,
# action simulation, or untyped conversions. Partial malformed ledgers
# must not manufacture a zero balance, score or pending victory.
static func strategic_header(state: Dictionary, vs_ai: bool) -> Dictionary:
    var output := {"title":"TARVOKA   ◈   ESPERANDO PARTIDA","relay_visible":false,"relay_text":"","credits":null,"signal":[]}
    var side: Variant = state.get("faction")
    var winner: Variant = state.get("winner")
    if not side is int or side not in [0,1] or not winner is int or winner not in [-1,0,1]:
        return output
    var viewer: int = 0 if vs_ai else side
    var faction_title: String = "ALIANZA AZUL" if side == 0 else "PACTO ROJO"
    if state.has(Identity.STATE_FIELD):
        faction_title = Identity.name_for(state,side).to_upper()
    if vs_ai and Commands.present(state.get("economy")) and side == 0 and not Commands.at_the_controls(state,vs_ai):
        faction_title = "TURNO ALIADO · %s" % faction_title
    if vs_ai and side == 1:
        faction_title = "TURNO DEL RIVAL · %s" % Identity.name_for(state,side).to_upper() if state.has(Identity.STATE_FIELD) else "TURNO DEL RIVAL"
    var header: String = "TARVOKA   ◈   %s   |   %s" % [faction_title,"BATALLA FINALIZADA" if winner != -1 else "OPERACIÓN EN CURSO"]
    var economy: Variant = state.get("economy")
    if economy is Dictionary:
        var credits: Variant = economy.get("credits")
        if credits is Array and credits.size() == 2 and credits[viewer] is int and credits[viewer] >= 0:
            output["credits"] = credits[viewer]
            header += "   |   %d CR" % credits[viewer]
    var control: Variant = state.get("control")
    if control is Dictionary:
        var scores: Variant = control.get("scores")
        var target: Variant = control.get("target")
        if scores is Array and scores.size() == 2 and scores[0] is int and scores[0] >= 0 and scores[1] is int and scores[1] >= 0 and target is int and target > 0:
            output["relay_visible"] = true
            output["signal"] = scores.duplicate()
            output["signal_target"] = target
            var relay_text: String = "SEÑAL · %s %d | %s %d / %d" % [
                Identity.team_name(state,0,viewer),scores[0],Identity.team_name(state,1,viewer),scores[1],target]
            var fair: Variant = control.get("fair_round",false)
            var paired: Variant = control.get("round_scoring",false)
            var turns: Variant = control.get("turns")
            if winner == -1 and fair is bool and fair and paired is bool and turns is int and turns >= 0:
                if paired and turns % 2 == 1:
                    relay_text += " | Señal pendiente hasta el cierre de la ronda"
                elif turns % 2 == 1 and maxi(scores[0],scores[1]) >= target:
                    relay_text += " | Victoria pendiente de respuesta"
                elif scores[0] == scores[1] and scores[0] >= target:
                    relay_text += " | Empate: sigue el combate"
            output["relay_text"] = relay_text
            header += "   |   SEÑAL %d–%d" % [scores[0],scores[1]]
    output["title"] = header
    return output
