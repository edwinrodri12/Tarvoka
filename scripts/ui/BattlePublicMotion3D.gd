extends RefCounted

# Consume only public presentation cues, on the same clock as TouchBoard.
# The specialised naval, aircraft, G11 and G13 drivers keep ownership.
const Route = preload("res://scripts/ui/BattleRouteMotion.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")
const ROLES := ["line","scout","bulwark","piercer","artillery","assault",
    "engineer","apc","ifv","tank","spg","sam","ew","logistics","uav_recon","fpv","attack_heli"]
var _active := {}
# R2: last publicly presented heading per unit id. Survives scene rebuilds
# (reset) so a unit keeps facing where it last moved; visual only, never
# saved and only fed by cues the viewer was allowed to see.
var _headings := {}

func reset() -> void:
    _active.clear()

func clear_headings() -> void:
    _headings.clear()

# Keyed per viewer: hot-seat sides never inherit each other's sightings.
func _side(viewer: int) -> Dictionary:
    if not _headings.has(viewer):
        _headings[viewer] = {}
    return _headings[viewer]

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
        var cell: Variant = child.get_meta("cell", null)
        if role not in ROLES or not cell is Vector2i:
            continue
        var id: String = str(child.name).substr("Unidad3D_".length())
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
    if model.get_meta("cell",null)!=cell or model.get_meta("tarvoka_logical_role","")!=role:
        return null
    if not _active.has(id):
        _active[id] = {"model":model,"rest":model.transform,"art":Terrain.tactical_art_role(role)}
    return model

func _ground(cells: Dictionary, cell: Vector2i) -> Vector3:
    return Terrain.world_at(cell)+Vector3.UP*Terrain.height_at(cells,cell)

func step(scene: Node3D, cells: Dictionary, board: Control, viewer: int) -> void:
    if board.motion_effects.is_empty() and board.combat_effects.is_empty() and _active.is_empty():
        return
    var seen := {}
    for cue in board.motion_effects:
        if cue.get("viewer")!=viewer or not cue.has("path"):
            continue
        var id: String = cue.id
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
    for id in _active.keys():
        if not seen.has(id):
            var actor: Dictionary = _active[id]
            if is_instance_valid(actor.model):
                Terrain.Models.restore_model_pose(actor.art,actor.model)
                actor.model.transform = actor.rest
                apply_rest_heading(actor.model, actor.art, _side(viewer).get(id, Vector2i.ZERO))
            _active.erase(id)
