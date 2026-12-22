extends Node3D
class_name TarvokaBattleWeather3D

# Presentation-only effect. No gameplay state, RNG, physics or hidden cells.
const Weather = preload("res://scripts/core/Weather.gd")
const MAX_PARTICLES := 144
const STEP := 0.05
const FADE_SECONDS := 1.2
# 94 seconds = 96 rain drops or 17 snow descents of 4.7m.
# All particle positions and four snow rotations meet at the wrap seam.
const MOTION_PERIOD := 94.0
var rain: float = 0.0
var snow: float = 0.0
var mode: String = Weather.CLEAR
var _elapsed: float = 0.0
var _phase: float = 0.0
var _particles_suppressed:bool=false
var _origins: Array[Vector3] = []
# Fixed origin positions for the current public snapshot. Compute the
# low-discrepancy mapping once, not in every precipitation draw update.
var _slot_bases: Array[Vector3] = []
var _rain: MultiMeshInstance3D
var _snow: MultiMeshInstance3D
var _surface: MeshInstance3D
var _surface_mat: StandardMaterial3D
var _background := Color.WHITE
# Opaque: shown behind the board instead of the biome/weather colour.
var void_color := Color.TRANSPARENT
var _env: Environment
var _sun: DirectionalLight3D
var _night := false

func configure(origins: Array[Vector3], surface: ArrayMesh,
        environment: Environment, sunlight: DirectionalLight3D,
        background: Color, current: String, initial: Vector2, night: bool = false,
        initial_motion:Vector2=Vector2.ZERO) -> void:
    _release_visuals()
    _origins = origins.duplicate()
    _cache_slot_bases()
    _env = environment
    _sun = sunlight
    _background = background.lerp(Color("#142535"),0.78) if night else background
    _night = night
    mode = current if Weather.valid(current) else Weather.CLEAR
    rain = clampf(initial.x,0.0,1.0) if is_finite(initial.x) else 0.0
    snow = clampf(initial.y,0.0,1.0) if is_finite(initial.y) else 0.0
    _phase=fposmod(initial_motion.x,MOTION_PERIOD) if is_finite(initial_motion.x) else 0.0
    _elapsed=clampf(initial_motion.y,0.0,STEP) if is_finite(initial_motion.y) else 0.0
    _particles_suppressed=false
    if not _origins.is_empty():
        _rain = _make_particles("Lluvia3D",Vector3(0.032,0.48,0.032),
            Color("#b9d6e8"))
        _snow = _make_particles("Nieve3D",Vector3(0.090,0.090,0.090),
            Color("#f1f7fb"))
    if surface != null:
        _surface = MeshInstance3D.new()
        _surface.name = "HumedadYNieveSuperficial3D"
        _surface.mesh = surface
        _surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        _surface_mat = StandardMaterial3D.new()
        _surface_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _surface_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        _surface_mat.roughness = 0.75
        _surface.material_override = _surface_mat
        add_child(_surface)
    advance(0.0,false)

# Reconfiguration must not retain old precipitation or surface nodes.
# Free only nodes created by this effect; environment and sun are borrowed.
func _release_visuals() -> void:
    for node in [_rain,_snow,_surface]:
        if is_instance_valid(node):
            node.free()
    _rain = null
    _snow = null
    _surface = null
    _surface_mat = null
    _slot_bases.clear()

func _cache_slot_bases() -> void:
    var count: int = mini(MAX_PARTICLES,_origins.size()*2)
    _slot_bases.resize(count)
    for i in range(count):
        var index: int = mini(_origins.size()-1,int(_origin_fraction(i)*float(_origins.size())))
        _slot_bases[i] = _origins[index]

func _make_particles(label: String, dimensions: Vector3, tint: Color) -> MultiMeshInstance3D:
    var box := BoxMesh.new()
    box.size = dimensions
    var mat := StandardMaterial3D.new()
    mat.albedo_color = tint
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    box.material = mat
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.mesh = box
    mm.instance_count = _slot_bases.size()
    mm.visible_instance_count = 0
    var draw := MultiMeshInstance3D.new()
    draw.name = label
    draw.multimesh = mm
    draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(draw)
    return draw

func weights() -> Vector2:
    return Vector2(rain,snow)

func motion_state()->Vector2:
    return Vector2(_phase,_elapsed)

# A fixed low-discrepancy sequence covers the entire public origin list
# even during a partial fade. An existing slot never jumps to another cell
# just because fewer slots are visible.
static func _origin_fraction(index:int)->float:
    var value:int=index+1
    var result:float=0.0
    var bit:float=0.5
    while value>0:
        if value&1:result+=bit
        bit*=0.5
        value=value>>1
    return result

# shadows/particles: individual graphics options (GraphicsPreferences); the
# battery saver preset still turns both off.
func advance(delta: float, battery: bool, shadows: bool = true, particles: bool = true) -> void:
    if not is_finite(delta) or delta<0.0:
        return
    var amount: float = delta/FADE_SECONDS
    rain = move_toward(rain,1.0 if mode==Weather.RAIN else 0.0,amount)
    snow = move_toward(snow,1.0 if mode==Weather.SNOW else 0.0,amount)
    if _env != null:
        var rain_color := Color("#253a50") if _night else Color("#536775")
        var snow_color := Color("#52677b") if _night else Color("#c1d0d9")
        _env.background_color = _background.lerp(rain_color,rain*0.55).lerp(snow_color,snow*0.48)
        if void_color.a > 0.0:
            _env.background_color = void_color
        _env.ambient_light_energy = (0.23 if _night else 0.41)+0.10*snow+0.04*rain
    if _sun != null:
        _sun.light_energy = (0.45-0.18*rain-0.10*snow) if _night else (1.06-0.42*rain-0.24*snow)
        var base_light := Color("#adc5e8") if _night else Color.WHITE
        _sun.light_color = base_light.lerp(Color("#bed6eb"),rain*0.35+snow*0.22)
        _sun.shadow_enabled = shadows and not battery
    if _surface != null:
        _surface.visible = rain+snow>0.005
        var tint: Color = Color("#29485a").lerp(Color("#e2edf2"),snow/maxf(rain+snow,0.001))
        tint.a = clampf(rain*0.27+snow*0.56,0.0,0.65)
        _surface_mat.albedo_color = tint
        _surface_mat.roughness = lerpf(0.93,0.32,rain)
    if _rain == null or _snow == null:
        return
    if battery or not particles:
        _rain.multimesh.visible_instance_count = 0
        _snow.multimesh.visible_instance_count = 0
        _particles_suppressed=true
        return
    # A zero-delta redraw (configure, unmute battery mode, rebuild) does
    # not consume the saved sub-step. Resume is immediate even below STEP.
    _elapsed += delta
    if delta>0.0 and _elapsed<STEP and not _particles_suppressed:
        return
    if _elapsed>=STEP and delta>0.0:
        _phase = fposmod(_phase+_elapsed,MOTION_PERIOD)
        _elapsed = 0.0
    _particles_suppressed=false
    _animate(_rain,rain,4.8,true)
    _animate(_snow,snow,0.85,false)

func _animate(draw: MultiMeshInstance3D, weight: float, speed: float, is_rain: bool) -> void:
    var mm: MultiMesh = draw.multimesh
    var count: int = int(round(float(mm.instance_count)*weight))
    mm.visible_instance_count = count
    for i in range(count):
        var base: Vector3 = _slot_bases[i]
        var height: float = 0.28+fposmod(float(i)*1.137-_phase*speed,4.7)
        var x: float = 0.65*sin(float(i)*2.17+height*(0.10 if is_rain else 0.60))
        var z: float = 0.65*cos(float(i)*1.91+height*0.24)
        var rotation := Basis(Vector3.FORWARD,-0.16 if is_rain else _phase*TAU*4.0/MOTION_PERIOD)
        mm.set_instance_transform(i,Transform3D(rotation,base+Vector3(x,height,z)))
