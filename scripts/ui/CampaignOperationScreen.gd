extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Outcome = preload("res://scripts/core/CampaignMeridianOutcome.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")

@export var chapter: int

# Decisions in earlier chapters are immutable during this screen's lifetime.
var history: Dictionary = {}

func _ready() -> void:
    mission_rules = Catalog.mission(chapter)
    store = ScenarioStore.new(chapter)
    checkpoint_path = store.current_path()
    completion_path = store.archive_path()
    var spec: Dictionary = mission_rules.spec
    var failures := {"deadline":"Se agotó el plazo de la operación.","team":"Se perdió un equipo indispensable."}
    failures.merge(spec.get("failures",{}))
    briefing = {
        "title":"%02d · %s" % [chapter,spec["title"].to_upper()],"faction":spec["faction"],
        "opening":spec["briefing"],"objective":spec["objective"],"optional":spec["optional"],
        "locked":"Completa el capítulo %d para iniciar la operación." % (chapter-1),
        "victory":spec.get("award","VICTORIA · OBJETIVOS CUMPLIDOS"),
        "events":spec["events"],"choices":spec.get("choices",{}),"markers":spec.get("markers",{}),
        "setup":_setup,"dynamic_markers":mission_rules.markers,"presentation":mission_rules.observed,
        "failures":failures,"closing":_closing,"night":spec.get("night",false)
    }
    if (chapter >= 41 or spec.has("context")) and _allowed():
        history = Ledger.snapshot()["chapters"]
        for number in history.keys():
            if number >= chapter:
                history.erase(number)
    if chapter >= 41 and not history.is_empty():
        briefing["optional"] += "\n"+Outcome.summary(history)
        if chapter == 49:
            briefing["optional"] += "\nMesa conjunta: integridad 5, confianza 4, transparencia 3, coste hasta 2 y supremacía menor que 4. Mando único: supremacía 4. Sin esos apoyos, la red se divide."
        if chapter < 49:
            briefing["optional"] += "\nLa cooperación y las pruebas favorecen el armisticio. El control militar favorece la hegemonía. El aislamiento divide la red."
    super._ready()

func _setup() -> Dictionary:
    return mission_rules.begin(history)

func _closing(state: Dictionary) -> String:
    var ending: Variant = mission_rules.spec["closing"]
    return ending.call(state) if ending is Callable else ending

func _allowed() -> bool:
    return Access.can_start_scenario(chapter,checkpoint_path,completion_path)

func _archive() -> bool:
    return Access.remember_scenario(chapter,mission,completion_path)

func _special_order(cell: Vector2i) -> String:
    return mission_rules.support(mission,selected,cell)

func _refresh() -> void:
    super._refresh()
    if pending_order.begins_with("task:"):
        var task: Dictionary = mission_rules.spec["tasks"][pending_order.get_slice(":",1)]
        confirm.text = task.get("action","CONFIRMAR · "+task["label"])

# Public round counter already shown in progress_text. No hidden information.
# Preserve the authored final battle and epilogue score in chapters 49/50.
func audio_rounds_remaining() -> int:
    if chapter<30 or chapter>48 or mission.get("status")!="active" or mission_rules==null:
        return -1
    var turn: Variant=mission.get("turn")
    var limit: Variant=mission_rules.spec.get("limit")
    if not turn is int or not limit is int or turn<1 or limit<turn:
        return -1
    return int(limit)-int(turn)+1
