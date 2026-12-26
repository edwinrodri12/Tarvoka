extends "res://scripts/ui/CampaignTransportFieldScreen.gd"

const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Outcome = preload("res://scripts/core/CampaignMeridianOutcome.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")

const LAST_LOOK := 2.2

@export var chapter: int

# Decisions in earlier chapters are immutable during this screen's lifetime.
var history: Dictionary = {}
var next_chapter: Button
var finale_button: Button # After the last mission, the end of the story.
var _last_look: Timer
var outcome_summary: Label
var _archived := false
var _departing := false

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
        "failures":failures,"closing":_closing,"night":spec.get("night",false),"before":spec.get("before",{})
    }
    if (chapter >= 41 or spec.has("context")) and _allowed():
        history = Ledger.snapshot(chapter-1)["chapters"]
    if chapter >= 41 and not history.is_empty():
        briefing["optional"] += "\n"+Outcome.summary(history)
        if chapter == 49:
            briefing["optional"] += "\nMesa conjunta: integridad 5, confianza 4, transparencia 3, coste hasta 2 y supremacía menor que 4. Mando único: supremacía 4. Sin esos apoyos, la red se divide."
        if chapter < 49:
            briefing["optional"] += "\nLa cooperación y las pruebas favorecen el armisticio. El control militar favorece la hegemonía. El aislamiento divide la red."
    super._ready()
    # Keep the narrative scrollable and the next action above the replay row.
    var panel := begin.get_parent()
    outcome_summary = _label(panel,"",14)
    outcome_summary.add_theme_color_override("font_color",Chrome.MUTED)
    outcome_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    panel.move_child(outcome_summary,begin.get_index())
    next_chapter = _button(panel,"",_continue_chapter)
    next_chapter.name = "ContinuarCampaña"
    next_chapter.custom_minimum_size.y = 48
    Chrome.emphasize(next_chapter,"primary")
    panel.move_child(next_chapter,begin.get_index())
    finale_button = _button(panel,"VER EL FINAL",_play_ending)
    finale_button.name = "VerElFinal"
    finale_button.custom_minimum_size.y = 48
    Chrome.emphasize(finale_button,"primary")
    panel.move_child(finale_button,begin.get_index())
    _last_look = Timer.new()
    _last_look.one_shot = true
    _last_look.timeout.connect(func():
        if board.native_board.showing():
            _last_look.start(0.2)
        else:
            _play_ending())
    add_child(_last_look)
    restart_dialog.dialog_text = "Se reemplazará el progreso de esta misión. Conservarás los logros archivados."
    restart_dialog.ok_button_text = "Reiniciar"
    restart_dialog.cancel_button_text = "Cancelar"
    _refresh_outcome()

func _setup() -> Dictionary:
    return mission_rules.begin(history)

func _closing(state: Dictionary) -> String:
    var ending: Variant = mission_rules.spec["closing"]
    return ending.call(state) if ending is Callable else ending

func _allowed() -> bool:
    return Access.can_start_scenario(chapter,checkpoint_path,completion_path)

func _archive() -> bool:
    _archived = Access.remember_scenario(chapter,mission,completion_path)
    return _archived

func _refresh_outcome() -> void:
    if next_chapter == null:
        return
    var won: bool = mission.get("status") == "won"
    var finished: bool = won or mission.get("status") == "lost"
    outcome_summary.visible = finished
    if finished:
        outcome_summary.text = "Ronda %d de %d  ·  %s" % [mission["turn"],Level.limit(mission,mission_rules.spec["limit"],mission_rules.CHAPTER),
            "Victoria archivada" if won and _archived else ("Archivo pendiente" if won else "Misión fallida")]
    next_chapter.visible = won and (not _archived or chapter < Catalog.LAST_CHAPTER)
    next_chapter.disabled = not next_chapter.visible or _departing
    finale_button.visible = won and _archived and chapter == Catalog.LAST_CHAPTER
    if next_chapter.visible:
        next_chapter.text = "CONTINUAR  ·  CAPÍTULO %02d" % (chapter+1) if _archived else "REINTENTAR ARCHIVO"

func _continue_chapter() -> void:
    if _departing or not is_visible_in_tree() or get_tree().current_scene != self or restart_dialog.visible:
        return
    if next_chapter.disabled or not next_chapter.visible or mission.get("status") != "won":
        return
    # A retry only repairs the archive. It never starts a different mission.
    if not _archived:
        if _preserve_award():
            _set_notice("")
        _refresh_outcome()
        next_chapter.disabled = true
        _refresh_outcome.call_deferred()
        return
    if chapter >= Catalog.LAST_CHAPTER:
        return
    _departing = true
    next_chapter.disabled = true
    _open_next.call_deferred()

func _offers_next() -> bool:
    return false

func _play_ending() -> void:
    _last_look.stop()
    if mission.get("status") == "won" and is_visible_in_tree() and not _departing and not restart_dialog.visible:
        shell.play_finale(mission)

# The end begins by itself once the last order has been seen on the map.
func _apply(order: String) -> void:
    var playing: bool = mission.get("status") == "active"
    super._apply(order)
    if chapter == Catalog.LAST_CHAPTER and playing and mission.get("status") == "won":
        _last_look.start(LAST_LOOK)

func _open_next() -> void:
    if not is_visible_in_tree() or get_tree().current_scene != self or restart_dialog.visible or mission.get("status") != "won":
        _departing = false
        _refresh_outcome()
        return
    # Recheck the archive independently. A current checkpoint alone can
    # unlock a dossier, but the historical choices must also be durable.
    _archived = Catalog.completed(chapter,store.load(completion_path))
    if not _archived:
        _set_notice("No se pudo verificar el resultado. Vuelve a archivarlo.")
    else:
        var target := Access.scenario_scene(chapter+1)
        Shell.announce(get_tree(),chapter+1)
        if not target.is_empty() and Shell.Curtain.open(get_tree(),chapter+1,target) == OK:
            return
        _set_notice("No se pudo abrir el capítulo. Vuelve al mapa de campaña.")
    _departing = false
    _refresh_outcome()

func _confirm_restart() -> void:
    if not _departing:
        super._confirm_restart()

func _restart(replace_unreadable: bool = false) -> void:
    if not _departing:
        super._restart(replace_unreadable)

func _back() -> void:
    if not _departing and not restart_dialog.visible:
        _departing = true
        super._back()

func _special_order(cell: Vector2i) -> String:
    return mission_rules.support(mission,selected,cell)

func _refresh_mission() -> void:
    super._refresh_mission()
    _refresh_outcome()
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
    if not turn is int or not limit is int:
        return -1
    limit=Level.limit(mission,limit,mission_rules.CHAPTER)
    return limit-turn+1 if turn>=1 and limit>=turn else -1
