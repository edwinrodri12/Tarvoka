extends "res://scripts/ui/CampaignFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignRidgeMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(16)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"16 · POSICIONES IMPOSIBLES","faction":5,
        "opening":Mission.EVENTS["alert"],
        "objective":"Legión Ámbar. Termina seis rondas con los tres accesos de montaña bajo control. Dos accesos perdidos a la vez obligan a retirarse.",
        "optional":"El alcance real del G12 aparece en naranja, incluso desde la casilla marcada para mover. Consume munición y tiene hueco a corta distancia.",
        "locked":"Completa el capítulo 15 para defender los accesos.",
        "victory":"VICTORIA · PERFIL G12 LANZACOHETES DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{},"coverage":Mission.coverage,
        "markers":{Mission.NORTH:"NORTE",Mission.CENTER:"CENTRO",Mission.SOUTH:"SUR"},
        "failures":{"collapse":"Cedieron dos accesos.","army":"Se perdió la sección de defensa.","deadline":"Al cierre faltaba un acceso."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(16,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(16,mission,completion_path)
