extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignValleyMission.gd")
const Store = preload("res://scripts/core/CampaignValleyStore.gd")
const BridgeStore = preload("res://scripts/core/CampaignBridgeStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

var c11_path: String = BridgeStore.DEFAULT_PATH
var c11_archive: String = Access.C11_ARCHIVE

func _ready() -> void:
    mission_rules = Mission
    store = Store
    checkpoint_path = Store.DEFAULT_PATH
    completion_path = Access.C12_ARCHIVE
    var context: Dictionary = Ledger.record_for(11,BridgeStore.load(c11_path),BridgeStore.load(c11_archive))
    var bridge_intact: bool = context.get("decision",{}).get("bridge_intact",false)
    briefing = {
        "title":"12 · LAS RESERVAS DEL VALLE","faction":2,
        "opening":Mission.EVENTS["bridge" if bridge_intact else "ford"],
        "objective":"Entrega cinco cargas de agua y cinco de alimentos en seis rondas. Mantén ambos centros en manos de Unión Verde. Los envíos de las rondas 3 y 5 requieren una reserva.",
        "optional":"El vehículo de infantería transporta una escuadra. Para solicitar reservas al pueblo, lleva allí a una unidad de infantería y pulsa APOYO.",
        "locked":"Completa el capítulo 11 para abrir las reservas del valle.",
        "victory":"VICTORIA · VEHÍCULO DE INFANTERÍA DESBLOQUEADO",
        "events":Mission.EVENTS,
        "choices":{},
        "markers":{Mission.PUMP:"AGUA",Mission.FARM:"GRANJA",Mission.TOWN:"PUEBLO"},
        "failures":{"sites":"Las incursiones se apoderaron de ambos centros.","shipments":"No se completaron los envíos o se perdió un centro."},
        "setup":Mission.begin.bind(bridge_intact)
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_c12(c11_path,c11_archive,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_c12(mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected == Mission.IFV:
        return Mission.unload_order(cell)
    var vehicle: Dictionary = Field.unit(mission["field"],Mission.IFV)
    if vehicle["hp"] > 0 and vehicle["pos"] == cell:
        return "embark:"+selected
    if cell == Maps.at(mission,Mission.TOWN):
        return "town:"+selected
    return ""
