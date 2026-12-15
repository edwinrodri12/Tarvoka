extends ConfirmationDialog

# Shared, UI-only confirmation for an existing unreadable mission slot.
# Callers retain their own authoritative gate, store and archive rules.
var pending := false

func _ready() -> void:
    title = "Guardado no recuperable"
    dialog_text = "No se encontró una copia válida. Iniciar otra misión sustituirá este checkpoint. Los capítulos completados se conservan."
    ok_button_text = "INICIAR DE NUEVO"
    cancel_button_text = "CANCELAR"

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
