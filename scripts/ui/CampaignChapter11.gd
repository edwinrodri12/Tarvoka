extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignBridgeMission.gd")
const Store = preload("res://scripts/core/CampaignBridgeStore.gd")
const CrossingStore = preload("res://scripts/core/CampaignCrossingStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

var c10_path: String = CrossingStore.DEFAULT_PATH
var c10_archive: String = Access.C10_ARCHIVE

func _ready() -> void:
    mission_rules = Mission
    store = Store
    checkpoint_path = Store.DEFAULT_PATH
    completion_path = Access.C11_ARCHIVE
    briefing = {
        "title":"11 · UN PUENTE PARA NADIE","faction":0,
        "opening":"COMANDANCIA: La carretera termina en el río. Las ambulancias siguen esperando en esta orilla.",
        "objective":"Embarca una escuadra en el transporte blindado y desembárcala al este. Conserva el control oriental hasta que la ambulancia V2 llegue a PUEBLO, o repliega toda la fuerza al oeste e inutiliza el puente.",
        "optional":"Selecciona una escuadra o el transporte blindado y pulsa CARGA para embarcar o desembarcar. V1 dispara a dos casillas, también desde el puente. Si ordenas cortar el puente, elige una escuadra en OESTE y señala PUENTE.",
        "before":{
            "objective":"Embarca una escuadra en el transporte blindado y desembárcala al este. Conserva el control oriental o repliega toda la fuerza al oeste e inutiliza el puente.",
            "optional":"Selecciona una escuadra o el transporte blindado y pulsa CARGA para embarcar o desembarcar. Si ordenas cortar el puente, elige una escuadra en OESTE y señala PUENTE."},
        "locked":"Completa el capítulo 10 para iniciar el Acto II.",
        "victory":"VICTORIA · TRANSPORTE BLINDADO DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{"hold":"CONSERVAR PUENTE","cut":"INUTILIZAR PUENTE"},
        "support_label":"CARGA",
        "markers":{Mission.BRIDGE:"PUENTE",Mission.CONTROL:"CONTROL",Mission.WEST:"OESTE"},"dynamic_markers":Mission.markers,
        "failures":{"transport":"El transporte quedó fuera de servicio.","infantry":"Ninguna escuadra está en condiciones de continuar.","deadline":"La operación superó el plazo de ocho rondas."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_c11(c10_path,c10_archive,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_c11(mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    var carrier: Dictionary = Field.unit(mission["field"],Mission.APC)
    if selected == Mission.APC:
        return Mission.unload_order(cell)
    if carrier["pos"] == cell:
        return "embark:"+selected
    if cell == Maps.at(mission,Mission.BRIDGE):
        return "cut_bridge:"+selected
    return ""
