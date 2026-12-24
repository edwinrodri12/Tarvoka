extends "res://scripts/ui/CampaignFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignDepotMission.gd")
const Store = preload("res://scripts/core/CampaignDepotStore.gd")
const PassStore = preload("res://scripts/core/CampaignPassStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

var c08_path: String = PassStore.DEFAULT_PATH
var c08_archive: String = Access.C08_ARCHIVE

func _ready() -> void:
    mission_rules = Mission
    store = Store
    checkpoint_path = Store.DEFAULT_PATH
    completion_path = Access.C09_ARCHIVE
    briefing = {
        "title":"09 · SETENTA Y DOS HORAS","faction":0,
        "opening":"COMANDANCIA: Protejamos el depósito. Y dejemos una salida para retirar las armas.",
        "objective":"Alianza Norte. Protege el depósito durante seis rondas y mantén una ruta para retirar el Lanzador. Si eliges el repliegue, llévalo a SALIDA.",
        "optional":"Un vehículo de infantería, V1, cubre el depósito; el rival trae otro. Selecciona L para ver las casillas de movimiento y el alcance de ataque en naranja. El Lanzador dispara a dos casillas y es vulnerable en contacto.",
        "locked":"Completa el capítulo 08 para defender el depósito.",
        "victory":"VICTORIA · G11 LANZADOR DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{"withdraw":"REPLEGAR","defend":"AUTORIZAR FUEGO"},
        "markers":{Mission.DEPOT:"DEPÓSITO",Mission.EXIT:"SALIDA",Mission.CONVOY:"CONVOY"},
        "coverage":Mission.range_overlay,
        "failures":{"depot":"El rival tomó el depósito.","launcher":"El Lanzador quedó fuera de combate.","retreat":"El Lanzador no tenía una salida segura al cierre."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_c09(c08_path,c08_archive,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_c09(mission,completion_path)
