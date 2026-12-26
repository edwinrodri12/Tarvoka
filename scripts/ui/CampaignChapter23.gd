extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignDamMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(23)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"23 · AGUA POR COMBUSTIBLE","faction":2,
        "opening":"INGENIERÍA: Dos técnicos siguen en la otra orilla. Solar tiene combustible, pero su convoy se quedó sin agua.",
        "objective":"Defiende la presa. Lleva el helicóptero de transporte a RESCATE, embarca a T1 y T2 y desembárcalos junto a PISTA. Nueve rondas.",
        "optional":"Con R, usa APOYO en ENLACE para negociar. Si aceptas el acuerdo, el helicóptero puede repostar en RESCATE. Conservar el agua exige volar sin desvíos.",
        "locked":"Completa el capítulo 22 para iniciar el rescate.",
        "victory":"VICTORIA · HELICÓPTERO DE TRANSPORTE DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{"trade":"CEDER AGUA","reserve":"CONSERVAR AGUA"},
        "markers":{Mission.DAM:"PRESA",Mission.PAD:"PISTA",Mission.PICKUP:"RESCATE",Mission.CONTACT:"ENLACE"},
        "failures":{"helo":"Se perdió el helicóptero.","dam":"El rival tomó la presa.","deadline":"La evacuación superó el plazo."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(23,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(23,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected == Mission.SCOUT and cell == Maps.at(mission,Mission.CONTACT):
        return "contact"
    if selected != Mission.HELO:
        return ""
    if cell == Maps.at(mission,Mission.PICKUP):
        return "refuel"
    for id in Mission.TECHS:
        var technician: Dictionary = Field.unit(mission["field"],id)
        if technician.get("pos") == cell and not id in mission["rescued"]:
            return "embark:"+id
    return Mission.unload_order(cell)
