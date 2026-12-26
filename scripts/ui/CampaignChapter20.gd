extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignStraitMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(20)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"20 · EL ESTRECHO VACÍO","faction":6,
        "opening":"CAPITANÍA: El estrecho está abierto al oleaje, pero no al comercio. La corbeta protege el desembarco. La lancha golpea desde más lejos.",
        "objective":"Dominio Turquesa. Escolta el buque de desembarco por el estrecho, desembarca las dos escuadras y toma el puerto. Doce rondas.",
        "optional":"La lancha misilera tiene mayor alcance y velocidad, pero menos combustible. La corbeta resiste mejor. Pulsa ACERCAR y arrastra el mapa para ver otros sectores.",
        "locked":"Completa el capítulo 19 para iniciar el cierre del Acto II.",
        "victory":"VICTORIA · FIN DEL ACTO II · CORBETA Y LANCHA MISILERA",
        "events":Mission.EVENTS,
        "choices":{},"support_label":"CARGA",
        "markers":{Mission.PORT:"PUERTO",Mission.NORTH:"PLAYA N",Mission.SOUTH:"PLAYA S"},
        "failures":{"ship":"Se perdió el buque de desembarco.","landing":"Se perdió la fuerza de desembarco.","deadline":"Terminó el plazo sin abrir el puerto."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(20,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(20,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    return Mission.unload_order(cell) if selected == Mission.SHIP else ""
