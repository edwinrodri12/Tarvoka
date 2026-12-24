extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignRefineryMission.gd")
const Store = preload("res://scripts/core/CampaignRefineryStore.gd")
const ValleyStore = preload("res://scripts/core/CampaignValleyStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

var c12_path: String = ValleyStore.DEFAULT_PATH
var c12_archive: String = Access.C12_ARCHIVE

func _ready() -> void:
    mission_rules = Mission
    store = Store
    checkpoint_path = Store.DEFAULT_PATH
    completion_path = Access.C13_ARCHIVE
    briefing = {
        "title":"13 · SUELO DE CENIZA","faction":3,
        "opening":"INGENIERÍA: No habrá combustible si perdemos la refinería. El dron alcanzará la planta al final de la quinta ronda.",
        "objective":"Confederación Solar. Reacondiciona un G09 por 750 créditos, enciende la batería local y toma la refinería intacta con infantería. Ocho rondas.",
        "optional":"Pulsa APOYO para usar el taller. Lleva infantería a CONTROL y activa la batería. Selecciona el camión y señala el tanque adyacente para transferir sus reservas.",
        "locked":"Completa el capítulo 12 para iniciar la recuperación.",
        "victory":"VICTORIA · PERFIL G09 TANQUE DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{},"support_actions":{"fabricate":"FABRICAR G09"},
        "markers":{Mission.WORKSHOP:"TALLER",Mission.CONSOLE:"CONTROL",Mission.REFINERY:"REFINERÍA"},
        "failures":{"refinery":"El dron alcanzó la planta.","infantry":"Ninguna escuadra puede recuperar la refinería.","deadline":"Terminó el plazo sin asegurar la planta."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_c13(c12_path,c12_archive,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_c13(mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected == Mission.TRUCK and not mission["tank"].is_empty():
        var tank: Dictionary = Field.unit(mission["field"],mission["tank"])
        if tank["hp"] > 0 and tank["pos"] == cell:
            return "supply:"+mission["tank"]
    if cell == Maps.at(mission,Mission.WORKSHOP):
        return "fabricate"
    if cell == Maps.at(mission,Mission.CONSOLE):
        return "aa:"+selected
    return ""
