extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignMissingConvoyMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(27)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"27 · SILENCIO EN CUBIERTA","faction":6,
        "opening":"CAPITANÍA: El convoy dejó de emitir junto al arrecife occidental. P rastrea la señal, C cubre el canal y R recoge a la tripulación.",
        "objective":"Inspecciona las dos balizas con P. Recoge a los náufragos con R y llévalos al puerto del sureste antes de trece rondas.",
        "optional":"Con APOYO, inspecciona desde una casilla vecina y reabastece en ESTACIÓN. Recupera el manifiesto si puedes. ACERCAR amplía el mapa.",
        "locked":"Completa el capítulo 26 para buscar al convoy.",
        "victory":"VICTORIA · TRIPULACIONES A SALVO",
        "events":Mission.EVENTS,"choices":{},"presentation":Mission.observed,"dynamic_markers":Mission.discovered_markers,
        "support_actions":{"scan":"INSPECCIONAR","supply":"REABASTECER"},
        "markers":{Mission.STATION:"ESTACIÓN",Mission.HARBOR:"PUERTO"},
        "failures":{"rescue":"Se perdió el buque de rescate.","search":"Se perdió el patrullero antes de fijar la señal.","deadline":"El plazo se agotó sin entregar a las tripulaciones."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(27,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(27,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected in Mission.TEAMS and cell == Mission.STATION:
        return "supply:"+selected
    if selected == Mission.RESCUE:
        if cell == Mission.HARBOR:
            return "deliver"
        if cell == Mission.DISTRESS:
            return "recover"
    if selected == Mission.SEARCH:
        if cell == Mission.MANIFEST:
            return "scan:manifest"
        for name in Mission.TRACKS:
            if Mission.TRACKS[name] == cell:
                return "scan:"+name
    return ""
