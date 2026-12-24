extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Mission = preload("res://scripts/core/CampaignContractsMission.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

var switch_button: Button
var jamming := false

func _ready() -> void:
    mission_rules = Mission
    store = ScenarioStore.new(21)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    briefing = {
        "title":"21 · UNA GUERRA RENTABLE","faction":4,
        "opening":"SINDICATO: Nos contratan para abrir el camino. Los anexos dicen quién cobra cuando sigue cerrado.",
        "objective":"Escolta los equipos a la salida y usa el vehículo de interferencia para recuperar al menos un contrato de las estaciones. Decide qué hacer con los anexos.",
        "optional":"Con el vehículo de interferencia seleccionado, pulsa APOYO y toca una estación a dos casillas o menos. Cambia a INTERFERIR para impedir su aviso en la próxima ronda. Ambas órdenes consumen una carga.",
        "locked":"Completa el capítulo 20 para iniciar el Acto III.",
        "victory":"VICTORIA · GUERRA ELECTRÓNICA DESBLOQUEADA",
        "events":Mission.EVENTS,
        "choices":{"publish":"PUBLICAR","reserve":"RESERVAR"},
        "markers":{Mission.EXIT:"SALIDA",Mission.STATIONS["north"]:"ADUANA",Mission.STATIONS["south"]:"OFICINA"},
        "dynamic_markers":Mission.markers,
        "failures":{"escort":"Se perdió la escolta.","evidence":"Se perdió el vehículo de interferencia antes de recuperar los contratos.","deadline":"Terminó el plazo de entrega."}
    }
    super._ready()
    switch_button = _button(pass_turn.get_parent(),"INTERFERIR",_switch)
    _refresh()

func _allowed() -> bool:
    return Access.can_start_scenario(21,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(21,mission,completion_path)

func _switch() -> void:
    jamming = not jamming
    _refresh()

func _special_order(cell: Vector2i) -> String:
    if selected != Mission.EW:
        return Mission.escort_order(selected,cell)
    for station in Mission.STATIONS:
        if Maps.at(mission,Mission.STATIONS)[station] == cell:
            return ("jam:" if jamming else "listen:")+station
    return ""

func _refresh_mission() -> void:
    super._refresh_mission()
    if switch_button == null:
        return
    switch_button.visible = special_mode and selected == Mission.EW and mission.get("status") == "active"
    switch_button.disabled = not pending_order.is_empty()
    switch_button.text = "ESCUCHAR" if jamming else "INTERFERIR"
