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

static func texture(style: String, high_quality: bool = false) -> Texture2D:
    var key: String = style+("/high" if high_quality else "")
    if _cached.has(key):
        return _cached[key]
    var pixels: int = HIGH_TILE_SIZE if high_quality else TILE_SIZE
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
            elif style=="water":
                var wave: float = 0.5+0.5*sin((sx+sy*2.0)*0.38)
                level = 0.90+wave*0.055+grain*0.035
            img.set_pixel(x,y,Color(level,level,level,1.0))
    img.generate_mipmaps()
    var result: ImageTexture = ImageTexture.create_from_image(img)
    _cached[key] = result
    return result

static func apply(material: StandardMaterial3D,
        style: String, high_quality: bool = false) -> void:
    material.vertex_color_use_as_albedo = true
    material.albedo_color = Color.WHITE
    material.albedo_texture = texture(style,high_quality)
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if high_quality else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    material.roughness = 0.94 if style in ["soil","sand"] else 0.88 if style=="rock" else 0.80 if style=="pavement" else 0.31
