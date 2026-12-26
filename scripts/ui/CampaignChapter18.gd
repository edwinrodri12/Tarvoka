extends "res://scripts/ui/CampaignFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignNeutralCityMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(18)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    var markers := {Mission.NORTH:"NORTE",Mission.SOUTH:"SUR"}
    for cell in Mission.CITY:
        markers[cell] = "NEUTRO"
    briefing = {
        "title":"18 · NO CRUZAR LA LÍNEA","faction":1,
        "opening":Mission.EVENTS["warning"],
        "objective":"Pacto Escarlata. Asegura los dos puestos exteriores e intercepta dos drones antes de que entren en la ciudad: uno viene del noreste y otro del sureste. Ocho rondas.",
        "before":{"objective":"Pacto Escarlata. Asegura los dos puestos exteriores e intercepta el dron antes de que entre en la ciudad. Ocho rondas."},
        "optional":"El antiaéreo solo ataca objetivos aéreos. Toma posiciones alrededor del perímetro y evita ocupar las casillas neutrales.",
        "locked":"Completa el capítulo 17 para abrir la misión fronteriza.",
        "victory":"VICTORIA · ANTIAÉREO DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{},"coverage":Mission.coverage,
        "markers":markers,
        "failures":{"city":"El dron alcanzó la ciudad neutral.","infantry":"No queda infantería para asegurar los puestos.","deadline":"Terminó el plazo de la operación."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(18,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(18,mission,completion_path)
