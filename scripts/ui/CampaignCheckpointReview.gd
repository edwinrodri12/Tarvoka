extends ConfirmationDialog

# Shared, UI-only confirmation for an existing unreadable mission slot.
# Callers retain their own authoritative gate, store and archive rules.
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")

var pending := false

func _ready() -> void:
    title = "Guardado no recuperable"
    dialog_text = "No se encontró una copia válida. Iniciar otra misión sustituirá este checkpoint. Los capítulos completados se conservan."
    Chrome.style_confirmation(self, "Reemplazar checkpoint", "Cancelar", "danger")

func request() -> void:
    if pending:
        return
    pending = true
    if DisplayServer.get_name() != "headless":
        popup_centered()
        get_cancel_button().grab_focus()

func consume() -> bool:
    if not pending:
        return false
    pending = false
    return true

static func present(report: Dictionary, button: Button, notice: Label,
        fresh_text: String, resume_text: String, review_text: String) -> void:
    if not report["state"].is_empty():
        button.text = resume_text if report["state"]["status"] == "active" else review_text
        notice.text = "Hay una copia anterior recuperable." if report["recovered"] else "Guardado disponible. No se modifica hasta confirmar una orden."
    elif report.get("exists",false):
        button.text = "INICIAR DE NUEVO"
        notice.text = "No se encontró una copia válida. El guardado existente no se ha reemplazado."
    else:
        button.text = fresh_text
        notice.text = ""

# A parse report alone cannot distinguish two different corrupt files.
# Keep bounded evidence for both slots while the player decides.
static func read_report(path: String, loader: Callable) -> Dictionary:
    var result: Dictionary = loader.call(path)
    result["revision"] = [_slot_revision(path), _slot_revision(path + ".bak")]
    return result

static func _slot_revision(path: String) -> Array:
    if not path.begins_with("user://tarvoka_campaign_") or path.get_file() != path.trim_prefix("user://"):
        return []
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return [FileAccess.file_exists(path)]
    var length := file.get_length()
    if length > Disk.MAX_BYTES:
        return [length, FileAccess.get_modified_time(path)]
    return [length, file.get_buffer(length)]
