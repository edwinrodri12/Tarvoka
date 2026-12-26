extends RefCounted
class_name TarvokaTerrainSurfaceFinish3D

# Deterministic grayscale albedo tiles (64px or 256px): no external assets, no shaders,
# no mipmap seams. Vertex colors remain the authoritative biome palette.
const TILE_SIZE := 64
const HIGH_TILE_SIZE := 256
static var _cached: Dictionary = {}

static func _hash(x: int, y: int, salt: int) -> float:
    var n: int = posmod(x*9283+y*7349+salt*1009,32749)
    n = posmod(n*n*17+193,32749)
    return float(n)/32749.0

# Drawn beforehand by tools/bake_ground_pictures.gd with the functions of this
# script, the rock and the mist: 65,536 points each, one after another, held up
# the first battle for a third of a second. Without its file it is drawn here.
const FOLDER := "res://assets/ground"
const STYLES := ["soil","sand","pavement","asphalt","water"]
const BIOMES := ["temperate","winter","canyon","coastal","desert","tropical","wetland","urban","archipelago"]

static func ready_made(name: String) -> Texture2D:
    var path: String = "%s/%s.res" % [FOLDER,name]
    return load(path) as Texture2D if ResourceLoader.exists(path) else null

static func texture(style: String, high_quality: bool = false) -> Texture2D:
    var key: String = style+("/high" if high_quality else "")
    if not _cached.has(key):
        var pixels: int = HIGH_TILE_SIZE if high_quality else TILE_SIZE
        var made: Texture2D = ready_made("%s_%d" % [style,pixels])
        _cached[key] = made if made != null else ImageTexture.create_from_image(picture(style,pixels))
    return _cached[key]

static func picture(style: String, pixels: int) -> Image:
    var img: Image = Image.create(pixels,pixels,false,Image.FORMAT_RGBA8)
    var salt: int = 11 if style=="soil" else 29 if style=="rock" else 61 if style=="sand" else 73 if style=="pavement" else 47
    for y in range(pixels):
        for x in range(pixels):
            # Preserve the original broad pattern and palette at exactly the
            # same world scale, adding real fine grain only in high quality.
            var sx: float = float(x)*float(TILE_SIZE)/float(pixels)
            var sy: float = float(y)*float(TILE_SIZE)/float(pixels)
            # Two repeatable scales and an occasional fine grain, with a very
            # small contrast range to preserve the approved faction/biome colors.
            var broad: float = _hash(floori(sx/8.0),floori(sy/8.0),salt)
            var grain: float = _hash(x,y,salt+7)
            var level: float = 0.88+broad*0.075+grain*0.055
            if style=="rock":
                var strata: float = _hash(floori(sx/7.0),floori(sy/3.0),salt+19)
                level = 0.83+strata*0.12+grain*0.04
            elif style=="sand":
                var ripple: float = 0.5+0.5*sin(sx*TAU/16.0+sin(sy*TAU/64.0)*1.3)
                level = 0.82+0.11*ripple+grain*0.055
            elif style=="pavement":
                var seam: bool = floori(sx)%16==0 or floori(sy)%16==0
                level = 0.76 if seam else 0.90+grain*0.055
            elif style=="asphalt":
                level = 0.90+grain*0.10
            elif style=="water":
                level = _waves(TAU*sx/TILE_SIZE,TAU*sy/TILE_SIZE)+grain*0.02
            img.set_pixel(x,y,Color(level,level,level,1.0))
    img.generate_mipmaps()
    return img

# Wavelets that the wind pushes, with calmer patches. Whole numbers of waves
# each way: the sea repeats this drawing every seven tiles, and a straight
# line crossed it wherever the old one did not meet itself.
static func _waves(u: float, v: float) -> float:
    var bend: float = 1.4*sin(2.0*u-v+0.5)+0.9*sin(3.0*v-u+1.0)
    var swell: float = pow(0.5+0.5*sin(3.0*u+9.0*v+bend*1.6),2.0)
    var ripple: float = pow(0.5+0.5*sin(8.0*u+13.0*v-bend*2.0+sin(5.0*u)),3.0)
    var calm: float = 0.5+0.5*sin(2.0*u-3.0*v+sin(u+v))
    return 0.90+0.05*swell*(0.45+0.55*calm)+0.045*ripple*(1.0-0.6*calm)+0.012*calm

# V44–V52: nine low-contrast, periodic terrain microtextures. All are
# grayscale, so tactical terrain colors and faction livery remain intact.
# One texture per biome/style, shared across all chunks.
static func biome_texture(biome: String, high_quality: bool = false) -> Texture2D:
    var key: String = "biome_v44_"+biome+("/high" if high_quality else "")
    if not _cached.has(key):
        var pixels: int = HIGH_TILE_SIZE if high_quality else TILE_SIZE
        var made: Texture2D = ready_made("biome_%s_%d" % [biome,pixels])
        _cached[key] = made if made != null else ImageTexture.create_from_image(biome_picture(biome,pixels))
    return _cached[key]

static func biome_picture(biome: String, pixels: int) -> Image:
    var img: Image = Image.create(pixels,pixels,false,Image.FORMAT_RGBA8)
    for y in range(pixels):
        for x in range(pixels):
            var u: float = TAU*float(x)/float(pixels)
            var v: float = TAU*float(y)/float(pixels)
            var grain: float = _hash(x,y,73)
            var broad: float = 0.5+0.5*sin(3.0*u+sin(2.0*v))
            var detail: float = broad
            match biome:
                "temperate":
                    detail = 0.5+0.5*sin(15.0*u+4.0*sin(3.0*v))*sin(9.0*v)
                "winter":
                    detail = 0.5+0.5*cos(4.0*u+2.0*v+sin(3.0*v))
                "canyon":
                    detail = 0.5+0.5*sin(12.0*v+2.0*sin(3.0*u))
                "coastal":
                    detail = 0.5+0.5*sin(5.0*u+7.0*v+sin(3.0*u))
                "desert":
                    detail = 0.5+0.5*sin(13.0*v+2.4*sin(2.0*u))
                "tropical":
                    detail = 0.5+0.5*sin(11.0*u)*cos(7.0*v+sin(4.0*u))
                "wetland":
                    detail = pow(0.5+0.5*sin(4.0*u+sin(3.0*v))*cos(3.0*v),2.0)
                "urban":
                    detail = 0.5+0.5*cos(16.0*u)*cos(16.0*v)
                "archipelago":
                    detail = 0.5+0.5*sin(18.0*v+0.8*sin(4.0*u))
            var level: float = 0.84+0.065*broad+0.065*detail+0.03*grain
            img.set_pixel(x,y,Color(level,level,level,1.0))
    img.generate_mipmaps()
    return img

static func apply(material: StandardMaterial3D,
        style: String, high_quality: bool = false) -> void:
    material.vertex_color_use_as_albedo = true
    material.albedo_color = Color.WHITE
    material.albedo_texture = texture(style,high_quality)
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if high_quality else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    material.roughness = 0.94 if style in ["soil","sand"] else 0.88 if style=="rock" else 0.80 if style=="pavement" else 0.31
