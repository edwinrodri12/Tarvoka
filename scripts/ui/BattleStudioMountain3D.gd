extends RefCounted

# Actual Studio V18b (5d6ea35b): V10 continuous uplift, V9 rock strata and
# V11 foothills. V19 (05be1b6e) pigments the same mesh in winter. Only
# public visible tiles are supplied; no simulation heights or saves change.
const Sampler = preload("res://scripts/ui/TerrainSurfaceSampler3D.gd")
const Directions := [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]
const MAX_BATTLE_MESHES := 2
static var _mesh_cache: Dictionary = {}
const SNOW := Color("#dce5e7")
const HARDPACK := Color("#b9c9d3")
const ICE := Color("#91b7c4")
const SLATE := Color("#71818a")
const FROSTED_STONE := Color("#a9b9bd")

const CELL := 2.4
static var _weather_noise: FastNoiseLite

static func _hash(seed: int) -> float:
    return float(posmod(seed*3571+9301,65521))/65521.0

static func _noise(at: Vector2, scene: int) -> float:
    if _weather_noise == null:
        _weather_noise = FastNoiseLite.new()
        _weather_noise.seed = 7193
        _weather_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
        _weather_noise.frequency = 0.18
        _weather_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
        _weather_noise.fractal_octaves = 4
    return _weather_noise.get_noise_2d(
        at.x+float(scene)*43.0,at.y-float(scene)*19.0)

static func _spine_axis(source: Vector2i, mountains: Dictionary,
        seed: int) -> Vector2:
    var x_count: int = int(mountains.has(source+Vector2i(1,0))) + int(
        mountains.has(source+Vector2i(-1,0)))
    var z_count: int = int(mountains.has(source+Vector2i(0,1))) + int(
        mountains.has(source+Vector2i(0,-1)))
    var along: Vector2 = Vector2.RIGHT if x_count >= z_count else Vector2.DOWN
    var irregular_angle: float = (_hash(seed+31)-0.5)*0.44
    return along.rotated(irregular_angle).normalized()

static func _fade_to_open_ground(cell: Dictionary,offset: Vector2,
        mountains: Dictionary) -> float:
    # World-grid distance to the nearest non-mountain cell is identical
    # when calculated from both sides of a shared mountain edge.
    var gx: float = float(cell["x"])+offset.x/CELL
    var gz: float = float(cell["z"])+offset.y/CELL
    var nearest: float = 5.0
    for z in range(int(floor(gz))-1,int(ceil(gz))+2):
        for x in range(int(floor(gx))-1,int(ceil(gx))+2):
            if mountains.has(Vector2i(x,z)):
                continue
            var distance: float = Vector2(gx-float(x),gz-float(z)).length()
            nearest = minf(nearest,distance)
    # Softer foothills create a taper, not a near-vertical wall around
    # a solid mesa-shaped mountain block.
    return smoothstep(0.32,1.18,nearest)

static func _source_shape(site: Vector2i, mountains: Dictionary, scene: int) -> Dictionary:
    var seed: int = site.x*283+site.y*593+scene*151
    var axis: Vector2 = _spine_axis(site,mountains,seed)
    return {"axis":axis,"lateral":Vector2(-axis.y,axis.x),
        "length":0.90+_hash(seed+19)*0.34,"sharp":2.30+_hash(seed+73)*1.35,
        "amount":1.18+_hash(seed+41)*0.82}

static func uplift(cell: Dictionary, offset: Vector2, mountains: Dictionary,
        scene: int, fade: float = -1.0) -> float:
    var c: Vector3 = cell["center"]
    var world := Vector2(c.x+offset.x,c.z+offset.y)
    var field: float = 0.0
    var strongest: float = 0.0
    # Each SOURCE mountain contributes to one coherent world-space field,
    # so the peak geometry has no dependence on which receiving tile
    # is rendering this position. A long narrow ridge replaces round humps.
    # Those beyond 3.5 cells cannot contribute. Keep a fixed local lookup
    # budget even on a 1,200-tile Android map.
    var grid: Vector2 = world/CELL
    for sy in range(ceili(grid.y-3.5),floori(grid.y+3.5)+1):
        for sx in range(ceili(grid.x-3.5),floori(grid.x+3.5)+1):
            var site := Vector2i(sx,sy)
            var displacement: Vector2 = grid-Vector2(site)
            if displacement.length_squared() > 12.25:
                continue
            var source: Variant = mountains.get(site)
            if source==null:
                continue
            var shape: Dictionary = source["ridge_shape"]
            var parallel: float = displacement.dot(shape["axis"])
            var perpendicular: float = displacement.dot(shape["lateral"])
            var length_width: float = shape["length"]
            var sharp_width: float = shape["sharp"]
            var amount: float = shape["amount"]
            var contribution: float = amount*exp(
                -(parallel*parallel*length_width
                +perpendicular*perpendicular*sharp_width))
            field += contribution
            strongest = maxf(strongest,contribution)
    # IMPORTANT: the sum of many closely packed peaks saturated into an
    # almost constant mesa. The dominant spine now controls height,
    # while the neighboring ridges softly join it instead of flattening it.
    var broad: float = strongest*1.08 + (field-strongest)*0.19
    # The same world-space fracture crosses tile boundaries. Subtractive
    # clefts expose saddles and clear variations between mountain summits.
    var fracture: float = _noise(world*2.4,scene)
    var fold: float = _noise(world*0.83+Vector2(71.0,17.0),scene)
    var cleavage: float = absf(sin(
        world.x*2.27+world.y*1.53+fold*2.1))
    var crest: float = broad*(
        0.88+0.27*fracture+0.13*fold-0.19*pow(cleavage,5.0))
    return maxf(0.0,crest)*(fade if fade>=0.0 else _fade_to_open_ground(cell,offset,mountains))

static var _fracture_noise: FastNoiseLite

static func _geology(at: Vector2, scene: int) -> float:
    if _fracture_noise == null:
        _fracture_noise = FastNoiseLite.new()
        _fracture_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
        _fracture_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
        _fracture_noise.fractal_octaves = 4
        _fracture_noise.frequency = 0.28
        _fracture_noise.seed = 24701
    return _fracture_noise.get_noise_2d(
        at.x*4.3+float(scene)*67.0,at.y*4.3)

static func _point(cell: Dictionary, dx: float, dz: float) -> Vector3:
    var p: Vector3 = cell["center"]
    return p+Vector3(dx,Sampler.height(float(cell["top"]),
        cell["corners"],dx,dz,float(cell["half"])),dz)

static func _tri(tool: SurfaceTool, a: Vector3, b: Vector3,
        c: Vector3, col_a: Color, col_b: Color, col_c: Color) -> void:
    for pair in [[a,col_a],[b,col_b],[c,col_c]]:
        tool.set_color(pair[1])
        tool.set_uv(Vector2(pair[0].x, pair[0].z)*0.13)
        tool.add_vertex(pair[0])

static func lithology_color(pos: Vector3, elevation: float,
        scene: int, layered: bool = true) -> Color:
    # World-space strata are vertex colors, no heavy textures/shaders.
    var rock: Color = Color("#53666b") if scene != 1 else Color("#776861")
    var top: float = clampf(elevation/2.0,0.0,1.0)
    if not layered:
        rock = rock.lerp(Color("#829193") if scene != 1
            else Color("#9f8b7b"),pow(top,1.34)*0.28)
        var legacy: float = 0.064*_geology(
            Vector2(pos.x,pos.z)*1.9,scene)
        return rock.lightened(legacy) if legacy >= 0.0 else rock.darkened(-legacy)
    # Bent sedimentary layers, deterministically anchored to the world.
    var fold: float = _geology(Vector2(pos.x,pos.z)*0.85,scene)
    var phase: float = pos.y*3.8+pos.x*0.19+pos.z*0.12+fold*0.82
    var band: float = fposmod(phase,1.0)
    var mineral: Color = (
        Color("#526269") if scene == 0 else
        Color("#847266") if scene == 1 else Color("#677a76"))
    var palette: Color = (
        Color("#8b9590") if scene == 0 else
        Color("#ad967f") if scene == 1 else Color("#8a9689"))
    if band < 0.14:
        rock = mineral.darkened(0.16)
    elif band < 0.42:
        rock = mineral
    elif band < 0.70:
        rock = mineral.lerp(palette,0.39)
    else:
        rock = mineral.darkened(0.075)
    var fractures: float = _geology(Vector2(pos.x,pos.z)*3.0,scene)*0.11
    rock = rock.lightened(fractures) if fractures > 0.0 else rock.darkened(-fractures)
    if top < 0.38 and scene != 1:
        var lichen: Color = Color("#647865") if scene == 0 else Color("#687f70")
        var cover: float = (0.38-top)*0.47*clampf(
            _geology(Vector2(pos.x,pos.z)*1.25,scene)+0.65,0.0,1.0)
        rock = rock.lerp(lichen,cover)
    return rock

static func _facet_grain(position: Vector3) -> float:
    var outer := sin(position.x*3.29+position.z*2.13+position.y*4.09)
    var inner := cos(position.z*7.31-position.x*5.83+position.y*1.93)
    return outer*inner

static func rock_color(base: Color, pos: Vector3, slope: Vector2,
        scene: int) -> Color:
    # Prefer dark exposed faces and sun-facing chamfers to uniformly
    # bright mineral bands. Facet orientation comes from REAL mesh heights.
    var normal := Vector3(-slope.x,1.0,-slope.y).normalized()
    var light := Vector3(-0.68,0.72,0.28).normalized()
    var sun: float = clampf(normal.dot(light),0.0,1.0)
    var steep: float = clampf(slope.length()/1.55,0.0,1.0)
    var shade: float = clampf(0.83+sun*0.18-steep*0.10,0.69,1.02)
    var mineral: Color = (
        Color("#51676a") if scene == 0 else
        Color("#867368") if scene == 1 else
        Color("#647876"))
    var result: Color = base.lerp(mineral,steep*0.16)
    # Fine-scale cross-bedding and fissures are visible at gameplay
    # distance; the break pattern doesn't restart at each cell boundary.
    var grain: float = _facet_grain(pos)
    var crease: float = pow(absf(sin(pos.x*6.1+pos.z*7.0-pos.y*4.3)),11.0)
    var grain_factor: float = 1.0+grain*0.075-crease*0.065
    result = result*clampf(shade*grain_factor,0.68,1.07)
    # Weathered foothills become slightly warmer and less bright.
    if pos.y < 0.80:
        var weather: float = (0.80-pos.y)*0.025
        result = result.lerp(Color("#6c7163"),clampf(weather,0.0,0.09))
    result.a = 1.0
    return result

static func _biome_grain(p: Vector3) -> float:
    return 0.5+0.5*sin(p.x*1.91+p.z*2.33+p.y*2.17)*cos(
        p.x*3.49-p.z*1.27+p.y*1.53)

static func mountain_color(base: Color, p: Vector3, rise: float,
        scene: int, open_contact: float) -> Color:
    # Higher rock stays mineral. Low/medium slopes inherit surrounding
    # forest moss, arid sandstone or tidal rock, continuously across tiles.
    var altitude: float = clampf(rise/2.2,0.0,1.0)
    var contact: float = clampf(open_contact,0.0,1.0)
    var grain: float = _biome_grain(p)
    var coverage: float = clampf(
        0.26+(1.0-altitude)*0.31+contact*0.21+
        (grain-0.5)*0.09,0.20,0.79)
    var pigment: Color
    if scene == 1:
        # Warm dry canyon walls, dusty foothills, pale strata.
        pigment = Color("#c0a07b").lerp(Color("#8d735e"),altitude*0.53)
    elif scene == 2:
        # Humid coastal green-gray stone with darker tidal base.
        pigment = Color("#4b766e").lerp(Color("#83928a"),altitude*0.63)
    else:
        # Green valley: mossed lower cliffs, neutral upper stone.
        pigment = Color("#557e5c").lerp(Color("#879186"),altitude*0.57)
    var result: Color = base.lerp(pigment,coverage)
    var mineral_bands: float = sin(p.y*4.25+p.x*0.57+p.z*0.38)
    if scene == 1:
        result = result.lerp(Color("#ddbb91"),
            (0.035+0.065*maxf(0.0,mineral_bands))*(1.0-altitude*0.55))
    elif scene == 2 and p.y < 1.15:
        result = result.lerp(Color("#426d6a"),0.06)
    result.a = 1.0
    return result

static func foothill_color(base: Color,p: Vector3,scene: int,
        forest: bool,inward: float) -> Color:
    # The real V11 footslope surface has four inward contours. Colour
    # them in place instead of placing a near-coplanar triangle layer
    # that could be hidden by the true mountain or z-fight with it.
    var t: float = clampf(inward,0.0,1.0)
    var grain: float = _biome_grain(p)
    var ground: Color
    var mineral: Color
    if scene == 1:
        ground = Color("#bea17b")
        mineral = Color("#a48972")
    elif scene == 2:
        ground = Color("#658e78") if forest else Color("#84a08b")
        mineral = Color("#597f7c")
    else:
        ground = Color("#597d5b") if forest else Color("#8a9c76")
        mineral = Color("#697f74")
    var pigment: Color = mineral.lerp(ground,smoothstep(0.10,0.95,t))
    var strength: float = clampf(
        0.31+0.24*t+0.11*grain,0.30,0.69)
    var result: Color = base.lerp(pigment,strength)
    result.a = 1.0
    return result

static func _snow_grain(x: float,z: float,seed: int = 0) -> float:
    return 0.5+0.5*sin(x*2.11+z*1.72+float(seed%17)*0.37)*cos(
        z*3.91-x*1.13+float(seed%13)*0.29)

static func _winter_mountain(base: Color,at: Vector3,rise: float,
        open_contact: float) -> Color:
    # Colours sit ON the actual sculpted ridgeline vertices (V18b).
    # Retain exposed slate on steep facets; brighten ridgelines and
    # sheltered low slopes with irregular compacted snow.
    var high: float = smoothstep(0.27,1.72,rise)
    var grain: float = _snow_grain(at.x,at.z,roundi(at.y*19.0))
    var snow_cover: float = clampf(
        0.30+0.37*high+0.20*clampf(open_contact,0.0,1.0)+
        (grain-0.5)*0.18,0.25,0.89)
    var rock: Color = SLATE.lerp(FROSTED_STONE,0.20+0.26*grain)
    var ice_cap: Color = HARDPACK.lerp(SNOW,0.55+0.24*high)
    return base.lerp(rock,0.56).lerp(ice_cap,snow_cover)

static func _winter_foothill(base: Color,at: Vector3,inward: float) -> Color:
    # Inward=0 contacts rock, inward=1 reaches the open snowfield.
    var cover: float = smoothstep(0.06,0.92,inward)
    var g: float = _snow_grain(at.x,at.z,roundi(at.y*13.0))
    var tone: Color = FROSTED_STONE.lerp(SNOW,cover*0.77+0.08*g)
    return base.lerp(tone,0.67+0.24*cover)


static func _ground_color(cell: Dictionary, scene: int) -> Color:
    if scene == 1:
        return Color("#a79479")
    return Color("#6d9076") if str(cell["kind"])=="forest" else Color("#7b967e")

static func _stone_color(scene: int) -> Color:
    return (
        Color("#768581") if scene == 0 else
        Color("#938273") if scene == 1 else
        Color("#7c8984"))

static func _apron_vertex(cell: Dictionary, mountain: Dictionary,
        facing: Vector2, tangent: Vector2, along: float, inward: float,
        scene: int, mountains: Dictionary, seed: int) -> Vector3:
    var half: float = float(cell["half"])
    # The inner contour undulates; the outer contour follows the same
    # mountain border as the V14 ridge, avoiding a straight tile outline.
    var wobble: float = (
        sin(along*2.6+float(seed%13))*0.067+
        sin(along*5.1+float(seed%17))*0.027)*sin(PI*inward)
    var reach: float = 0.84+0.21*_apron_hash(seed+19)
    var span: float = 0.070+inward*reach+wobble
    var offset: Vector2 = facing*(half-span)+tangent*along
    # Use the neighboring mountain's real continuous uplift at the
    # shared world border; this is a visible material transition only.
    var source_offset: Vector2 = -facing*half+tangent*along
    var mountain_rise: float = uplift(
        mountain,source_offset,mountains,scene)
    var height: float = (
        clampf(mountain_rise*0.64+0.05,0.045,0.34)*
        pow(1.0-inward,2.2)+0.009)
    return _point(cell,offset.x,offset.y)+Vector3.UP*height

static func _apron(mesh: SurfaceTool, cell: Dictionary,
        mountain: Dictionary, direction: Vector2i, scene: int,
        mountains: Dictionary, seed: int,
        winter: bool) -> int:
    var facing := Vector2(float(direction.x),float(direction.y))
    var tangent := Vector2(-facing.y,facing.x)
    var half: float = float(cell["half"])
    var rock: Color = _stone_color(scene)
    var ground: Color = _ground_color(cell,scene)
    var rows: Array = []
    var cross_sections := 8
    for j in range(4):
        var inward: float = float(j)/3.0
        var contour: Array = []
        for i in range(cross_sections+1):
            var fraction: float = float(i)/float(cross_sections)
            var along: float = lerpf(-half+0.13,half-0.13,fraction)
            var at: Vector3 = _apron_vertex(cell,mountain,
                facing,tangent,along,inward,scene,mountains,seed)
            var mineral: float = 0.10*_noise(
                Vector2(at.x,at.z)*1.5,scene)
            var tint: Color = rock.lerp(ground,
                smoothstep(0.03,0.98,inward))
            # Subtle mineral banding follows the slope, not a tile grid.
            var strata: float = sin(along*12.0+float(seed%19)*0.7)*0.027
            tint = tint.darkened(maxf(0.0,strata))
            if mineral>0.0:
                tint = tint.lightened(mineral)
            else:
                tint = tint.darkened(-mineral)
            tint = _winter_foothill(tint,at,inward) if winter else foothill_color(
                tint,at,scene,str(cell["kind"])=="forest",inward)
            contour.append({"at":at,"color":tint})
        rows.append(contour)
    for j in range(3):
        for i in range(cross_sections):
            var a: Dictionary = rows[j][i]
            var b: Dictionary = rows[j][i+1]
            var c: Dictionary = rows[j+1][i]
            var d: Dictionary = rows[j+1][i+1]
            _tri(mesh,a["at"],c["at"],b["at"],
                a["color"],c["color"],b["color"])
            _tri(mesh,b["at"],c["at"],d["at"],
                b["color"],c["color"],d["color"])
    return 3*cross_sections*2


static func _apron_hash(seed: int) -> float:
    return float(posmod(seed*2333+19661,65521))/65521.0

static func profile(biome: String) -> int:
    if biome in ["canyon","desert"]:
        return 1
    if biome in ["coastal","tropical","wetland","archipelago"]:
        return 2
    return 3 if biome == "winter" else 0

static func _make_mesh(tool: SurfaceTool) -> ArrayMesh:
    tool.generate_normals()
    tool.index()
    return tool.commit()

static func _place(parent: Node3D, label: String, shape: ArrayMesh) -> void:
    var surface := MeshInstance3D.new()
    surface.name = label
    surface.mesh = shape
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.roughness = 0.98
    material.metallic_specular = 0.11
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    surface.material_override = material
    surface.set_meta("visual_only",true)
    parent.add_child(surface)

static func _ridge_tile(tool: SurfaceTool, cell: Dictionary,
        mountains: Dictionary, scene: int, divisions: int) -> void:
    var half: float = float(cell["half"])
    var stride: int = divisions+1
    var points := PackedVector3Array()
    var tones := PackedColorArray()
    var rises := PackedFloat32Array()
    var contacts := PackedFloat32Array()
    for row in range(stride):
        for col in range(stride):
            var dx: float = lerpf(-half,half,float(col)/divisions)
            var dz: float = lerpf(-half,half,float(row)/divisions)
            var offset := Vector2(dx,dz)
            var fade: float = _fade_to_open_ground(cell,offset,mountains)
            var rise: float = uplift(cell,offset,mountains,scene,fade)
            var pos: Vector3 = _point(cell,dx,dz)+Vector3.UP*(rise+0.016)
            points.append(pos)
            tones.append(lithology_color(pos,rise,scene,true))
            rises.append(rise)
            contacts.append(1.0-fade)
    for row in range(stride):
        for col in range(stride):
            var i: int = row*stride+col
            var left: Vector3 = points[row*stride+maxi(0,col-1)]
            var right: Vector3 = points[row*stride+mini(divisions,col+1)]
            var up: Vector3 = points[maxi(0,row-1)*stride+col]
            var down: Vector3 = points[mini(divisions,row+1)*stride+col]
            var gradient := Vector2((right.y-left.y)/maxf(0.01,right.x-left.x),
                (down.y-up.y)/maxf(0.01,down.z-up.z))
            var mineral: Color = rock_color(tones[i],points[i],gradient,scene)
            tones[i] = _winter_mountain(mineral,points[i],rises[i],contacts[i]) if scene==3 else (
                mountain_color(mineral,points[i],rises[i],scene,contacts[i]))
    for row in range(divisions):
        for col in range(divisions):
            var a: int = row*stride+col
            var b: int = a+1
            var c: int = a+stride
            var d: int = c+1
            _tri(tool,points[a],points[c],points[b],tones[a],tones[c],tones[b])
            _tri(tool,points[b],points[c],points[d],tones[b],tones[c],tones[d])

# Same public terrain -> reuse immutable vertex/index buffers on turn
# refresh. The key includes visible ridge cells, public neighbour profiles,
# surface corner heights and the exact biome/quality; it contains no units
# or undiscovered map data. At most two pairs of meshes stay cached.
static func _mesh_key(tiles: Dictionary, mountains: Dictionary,
        biome: String, divisions: int) -> String:
    var coords: Array[Vector2i] = []
    for key: Vector2i in mountains:
        coords.append(key)
    coords.sort()
    var entries: Array = [biome,divisions]
    var included: Dictionary = {}
    for key in coords:
        included[key]=true
        for direction: Vector2i in Directions:
            if tiles.has(key+direction):
                included[key+direction]=true
    var nearby: Array = included.keys()
    nearby.sort()
    for key: Vector2i in nearby:
        var tile: Dictionary = tiles[key]
        entries.append([key,tile["kind"],tile["top"],tile["corners"]])
    var hash:=HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(var_to_bytes(entries))
    return hash.finish().hex_encode()

static func build(parent: Node3D, visual_tiles: Dictionary,
        biome: String, high_quality: bool) -> int:
    var mountains: Dictionary = {}
    for key in visual_tiles:
        var tile: Dictionary = visual_tiles[key]
        if tile["kind"]=="mountain":
            mountains[key] = tile
    if mountains.is_empty():
        return 0
    var scene: int = profile(biome)
    var divisions: int = 12 if high_quality else 6
    var sig: String = _mesh_key(visual_tiles,mountains,biome,divisions)
    if _mesh_cache.has(sig):
        var cached: Dictionary = _mesh_cache[sig]
        # Refresh insertion order for a small LRU window.
        _mesh_cache.erase(sig)
        _mesh_cache[sig] = cached
        _place(parent,"MacizosErosionadosContinuosV7",cached["ridge"])
        if cached["slopes"]!=null:
            _place(parent,"TaludesTransicionV11",cached["slopes"])
        for cell: Vector2i in cached["anchors"]:
            visual_tiles[cell]["ridge_center"]=cached["anchors"][cell]
        parent.set_meta("studio_mountains_v18b",cached["stats"].duplicate())
        parent.set_meta("studio_ridge_cache_hit",true)
        return mountains.size()
    for key: Vector2i in mountains:
        mountains[key]["ridge_shape"] = _source_shape(key,mountains,scene)
    var ridge := SurfaceTool.new()
    ridge.begin(Mesh.PRIMITIVE_TRIANGLES)
    var anchors: Dictionary = {}
    for key: Vector2i in mountains:
        _ridge_tile(ridge,mountains[key],mountains,scene,divisions)
        # Presentation-only anchor; same center as the mesh. Neither the
        # hit-test reference plane nor the underlying battle state changes.
        var center: float = uplift(mountains[key],Vector2.ZERO,mountains,scene)+0.016
        visual_tiles[key]["ridge_center"] = center
        anchors[key] = center
    var ridge_mesh: ArrayMesh = _make_mesh(ridge)
    _place(parent,"MacizosErosionadosContinuosV7",ridge_mesh)
    var slopes := SurfaceTool.new()
    slopes.begin(Mesh.PRIMITIVE_TRIANGLES)
    var count := 0
    for key: Vector2i in visual_tiles:
        var tile: Dictionary = visual_tiles[key]
        if tile["kind"] not in ["plain","forest"]:
            continue
        for direction: Vector2i in Directions:
            var near: Vector2i = key+direction
            if not mountains.has(near):
                continue
            var seed: int = key.x*227+key.y*619+direction.x*109+direction.y*61+scene*179
            count += _apron(slopes,tile,mountains[near],direction,scene,mountains,seed,scene==3)
    var slope_mesh: ArrayMesh
    if count>0:
        slope_mesh = _make_mesh(slopes)
        _place(parent,"TaludesTransicionV11",slope_mesh)
    var stats: Dictionary = {"tiles":mountains.size(),
        "triangles":mountains.size()*divisions*divisions*2,"foothill_triangles":count,
        "draw_batches":1+int(count>0),"profile":scene,"divisions":divisions}
    parent.set_meta("studio_mountains_v18b",stats.duplicate())
    if _mesh_cache.size()>=MAX_BATTLE_MESHES:
        _mesh_cache.erase(_mesh_cache.keys()[0])
    _mesh_cache[sig] = {"ridge":ridge_mesh,"slopes":slope_mesh,"anchors":anchors,"stats":stats}
    return mountains.size()
