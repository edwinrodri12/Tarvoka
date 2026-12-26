extends "res://scripts/ui/CampaignFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignCrossingMission.gd")
const Store = preload("res://scripts/core/CampaignCrossingStore.gd")
const DepotStore = preload("res://scripts/core/CampaignDepotStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")

var c09_path: String = DepotStore.DEFAULT_PATH
var c09_archive: String = Access.C09_ARCHIVE

func _ready() -> void:
    mission_rules = Mission
    store = Store
    checkpoint_path = Store.DEFAULT_PATH
    completion_path = Access.C10_ARCHIVE
    var opening: String = Mission.EVENTS["channel"]
    var evidence: Dictionary = Ledger.record_for(9,DepotStore.load(c09_path),DepotStore.load(c09_archive))
    if not evidence.is_empty():
        if "c09_fuego_preventivo" in evidence["flags"]:
            opening += "\nOFICIAL: El parte de Norte confirma que dispararon en el depósito."
        elif evidence["decision"]["order"] == "withdraw":
            opening += "\nOFICIAL: Norte retiró el Lanzador del depósito."
    briefing = {
        "title":"10 · EL PRIMER DISPARO OFICIAL","faction":1,
        "opening":opening,
        "objective":"Pacto Escarlata. Toma el puesto con infantería, sostenlo al cierre de dos rondas y lleva el vehículo logístico a APOYO. Ocho rondas.",
        "optional":"El helicóptero V1 despeja el paso, pero el rival llega con un antiaéreo. Puedes completar la misión sin abrir fuego. Conserva el puente evitando intercambios de fuego en la casilla PUENTE.",
        "locked":"Completa el capítulo 09 para llegar al cruce.",
        "victory":"VICTORIA · FIN DEL ACTO I",
        "events":Mission.EVENTS,
        "choices":{},
        "markers":{Mission.POST:"PUESTO",Mission.BRIDGE:"PUENTE",Mission.SUPPORT:"APOYO"},
        "failures":{"transport":"El vehículo logístico quedó fuera de servicio.","infantry":"Ninguna unidad puede tomar el puesto.","deadline":"El puesto y el apoyo no se aseguraron a tiempo."},
        "closing":_closing
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_c10(c09_path,c09_archive,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_c10(mission,completion_path)

func _closing(state: Dictionary) -> String:
    var line: String = Mission.EVENTS["shot" if state["local_shot"] else "elsewhere"]
    var map_report: String = Mission.EVENTS["epilogue"]
    var bridge: String = "El puente sigue abierto e intacto." if state["bridge_intact"] else "El paso provisional sigue abierto."
    return "%s\n\n%s\n\n%s" % [line,map_report,bridge]
