extends RefCounted
class_name TarvokaCampaignPublicProps3D

# Visual-only mission objects. Never insert these into field.units, the
# tactical roster, save data or the generic battle action controllers.
# Every item is passed by the mission's existing public presentation.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Civil = preload("res://scripts/ui/CivilianModels3D.gd")
const Timing = preload("res://scripts/ui/HitTiming.gd")
const KINDS := ["rubble","convoy","civilians"]
# How long each tile of their way takes, and picking up speed or stopping.
const TILE_SECONDS := {"convoy":0.5,"civilians":0.7}
const SPEED_UP := 0.25
const WALKS := "mission_walks"
static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}

static func _material(color: Color, roughness: float = 0.84) -> StandardMaterial3D:
    var key: String = color.to_html()+":"+str(roughness)
    if not _materials.has(key):
        var material := StandardMaterial3D.new()
        material.albedo_color = color
        material.roughness = roughness
        _materials[key] = material
    return _materials[key] as StandardMaterial3D

static func _box(parent: Node3D, name: String, position: Vector3, extent: Vector3, color: Color, roughness: float = 0.84) -> MeshInstance3D:
    var key: String = "box:"+str(extent)
    if not _meshes.has(key):
        var mesh := BoxMesh.new()
        mesh.size = extent
        _meshes[key] = mesh
    var node := MeshInstance3D.new()
    node.name = name
    node.mesh = _meshes[key] as Mesh
    node.material_override = _material(color,roughness)
    node.position = position
    parent.add_child(node)
    return node

static func _rubble(root: Node3D, quality: bool) -> void:
    # A low, broad obstruction, never an extra impassable gameplay tile.
    var stone := Color("#796f62")
    var debris := Color("#a1957e")
    var slabs: int = 7 if quality else 4
    for i in range(slabs):
        var angle: float = float(i)*2.399963
        var distance: float = 0.13+float(i%3)*0.19
        var position := Vector3(cos(angle)*distance,0.09+float(i%2)*0.04,sin(angle)*distance)
        var block := _box(root,"Fragmento%d"%i,position,Vector3(0.42,0.18+float(i%3)*0.07,0.35),stone.lerp(debris,float(i%3)*0.24))
        block.rotation = Vector3(float(i%3)*0.12,angle,float(i%2)*0.19)
    var plank := _box(root,"Viga",Vector3(0.0,0.18,0.05),Vector3(1.24,0.11,0.15),Color("#72513c"))
    plank.rotation.y = 0.39
    if quality:
        for side in [-1,1]:
            _box(root,"Arista%d"%side,Vector3(side*0.38,0.15,-0.18),Vector3(0.14,0.10,0.48),Color("#b8a68b")).rotation.y = side*0.6

# The front of the models looks to -Z.
static func _yaw(way: Vector2) -> float:
    return atan2(-way.x,-way.y)

static func _along(way: Vector2i) -> Vector2i:
    return Vector2i(signi(way.x),0) if absi(way.x) >= absi(way.y) else Vector2i(0,signi(way.y))

static func _prop(parent: Node3D, cells: Dictionary, item: Dictionary, name: String) -> Node3D:
    var prop := Node3D.new()
    prop.name = name
    prop.position = _spot(cells,item["cell"])
    prop.set_meta("mission_prop_kind",item["kind"])
    prop.set_meta("mission_prop_id",str(item.get("id","")))
    prop.set_meta("mission_prop_cell",item["cell"])
    prop.set_meta("visual_only",true)
    parent.add_child(prop)
    return prop

static func _spot(cells: Dictionary, cell: Vector2i) -> Vector3:
    return Terrain.world_at(cell)+Vector3.UP*Terrain.model_surface_y(cells,cell)

# The lorry or the group of people, looking where they are heading for.
static func _protected(prop: Node3D, item: Dictionary, heading: Vector2i) -> void:
    var model: Node3D = Civil.lorry() if item["kind"] == "convoy" else Civil.people(int(item.get("group",0)))
    model.rotation.y = _yaw(heading)
    prop.add_child(model)
    prop.set_meta("mission_prop_heading",heading)

# "before": what public_positions told of the picture that this one replaces.
static func build(parent: Node3D, cells: Dictionary, props: Array, quality: bool, before: Dictionary = {}) -> int:
    var count := 0
    for item in props:
        if not item is Dictionary:
            continue
        var cell: Variant = item.get("cell")
        var kind: String = str(item.get("kind",""))
        if not cell is Vector2i or kind not in KINDS or not cells.has(cell) or item.get("leaving",false):
            continue
        # Public mission knowledge may show a remembered objective label,
        # but a physical prop is only emitted on a currently visible tile.
        if not bool(cells[cell].get("visible",false)):
            continue
        var prop: Node3D = _prop(parent,cells,item,"MissionProp%d"%count)
        if kind == "rubble":
            _rubble(prop,quality)
        else:
            # Whoever has not moved goes on looking the same way; the others,
            # to the way out.
            var heading: Vector2i = _along(item.get("toward",cell)-cell)
            var old: Dictionary = before.get(str(item.get("id","")),{})
            if old.get("cell") == cell:
                heading = old["heading"]
            _protected(prop,item,heading if heading != Vector2i.ZERO else Vector2i.LEFT)
        count += 1
    return count

# Capture only roots that actually existed in the previous public scene.
# No raw mission, unseen actor or inferred route can enter this snapshot.
static func public_positions(parent: Node3D) -> Dictionary:
    var result: Dictionary = {}
    if not is_instance_valid(parent):
        return result
    for child in parent.get_children():
        var id: String = str(child.get_meta("mission_prop_id",""))
        if not id.is_empty() and child.has_meta("mission_prop_heading") and not child.has_meta("mission_prop_leaving"):
            result[id] = {"kind":child.get_meta("mission_prop_kind"),"cell":child.get_meta("mission_prop_cell"),
                "heading":child.get_meta("mission_prop_heading")}
    return result

static func _open(cells: Dictionary, cell: Vector2i) -> bool:
    return cells.has(cell) and bool(cells[cell].get("visible",false)) and cells[cell].get("kind") != "water"

# The tiles between two places that an escort can cover in one turn: one or
# two steps over ground in sight, the first of them on a road or on a plain
# where nobody stands. Empty if there is no such way.
static func route(cells: Dictionary, from: Vector2i, to: Vector2i, taken: Array) -> Array[Vector2i]:
    var way: Array[Vector2i] = []
    var gap: Vector2i = to-from
    var steps: int = absi(gap.x)+absi(gap.y)
    if steps < 1 or steps > 2 or not _open(cells,from) or not _open(cells,to):
        return way
    way.append(from)
    if steps == 2:
        for middle: Vector2i in [from+Vector2i(signi(gap.x),0),from+Vector2i(0,signi(gap.y))]:
            if middle != from and middle not in taken and _open(cells,middle) and cells[middle]["kind"] in ["road","plain"]:
                if way.size() == 1 or cells[middle]["kind"] == "road" and cells[way[1]]["kind"] != "road":
                    way.resize(1)
                    way.append(middle)
        if way.size() == 1:
            way.clear()
            return way
    way.append(to)
    return way

# What the last order took to another tile is seen going there, and whoever is
# already safe walks to the way out before leaving the map.
static func set_off(parent: Node3D, cells: Dictionary, props: Array, before: Dictionary, taken: Array) -> Array:
    var walks: Array = []
    var busy: Array = taken+props.filter(func(item): return item["kind"] == "rubble").map(func(item): return item["cell"])
    for item in props:
        var old: Dictionary = before.get(str(item.get("id","")),{})
        if old.get("kind","") != item["kind"] or old["cell"] == item["cell"]:
            continue
        var way: Array[Vector2i] = route(cells,old["cell"],item["cell"],busy)
        if way.is_empty():
            continue
        var prop: Node3D = null
        for child in parent.get_children():
            if child.get_meta("mission_prop_id") == str(item["id"]):
                prop = child
        if prop == null:
            prop = _prop(parent,cells,item,"MissionPropLeaving")
            _protected(prop,item,old["heading"])
            prop.set_meta("mission_prop_leaving",true)
        # The lorry stays as it arrived; people turn to where they are going.
        var rest: Vector2i = way[-1]-way[-2]
        if item["kind"] == "civilians" and item["toward"] != way[-1]:
            rest = _along(item["toward"]-way[-1])
        prop.set_meta("mission_prop_heading",rest)
        prop.set_meta("mission_motion_origin",old["cell"])
        prop.set_meta("mission_motion_active",true)
        var line := Curve3D.new()
        line.add_point(_spot(cells,way[0]))
        if way.size() == 3:
            # Halfway along each step begins and ends the bend.
            var corner: Vector3 = _spot(cells,way[1])
            var start: Vector3 = (_spot(cells,way[0])+corner)*0.5
            var end: Vector3 = (_spot(cells,way[2])+corner)*0.5
            line.add_point(start,Vector3.ZERO,(corner-start)*2.0/3.0)
            line.add_point(end,(corner-end)*2.0/3.0)
        line.add_point(_spot(cells,way[-1]))
        walks.append({"prop":prop,"line":line,"from":_yaw(old["heading"]),"to":_yaw(rest),"elapsed":0.0,"kind":item["kind"],"cell":way[-1],
            "seconds":TILE_SECONDS[item["kind"]]*(way.size()-1)+SPEED_UP})
    if not walks.is_empty():
        parent.set_meta(WALKS,walks)
        advance(parent,0.0)
    return walks

static func moving(parent: Node3D) -> bool:
    return is_instance_valid(parent) and parent.has_meta(WALKS)

# The same clock as the rest of the board: a late frame swallows no step.
static func advance(parent: Node3D, delta: float) -> void:
    if not moving(parent):
        return
    var walks: Array = parent.get_meta(WALKS)
    for i in range(walks.size()-1,-1,-1):
        var walk: Dictionary = walks[i]
        var whole: float = walk["seconds"]
        var now: float = minf(walk["elapsed"]+clampf(delta,0.0,Timing.MAX_STEP),whole)
        walk["elapsed"] = now
        # Gathers speed, keeps it and slows down.
        var line: Curve3D = walk["line"]
        var length: float = line.get_baked_length()
        var speed: float = length/(whole-SPEED_UP)
        var done: float = speed*(now-SPEED_UP*0.5)
        if now < SPEED_UP:
            done = speed*now*now*0.5/SPEED_UP
        elif now > whole-SPEED_UP:
            done = length-speed*(whole-now)*(whole-now)*0.5/SPEED_UP
        var prop: Node3D = walk["prop"]
        prop.position = line.sample_baked(done)
        var model: Node3D = prop.get_child(0)
        var step: Vector3 = line.sample_baked(minf(done+0.1,length))-line.sample_baked(maxf(done-0.1,0.0))
        model.rotation.y = lerp_angle(lerp_angle(walk["from"],_yaw(Vector2(step.x,step.z)),smoothstep(0.0,SPEED_UP,now)),
            walk["to"],smoothstep(whole-SPEED_UP,whole,now))
        Civil.pose(model,done,minf(minf(now,whole-now)/SPEED_UP,1.0))
        if now >= whole:
            walks.remove_at(i)
            if prop.has_meta("mission_prop_leaving"):
                prop.free()
            else:
                prop.set_meta("mission_motion_active",false)
    if walks.is_empty():
        parent.remove_meta(WALKS)
