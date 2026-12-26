extends "res://scripts/ui/CampaignFieldScreen.gd"

const ACTIONS := {
    "embark":"EMBARCAR","unload":"DESEMBARCAR","cut_bridge":"INUTILIZAR PUENTE","town":"RECOGER RESERVAS",
    "fabricate":"FABRICAR","aa":"ACTIVAR DEFENSA","supply":"ABASTECER","escort":"ESCOLTAR CUADRILLA",
    "restore":"REPARAR REPETIDOR","scan":"LEER REGISTRO","extract":"RETIRAR EQUIPOS",
    "listen":"LEER CONTRATO","jam":"INTERFERIR ESTACIÓN","negotiate":"NEGOCIAR RENDICIÓN",
    "contact":"ABRIR NEGOCIACIÓN","refuel":"REPOSTAR","withdraw":"REPLEGAR COLUMNA",
    "shield":"PROTEGER SUBESTACIÓN","recover":"RESCATAR TRIPULACIÓN","deliver":"ENTREGAR A PUERTO",
    "power":"ACTIVAR PODER"
}

var special_button: Button
var special_mode := false

func _ready() -> void:
    super._ready()
    special_button = _button(pass_turn.get_parent(),"APOYO",_toggle_special)
    _refresh()

func _toggle_special() -> void:
    special_mode = not special_mode
    pending_order = ""
    pending = Vector2i(-1,-1)
    _refresh()

func _special_order(_cell: Vector2i) -> String:
    return ""

func _cell_pressed(cell: Vector2i) -> void:
    if not special_mode:
        super._cell_pressed(cell)
        return
    var command: String = _special_order(cell)
    pending = Vector2i(-1,-1)
    pending_order = ""
    if not command.is_empty() and mission_rules.act(mission,command)["valid"]:
        pending = cell
        pending_order = command
    _refresh()

func _clear() -> void:
    special_mode = false
    super._clear()

func _refresh_mission() -> void:
    super._refresh_mission()
    if special_button == null:
        return
    var active: bool = mission.get("status") == "active"
    var choosing: bool = active and mission_rules.choice_pending(mission)
    special_button.visible = active and not choosing
    special_button.disabled = selected.is_empty() or not pending_order.is_empty()
    special_button.text = "VOLVER A MOVER" if special_mode else briefing.get("support_label","APOYO")
    if not special_mode:
        return
    board.set_snapshot(_public_view(mission),selected,pending,{},active and not choosing)
    if not pending_order.is_empty():
        var action: String = pending_order.get_slice(":",0)
        confirm.text = briefing.get("support_actions",{}).get(action,ACTIONS.get(action,"CONFIRMAR"))
