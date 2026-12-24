extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignSurrenderMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(22)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    var history := ScenarioStore.new(21)
    var evidence: Dictionary = Ledger.record_for(21,history.load(),history.load(history.archive_path()))
    var opening := "ENLACE: El consejo enviará una delegación si recibe garantías de que la ciudad seguirá funcionando."
    if evidence.get("decision",{}).get("publication") == "publish":
        opening += "\nLa delegación lleva copias de los contratos de escolta publicados por el Sindicato."
    var markers := {Mission.NORTH:"NORTE",Mission.SOUTH:"SUR",Mission.GATE:"ENLACE"}
    for cell in Mission.PROTECTED:
        markers[cell] = "CIVIL"
    briefing = {
        "title":"22 · LA CIUDAD QUE SE NEGÓ","faction":1,
        "opening":opening,
        "objective":"Pacto Escarlata. Controla los dos puestos exteriores y envía a R al punto de enlace para negociar. Mantén el alto el fuego hasta la respuesta.",
        "optional":"El dron FPV se consume en su primer ataque. Usarlo fuera de la ciudad añade una ronda de espera. La zona civil queda fuera del combate.",
        "locked":"Completa el capítulo 21 para iniciar el cerco.",
        "victory":"VICTORIA · DRON FPV DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{},
        "markers":markers,
        "failures":{"delegate":"Se perdió al representante de la misión.","deadline":"La delegación no consiguió un acuerdo a tiempo."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(22,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(22,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    return "negotiate" if selected == Mission.DELEGATE and cell == Maps.at(mission,Mission.GATE) else ""
