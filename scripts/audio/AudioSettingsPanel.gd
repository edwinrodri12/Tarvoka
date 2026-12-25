extends VBoxContainer
class_name TarvokaAudioSettingsPanel

const Director=preload("res://scripts/audio/AudioDirector.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
var director: Director
var sliders: Dictionary={}
var values: Dictionary={}
var status: Label
var apply_button: Button
var preview_button: Button
var _settle: Timer # Saves shortly after the last touch on a slider.

func _ready() -> void:
    add_theme_constant_override("separation",6)
    _settle=Timer.new()
    _settle.one_shot=true
    _settle.wait_time=0.2
    _settle.timeout.connect(_apply)
    add_child(_settle)
    var titles: Dictionary={"master":"GENERAL","music":"MÚSICA","effects":"EFECTOS","ambience":"AMBIENTE"}
    for key in Prefs.FIELDS:
        var row:=HBoxContainer.new()
        row.add_theme_constant_override("separation",8)
        add_child(row)
        var title:=Label.new()
        title.text=titles[key]
        title.custom_minimum_size.x=88
        title.add_theme_font_size_override("font_size",13)
        row.add_child(title)
        var slider:=HSlider.new()
        slider.min_value=0
        slider.max_value=100
        slider.step=1
        slider.custom_minimum_size.y=44
        slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        row.add_child(slider)
        sliders[key]=slider
        var label:=Label.new()
        label.custom_minimum_size.x=42
        label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
        row.add_child(label)
        values[key]=label
        slider.value_changed.connect(_value_changed.bind(key))
        slider.value_changed.connect(func(_value: float): _settle.start())
    apply_button=_button("APLICAR",_apply)
    apply_button.hide() # Every other setting saves by itself, and so do these.
    visibility_changed.connect(_save_pending)
    preview_button=_button("PROBAR EFECTO",_preview)
    _button("RESTABLECER",_restore_defaults)
    status=Label.new()
    status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    status.add_theme_font_size_override("font_size",12)
    add_child(status)
    reload()

func _button(label: String,action: Callable) -> Button:
    var button:=Button.new()
    button.text=label
    button.custom_minimum_size.y=44
    button.pressed.connect(action)
    add_child(button)
    return button

func bind_audio(value: Director) -> void:
    director=value
    if is_node_ready():
        reload()

func reload() -> void:
    if sliders.is_empty():
        return
    var config: Dictionary=director.preferences() if is_instance_valid(director) else Prefs.DEFAULTS.duplicate()
    _show_values(config)
    apply_button.disabled=not is_instance_valid(director)
    preview_button.disabled=apply_button.disabled
    status.text="Valen para todas tus partidas." if not apply_button.disabled else "Audio no disponible en esta escena."

func _show_values(config: Dictionary) -> void:
    for key in Prefs.FIELDS:
        var slider: HSlider=sliders[key]
        slider.set_value_no_signal(float(config[key]))
        _value_changed(slider.value,key)

func _value_changed(value: float,key: String) -> void:
    var label: Label=values[key]
    label.text="%d%%"%int(value)

func _draft() -> Dictionary:
    var result: Dictionary={}
    for key in Prefs.FIELDS:
        var slider: HSlider=sliders[key]
        result[key]=int(slider.value)
    return result

func _apply() -> void:
    _settle.stop()
    if not is_instance_valid(director):
        return
    if director.set_preferences(_draft()):
        _show_values(director.preferences())
        status.text="Ajustes guardados."
    else:
        _show_values(director.preferences())
        status.text="No se pudieron guardar; se conserva la configuración anterior."

func _save_pending() -> void:
    if not _settle.is_stopped():
        _settle.stop()
        _apply()

func _preview() -> void:
    _save_pending()
    if is_instance_valid(director):
        status.text="Así suenan los efectos con este volumen." if director.play_effect("ui_accept") else "Efectos silenciados o voces ocupadas."

func _restore_defaults() -> void:
    _show_values(Prefs.DEFAULTS.duplicate())
    _settle.stop()
    _apply()
