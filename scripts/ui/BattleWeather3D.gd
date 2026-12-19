extends Node3D
class_name TarvokaBattleWeather3D

# Presentation-only effect. No gameplay state, RNG, physics or hidden cells.
const Weather = preload("res://scripts/core/Weather.gd")
const MAX_PARTICLES := 144
const STEP := 0.05
const FADE_SECONDS := 1.2
var rain: float = 0.0
var snow: float = 0.0
var mode: String = Weather.CLEAR
var _elapsed: float = 0.0
var _phase: float = 0.0
var _origins: Array[Vector3] = []
var _rain: MultiMeshInstance3D
var _snow: MultiMeshInstance3D
var _surface: MeshInstance3D
var _surface_mat: StandardMaterial3D
var _background := Color.WHITE
var _env: Environment
var _sun: DirectionalLight3D
var _night := false

func configure(origins: Array[Vector3], surface: ArrayMesh,
        environment: Environment, sunlight: DirectionalLight3D,
        background: Color, current: String, initial: Vector2, night: bool = false) -> void:
    _origins = origins
    _env = environment
    _sun = sunlight
    _background = background.lerp(Color("#142535"),0.78) if night else background
    _night = night
    mode = current
    rain = clampf(initial.x,0.0,1.0)
    snow = clampf(initial.y,0.0,1.0)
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
    mm.instance_count = mini(MAX_PARTICLES,_origins.size()*2)
    mm.visible_instance_count = 0
    var draw := MultiMeshInstance3D.new()
    draw.name = label
    draw.multimesh = mm
    draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(draw)
    return draw

func weights() -> Vector2:
    return Vector2(rain,snow)

# shadows/particles: individual graphics options (GraphicsPreferences); the
# battery saver preset still turns both off.
func advance(delta: float, battery: bool, shadows: bool = true, particles: bool = true) -> void:
    var amount: float = maxf(delta,0.0)/FADE_SECONDS
    rain = move_toward(rain,1.0 if mode==Weather.RAIN else 0.0,amount)
    snow = move_toward(snow,1.0 if mode==Weather.SNOW else 0.0,amount)
    if _env != null:
        var rain_color := Color("#253a50") if _night else Color("#536775")
        var snow_color := Color("#52677b") if _night else Color("#c1d0d9")
        _env.background_color = _background.lerp(rain_color,rain*0.55).lerp(snow_color,snow*0.48)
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
        return
    _elapsed += delta
    if _elapsed<STEP and delta>0.0:
        return
    _phase = fposmod(_phase+_elapsed,60.0)
    _elapsed = 0.0
    _animate(_rain,rain,4.8,true)
    _animate(_snow,snow,0.85,false)

func _animate(draw: MultiMeshInstance3D, weight: float, speed: float, is_rain: bool) -> void:
    var mm: MultiMesh = draw.multimesh
    var count: int = int(round(float(mm.instance_count)*weight))
    mm.visible_instance_count = count
    if _origins.is_empty():
        return
    for i in range(count):
        # Spread across the entire visible map; no accidental stride/gcd bias.
        var index: int = mini(_origins.size()-1,int(float(i)*float(_origins.size())/float(maxi(count,1))))
        var base: Vector3 = _origins[index]
        var height: float = 0.28+fposmod(float(i)*1.137-_phase*speed,4.7)
        var x: float = 0.65*sin(float(i)*2.17+height*(0.10 if is_rain else 0.60))
        var z: float = 0.65*cos(float(i)*1.91+height*0.24)
        var rotation := Basis(Vector3.FORWARD,-0.16 if is_rain else _phase*0.3)
        mm.set_instance_transform(i,Transform3D(rotation,base+Vector3(x,height,z)))
