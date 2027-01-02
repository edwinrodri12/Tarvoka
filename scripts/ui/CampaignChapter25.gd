extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignAirCorridorMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(25)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    var rear_store := ScenarioStore.new(24)
    var report: Dictionary = Ledger.record_for(24,rear_store.load(),rear_store.load(rear_store.archive_path()))
    var reinforced: bool = report.get("decision",{}).get("rear_guard_saved",false)
    briefing = {
        "title":"25 · ALAS SOBRE LAS CENIZAS","faction":3,
        "opening":"CONTROL SOLAR: Los equipos civiles siguen en tierra. Dos drones se acercan por corredores separados y una batería cubre la carretera.",
        "objective":"Desactiva la batería terrestre y derriba ambos drones antes de que lleguen a NORTE o SUR. Protege al helicóptero de ataque y al antiaéreo.",
        "optional":"Hay un disparo inicial por unidad. Con el helicóptero de ataque o el antiaéreo seleccionado, toca APOYO y el camión logístico adyacente para tomar munición de su reserva.",
        "locked":"Finaliza el capítulo 24 para defender los corredores.",
        "victory":"VICTORIA · CORREDORES ABIERTOS Y HELICÓPTERO DE ATAQUE DESBLOQUEADO",
        "setup":Mission.begin.bind(reinforced),"events":Mission.EVENTS,"choices":{},
        "markers":{Mission.NORTH:"NORTE",Mission.SOUTH:"SUR",Vector2i(2,4):"PISTA"},
        "failures":{"breach":"Un dron alcanzó el corredor civil.","defense":"El corredor perdió una de sus defensas.","deadline":"Se agotó el plazo de reapertura."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(25,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(25,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected in [Mission.HELO,Mission.AA] and Field.unit(mission["field"],Mission.TRUCK).get("pos") == cell:
        return "supply:"+selected
    return ""
