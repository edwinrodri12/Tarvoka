extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignDividedOrdersMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(28)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"28 · DOS ÓRDENES CONTRARIAS","faction":5,
        "opening":"LEGIÓN ÁMBAR: Dos mandos ordenan retener objetivos incompatibles. El vehículo de interferencia solo puede cubrir uno.",
        "objective":"Elige una orden. Protege la subestación durante tres rondas con una escuadra dentro o interfiere el canal oriental y extrae el registro con R.",
        "optional":"Usa APOYO con E a dos casillas de RED o CANAL. Hay tres cargas. Si eliges el repetidor, abre el registro en ENLACE durante la interferencia.",
        "locked":"Completa el capítulo 27 para recibir las dos órdenes.",
        "victory":"VICTORIA · SE CUMPLIÓ LA ORDEN ELEGIDA",
        "events":Mission.EVENTS,"choices":{"grid":"RETENER SUBESTACIÓN","relay":"RETENER REPETIDOR"},
        "support_actions":{"jam":"INTERFERIR CANAL","scan":"RECUPERAR REGISTRO","extract":"SACAR REGISTRO"},
        "markers":{Mission.GRID:"RED",Mission.RELAY:"ENLACE",Mission.JAMMER:"CANAL",Mission.EXIT:"SALIDA"},
        "failures":{"grid":"La subestación quedó fuera de servicio.","scout":"Se perdió el equipo con el registro.","deadline":"Cerró la ruta de salida."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(28,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(28,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected == Mission.EW:
        if cell == Maps.at(mission,Mission.GRID):
            return "shield"
        if cell == Maps.at(mission,Mission.JAMMER):
            return "jam"
    if selected == "R":
        if cell == Maps.at(mission,Mission.RELAY):
            return "scan"
        if cell == Maps.at(mission,Mission.EXIT):
            return "extract"
    return ""
