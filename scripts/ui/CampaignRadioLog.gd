extends VBoxContainer

# A read-only view of delivered narrative events. No checkpoint writes,
# independent audio, future events, or tactical actions.
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const SPEAKERS := {"alianza_norte":"ALIANZA NORTE","pacto_escarlata":"PACTO ESCARLATA","control":"CENTRAL DE CONTROL"}
var toggle: Button
var transcript_label: Label
var _spec: Dictionary = {}

static func event_text(value: Variant) -> String:
    if value is String:
        return value
    var lines: Array[String] = []
    if value is Array:
        for item in value:
            if not item is Dictionary or not item.get("text") is String:
                continue
            var message: String = item["text"]
            if not message.is_empty():
                lines.append("%s: %s" % [str(SPEAKERS.get(str(item.get("speaker","")),"CONTROL")),message])
    return "\n".join(lines)

static func transcript(spec: Dictionary, state: Dictionary, ending: String = "") -> String:
    var messages: Array[String] = []
    var opening: String = str(spec.get("opening",""))
    if not opening.is_empty():
        messages.append(opening)
    var known: Variant = spec.get("events",{})
    var seen: Variant = state.get("events_seen",[])
    if known is Dictionary and seen is Array:
        for key in seen:
            if not key is String:
                continue
            var message: String = event_text(known.get(key))
            if not message.is_empty() and not messages.has(message):
                messages.append(message)
    if state.get("status") == "won" and not ending.is_empty() and not messages.has(ending):
        messages.append(ending)
    return "\n\n".join(messages)

func _ready() -> void:
    add_theme_constant_override("separation",6)
    toggle = Button.new()
    toggle.text = "HISTORIAL DE RADIO"
    toggle.custom_minimum_size.y = 48
    toggle.add_theme_font_size_override("font_size",14)
    Chrome.emphasize(toggle,"secondary")
    toggle.pressed.connect(_toggle)
    add_child(toggle)
    transcript_label = Label.new()
    transcript_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    transcript_label.add_theme_font_size_override("font_size",15)
    transcript_label.add_theme_color_override("font_color",Chrome.TEXT)
    add_child(transcript_label)
    reset()
    hide()

func configure(opening: String, events: Dictionary) -> void:
    _spec = {"opening":opening,"events":events}
    reset()

func sync_state(state: Dictionary, ending: String = "") -> void:
    visible = not state.is_empty()
    if state.is_empty():
        reset()
        transcript_label.text = ""
        return
    var content: String = transcript(_spec,state,ending)
    if transcript_label.text != content:
        transcript_label.text = content
    toggle.disabled = content.is_empty()
    if toggle.disabled:
        reset()

func reset() -> void:
    if not is_instance_valid(toggle):
        return
    toggle.text = "HISTORIAL DE RADIO"
    transcript_label.hide()

func _toggle() -> void:
    if not is_visible_in_tree() or toggle.disabled:
        return
    transcript_label.visible = not transcript_label.visible
    toggle.text = "OCULTAR HISTORIAL" if transcript_label.visible else "HISTORIAL DE RADIO"
