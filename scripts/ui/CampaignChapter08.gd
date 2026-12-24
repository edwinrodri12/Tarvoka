extends "res://scripts/ui/CampaignFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignPassMission.gd")
const Store = preload("res://scripts/core/CampaignPassStore.gd")
const HarborStore = preload("res://scripts/core/CampaignHarborStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

var c07_path: String = HarborStore.DEFAULT_PATH
var c07_archive: String = Access.C07_ARCHIVE

func _ready() -> void:
    mission_rules = Mission
    store = Store
    checkpoint_path = Store.DEFAULT_PATH
    completion_path = Access.C08_ARCHIVE
    briefing = {
        "title":"08 · LA ORDEN","faction":5,
        "opening":"COMANDANCIA: Si avanzamos sin saber contra quién, seremos peligrosos.",
        "objective":"Legión Ámbar. Conserva los dos accesos al final de siete rondas y deja libre la retirada. Solo la infantería puede tomar los accesos.",
        "optional":"El tanque V1 refuerza tu línea y el rival trae un vehículo de infantería. El bosque protege al Baluarte. El Rompedor rival atraviesa su escudo. Si aceptas la orden de avance, ocupa VALLE.",
        "locked":"Completa el capítulo 07 para defender el paso.",
        "victory":"VICTORIA · G06 BALUARTE DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{"hold":"MANTENER CORDÓN","advance":"AVANZAR AL VALLE"},
        "markers":{Mission.NORTH:"NORTE",Mission.SOUTH:"SUR",Mission.VALLEY:"VALLE",Mission.EXIT:"SALIDA"},
        "failures":{"passes":"El rival tomó ambos accesos.","army":"La sección quedó fuera de combate.","deadline":"Al terminar el plazo faltaba un acceso o la retirada estaba bloqueada."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_c08(c07_path,c07_archive,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_c08(mission,completion_path)
