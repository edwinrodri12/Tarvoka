extends "res://scripts/ui/CampaignFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignBridgeMission.gd")
const Store = preload("res://scripts/core/CampaignBridgeStore.gd")
const CrossingStore = preload("res://scripts/core/CampaignCrossingStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

var c10_path: String = CrossingStore.DEFAULT_PATH
var c10_archive: String = Access.C10_ARCHIVE
var special_button: Button
var special_mode := false

func _ready() -> void:
    mission_rules = Mission
    store = Store
    checkpoint_path = Store.DEFAULT_PATH
    completion_path = Access.C11_ARCHIVE
    briefing = {
        "title":"11 · UN PUENTE PARA NADIE","faction":0,
        "opening":"COMANDANCIA: La carretera termina en el río. Las ambulancias siguen esperando en esta orilla.",
        "objective":"Embarca una escuadra en el G07 y desembárcala al este. Conserva el control oriental o repliega toda la fuerza al oeste e inutiliza el puente.",
        "optional":"Selecciona una escuadra o el G07 y pulsa CARGA para embarcar o desembarcar. Si ordenas cortar el puente, elige una escuadra en OESTE y señala PUENTE.",
        "locked":"Completa el capítulo 10 para iniciar el Acto II.",
        "victory":"VICTORIA · G07 TRANSPORTE BLINDADO DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{"hold":"CONSERVAR PUENTE","cut":"INUTILIZAR PUENTE"},
        "markers":{Mission.BRIDGE:"PUENTE",Mission.CONTROL:"CONTROL",Mission.WEST:"OESTE"},
        "failures":{"transport":"El transporte quedó fuera de servicio.","infantry":"Ninguna escuadra está en condiciones de continuar.","deadline":"La operación superó el plazo de ocho rondas."}
    }
    super._ready()
    special_button = _button(pass_turn.get_parent(),"CARGA",_toggle_special)
    _refresh()

func _allowed() -> bool:
    return Access.can_start_c11(c10_path,c10_archive,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_c11(mission,completion_path)

func _toggle_special() -> void:
    special_mode = not special_mode
    pending_order = ""
    pending = Vector2i(-1,-1)
    _refresh()

func _cell_pressed(cell: Vector2i) -> void:
    if not special_mode:
        super._cell_pressed(cell)
        return
    var carrier: Dictionary = Field.unit(mission["field"],Mission.APC)
    var command := ""
    if selected == Mission.APC:
        command = Mission.unload_order(cell)
    elif carrier["pos"] == cell:
        command = "embark:"+selected
    elif cell == Mission.BRIDGE:
        command = "cut_bridge:"+selected
    pending = Vector2i(-1,-1)
    pending_order = ""
    if not command.is_empty() and Mission.act(mission,command)["valid"]:
        pending = cell
        pending_order = command
    _refresh()

func _clear() -> void:
    special_mode = false
    super._clear()

func _refresh() -> void:
    super._refresh()
    if special_button == null:
        return
    var active: bool = mission.get("status") == "active"
    special_button.visible = active and not Mission.choice_pending(mission)
    special_button.disabled = selected.is_empty() or not pending_order.is_empty()
    special_button.text = "VOLVER A MOVER" if special_mode else "CARGA"
    if not special_mode:
        return
    board.set_snapshot(mission,selected,pending,{},active)
    match pending_order.get_slice(":",0):
        "embark":
            confirm.text = "EMBARCAR"
        "unload":
            confirm.text = "DESEMBARCAR"
        "cut_bridge":
            confirm.text = "INUTILIZAR PUENTE"
