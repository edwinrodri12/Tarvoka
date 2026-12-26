extends RefCounted

# Actual Studio V18b (5d6ea35b): V10 continuous uplift and V11 foothills. The
# rock of each biome is painted by mountain_rock.gdshader. Only public visible
# tiles are supplied; no simulation heights or saves change.
const Sampler = preload("res://scripts/ui/TerrainSurfaceSampler3D.gd")
const Grain = preload("res://scripts/ui/TerrainSurfaceFinish3D.gd")
const Sight = preload("res://scripts/ui/BattleSight3D.gd")
const Directions := [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]
const MAX_BATTLE_MESHES := 2
# Scene metadata: the points of the rock over each tile and, for the mist, the
# heights of its whole lattice, for whoever has to paint on it. Kept apart from
# the public cells, the same in every quality.
const RELIEF := "mountain_relief"
static var _mesh_cache: Dictionary = {}
const CELL := 2.4
# How far a summit still lifts the ground around it, in tiles, squared.
const SPAN := 3.61
const ROCK := preload("res://assets/shaders/mountain_rock.gdshader")
# What the rock of each biome looks like and what grows on it. The ground
# under the mountain keeps its own colour; `top` is where the growth ends.
const PALETTES := {
    "temperate":{"cliff":Color("#3b403d"),"rock":Color("#6d726b"),"summit":Color("#969a92"),"growth":Color("#5c7d49"),"cover":0.90,"top":1.25,"layers":0.09},
    "winter":{"cliff":Color("#465663"),"rock":Color("#6f808c"),"summit":Color("#a3b1bb"),"growth":Color("#a6b4bf"),"cover":0.95,"top":3.0,"layers":0.05},
    "canyon":{"cliff":Color("#7a3f28"),"rock":Color("#a5633f"),"summit":Color("#ba7f57"),"growth":Color("#b98a5c"),"cover":0.55,"top":0.8,"layers":0.17},
    "coastal":{"cliff":Color("#39443f"),"rock":Color("#66736b"),"summit":Color("#8c978c"),"growth":Color("#5a8a68"),"cover":0.85,"top":1.10,"layers":0.09},
    "desert":{"cliff":Color("#7f5c39"),"rock":Color("#ae8455"),"summit":Color("#c9a06c"),"growth":Color("#c0935c"),"cover":0.60,"top":0.9,"layers":0.15},
    "urban":{"cliff":Color("#3d4144"),"rock":Color("#676b6e"),"summit":Color("#8b8f91"),"growth":Color("#7e8a7a"),"cover":0.70,"top":0.8,"layers":0.10},
    "tropical":{"cliff":Color("#363c37"),"rock":Color("#596154"),"summit":Color("#748065"),"growth":Color("#37742f"),"cover":0.95,"top":1.9,"layers":0.08},
    "wetland":{"cliff":Color("#3d3c31"),"rock":Color("#5c5946"),"summit":Color("#7a765d"),"growth":Color("#666a37"),"cover":0.90,"top":1.4,"layers":0.08},
    "archipelago":{"cliff":Color("#433d38"),"rock":Color("#675d52"),"summit":Color("#857a68"),"growth":Color("#558544"),"cover":0.90,"top":1.5,"layers":0.09}}
static var _weather_noise: FastNoiseLite

static func _hash(seed: int) -> float:
    return float(posmod(seed*3571+9301,65521))/65521.0

static func _weathering() -> FastNoiseLite:
    if _weather_noise == null:
        _weather_noise = FastNoiseLite.new()
        _weather_noise.seed = 7193
        _weather_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
        _weather_noise.frequency = 0.18
        _weather_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
        _weather_noise.fractal_octaves = 4
    return _weather_noise

static func _spine_axis(source: Vector2i, mountains: Dictionary,
        seed: int) -> Vector2:
    var x_count: int = int(mountains.has(source+Vector2i(1,0))) + int(
        mountains.has(source+Vector2i(-1,0)))
    var z_count: int = int(mountains.has(source+Vector2i(0,1))) + int(
        mountains.has(source+Vector2i(0,-1)))
    var along: Vector2 = Vector2.RIGHT if x_count >= z_count else Vector2.DOWN
    var irregular_angle: float = (_hash(seed+31)-0.5)*0.44
    return along.rotated(irregular_angle).normalized()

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

# Distance, in tiles, from a point to a tile centred on the origin.
static func _box_distance(at: Vector2) -> float:
    return Vector2(maxf(0.0,absf(at.x)-0.5),maxf(0.0,absf(at.y)-0.5)).length()

static func _source_shape(site: Vector2i, mountains: Dictionary, scene: int) -> Dictionary:
    var seed: int = site.x*283+site.y*593+scene*151
    var axis: Vector2 = _spine_axis(site,mountains,seed)
    return {"axis":axis,"lateral":Vector2(-axis.y,axis.x),
        "length":0.90+_hash(seed+19)*0.34,"sharp":2.30+_hash(seed+73)*1.35,
        "amount":1.18+_hash(seed+41)*0.82}

static func profile(biome: String) -> int:
    if biome in ["canyon","desert"]:
        return 1
    if biome in ["coastal","tropical","wetland","archipelago"]:
        return 2
    return 3 if biome == "winter" else 0

static func _place(parent: Node3D, label: String, shape: ArrayMesh, biome: String, dissolving: bool = false) -> void:
    var surface := MeshInstance3D.new()
    surface.name = label
    surface.mesh = shape
    surface.material_override = _material(biome,dissolving,parent.has_meta(Sight.FOG))
    if dissolving:
        surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    surface.set_meta("visual_only",true)
    parent.add_child(surface)

static var _materials: Dictionary = {}
static var _shaders: Dictionary = {}
# What the weather leaves on the ground: its colour, how much (alpha) and how
# much of that is snow, which does not hold on to a cliff.
static var _sky := Color(0,0,0,0)
static var _snowfall := 0.0
static var _stone: Texture2D

# The layer of BattleWeather3D lies on the ground, under the rock.
static func set_weather(layer: Color, snowfall: float) -> void:
    if layer == _sky and snowfall == _snowfall:
        return
    _sky = layer
    _snowfall = snowfall
    for material: ShaderMaterial in _materials.values():
        _expose(material)

static func _expose(material: ShaderMaterial) -> void:
    material.set_shader_parameter("sky",Vector4(_sky.r,_sky.g,_sky.b,_sky.a))
    material.set_shader_parameter("snowfall",_snowfall)

# Shared with the leaves of the woods.
static func stone() -> Texture2D:
    if _stone == null:
        _stone = Grain.ready_made("stone")
        if _stone == null:
            _stone = ImageTexture.create_from_image(stone_picture())
    return _stone

static func _shader(dissolving: bool, fog: bool) -> Shader:
    var key := Vector2i(int(dissolving),int(fog))
    if not _shaders.has(key):
        var made: Shader = ROCK
        if dissolving:
            made = Shader.new()
            made.code = ROCK.code.replace("// RIM: ","")
        _shaders[key] = Sight.awake(made) if fog else made
    return _shaders[key]

static func _material(biome: String, dissolving: bool, fog: bool = false) -> ShaderMaterial:
    var key := biome+("/rim" if dissolving else "")+("/fog" if fog else "")
    if _materials.has(key):
        return _materials[key]
    var material := ShaderMaterial.new()
    material.shader = _shader(dissolving,fog)
    if dissolving:
        # Under every other see-through layer (move and range tiles, water).
        material.render_priority = -8
    if fog:
        Sight.follow(material)
    var look: Dictionary = PALETTES.get(biome,PALETTES["temperate"])
    for paint: String in ["cliff","rock","summit","growth"]:
        var tint: Color = look[paint]
        material.set_shader_parameter(paint,Vector3(tint.r,tint.g,tint.b))
    material.set_shader_parameter("cover",look["cover"])
    material.set_shader_parameter("cover_top",look["top"])
    material.set_shader_parameter("layers",look["layers"])
    material.set_shader_parameter("stone",stone())
    _expose(material)
    _materials[key] = material
    return material

# Broken stone. The battle takes the one that tools/bake_ground_pictures.gd
# kept: the same on every phone, and at once.
# Red and green lean the light, blue is the height: 0 inside a crack.
const STONE_SIDE := 256

static func stone_picture() -> Image:
    var noise := FastNoiseLite.new()
    noise.seed = 24701
    noise.noise_type = FastNoiseLite.TYPE_CELLULAR
    noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
    noise.cellular_jitter = 1.0
    noise.frequency = 0.021
    noise.fractal_type = FastNoiseLite.FRACTAL_FBM
    noise.fractal_octaves = 3
    noise.fractal_gain = 0.42
    var broken: Image = noise.get_seamless_image(STONE_SIDE,STONE_SIDE,false,false,0.25,true)
    broken.convert(Image.FORMAT_L8)
    var heights: PackedByteArray = broken.get_data()
    broken.convert(Image.FORMAT_RGBA8)
    broken.bump_map_to_normal_map(7.0)
    var packed: PackedByteArray = broken.get_data()
    for i in range(heights.size()):
        packed[i*4+2] = heights[i]
    broken = Image.create_from_data(STONE_SIDE,STONE_SIDE,false,Image.FORMAT_RGBA8,packed)
    broken.generate_mipmaps()
    return broken

# Edwin (S23 Ultra, 23-dic): mountains showed a pale square frame. Their height
# stopped at the tile border and flat strips of one fixed colour hid the cut.
# Now one continuous surface runs past the border: the same height field, the
# colour of the real ground at its foot, and a rim that dissolves unevenly.
# Every lattice point is computed once and shared by all the tiles it touches,
# normals included, so no tile outline can appear.
# Farthest the rim can get from the body of the massif, in tiles.
const REACH := 0.24
const REACH_MAX := 0.36
const LIFT := 0.016
const SOLID := 0.999
# Steps per tile of the smooth and slow part of the relief: the summits
# around and the distance to the spine. The crests are cut on every point.
const SMOOTH := 6
# Height of a point over ground that takes no slope.
const NOWHERE := -1000.0

# How high the ground is lifted, how far the spine is and how near the roads
# or the water are: [lift, away, clear] over one tile and one more step around it. Everything is measured in the world, so both sides of a
# border find the same values.
static func _smooth_relief(key: Vector2i, cell: Dictionary, mountains: Dictionary) -> Array:
    var wide: int = SMOOTH+3
    var lifts := PackedFloat32Array()
    var aways := PackedFloat32Array()
    var clears := PackedFloat32Array()
    for field: PackedFloat32Array in [lifts,aways,clears]:
        field.resize(wide*wide)
        field.fill(0.0)
    var noise: FastNoiseLite = _weathering()
    # Each SOURCE mountain contributes to one coherent world-space field, so
    # the peaks have no dependence on which tile is rendering this position.
    var source_x := PackedFloat32Array()
    var source_z := PackedFloat32Array()
    var axis_x := PackedFloat32Array()
    var axis_z := PackedFloat32Array()
    var lengths := PackedFloat32Array()
    var sharps := PackedFloat32Array()
    var amounts := PackedFloat32Array()
    var deep := true
    for z in range(-2,3):
        for x in range(-2,3):
            var source: Variant = mountains.get(key+Vector2i(x,z))
            if source == null:
                deep = deep and maxi(absi(x),absi(z)) > 1
                continue
            if absi(x)+absi(z) == 4:
                continue # Out of reach from every point.
            var shape: Dictionary = source["ridge_shape"]
            source_x.append(x)
            source_z.append(z)
            axis_x.append(shape["axis"].x)
            axis_z.append(shape["axis"].y)
            lengths.append(shape["length"])
            sharps.append(shape["sharp"])
            amounts.append(shape["amount"])
    # With mountains all around, the whole tile is spine.
    var spine: Array[Rect2] = []
    if not deep:
        spine = _spine(key,mountains)
    var blocked: Array = cell.get("blocked",[])
    var misty: Array = cell.get("misty",[])
    var count: int = amounts.size()
    for row in range(wide):
        var z: float = float(row-1)/SMOOTH-0.5
        for col in range(wide):
            var x: float = float(col-1)/SMOOTH-0.5
            var index: int = row*wide+col
            var here := Vector2(x,z)
            var away := 0.0
            if not deep:
                var nearest := 16.0
                for part: Rect2 in spine:
                    nearest = minf(nearest,here.distance_squared_to(here.clamp(part.position,part.end)))
                away = sqrt(nearest)
            aways[index] = away-0.5
            if away > 1.06:
                continue
            # Roads, water, map edges and unseen tiles keep their own flat
            # surface: 0 on their edge, 1 a third of a tile away.
            var clear := 1.0
            for side: Vector2i in blocked:
                clear = minf(clear,_box_distance(here-Vector2(side))/0.34)
            clears[index] = smoothstep(0.0,1.0,clear)
            # Beside what has not been explored it goes down as well, but it is
            # rock up to the border: the mist lies on it.
            for side: Vector2i in misty:
                clear = minf(clear,_box_distance(here-Vector2(side))/0.34)
            clear = smoothstep(0.0,1.0,clear)
            if clear <= 0.0:
                continue
            # The height follows the spine of the massif, not its tiles: a lone
            # mountain is round and a range is a ridge with rounded ends.
            # Spurs and bays: it gets wider and narrower along its way.
            var world_x: float = (float(key.x)+x)*CELL
            var world_z: float = (float(key.y)+z)*CELL
            var ragged: float = 0.09*noise.get_noise_2d(world_x*2.7,world_z*2.7)+0.26*noise.get_noise_2d(world_x*1.15+215.0,world_z*1.15-95.0)
            var fade: float = 1.0-smoothstep(0.02,0.70,away+ragged)
            if fade <= 0.0:
                continue
            var field := 0.0
            var strongest := 0.0
            for n in range(count):
                var side_x: float = x-source_x[n]
                var side_z: float = z-source_z[n]
                var span: float = side_x*side_x+side_z*side_z
                if span > SPAN:
                    continue
                var along: float = side_x*axis_x[n]+side_z*axis_z[n]
                var across: float = side_z*axis_x[n]-side_x*axis_z[n]
                # A pointed top on wide shoulders, not a round hump.
                var far: float = along*along*lengths[n]+across*across*sharps[n]
                var push: float = amounts[n]*(1.0-span/SPAN)*(0.45*exp(-far)+0.55*exp(-1.05*sqrt(far)))
                field += push
                if push > strongest:
                    strongest = push
            # The sum of many closely packed peaks saturated into a mesa. The
            # dominant spine controls the height and the others join it softly.
            # Steep near the top and gentle at its foot, not a loaf.
            lifts[index] = (strongest*1.08+(field-strongest)*0.19)*fade*(0.45+0.55*fade)*clear
    return [lifts,aways,clears]

# How far from the centre of the tile a vehicle rests, up or down: no peak
# reaches higher than its belly, and its wheels are not left in the air.
const BELLY := 0.30
static func _seat(heights: PackedFloat32Array, side: int, divisions: int) -> float:
    var middle: int = (divisions/2+1)*(side+1)
    # Only points that both qualities have, a sixth of a tile apart: a vehicle
    # rests at the same height in the two of them.
    var stride: int = divisions/SMOOTH
    var highest: float = NOWHERE
    var total := 0.0
    for row in range(-2,3):
        for col in range(-2,3):
            var here: float = heights[middle+(row*side+col)*stride]
            highest = maxf(highest,here)
            total += here
    return maxf(total/25.0,highest-BELLY)-heights[middle]

# One tile of the massif sculpted whole: [rock, rim, height of its centre,
# seat of a vehicle, what goes to RELIEF].
# Rock and rim are [vertices, normals, colors, uvs, indices], empty if the
# tile has none; the opaque rock and its dissolving rim share their border.
static func _sculpt(key: Vector2i, tiles: Dictionary, mountains: Dictionary,
        scene: int, divisions: int) -> Array:
    var cell: Dictionary = tiles[key]
    var smooth: Array = _smooth_relief(key,cell,mountains)
    var lifts: PackedFloat32Array = smooth[0]
    var aways: PackedFloat32Array = smooth[1]
    var clears: PackedFloat32Array = smooth[2]
    var wide: int = SMOOTH+3
    var halved: bool = divisions == SMOOTH*2
    var noise: FastNoiseLite = _weathering()
    var drift_x: float = scene*43.0
    var drift_z: float = -scene*19.0
    var half: float = float(cell["half"])
    # One more step on each side: the normals of the border come out the
    # same from both tiles, so no outline of a tile can appear.
    var side: int = divisions+3
    var heights := PackedFloat32Array()
    var rises := PackedFloat32Array()
    var covers := PackedFloat32Array()
    var edges := PackedFloat32Array()
    for field: PackedFloat32Array in [heights,rises,covers,edges]:
        field.resize(side*side)
        field.fill(0.0)
    for row in range(side):
        var z: float = float(row-1)/divisions-0.5
        var world_z: float = (float(key.y)+z)*CELL
        var over_z: int = int(row==side-1)-int(row==0)
        for col in range(side):
            var over_x: int = int(col==side-1)-int(col==0)
            if over_x != 0 and over_z != 0:
                continue
            var index: int = row*side+col
            var ground: Dictionary = cell
            if over_x != 0 or over_z != 0:
                var beside: Variant = tiles.get(key+Vector2i(over_x,over_z))
                if beside == null:
                    heights[index] = NOWHERE
                    continue
                ground = beside
            var x: float = float(col-1)/divisions-0.5
            var lift: float
            var away: float
            var clear: float
            if halved:
                var up: int = ((row+1)>>1)*wide
                var down: int = up+wide*((row+1)&1)
                var left: int = (col+1)>>1
                var right: int = left+((col+1)&1)
                lift = (lifts[up+left]+lifts[up+right]+lifts[down+left]+lifts[down+right])*0.25
                away = (aways[up+left]+aways[up+right]+aways[down+left]+aways[down+right])*0.25
                clear = (clears[up+left]+clears[up+right]+clears[down+left]+clears[down+right])*0.25
            else:
                lift = lifts[index]
                away = aways[index]
                clear = clears[index]
            var world_x: float = (float(key.x)+x)*CELL
            var rise := 0.0
            if lift > 0.0:
                # The same crests cross the borders of the tiles: sharp lines with
                # wide slopes between them. Round lumps looked like clouds.
                var spur: float = 1.0-minf(1.0,absf(noise.get_noise_2d(world_x*1.9+drift_x,world_z*1.9+drift_z))*3.2)
                var rib: float = 1.0-minf(1.0,absf(noise.get_noise_2d(world_x*4.3+71.0+drift_x,world_z*4.3+17.0+drift_z))*2.8)
                rise = lift*(0.72+0.36*spur+0.16*rib)
            heights[index] = Sampler.height(ground["top"],ground["corners"],(x-over_x)*CELL,(z-over_z)*CELL,half)+rise+LIFT
            if over_x != 0 or over_z != 0:
                continue
            rises[index] = rise
            edges[index] = away
            # The rim follows the spine as well, inside the mountain tiles too: a
            # flat corner or a side along a road shows the real ground, no patch.
            if away >= REACH_MAX:
                continue
            if away > -0.08:
                var reach: float = REACH*(0.62+0.55*noise.get_noise_2d(world_x*3.1+drift_x,world_z*3.1+drift_z)+0.25*noise.get_noise_2d(world_x*8.7+drift_x,world_z*8.7+drift_z))
                clear *= 1.0-smoothstep(-0.08,maxf(0.12,reach),away)
            covers[index] = clear
    var rocky: bool = mountains.has(key)
    var kinds := PackedByteArray()
    kinds.resize(divisions*divisions)
    var seen: Array[bool] = [false,false]
    for row in range(divisions):
        for col in range(divisions):
            var at: int = (row+1)*side+col+1
            var a: float = covers[at]
            var b: float = covers[at+1]
            var c: float = covers[at+side]
            var d: float = covers[at+side+1]
            var kind := 0
            if a > 0.004 or b > 0.004 or c > 0.004 or d > 0.004:
                kind = 1 if rocky and a >= SOLID and b >= SOLID and c >= SOLID and d >= SOLID else 2
                seen[kind-1] = true
            kinds[row*divisions+col] = kind
    var tints: Array = cell.get("tints",[])
    if tints.size() != 4:
        tints = [Color("#6e8c63"),Color("#6e8c63"),Color("#6e8c63"),Color("#6e8c63")]
    var north_west: Color = tints[0]
    var north_east: Color = tints[1]
    var south_east: Color = tints[2]
    var south_west: Color = tints[3]
    var step: float = CELL/divisions
    var around := PackedInt32Array([0,1,side,side+1])
    var shapes: Array = []
    var piece: Array = [[],[],rises[(divisions/2+1)*side+divisions/2+1],_seat(heights,side,divisions) if rocky else 0.0,
        {"steps":divisions,"points":shapes,"lattice":heights}]
    for part in range(2):
        if not seen[part]:
            continue
        var vertices := PackedVector3Array()
        var normals := PackedVector3Array()
        var colors := PackedColorArray()
        var uvs := PackedVector2Array()
        var indices := PackedInt32Array()
        var slots := PackedInt32Array()
        slots.resize(side*side)
        slots.fill(-1)
        for row in range(divisions):
            for col in range(divisions):
                if kinds[row*divisions+col] != part+1:
                    continue
                var first: int = (row+1)*side+col+1
                for n in around:
                    var at: int = first+n
                    if slots[at] >= 0:
                        continue
                    slots[at] = vertices.size()
                    var u: float = float(at%side-1)/divisions
                    var v: float = float(at/side-1)/divisions
                    var here: float = heights[at]
                    # Central differences; one-sided next to a tile without slope.
                    var west: float = heights[at-1]
                    var east: float = heights[at+1]
                    var north: float = heights[at-side]
                    var south: float = heights[at+side]
                    var run_x: float = step*2.0
                    var run_z: float = step*2.0
                    if west == NOWHERE:
                        west = here
                        run_x -= step
                    if east == NOWHERE:
                        east = here
                        run_x -= step
                    if north == NOWHERE:
                        north = here
                        run_z -= step
                    if south == NOWHERE:
                        south = here
                        run_z -= step
                    vertices.append(Vector3((float(key.x)+u-0.5)*CELL,here,(float(key.y)+v-0.5)*CELL))
                    normals.append(Vector3((west-east)/maxf(0.01,run_x),1.0,(north-south)/maxf(0.01,run_z)).normalized())
                    # The ground colour drawn under this point: same corner tints,
                    # same average brightness as its grayscale texture.
                    var soil: Color = north_west.lerp(north_east,u).lerp(south_west.lerp(south_east,u),v)*0.92
                    soil.a = covers[at]
                    colors.append(soil)
                    # Whatever the slope, the rim takes the colour of the ground
                    # before it starts to dissolve: no halo around the massif.
                    uvs.append(Vector2(rises[at],maxf(1.0-smoothstep(0.02,0.16,rises[at]),smoothstep(-0.20,0.03,edges[at]))))
                var nw: int = slots[first]
                var ne: int = slots[first+1]
                var sw: int = slots[first+side]
                indices.append(nw)
                indices.append(ne)
                indices.append(sw)
                indices.append(ne)
                indices.append(slots[first+side+1])
                indices.append(sw)
        piece[part] = [vertices,normals,colors,uvs,indices]
        shapes.append(vertices)
    return piece

# The rock (part 0) or the rim (part 1) of all those tiles in one mesh.
static func _merge(pieces: Dictionary, part: int) -> ArrayMesh:
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var colors := PackedColorArray()
    var uvs := PackedVector2Array()
    var indices := PackedInt32Array()
    for key: Vector2i in pieces:
        var piece: Array = pieces[key][part]
        if piece.is_empty():
            continue
        var base: int = vertices.size()
        vertices.append_array(piece[0])
        normals.append_array(piece[1])
        colors.append_array(piece[2])
        uvs.append_array(piece[3])
        for index: int in piece[4]:
            indices.append(base+index)
    if indices.is_empty():
        return null
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return mesh

# With fog, every step can uncover ground. Only the tiles whose surroundings
# really changed are sculpted again; the rest of the massif is reused.
const PIECE_LIMIT := 900
static var _pieces: Dictionary = {}

static func _piece(key: Vector2i, tiles: Dictionary, mountains: Dictionary,
        scene: int, divisions: int) -> Array:
    var signature: Array = _piece_key(key,tiles,scene,divisions)
    var known: Variant = _pieces.get(signature)
    if known != null:
        return known
    if _pieces.size() >= PIECE_LIMIT:
        _pieces.clear()
    var piece: Array = _sculpt(key,tiles,mountains,scene,divisions)
    _pieces[signature] = piece
    return piece
# Everything a sculpted tile depends on: its own ground, that of the tiles it
# touches and the ridges and open ground up to three tiles away.
static func _piece_key(key: Vector2i, tiles: Dictionary, scene: int, divisions: int) -> Array:
    var entries: Array = [key,scene,divisions,tiles[key].get("misty",[])]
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
                entries.append(tile["top"])
                entries.append(tile.get("tints",[]))
                entries.append(tile["center"])
    return entries

# Same public terrain -> reuse immutable vertex/index buffers on turn
# refresh. The key includes visible ridge cells, public neighbour profiles,
# surface corner heights, where the mist begins and the exact biome/quality; it
# contains no units or undiscovered map data. At most two pairs of meshes stay
# cached.
static func _mesh_key(tiles: Dictionary, mountains: Dictionary,
        biome: String, divisions: int, public: Dictionary) -> String:
    var coords: Array[Vector2i] = []
    for key: Vector2i in mountains:
        coords.append(key)
    coords.sort()
    var entries: Array = [biome,divisions]
    var included: Dictionary = {}
    var misty: Dictionary = {}
    for key in coords:
        for z in range(-2,3):
            for x in range(-2,3):
                var beside: Vector2i = key+Vector2i(x,z)
                if tiles.has(beside):
                    included[beside]=true
                elif public.has(beside) and not Sight.explored(public[beside]):
                    misty[beside]=true
    var hidden: Array = misty.keys()
    hidden.sort()
    entries.append(hidden)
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

# Places ridges already made and tells every tile the height of its summit
# and where a vehicle rests on it.
static func reuse(parent: Node3D, sig: String, tiles: Dictionary) -> bool:
    if not _mesh_cache.has(sig):
        return false
    var cached: Dictionary = _mesh_cache[sig]
    # Refresh insertion order for a small LRU window.
    _mesh_cache.erase(sig)
    _mesh_cache[sig] = cached
    if cached["ridge"]!=null:
        _place(parent,"MacizosErosionadosContinuosV7",cached["ridge"],cached["biome"])
    if cached["slopes"]!=null:
        _place(parent,"TaludesTransicionV11",cached["slopes"],cached["biome"],true)
    for cell: Vector2i in cached["anchors"]:
        tiles[cell]["ridge_center"]=cached["anchors"][cell][0]
        tiles[cell]["ridge_seat"]=cached["anchors"][cell][1]
    parent.set_meta(RELIEF,cached["relief"])
    parent.set_meta("studio_mountains_v18b",cached["stats"].duplicate())
    parent.set_meta("studio_ridge_cache_hit",true)
    return true

# `public`: all the tiles of the board, to know which are still in the mist.
static func build(parent: Node3D, visual_tiles: Dictionary,
        biome: String, high_quality: bool, public: Dictionary = {}) -> int:
    last_signature = ""
    var mountains: Dictionary = {}
    for key in visual_tiles:
        var tile: Dictionary = visual_tiles[key]
        if tile["kind"]=="mountain":
            mountains[key] = tile
    if mountains.is_empty():
        return 0
    var scene: int = profile(biome)
    var divisions: int = SMOOTH*2 if high_quality else SMOOTH
    var sig: String = _mesh_key(visual_tiles,mountains,biome,divisions,public)
    last_signature = sig
    if reuse(parent,sig,visual_tiles):
        return mountains.size()
    for key: Vector2i in mountains:
        mountains[key]["ridge_shape"] = _source_shape(key,mountains,scene)
    # Only visible open ground takes the slope; anything else keeps its shape.
    var foot_cells: Array[Vector2i] = []
    for key: Vector2i in visual_tiles:
        var blocked: Array[Vector2i] = []
        var misty: Array[Vector2i] = []
        var touches := false
        for z in range(-1,2):
            for x in range(-1,2):
                var side := Vector2i(x,z)
                if not visual_tiles.has(key+side):
                    if public.has(key+side) and not Sight.explored(public[key+side]):
                        misty.append(side)
                    else:
                        blocked.append(side)
                touches = touches or mountains.has(key+side)
        visual_tiles[key]["blocked"] = blocked
        visual_tiles[key]["misty"] = misty
        if touches:
            foot_cells.append(key)
    var pieces: Dictionary = {}
    var anchors: Dictionary = {}
    var relief: Dictionary = {}
    for key: Vector2i in foot_cells:
        var piece: Array = _piece(key,visual_tiles,mountains,scene,divisions)
        pieces[key] = piece
        if mountains.has(key):
            # Presentation-only anchor; same center as the mesh. Neither the
            # hit-test reference plane nor the underlying battle state changes.
            visual_tiles[key]["ridge_center"] = float(piece[2])+LIFT
            visual_tiles[key]["ridge_seat"] = piece[3]
            anchors[key] = [visual_tiles[key]["ridge_center"],piece[3]]
        if not piece[4]["points"].is_empty():
            relief[key] = piece[4]
    var ridge_mesh: ArrayMesh = _merge(pieces,0)
    if ridge_mesh != null:
        _place(parent,"MacizosErosionadosContinuosV7",ridge_mesh,biome)
    var slope_mesh: ArrayMesh = _merge(pieces,1)
    var count := 0
    if slope_mesh != null:
        count = slope_mesh.surface_get_array_index_len(0)/3
        _place(parent,"TaludesTransicionV11",slope_mesh,biome,true)
    parent.set_meta(RELIEF,relief)
    var stats: Dictionary = {"tiles":mountains.size(),
        "triangles":ridge_mesh.surface_get_array_index_len(0)/3 if ridge_mesh != null else 0,"foothill_triangles":count,
        "draw_batches":1+int(count>0),"profile":scene,"divisions":divisions}
    parent.set_meta("studio_mountains_v18b",stats.duplicate())
    if _mesh_cache.size()>=MAX_BATTLE_MESHES:
        _mesh_cache.erase(_mesh_cache.keys()[0])
    _mesh_cache[sig] = {"biome":biome,"ridge":ridge_mesh,"slopes":slope_mesh,"anchors":anchors,"relief":relief,"stats":stats}
    return mountains.size()
