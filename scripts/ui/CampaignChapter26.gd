extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignHumanitarianMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(26)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"26 · LOS QUE NO TIENEN BANDERA","faction":7,
        "opening":"ENLACE ÓNIX: Hay dos autobuses detenidos entre la guardia del oeste y la fuerza oriental. Ambos puestos quieren quedarse con la calzada.",
        "objective":"Habla con los dos enlaces usando R. Escolta a las familias hasta SALIDA dentro de doce rondas.",
        "optional":"Con G o R junto a FAMILIAS, usa APOYO y elige el destino. El alto el fuego abre la calzada. Una intervención con la munición merodeadora obliga a cruzar por DRENAJE.",
        "locked":"Completa el capítulo 25 para abrir el corredor.",
        "victory":"VICTORIA · FAMILIAS A SALVO Y MUNICIÓN MERODEADORA DESBLOQUEADA",
        "events":Mission.EVENTS,"choices":{"truce":"ESPERAR ALTO EL FUEGO","strike":"ABRIR EL DRENAJE"},
        "support_actions":{"contact":"HABLAR CON ENLACE","escort":"ESCOLTAR FAMILIAS"},
        "markers":{Mission.WEST:"OESTE",Mission.EAST:"ESTE",Mission.SOUTH_GATE:"DRENAJE",Mission.EXIT:"SALIDA"},
        "dynamic_markers":Mission.markers,
        "failures":{"deadline":"Las familias no cruzaron antes del cierre.","escorts":"Las familias se quedaron sin escolta."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(26,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(26,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected == Mission.SCOUT and not mission["west"] and cell == Maps.at(mission,Mission.WEST):
        return "contact:west"
    if selected == Mission.SCOUT and not mission["identified"] and cell == Maps.at(mission,Mission.EAST):
        return "contact:east"
    return Mission.escort_order(selected,cell) if selected in Mission.ESCORTS else ""
