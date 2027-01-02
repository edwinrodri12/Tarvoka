extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignLandfallMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(15)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"15 · MAR DE SEPARACIÓN","faction":6,
        "opening":"CAPITANÍA: Las carreteras terminaron en esta orilla. El puerto necesita dos escuadras y un corredor marítimo.",
        "objective":"Dominio Turquesa. Embarca las dos escuadras en el buque de desembarco, cruza con los patrulleros y desembarca en la orilla oriental. Toma el puerto en diez rondas.",
        "optional":"Los barcos solo navegan por agua y las escuadras desembarcan en tierra adyacente. Conservar ambos patrulleros cuenta como objetivo secundario.",
        "locked":"Completa el capítulo 14 para abrir la operación anfibia.",
        "victory":"VICTORIA · BUQUE DE DESEMBARCO DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{},"support_label":"CARGA",
        "markers":{Mission.PORT:"PUERTO",Mission.NORTH_BEACH:"PLAYA N",Mission.SOUTH_BEACH:"PLAYA S"},
        "failures":{"ship":"Se perdió el buque de desembarco.","squads":"La operación ya no dispone de las dos escuadras necesarias.","deadline":"Terminó el plazo para tomar el puerto."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(15,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(15,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected == Mission.SHIP:
        return Mission.unload_order(cell)
    var ship: Dictionary = Field.unit(mission["field"],Mission.SHIP)
    return "embark:"+selected if ship["pos"] == cell else ""
