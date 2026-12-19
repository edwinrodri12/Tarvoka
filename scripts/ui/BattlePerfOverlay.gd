extends Label

# R1 (#1857) real-device measurement. A three-finger touch on the live 3D
# battle toggles this read-only panel; it is never created until then, is
# not persisted and never receives input. It reports what a phone tester can
# screenshot: frame rate, frame-time percentiles over the last two seconds,
# the cost of the last full 3D scene rebuild and engine render counters.
# Measurement only: it does not change rendering, rules or quality settings.

const WINDOW := 120
const UPDATE_SECONDS := 0.5

var _frames := PackedFloat32Array()
var _cursor := 0
var _elapsed := 0.0
var _rebuild_us := 0
var _rebuild_peak_us := 0
var _rebuilds := 0
var _context := ""

func _ready() -> void:
    name = "RendimientoPruebas"
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    position = Vector2(12, 70)
    add_theme_font_size_override("font_size", 15)
    add_theme_color_override("font_color", Color("#f4f1de"))
    add_theme_color_override("font_outline_color", Color("#0b1620"))
    add_theme_constant_override("outline_size", 5)
    var panel := StyleBoxFlat.new()
    panel.bg_color = Color(0.04, 0.09, 0.13, 0.78)
    panel.set_corner_radius_all(6)
    panel.set_content_margin_all(8)
    add_theme_stylebox_override("normal", panel)
    z_index = 50
    text = "Rendimiento: midiendo…"
    set_process(visible)

func toggle() -> bool:
    visible = not visible
    set_process(visible)
    _frames.clear()
    _cursor = 0
    _elapsed = 0.0
    if visible:
        text = "Rendimiento: midiendo…"
    return visible

func note_rebuild(usec: int, context: String) -> void:
    _rebuild_us = usec
    _rebuild_peak_us = maxi(_rebuild_peak_us, usec)
    _rebuilds += 1
    _context = context

func _process(delta: float) -> void:
    if not visible:
        return
    var ms := delta * 1000.0
    if _frames.size() < WINDOW:
        _frames.append(ms)
    else:
        _frames[_cursor] = ms
        _cursor = (_cursor + 1) % WINDOW
    _elapsed += delta
    if _elapsed >= UPDATE_SECONDS:
        _elapsed = 0.0
        text = report()

func report() -> String:
    var sorted := Array(_frames)
    sorted.sort()
    var n := sorted.size()
    var p50 := 0.0
    var p95 := 0.0
    var worst := 0.0
    if n > 0:
        p50 = sorted[n / 2]
        p95 = sorted[mini(n - 1, int(ceil(n * 0.95)) - 1)]
        worst = sorted[n - 1]
    var lines: Array[String] = []
    lines.append("FPS %d · cuadro p50 %.1f ms · p95 %.1f ms · peor %.1f ms" % [
        Engine.get_frames_per_second(), p50, p95, worst])
    lines.append("Reconstrucción 3D: última %.0f ms · máx %.0f ms · %d veces" % [
        _rebuild_us / 1000.0, _rebuild_peak_us / 1000.0, _rebuilds])
    lines.append("Dibujado: %d llamadas · %d objetos · %d primitivas" % [
        int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
        int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
        int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
    lines.append("Memoria: %.0f MB · vídeo %.0f MB · nodos %d" % [
        Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
        Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
        int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
    if not _context.is_empty():
        lines.append(_context)
    lines.append("%s · %s · %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name(),
        str(ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"))])
    return "\n".join(lines)
