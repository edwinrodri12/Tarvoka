extends Node3D
class_name TarvokaG11AndroidPerfLab

# Isolated G11 Android benchmark scene, NOT loaded by the normal campaign.
# The actual device measures FPS and draw calls; it does not claim any score
# until it runs on hardware. No game rules, player data or saves touched.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Mobile = preload("res://scripts/ui/G11MobileLOD.gd")
const AuditV33 = preload("res://scripts/ui/G11FinalAuditV33.gd")
const Samples = preload("res://scripts/ui/G11PerfSamples.gd")
const MAX_REPORTS := 36
const SAMPLE_FRAMES := 180
const WARMUP_FRAMES := 45
const OUTPUT := "user://g11_android_performance.json"
var _models: Array[Node3D] = []
var _group: Node3D
var _camera: Camera3D
var _label: Label
var _message: Label
var _units: int = 8
var _quality: int = 10
var _total_frames: int = 0
var _samples := Samples.new()
var _capture_conditions: Dictionary = {}
var _last_report: Dictionary = {}
var _history: Array[Dictionary] = []
var _units_validated: int = 0
var _lod_validated: bool = false

func _ready() -> void:
    _create_environment()
    _create_controls()
    set_scenario(8,10)

func _create_environment() -> void:
    _group = Node3D.new()
    _group.name = "G11AndroidUnits"
    add_child(_group)
    _camera = Camera3D.new()
    _camera.current = true
    _camera.fov = 61.0
    add_child(_camera)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-50,-35,0)
    light.light_energy = 1.25
    light.shadow_enabled = false
    add_child(light)
    var ground := MeshInstance3D.new()
    ground.name = "G11AndroidGround"
    var plane := PlaneMesh.new()
    plane.size = Vector2(48,48)
    ground.mesh = plane
    ground.position = Vector3(9,-0.31,9)
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#455451")
    material.roughness = 0.90
    ground.material_override = material
    add_child(ground)

func _make_button(parent: Control, title: String, callback: Callable) -> Button:
    var button := Button.new()
    button.text = title
    button.custom_minimum_size = Vector2(112,43)
    button.pressed.connect(callback)
    parent.add_child(button)
    return button

func _create_controls() -> void:
    var overlay := CanvasLayer.new()
    overlay.name = "G11RendimientoAndroidUI"
    add_child(overlay)
    var shell := Control.new()
    shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    overlay.add_child(shell)
    var panel := PanelContainer.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    panel.custom_minimum_size = Vector2(0,132)
    shell.add_child(panel)
    var column := VBoxContainer.new()
    panel.add_child(column)
    _label = Label.new()
    _label.text = "TARVOKA · G11 · diagnóstico de rendimiento"
    _label.add_theme_font_size_override("font_size",19)
    column.add_child(_label)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation",6)
    column.add_child(row)
    _make_button(row,"8 unidades",func(): set_scenario(8,_quality))
    _make_button(row,"32 unidades",func(): set_scenario(32,_quality))
    _make_button(row,"64 unidades",func(): set_scenario(64,_quality))
    _make_button(row,"LOD cercano",func(): set_scenario(_units,10))
    _make_button(row,"LOD lejano",func(): set_scenario(_units,8))
    _make_button(row,"Guardar",save_report)
    _make_button(row,"Copiar",copy_report)
    _message = Label.new()
    _message.text = "Iniciando captura…"
    _message.add_theme_font_size_override("font_size",14)
    column.add_child(_message)

func set_scenario(unit_count: int, detail: int) -> void:
    _units = clampi(unit_count,1,96)
    _quality = 8 if detail <= 8 else 10
    _total_frames = 0
    _samples.begin(WARMUP_FRAMES,SAMPLE_FRAMES)
    _capture_conditions = _conditions()
    _units_validated = 0
    _lod_validated = false
    for old in _group.get_children():
        _group.remove_child(old)
        old.queue_free()
    _models.clear()
    var columns: int = 8
    var rows: int = ceili(float(_units)/float(columns))
    var width: float = float(columns-1)*2.70
    var depth: float = float(rows-1)*2.95
    _camera.position = Vector3(width*0.5+18,17.0+float(rows)*2.0,
        depth*0.5+22)
    _camera.look_at(Vector3(width*0.5,0.65,depth*0.5))
    for i in range(_units):
        var unit: Node3D = Models.build("mlrs",i%8,false,_quality)
        if unit == null:
            push_error("G11 Android Lab: model not built for index %d" % i)
            continue
        unit.position += Vector3(float(i%columns)*2.70,0,
            float(i/columns)*2.95)
        unit.rotation_degrees.y = float(i%4)*90.0
        _group.add_child(unit)
        _models.append(unit)
        if AuditV33.verify_tactical_model(unit,_quality):
            _units_validated+=1
    _lod_validated=_units_validated==_units
    if not _lod_validated:
        _samples.invalidate()
        push_error("G11 Android Lab: model detail does not match requested true tactical LOD")
    _label.text = "G11 en Android · %d unidades · LOD %d" % [_units,_quality]
    _message.text = ("Preparando medición nativa… (LOD de batalla verificado)"
        if _lod_validated else "Error: alguno de los modelos no coincide con el LOD elegido")

# Report runtime settings, not a guessed engine or physical hardware label.
# Never collect serial numbers, device identifiers or user paths.
func _conditions() -> Dictionary:
    var viewport := get_viewport().get_visible_rect().size
    return {
        "engine_version": str(Engine.get_version_info().get("string","unknown")),
        "configured_rendering_method": str(ProjectSettings.get_setting("rendering/renderer/rendering_method","unknown")),
        "runtime_rendering_method": str(RenderingServer.call("get_current_rendering_method")) if RenderingServer.has_method("get_current_rendering_method") else "unavailable",
        "renderer": RenderingServer.get_video_adapter_name(),
        "viewport_pixels": [int(viewport.x),int(viewport.y)],
        "max_fps": Engine.max_fps,
        "vsync_mode": DisplayServer.window_get_vsync_mode(),
    }

func _notification(what: int) -> void:
    if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
        if _samples.active():
            _samples.invalidate()
            if _message != null:
                _message.text = "Medición interrumpida. Elige un escenario para repetirla."

func _process(_delta: float) -> void:
    var now := Time.get_ticks_usec()
    _total_frames += 1
    for i in range(mini(8,_models.size())):
        Models.pose_model("mlrs",_models[i],"attack",
            fmod(float(_total_frames)*0.02+float(i)*0.13,1.0),Vector2i(1,0))
    if not _samples.active():
        return
    # Frame timing uses a monotonic clock rather than game delta (which can
    # be scaled or capped). Don't silently drop long foreground intervals.
    _samples.record(now,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
        int(Performance.get_monitor(Performance.MEMORY_STATIC)))
    if not _samples.active() and not _samples.complete():
        _message.text = "Medición inválida. Elige un escenario para repetirla."
        return
    var count := _samples.count()
    if count > 0 and count % 30 == 0:
        _message.text = "Muestra %d/%d · %.1f FPS actuales" % [
            count,SAMPLE_FRAMES,Engine.get_frames_per_second()]
    if _samples.complete():
        if _conditions() != _capture_conditions:
            _samples.invalidate()
            _message.text = "Cambió la configuración. Repite la medición."
            return
        _last_report = _samples.summary()
        _last_report.merge(_capture_conditions)
        _last_report.merge({
            "device_platform": OS.get_name(),
            "units": _units,
            "lod": _quality,
            "sample_type": "real mobile/tactical models, NOT hero sculpture",
            "verified_tactical_models": _units_validated,
            "lod_validated": _lod_validated,
            "date_utc": Time.get_datetime_string_from_system(true),
            "android_runtime": OS.get_name()=="Android",
            "hardware_tested": false,
            "physical_hardware_verified": false,
        })
        if _history.size() >= MAX_REPORTS:
            _history.pop_front()
        _history.append(_last_report.duplicate(true))
        _message.text = "%.1f FPS · P95 %.2f ms · %.0f draw calls · toca Guardar" % [
            _last_report["fps_mean"],_last_report["frame_p95_ms"],_last_report["draw_calls_mean"]]
        save_report()

func _report_json() -> String:
    var payload: Dictionary = {
        "schema": 2,
        "platform": OS.get_name(),
        "kind": "G11 native tactical LOD visual benchmark",
        "note": "Short G11 microbenchmark. Android runtime may be an emulator; physical hardware is not verified. Engine static memory is not process RAM.",
        "tests": _history
    }
    return JSON.stringify(payload,"\t")

func copy_report() -> void:
    DisplayServer.clipboard_set(_report_json())
    if _message != null:
        _message.text = "Resultados copiados. Pégalos en el chat para analizarlos."

func save_report() -> void:
    if _history.is_empty():
        return
    var temporary := OUTPUT + ".tmp"
    var file: FileAccess = FileAccess.open(temporary,FileAccess.WRITE)
    if file == null:
        push_error("G11 Android Lab: failed to open temporary report")
        if _message != null:
            _message.text = "Error: no pude guardar el informe"
        return
    var json := _report_json()
    file.store_string(json)
    file.flush()
    var error := file.get_error()
    file.close()
    var staging := ProjectSettings.globalize_path(temporary)
    if error != OK or FileAccess.get_file_as_bytes(temporary) != json.to_utf8_buffer() or DirAccess.rename_absolute(staging,ProjectSettings.globalize_path(OUTPUT)) != OK:
        DirAccess.remove_absolute(staging)
        push_error("G11 Android Lab: report commit failed")
        if _message != null:
            _message.text = "Error: informe anterior conservado"
        return
    if _samples.complete() and _message != null:
        _message.text += " · informe guardado"
