extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignSignalMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(17)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"17 · LAS VOCES DEL APAGÓN","faction":7,
        "opening":"ARCHIVO ÓNIX: El repetidor conserva voces que no llegaron al registro central. El dron debe volver con ambas copias.",
        "objective":"Orden Ónix. Repara el repetidor con R. Localiza dos emisiones con el dron y léelas desde una casilla adyacente. Vuelve a PISTA con el dron y a SALIDA con R.",
        "optional":"Usa APOYO para reparar, leer y retirar. Controla el combustible del dron de reconocimiento y evita el alcance de la batería rival. Tienes diez rondas.",
        "locked":"Completa el capítulo 16 para investigar el apagón.",
        "victory":"VICTORIA · DRON DE RECONOCIMIENTO DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{},"presentation":Mission.observed,"dynamic_markers":Mission.discovered_markers,
        "markers":{Mission.PAD:"PISTA",Mission.RELAY:"REPETIDOR",Mission.EXTRACT:"SALIDA"},
        "failures":{"air":"Se perdió el dron de reconocimiento.","scout":"Se perdió el equipo del repetidor.","deadline":"Terminó el plazo de retirada."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(17,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(17,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected == Mission.SCOUT and cell == Maps.at(mission,Mission.RELAY):
        return "restore"
    if selected in [Mission.SCOUT,Mission.DRONE] and cell in Maps.at(mission,[Mission.EXTRACT,Mission.PAD]):
        return "extract"
    if selected == Mission.DRONE:
        var markers: Dictionary = Mission.discovered_markers(mission)
        if markers.has(cell):
            for fragment in Mission.FRAGMENTS:
                if Maps.at(mission,Mission.FRAGMENTS)[fragment] == cell:
                    return "scan:"+fragment
    return ""
