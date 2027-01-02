extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignWinterMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(19)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"19 · EL INVIERNO EN RUTA","faction":2,
        "opening":"CORREO DEL VALLE: El pueblo lleva dos días esperando comida. El ramal sigue abierto. También podemos desviarnos por el bosque.",
        "objective":"Unión Verde. Elige una salida y escolta la carga hasta el valle en doce rondas. Señala el siguiente tramo desde una escuadra adyacente.",
        "optional":"La nieve encarece el movimiento del camión. Pulsa APOYO con el camión logístico seleccionado y señala una escuadra adyacente para compartir munición.",
        "locked":"Completa el capítulo 18 para escoltar el convoy.",
        "victory":"VICTORIA · ALIMENTOS ENTREGADOS",
        "events":Mission.EVENTS,
        "choices":{"rail":"RAMAL CENTRAL","forest":"DESVÍO FORESTAL"},
        "markers":{},"dynamic_markers":Mission.markers,"support_actions":{"escort":"ESCOLTAR CARGA"},
        "failures":{"escort":"No quedan escuadras de escolta.","deadline":"El convoy superó el plazo."}
    }
    super._ready()

func _allowed() -> bool:
    return Access.can_start_scenario(19,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(19,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    if selected == Mission.TRUCK:
        for id in Mission.ESCORTS:
            var unit: Dictionary = Field.unit(mission["field"],id)
            if unit["hp"] > 0 and unit["pos"] == cell:
                return "supply:"+id
        return ""
    return Mission.escort_order(selected,cell)
