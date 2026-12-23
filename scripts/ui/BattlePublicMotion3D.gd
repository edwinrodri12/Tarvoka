extends RefCounted

# Consume only public presentation cues, on the same clock as TouchBoard.
# The specialised naval, aircraft, G11 and G13 drivers keep ownership.
const Route = preload("res://scripts/ui/BattleRouteMotion.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")
const ROLES := ["line","scout","bulwark","piercer","artillery","assault",
    "engineer","apc","ifv","tank","spg","sam","ew","logistics","uav_recon","fpv","attack_heli"]
var _active := {}
# Edwin (S23 Ultra, 20-dic): rocket launchers, mobile AA, boats, ships, drones
# and aircraft slid to their new cell still facing their old direction. Their
# own drivers (G11, G13, patrol, A03/A04/A06, M02-M08) own position and pose,
# so here they only get their hull turned to face the destination, kept
# after the move. All these models point their bow along -Z, like the tank.
const HEADING_ONLY := ["mlrs","mobile_aa","patrol","loitering","ucav",
    "transport_heli","fighter","bomber","missile_boat","corvette","frigate",
    "destroyer","submarine","landing_ship","usv"]
# Frames a finished turn is re-applied: drivers that restore their start yaw
# when they stop (patrol, M02, M06) may finish after the public cue.
const HOLD_FRAMES := 150
# Drivers that already fly or drive the whole confirmed move themselves
# (straight from origin to destination, so the hull faces the destination).
# The other heading-only drivers translate a one-cell move only and keep a
# longer move "in place" at its destination (they do not know the route),
# so those units jumped there (Edwin, S23, 21-dic: "no giran"). For them
# the model follows the public route cell by cell, facing each leg.
const DRIVER_ROUTE := ["mlrs","mobile_aa","fighter","bomber"]
var _yaws := {}
var _hold := {}
# id -> {"model": Node3D, "rest": Vector3, "yaw": float} while a route slides.
var _slides := {}
# Placements written after every node's _process this frame, so a driver
# that rewrites its in-place destination cannot undo the route position.
var _placements: Array = []
var _flush_queued := false
# R2: last publicly presented heading per unit id. Survives scene rebuilds
# (reset) so a unit keeps facing where it last moved; visual only, never
# saved and only fed by cues the viewer was allowed to see.
var _headings := {}

func reset() -> void:
    _active.clear()
    _hold.clear()
    _slides.clear()
    _placements.clear()

func clear_headings() -> void:
    _headings.clear()
    _yaws.clear()

# Keyed per viewer: hot-seat sides never inherit each other's sightings.
func _side(viewer: int) -> Dictionary:
    if not _headings.has(viewer):
        _headings[viewer] = {}
    return _headings[viewer]

func _yaw_side(viewer: int) -> Dictionary:
    if not _yaws.has(viewer):
        _yaws[viewer] = {}
    return _yaws[viewer]

func yaw_of(viewer: int, id: String) -> Variant:
    return _yaw_side(viewer).get(id, null)

func heading_of(viewer: int, id: String) -> Vector2i:
    return _side(viewer).get(id, Vector2i.ZERO)

static func _infantry(art: String) -> bool:
    return Terrain.Models.InfantryFamily.supports(art)

# Deployment default: face the far side of the map along the long axis.
static func default_heading(cell: Vector2i, dims: Vector2i) -> Vector2i:
    if dims.x >= dims.y:
        return Vector2i.RIGHT if cell.x * 2 < dims.x else Vector2i.LEFT
    return Vector2i.DOWN if cell.y * 2 < dims.y else Vector2i.UP

# Vehicles turn the whole model (rigs aim turrets relative to it). Infantry
# rigs turn their own soldier node, so the root stays unrotated for them.
static func apply_rest_heading(model: Node3D, art: String, heading: Vector2i) -> void:
    if not is_instance_valid(model) or heading == Vector2i.ZERO:
        return
    if _infantry(art):
        Terrain.Models.pose_model(art, model, "idle", 0.0, heading)
    else:
        model.rotation_degrees.y = TankRig.heading_yaw(heading)

# Called after every scene build: persisted heading, else deployment default.
func apply_headings(scene: Node3D, dims: Vector2i, viewer: int) -> int:
    var applied := 0
    if not is_instance_valid(scene):
        return applied
    for child in scene.get_children():
        if not child is Node3D or not str(child.name).begins_with("Unidad3D_"):
            continue
        var role: String = str(child.get_meta("tarvoka_logical_role", ""))
        var cell: Variant = child.get_meta("cell", Vector2i(-9999, -9999))
        var id: String = str(child.name).substr("Unidad3D_".length())
        if role in HEADING_ONLY and cell is Vector2i:
            var yaw: Variant = _yaw_side(viewer).get(id, null)
            if yaw is float:
                (child as Node3D).rotation.y = yaw
                applied += 1
            continue
        if role not in ROLES or not cell is Vector2i:
            continue
        var heading: Vector2i = _side(viewer).get(id, default_heading(cell, dims))
        apply_rest_heading(child, Terrain.tactical_art_role(role), heading)
        applied += 1
    return applied

func _actor(scene: Node3D, id: String, cell: Vector2i, role: String) -> Node3D:
    if role not in ROLES or id.is_empty():
        return null
    var model: Node3D = _active[id].model if _active.has(id) else scene.get_node_or_null(NodePath("Unidad3D_"+id)) as Node3D
    if not is_instance_valid(model) or model.get_parent()!=scene or model.name!="Unidad3D_"+id:
        return null
    if model.get_meta("cell", Vector2i(-9999, -9999))!=cell or model.get_meta("tarvoka_logical_role","")!=role:
        return null
    if not _active.has(id):
        model.set_meta(Terrain.TOUCHED,true)
        # The finished carrier and launcher remember where they first posed.
        for rest in ["tarvoka_apc_v1_rest","tarvoka_g11_rest_position","tarvoka_g11_rest_yaw"]:
            if model.has_meta(rest):
                model.remove_meta(rest)
        _active[id] = {"model":model,"rest":model.transform,"art":Terrain.tactical_art_role(role)}
    return model

func _ground(cells: Dictionary, cell: Vector2i) -> Vector3:
    return Terrain.world_at(cell)+Vector3.UP*Terrain.height_at(cells,cell)

func step(scene: Node3D, cells: Dictionary, board: Control, viewer: int) -> void:
    if board.motion_effects.is_empty() and board.combat_effects.is_empty() and _active.is_empty() and _hold.is_empty() and _slides.is_empty():
        return
    var seen := {}
    var sliding := {}
    for cue in board.motion_effects:
        if cue.get("viewer")!=viewer or not cue.has("path"):
            continue
        var id: String = cue.id
        if cue.get("role") in HEADING_ONLY:
            if _turn_toward(scene,cells,cue,viewer):
                sliding[id] = true
            continue
        var model := _actor(scene,id,cue.to,cue.role)
        if model==null or model.get_meta("faction")!=cue.side:
            continue
        var point := Route.sample(cue)
        var rest: Transform3D = _active[id].rest
        model.transform = rest
        Terrain.Models.pose_model(_active[id].art,model,"move",point.phase,point.heading)
        if point.heading != Vector2i.ZERO:
            _side(viewer)[id] = point.heading
            if not _infantry(_active[id].art):
                model.rotation_degrees.y = TankRig.heading_yaw(point.heading)
        var pos := _ground(cells,point.a).lerp(_ground(cells,point.b),point.alpha)
        model.position = rest.origin+pos-_ground(cells,cue.to)
        seen[id] = true
    for cue in board.combat_effects:
        if cue.get("viewer")!=viewer or not cue.has("actor_id"):
            continue
        var phase := clampf(float(cue.elapsed)/board.COMBAT_EFFECT_SECONDS,0.0,1.0)
        for hit in [false,true]:
            if hit and (phase<0.45 or cue.damage<=0):
                continue
            var id: String = cue.target_id if hit else cue.actor_id
            var model := _actor(scene,id,cue.target if hit else cue.origin,cue.defender_role if hit else cue.attacker_role)
            if model==null:
                continue
            var rest: Transform3D = _active[id].rest
            model.transform = rest
            var direction: Vector2i = Vector2i.UP if hit else cue.target-cue.origin
            Terrain.Models.pose_model(_active[id].art,model,"hit" if hit else "attack",(phase-0.45)/0.55 if hit else phase,direction)
            model.position = rest.origin
            if not hit and direction != Vector2i.ZERO and _infantry(_active[id].art):
                # Soldiers keep facing their target; vehicles keep the hull.
                _side(viewer)[id] = direction
            seen[id] = true
    # A finished slide lands exactly on its destination and keeps facing
    # the last leg (held for drivers that restore their start yaw).
    for id in _slides.keys():
        if sliding.has(id):
            continue
        var slide: Dictionary = _slides[id]
        _slides.erase(id)
        if is_instance_valid(slide.model) and slide.model.get_parent() == scene:
            _place(slide.model, slide.rest, slide.yaw)
            _hold[id] = {"model":slide.model,"yaw":slide.yaw,"frames":HOLD_FRAMES}
    for id in _hold.keys():
        var held: Dictionary = _hold[id]
        if not is_instance_valid(held.model) or held.model.get_parent()!=scene or held.frames<=0:
            _hold.erase(id)
            continue
        _place(held.model, held.model.position, held.yaw, false)
        held.frames -= 1
    for id in _active.keys():
        if not seen.has(id):
            var actor: Dictionary = _active[id]
            if is_instance_valid(actor.model):
                Terrain.Models.restore_model_pose(actor.art,actor.model)
                actor.model.transform = actor.rest
                apply_rest_heading(actor.model, actor.art, _side(viewer).get(id, Vector2i.ZERO))
                # A soldier whose animation ended is back to its built state
                # (test_unit_model_reuse), and soldiers are the expensive
                # models: the next scene may carry it over. Cut short by a
                # rebuild, it never gets here and is built again.
                if _infantry(actor.art):
                    actor.model.remove_meta(Terrain.TOUCHED)
            _active.erase(id)

static func _yaw_for(step: Vector2i) -> float:
    return atan2(-float(step.x),-float(step.y))

# Visual only, public cues only. A one-cell move (and every move of the
# DRIVER_ROUTE roles) is translated by the unit's own driver: the hull turns
# toward the destination. A longer move follows the public route here, cell
# by cell, facing each leg. Returns true while it slides the model.
func _turn_toward(scene: Node3D, cells: Dictionary, cue: Dictionary, viewer: int) -> bool:
    var id: String = str(cue.get("id",""))
    var to: Variant = cue.get("to")
    var from: Variant = cue.get("from")
    if id.is_empty() or not to is Vector2i or not from is Vector2i or to == from:
        return false
    var model := scene.get_node_or_null(NodePath("Unidad3D_"+id)) as Node3D
    if model == null or model.get_meta("cell", Vector2i(-9999, -9999)) != to or model.get_meta("faction",-1) != cue.get("side") or model.get_meta("tarvoka_logical_role","") != cue.get("role"):
        return false
    model.set_meta(Terrain.TOUCHED,true)
    var path: Array = cue.get("path", [])
    var slide: bool = path.size() > 2 and cue.get("role") not in DRIVER_ROUTE
    if not slide:
        var yaw: float = _yaw_for(to - from)
        model.rotation.y = yaw
        _yaw_side(viewer)[id] = yaw
        _hold[id] = {"model":model,"yaw":yaw,"frames":HOLD_FRAMES}
        return false
    var last_leg: Vector2i = Vector2i(path[path.size()-1]) - Vector2i(path[path.size()-2])
    var final_yaw: float = _yaw_for(last_leg)
    if not _slides.has(id) or _slides[id].model != model:
        _slides[id] = {"model":model,"rest":model.position,"yaw":final_yaw}
    _hold.erase(id)
    var point := Route.sample(cue)
    var heading: Vector2i = point.heading if point.heading != Vector2i.ZERO else last_leg
    var rest: Vector3 = _slides[id].rest
    var pos: Vector3 = rest + _ground(cells,point.a).lerp(_ground(cells,point.b),point.alpha) - _ground(cells,to)
    _place(model, pos, _yaw_for(heading))
    _yaw_side(viewer)[id] = final_yaw
    return true

# Queue a placement for the end of this frame (after every driver ran).
func _place(model: Node3D, pos: Vector3, yaw: float, move: bool = true) -> void:
    if move:
        model.position = pos
    model.rotation.y = yaw
    _placements.append([model, pos, yaw, move])
    if not _flush_queued:
        _flush_queued = true
        _flush_placements.call_deferred()

func _flush_placements() -> void:
    _flush_queued = false
    for item in _placements:
        var model: Variant = item[0]
        if is_instance_valid(model):
            if item[3]:
                (model as Node3D).position = item[1]
            (model as Node3D).rotation.y = item[2]
    _placements.clear()
