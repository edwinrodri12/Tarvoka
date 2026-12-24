extends RefCounted

# Actual Studio V18b (5d6ea35b): V10 continuous uplift, V9 rock strata and
# V11 foothills. V19 (05be1b6e) pigments the same mesh in winter. Only
# public visible tiles are supplied; no simulation heights or saves change.
const Sampler = preload("res://scripts/ui/TerrainSurfaceSampler3D.gd")
const Directions := [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]
const MAX_BATTLE_MESHES := 2
# Scene metadata: the points of the rock over each tile, for whoever has to
# paint on it. Kept apart from the public cells, the same in every quality.
const RELIEF := "mountain_relief"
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

static func _fade_to_open_ground(cell: Dictionary,offset: Vector2) -> float:
    # World-grid distances are identical when calculated from both sides of a
    # shared edge. The height follows the spine of the massif, not its tiles:
    # a lone mountain is round and a range is a ridge with rounded ends.
    var at: Vector2 = offset/CELL
    var world: Vector2 = (at+Vector2(cell["x"],cell["z"]))*CELL
    # Spurs and bays: the range gets wider and narrower along its way.
    var ragged: float = 0.09*_noise(world*2.7,0)+0.26*_noise(world*1.15,5)
    var fade: float = 1.0-smoothstep(0.06,0.66,_to_spine(cell,offset)+ragged)
    if fade <= 0.0:
        return 0.0
    # Roads, water, map edges and unseen tiles keep their own flat surface:
    # the slope comes down to nothing before reaching them.
    return fade*_clearance(cell,offset)

# Distance, in tiles, to the lines and blocks joining the centres of the
# mountains around.
static func _to_spine(cell: Dictionary, offset: Vector2) -> float:
    var at: Vector2 = offset/CELL
    var best := 4.0
    for part: Rect2 in cell["spine"]:
        best = minf(best,at.distance_squared_to(at.clamp(part.position,part.end)))
    return sqrt(best)

static func _spine(site: Vector2i, mountains: Dictionary) -> Array[Rect2]:
    var parts: Array[Rect2] = []
    for z in range(-1,2):
        for x in range(-1,2):
            var from := Vector2i(x,z)
            if not mountains.has(site+from):
                continue
            var right: bool = mountains.has(site+from+Vector2i.RIGHT)
            var down: bool = mountains.has(site+from+Vector2i.DOWN)
            var here := Vector2(from)
            if right and down and mountains.has(site+from+Vector2i.ONE):
                parts.append(Rect2(here,Vector2.ONE))
                continue
            parts.append(Rect2(here,Vector2.RIGHT if right else Vector2.ZERO))
            if down:
                parts.append(Rect2(here,Vector2.DOWN))
    # Blocks that start one tile before still reach this one.
    for z in range(-2,2):
        for x in range(-2,2):
            if x > -2 and z > -2:
                continue
            var corner := Vector2i(x,z)
            if mountains.has(site+corner) and mountains.has(site+corner+Vector2i.RIGHT) and mountains.has(site+corner+Vector2i.DOWN) and mountains.has(site+corner+Vector2i.ONE):
                parts.append(Rect2(Vector2(corner),Vector2.ONE))
    return parts

# 0 on the edge of a tile that takes no slope, 1 a third of a tile away.
static func _clearance(cell: Dictionary, offset: Vector2) -> float:
    var clear := 1.0
    for side: Vector2i in cell.get("blocked",[]):
        clear = minf(clear,_box_distance(offset/CELL-Vector2(side))/0.34)
    return smoothstep(0.0,1.0,clear)

# Distance, in tiles, from a point to a tile centred on the origin.
static func _box_distance(at: Vector2) -> float:
    return Vector2(maxf(0.0,absf(at.x)-0.5),maxf(0.0,absf(at.y)-0.5)).length()

static func _source_shape(site: Vector2i, mountains: Dictionary, scene: int) -> Dictionary:
    var seed: int = site.x*283+site.y*593+scene*151
    var axis: Vector2 = _spine_axis(site,mountains,seed)
    return {"axis":axis,"lateral":Vector2(-axis.y,axis.x),
        "length":0.90+_hash(seed+19)*0.34,"sharp":2.30+_hash(seed+73)*1.35,
        "amount":1.18+_hash(seed+41)*0.82}

# What a tile needs to know about its surroundings, looked up once for all of
# its points. A ridge no longer contributes 2.6 tiles away.
static func _survey(cell: Dictionary, mountains: Dictionary) -> void:
    var site := Vector2i(int(cell["x"]),int(cell["z"]))
    var massifs: Array[Vector2] = []
    var sources: Array = []
    for z in range(-3,4):
        for x in range(-3,4):
            var side := Vector2(x,z)
            var source: Variant = mountains.get(site+Vector2i(x,z))
            var ring := maxi(absi(x),absi(z))
            if source==null:
                continue
            if ring<2:
                massifs.append(side)
            if _box_distance(side)<2.6:
                sources.append([side,source["ridge_shape"]])
    cell["spine"] = _spine(site,mountains)
    cell["massifs"] = massifs
    cell["sources"] = sources

static func uplift(cell: Dictionary, offset: Vector2, scene: int, fade: float = -1.0) -> float:
    var c: Vector3 = cell["center"]
    var world := Vector2(c.x+offset.x,c.z+offset.y)
    var field: float = 0.0
    var strongest: float = 0.0
    # Each SOURCE mountain contributes to one coherent world-space field,
    # so the peak geometry has no dependence on which receiving tile
    # is rendering this position. A long narrow ridge replaces round humps.
    var at: Vector2 = offset/CELL
    for source: Array in cell["sources"]:
        var displacement: Vector2 = at-(source[0] as Vector2)
        if displacement.length_squared() > 6.76:
            continue
        var shape: Dictionary = source[1]
        var parallel: float = displacement.dot(shape["axis"])
        var perpendicular: float = displacement.dot(shape["lateral"])
        var contribution: float = shape["amount"]*exp(
            -(parallel*parallel*float(shape["length"])
            +perpendicular*perpendicular*float(shape["sharp"])))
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
    return maxf(0.0,crest)*(fade if fade>=0.0 else _fade_to_open_ground(cell,offset))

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

static func profile(biome: String) -> int:
    if biome in ["canyon","desert"]:
        return 1
    if biome in ["coastal","tropical","wetland","archipelago"]:
        return 2
    return 3 if biome == "winter" else 0

static func _place(parent: Node3D, label: String, shape: ArrayMesh, dissolving: bool = false) -> void:
    var surface := MeshInstance3D.new()
    surface.name = label
    surface.mesh = shape
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    # Same response to light as the ground, so the grass at its foot matches.
    material.roughness = 0.94
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    if dissolving:
        # Under every other see-through layer (move and range tiles, water).
        material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        material.render_priority = -8
        surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    surface.material_override = material
    surface.set_meta("visual_only",true)
    parent.add_child(surface)

# Edwin (S23 Ultra, 23-dic): mountains showed a pale square frame. Their height
# stopped at the tile border and flat strips of one fixed colour hid the cut.
# Now one continuous surface runs past the border: the same height field, the
# colour of the real ground at its foot, and a rim that dissolves unevenly.
# Every lattice point is computed once and shared by all the tiles it touches,
# normals included, so no tile outline can appear.
const REACH := 0.24
# Farthest the rim can get, in tiles: REACH with its noise at the maximum.
const REACH_MAX := 0.36
const LIFT := 0.016
const SOLID := 0.999

static func _to_massif(cell: Dictionary, offset: Vector2) -> float:
    var away := 2.0
    for side: Vector2 in cell["massifs"]:
        away = minf(away,_box_distance(offset/CELL-side))
    return away

static func _lattice_point(cell: Dictionary, col: int, row: int, mountains: Dictionary,
        scene: int, divisions: int, points: Dictionary) -> Dictionary:
    var key := Vector2i(int(cell["x"])*divisions+col,int(cell["z"])*divisions+row)
    if points.has(key):
        return points[key]
    var half: float = float(cell["half"])
    var offset := Vector2(lerpf(-half,half,float(col)/divisions),lerpf(-half,half,float(row)/divisions))
    if not cell.has("sources"):
        _survey(cell,mountains)
    # The rim follows the spine as well, inside the mountain tiles too: a flat
    # corner or a side along a road shows the real ground, never a patch.
    var away: float = _to_spine(cell,offset)-0.5
    var cover := _clearance(cell,offset)
    if away > -0.08:
        var center: Vector3 = cell["center"]
        var world := Vector2(center.x+offset.x,center.z+offset.y)
        var reach: float = REACH*(0.62+0.55*_noise(world*3.1,scene)+0.25*_noise(world*8.7,scene))
        cover *= 1.0-smoothstep(-0.08,maxf(0.12,reach),away)
    var fade: float = _fade_to_open_ground(cell,offset)
    var rise: float = uplift(cell,offset,scene,fade) if fade > 0.0 else 0.0
    var row_data := {"at":_point(cell,offset.x,offset.y)+Vector3.UP*(rise+LIFT),
        "rise":rise,"fade":fade,"cover":cover,"away":away,"soil":_soil(cell,offset)}
    points[key] = row_data
    return row_data

# The ground colour drawn under this point: same corner tints, same average
# brightness as its grayscale texture.
static func _soil(cell: Dictionary, offset: Vector2) -> Color:
    var tints: Array = cell.get("tints",[])
    if tints.size() != 4:
        return Color("#6e8c63")
    var u: float = clampf(offset.x/CELL+0.5,0.0,1.0)
    var v: float = clampf(offset.y/CELL+0.5,0.0,1.0)
    var top: Color = (tints[0] as Color).lerp(tints[1],u)
    return top.lerp((tints[3] as Color).lerp(tints[2],u),v)*0.92

static func _shade(point: Dictionary, normal: Vector3, scene: int) -> Color:
    var at: Vector3 = point["at"]
    var rise: float = point["rise"]
    var slope := Vector2(-normal.x,-normal.z)/maxf(0.05,normal.y)
    var mineral: Color = rock_color(lithology_color(at,rise,scene,true),at,slope,scene)
    var contact: float = 1.0-float(point["fade"])
    var tone: Color = _winter_mountain(mineral,at,rise,contact) if scene==3 else (
        mountain_color(mineral,at,rise,scene,contact))
    if scene != 3:
        # Readable from above: dark bare flanks, pale weathered summit.
        var flank: Color = [Color("#5d625f"),Color("#7b5f4b"),Color("#51625f")][scene]
        var summit: Color = [Color("#c3c9c4"),Color("#dcc09a"),Color("#b9c6c0")][scene]
        tone = tone.lerp(flank,0.50*smoothstep(0.25,0.95,slope.length()))
        tone = tone.lerp(summit,0.62*smoothstep(0.75,1.75,rise+0.18*_noise(Vector2(at.x,at.z)*5.1,scene)))
    else:
        # Wind-swept rock, or the ridge is lost against the snowfield.
        tone = tone.lerp(Color("#4f606b"),0.80*smoothstep(0.30,1.05,slope.length()+0.25*_noise(Vector2(at.x,at.z)*5.1,scene)))
    # Grass climbs the gentle lower slopes; steep rock stays bare.
    var plan := Vector2(at.x,at.z)
    var patch: float = 0.5+0.5*_noise(plan*2.3,scene)+0.35*_noise(plan*6.7,scene)
    var climb: float = 1.0-smoothstep(0.03,0.14+0.34*clampf(patch,0.0,1.0),rise)
    # Flat shoulders go back to grass, which rounds off the tile corners.
    climb = maxf(climb,(1.0-smoothstep(0.18,0.62,slope.length()))*(1.0-smoothstep(0.30,0.85,rise)))
    climb *= 1.0-0.55*smoothstep(0.55,1.35,slope.length())
    # Whatever the slope, the rim has taken the colour of the ground before it
    # starts to dissolve: no pale halo around the massif.
    climb = maxf(climb,smoothstep(-0.20,0.03,float(point["away"])+0.16*(patch-0.5)))
    tone = tone.lerp(point["soil"],climb*0.94)
    tone.a = point["cover"]
    return tone

static func _surface(tiles: Dictionary, wanted: Array[Vector2i], mountains: Dictionary,
        scene: int, divisions: int, points: Dictionary, foot: bool) -> ArrayMesh:
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    for key: Vector2i in wanted:
        var piece: Array = _piece(key,tiles,mountains,scene,divisions,points,foot)
        var base: int = vertices.size()
        if not piece[0].is_empty():
            if not tiles[key].has("relief"):
                tiles[key]["relief"] = {"steps":divisions,"points":[]}
            tiles[key]["relief"]["points"].append(piece[0])
        vertices.append_array(piece[0])
        normals.append_array(piece[1])
        colors.append_array(piece[2])
        for index: int in piece[3]:
            indices.append(base+index)
    if indices.is_empty():
        return null
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return mesh

# With fog, every step can uncover ground. Only the tiles whose surroundings
# really changed are sculpted again; the rest of the massif is reused.
const PIECE_LIMIT := 900
static var _pieces: Dictionary = {}

static func _piece(key: Vector2i, tiles: Dictionary, mountains: Dictionary,
        scene: int, divisions: int, points: Dictionary, foot: bool) -> Array:
    var signature: Array = _piece_key(key,tiles,scene,divisions,foot)
    var known: Variant = _pieces.get(signature)
    if known != null:
        return known
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    var slots: Dictionary = {}
    var cell: Dictionary = tiles[key]
    if not cell.has("sources"):
        _survey(cell,mountains)
    for row in range(divisions):
        for col in range(divisions):
            var quad: Array[int] = []
            var seen := false
            var solid := true
            if foot and not mountains.has(key):
                # Most of the open tile is out of reach: skip it unmeasured.
                var middle := (Vector2(col,row)+Vector2(0.5,0.5))/divisions-Vector2(0.5,0.5)
                if _to_massif(cell,middle*CELL) > REACH_MAX+0.71/divisions:
                    continue
            for step: Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]:
                var cover: float = _lattice_point(cell,col+step.x,row+step.y,mountains,scene,divisions,points)["cover"]
                seen = seen or cover > 0.004
                solid = solid and cover >= SOLID and mountains.has(key)
            # The opaque part of the massif and its dissolving rim are two
            # meshes that share the points along their border.
            if not seen or solid == foot:
                continue
            for step: Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]:
                var id := key*divisions+Vector2i(col,row)+step
                if not slots.has(id):
                    slots[id] = vertices.size()
                    var point: Dictionary = points[id]
                    if not point.has("normal"):
                        point["normal"] = _normal(id,tiles,mountains,scene,divisions,points)
                        point["color"] = _shade(point,point["normal"],scene)
                    vertices.append(point["at"])
                    normals.append(point["normal"])
                    colors.append(point["color"])
                quad.append(slots[id])
            indices.append_array([quad[0],quad[1],quad[2],quad[1],quad[3],quad[2]])
    if _pieces.size() >= PIECE_LIMIT:
        _pieces.clear()
    var piece: Array = [vertices,normals,colors,indices]
    _pieces[signature] = piece
    return piece

# Everything a sculpted tile depends on: its own ground, that of the tiles it
# touches and the ridges and open ground up to three tiles away.
static func _piece_key(key: Vector2i, tiles: Dictionary, scene: int, divisions: int, foot: bool) -> Array:
    var entries: Array = [key,scene,divisions,foot]
    for z in range(-3,4):
        for x in range(-3,4):
            var tile: Variant = tiles.get(key+Vector2i(x,z))
            if tile == null:
                entries.append(0)
                continue
            var shape: Variant = tile.get("ridge_shape")
            entries.append(1 if shape == null else shape["axis"])
            if absi(x)<2 and absi(z)<2:
                entries.append(tile["corners"])
                entries.append(tile.get("tints",[]))
                entries.append(tile["center"])
    return entries
# Central differences on the shared lattice; one-sided next to a tile that
# has no slope of its own.
static func _normal(id: Vector2i, tiles: Dictionary, mountains: Dictionary,
        scene: int, divisions: int, points: Dictionary) -> Vector3:
    var here: Vector3 = points[id]["at"]
    var ends: Array[Vector3] = []
    for step: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
        var next: Vector2i = id+step
        if not points.has(next):
            # A point on a border belongs to every tile it touches; any visible
            # one will do, and both sides must find the same.
            for corner: Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.UP,-Vector2i.ONE]:
                var owner := Vector2i(floori(float(next.x)/divisions),floori(float(next.y)/divisions))+corner
                var local: Vector2i = next-owner*divisions
                if tiles.has(owner) and local.x<=divisions and local.y<=divisions:
                    _lattice_point(tiles[owner],local.x,local.y,mountains,scene,divisions,points)
                    break
        ends.append(points[next]["at"] if points.has(next) else here)
    var dx: float = (ends[1].y-ends[0].y)/maxf(0.01,ends[1].x-ends[0].x)
    var dz: float = (ends[3].y-ends[2].y)/maxf(0.01,ends[3].z-ends[2].z)
    return Vector3(-dx,1.0,-dz).normalized()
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
        for z in range(-2,3):
            for x in range(-2,3):
                if tiles.has(key+Vector2i(x,z)):
                    included[key+Vector2i(x,z)]=true
    var nearby: Array = included.keys()
    nearby.sort()
    for key: Vector2i in nearby:
        var tile: Dictionary = tiles[key]
        entries.append([key,tile["kind"],tile["top"],tile["corners"],tile.get("tints",[])])
    var hash:=HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(var_to_bytes(entries))
    return hash.finish().hex_encode()

# Signature of the last ridges asked for; "" on a map without mountains.
static var last_signature := ""

# Places ridges already made and tells every tile the height of its summit.
static func reuse(parent: Node3D, sig: String, tiles: Dictionary) -> bool:
    if not _mesh_cache.has(sig):
        return false
    var cached: Dictionary = _mesh_cache[sig]
    # Refresh insertion order for a small LRU window.
    _mesh_cache.erase(sig)
    _mesh_cache[sig] = cached
    if cached["ridge"]!=null:
        _place(parent,"MacizosErosionadosContinuosV7",cached["ridge"])
    if cached["slopes"]!=null:
        _place(parent,"TaludesTransicionV11",cached["slopes"],true)
    for cell: Vector2i in cached["anchors"]:
        tiles[cell]["ridge_center"]=cached["anchors"][cell]
    parent.set_meta(RELIEF,cached["relief"])
    parent.set_meta("studio_mountains_v18b",cached["stats"].duplicate())
    parent.set_meta("studio_ridge_cache_hit",true)
    return true

static func build(parent: Node3D, visual_tiles: Dictionary,
        biome: String, high_quality: bool) -> int:
    last_signature = ""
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
    last_signature = sig
    if reuse(parent,sig,visual_tiles):
        return mountains.size()
    for key: Vector2i in mountains:
        mountains[key]["ridge_shape"] = _source_shape(key,mountains,scene)
    # Only visible open ground takes the slope; anything else keeps its shape.
    var ridge_cells: Array[Vector2i] = []
    var foot_cells: Array[Vector2i] = []
    for key: Vector2i in visual_tiles:
        var blocked: Array[Vector2i] = []
        var touches := false
        for z in range(-1,2):
            for x in range(-1,2):
                var side := Vector2i(x,z)
                if not visual_tiles.has(key+side):
                    blocked.append(side)
                touches = touches or mountains.has(key+side)
        visual_tiles[key]["blocked"] = blocked
        if mountains.has(key):
            ridge_cells.append(key)
        if touches:
            foot_cells.append(key)
    var points: Dictionary = {}
    var ridge_mesh: ArrayMesh = _surface(visual_tiles,ridge_cells,mountains,scene,divisions,points,false)
    var anchors: Dictionary = {}
    for key: Vector2i in ridge_cells:
        # Presentation-only anchor; same center as the mesh. Neither the
        # hit-test reference plane nor the underlying battle state changes.
        if not mountains[key].has("sources"):
            _survey(mountains[key],mountains)
        var center: float = uplift(mountains[key],Vector2.ZERO,scene)+LIFT
        visual_tiles[key]["ridge_center"] = center
        anchors[key] = center
    if ridge_mesh != null:
        _place(parent,"MacizosErosionadosContinuosV7",ridge_mesh)
    var slope_mesh: ArrayMesh = _surface(visual_tiles,foot_cells,mountains,scene,divisions,points,true)
    var count := 0
    if slope_mesh != null:
        count = slope_mesh.surface_get_array_index_len(0)/3
        _place(parent,"TaludesTransicionV11",slope_mesh,true)
    var relief: Dictionary = {}
    for key: Vector2i in foot_cells:
        if visual_tiles[key].has("relief"):
            relief[key] = visual_tiles[key]["relief"]
    parent.set_meta(RELIEF,relief)
    var stats: Dictionary = {"tiles":mountains.size(),
        "triangles":ridge_mesh.surface_get_array_index_len(0)/3 if ridge_mesh != null else 0,"foothill_triangles":count,
        "draw_batches":1+int(count>0),"profile":scene,"divisions":divisions}
    parent.set_meta("studio_mountains_v18b",stats.duplicate())
    if _mesh_cache.size()>=MAX_BATTLE_MESHES:
        _mesh_cache.erase(_mesh_cache.keys()[0])
    _mesh_cache[sig] = {"ridge":ridge_mesh,"slopes":slope_mesh,"anchors":anchors,"relief":relief,"stats":stats}
    return mountains.size()
