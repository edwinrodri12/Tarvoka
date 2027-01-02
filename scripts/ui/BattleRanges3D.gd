extends RefCounted
class_name TarvokaBattleRanges3D

# Advisory highlights only. Uses the actual TacticalHints API; never builds
# alternate pathfinding, fire ranges, damage estimates or game orders.
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Mountains = preload("res://scripts/ui/BattleStudioMountain3D.gd")
const Woods = preload("res://scripts/ui/BattleWoods3D.gd")
const FinishedBuilding = preload("res://scripts/ui/FinishedBuilding3D.gd")
# A building covers most of its tile: the colour left around it is stronger.
const AROUND_BUILDING := 2.2
const ROAD_CLEARANCE := 0.13
const MOVEMENT := Color(0.19,0.62,0.99,0.39)
const COVERAGE := Color(1.0,0.63,0.17,0.31)
const TARGET := Color(0.98,0.21,0.21,0.65)

static func legal_snapshot(state: Dictionary, unit_id: String,
        public_cells: Dictionary) -> Dictionary:
    var result: Dictionary = {"moves":{},"coverage":{},"attacks":{}}
    var selected: Dictionary = {}
    var viewer: int = int(state.get("faction",-1))
    if unit_id.is_empty() or viewer not in [0,1]:
        return result
    for unit in state.get("units",[]):
        if unit is Dictionary and str(unit.get("id","")) == unit_id:
            selected = unit
            break
    if selected.is_empty() or int(selected.get("hp",0)) <= 0:
        return result
    if int(selected.get("faction",-1)) != viewer:
        # A visible enemy inspected by tap (Edwin, 20-dic): its theoretical
        # reach from observed facts only. Blue: where it can move; orange:
        # where it could attack after moving. Never an order or a target.
        var intel: Dictionary = Hints.inspect_enemy(state,unit_id,viewer)
        if not bool(intel.get("valid",false)):
            return result
        for pos in intel.get("moves",{}):
            if public_cells.has(pos) and bool(public_cells[pos].get("visible",false)):
                result["moves"][pos] = intel["moves"][pos]
        for pos in intel.get("attacks",{}):
            if public_cells.has(pos) and bool(public_cells[pos].get("visible",false)):
                result["coverage"][pos] = true
        return result
    var authoritative: Dictionary = Hints.friendly_ranges(state,unit_id)
    var footprint: Dictionary = authoritative["coverage"]
    for pos in authoritative.get("moves",{}):
        if public_cells.has(pos) and bool(public_cells[pos].get("visible",false)):
            result["moves"][pos] = authoritative["moves"][pos]
    for pos in footprint:
        if public_cells.has(pos) and bool(public_cells[pos].get("visible",false)):
            result["coverage"][pos] = true
    for pos in authoritative.get("attacks",{}):
        if public_cells.has(pos) and bool(public_cells[pos].get("visible",false)):
            result["attacks"][pos] = authoritative["attacks"][pos]
    return result

# One tint over these tiles of a battle scene.
static func paint(parent: Node3D, wanted: Array[Vector2i],
        cells: Dictionary, scene: Node3D, tint: Color, label: String) -> void:
    if wanted.is_empty():
        return
    var relief: Dictionary = scene.get_meta(Mountains.RELIEF) if scene.has_meta(Mountains.RELIEF) else {}
    var buildings: Dictionary = scene.get_meta(FinishedBuilding.CELLS,{})
    var strong := Color(tint,minf(tint.a*AROUND_BUILDING,0.95))
    var vertices := PackedVector3Array()
    var colors := PackedColorArray()
    for cell: Vector2i in wanted:
        vertices.append_array(tile_surface(cells,cell,relief.get(cell,{})))
        var tile := PackedColorArray()
        tile.resize(vertices.size()-colors.size())
        tile.fill(strong if buildings.has(cell) else tint)
        colors.append_array(tile)
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_COLOR] = colors
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    var colored := MeshInstance3D.new()
    colored.name = label
    colored.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    mat.render_priority = 2
    colored.material_override = mat
    parent.add_child(colored)
    Woods.mark(scene,colored,wanted,tint)

# Triangles of the highlight of one tile, lying on what is really drawn there.
# Edwin (S23 Ultra, 23-dic): on mountains it stayed under the rock. The
# relief of the tile and of its slopes is followed point by point, and the
# result stays with it for the next selection.
static func tile_surface(cells: Dictionary, cell: Vector2i, relief: Dictionary = {}) -> PackedVector3Array:
    if relief.has("highlight"):
        return relief["highlight"]
    var at: Vector3 = Terrain.world_at(cell)
    var half: float = Terrain.CELL*0.49
    var result := PackedVector3Array()
    var top: float = Terrain._cell_height(cells.get(cell,{}))
    var corners: PackedFloat32Array = Terrain._corners(cells,cell)
    if relief.is_empty():
        # The same four triangles as the rendered ground, avoiding the false
        # flat-plane highlights that clip into road cutouts.
        var level: bool = str(cells.get(cell,{}).get("kind","unknown")) in ["water","unknown"]
        var center: Vector3 = at+Vector3.UP*(top+ROAD_CLEARANCE)
        var ring := PackedVector3Array()
        for i in range(4):
            ring.append(center+Vector3(half if i in [1,2] else -half,
                0.0 if level else (corners[i]-top)*0.98,half if i >= 2 else -half))
        for i in range(4):
            result.append(ring[i])
            result.append(center)
            result.append(ring[(i+1)%4])
        return result
    var steps: int = relief["steps"]
    var side_points: int = steps+1
    var scale: float = steps/Terrain.CELL
    var heights := PackedFloat32Array()
    heights.resize(side_points*side_points)
    heights.fill(-INF)
    for points: PackedVector3Array in relief["points"]:
        for point: Vector3 in points:
            heights[roundi((point.z-at.z+Terrain.CELL*0.5)*scale)*side_points+roundi((point.x-at.x+Terrain.CELL*0.5)*scale)] = point.y
    var grid := PackedVector3Array()
    grid.resize(heights.size())
    for row in range(side_points):
        var z: float = (float(row)/steps-0.5)*2.0*half
        for col in range(side_points):
            var x: float = (float(col)/steps-0.5)*2.0*half
            var index: int = row*side_points+col
            var y: float = maxf(heights[index],Terrain.SurfaceSampler.height(top,corners,x,z,Terrain.CELL*0.5))
            grid[index] = Vector3(at.x+x,y+ROAD_CLEARANCE,at.z+z)
    result.resize(steps*steps*6)
    var next := 0
    for row in range(steps):
        for col in range(steps):
            var nw: int = row*side_points+col
            var sw: int = nw+side_points
            result[next] = grid[nw]
            result[next+1] = grid[nw+1]
            result[next+2] = grid[sw]
            result[next+3] = grid[nw+1]
            result[next+4] = grid[sw+1]
            result[next+5] = grid[sw]
            next += 6
    relief["highlight"] = result
    return result

static func build(parent: Node3D, state: Dictionary, unit_id: String,
        public_cells: Dictionary, landing: Dictionary = {}) -> Node3D:
    var node := Node3D.new()
    node.name = "GuiasAlcance3D"
    parent.add_child(node)
    # While somebody is stepping out of a transport only those tiles count.
    var hints: Dictionary = legal_snapshot(state,unit_id,public_cells) if landing.is_empty() else {"moves":landing,"coverage":{},"attacks":{}}
    var moves: Array[Vector2i] = []
    var coverage: Array[Vector2i] = []
    var attacks: Array[Vector2i] = []
    # Mutually exclusive paint priority: red attack > blue destination >
    # orange weapon footprint. A highlight NEVER authorizes an order.
    for cell in hints["coverage"]:
        if not hints["attacks"].has(cell) and not hints["moves"].has(cell):
            coverage.append(cell)
    for cell in hints["moves"]:
        if not hints["attacks"].has(cell):
            moves.append(cell)
    for cell in hints["attacks"]:
        attacks.append(cell)
    paint(node,moves,public_cells,parent,MOVEMENT,"DestinosLegalesAzules")
    paint(node,coverage,public_cells,parent,COVERAGE,"CoberturaPotencialNaranja")
    paint(node,attacks,public_cells,parent,TARGET,"ObjetivosAtacablesRojos")
    node.set_meta("unit_id",unit_id)
    node.set_meta("hints",hints)
    node.set_meta("counts",{"moves":moves.size(),
        "coverage":coverage.size(),"attacks":attacks.size()})
    node.set_meta("visual_only",true)
    return node
