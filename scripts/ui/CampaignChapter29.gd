extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignEnemyFiguresMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(29)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    var prior := ScenarioStore.new(28)
    var report := Ledger.record_for(28,prior.load(),prior.load(prior.archive_path()))
    var linked: bool = report.get("decision",{}).get("infrastructure") == "relay"
    briefing = {
        "title":"29 · LAS CIFRAS DEL ENEMIGO","faction":4,
        "opening":"SINDICATO VIOLETA: Los testigos cuestionan nuestro parte. El servidor que guarda el inventario se borrará al terminar la cuarta ronda.",
        "objective":"Con APOYO, recoge el testimonio con G desde una casilla vecina y copia el servidor con R encima. Selecciona R y pulsa APOYO sobre TESTIGOS para certificar el informe.",
        "optional":"Usa el dron de combate en dos rondas. Antes de certificar, R puede recuperar el respaldo en COPIA.",
        "locked":"Resuelve las órdenes de Ámbar para acceder al inventario.",
        "victory":"VICTORIA · INVENTARIO CERTIFICADO Y DRON DE COMBATE DESBLOQUEADO",
        "events":Mission.EVENTS,"choices":{},"setup":Mission.begin.bind(linked),
        "support_actions":{"scan":"COPIAR ARCHIVO","contact":"RECOGER TESTIMONIO","extract":"CERTIFICAR INFORME"},
        "markers":{Mission.SERVER:"SERVIDOR",Mission.WITNESSES:"TESTIGOS",Mission.ARCHIVE:"COPIA"},
        "failures":{"witnesses":"La patrulla aisló a los testigos.","purge":"El servidor se borró.","guard":"Se perdió la escolta.","scout":"Se perdió el equipo de datos.","deadline":"Venció el plazo del informe."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(29,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(29,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected == Mission.GUARD and cell == Maps.at(mission,Mission.WITNESSES):
        return "contact:witnesses"
    if selected == Mission.SCOUT:
        if cell == Maps.at(mission,Mission.SERVER):
            return "scan:server"
        if cell == Maps.at(mission,Mission.ARCHIVE):
            return "scan:audit"
        if cell == Maps.at(mission,Mission.WITNESSES):
            return "extract"
    return ""
