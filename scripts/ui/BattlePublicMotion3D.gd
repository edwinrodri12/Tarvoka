extends RefCounted

# Consume only public presentation cues, on the same clock as TouchBoard.
# The specialised naval, aircraft, G11 and G13 drivers keep ownership of what
# they are playing; whatever nobody plays is shown here.
const Route = preload("res://scripts/ui/BattleRouteMotion.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")
const ROLES := ["line","scout","bulwark","piercer","artillery","assault",
    "engineer","apc","ifv","tank","spg","sam","ew","logistics","uav_recon","fpv","attack_heli",
    "infantry_commando","infantry_sniper","infantry_logistic","infantry_medic"]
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
# How a driver shows that it has a model in its hands: a mark on the model or,
# from the moment that it takes the order, a list of its own.
const MARKS := {"mlrs":["tarvoka_g11_v29_live_battle_action"],"mobile_aa":["tarvoka_g13_v70_live_battle_action"],
    "fighter":["tarvoka_a07_live_action","tarvoka_a07_live_hit"],"bomber":["tarvoka_a08_live_action","tarvoka_a08_live_hit"],
    "patrol":["tarvoka_m01_live_battle_action"],"transport_heli":["tarvoka_a06_live_action"],
    "landing_ship":["m07_visual_move","m07_visual_hit"]}
const LISTS := {"corvette":["M03_AccionesBatalla",["_moves","_attacks","_hits"]],
    "frigate":["M04_AccionesBatalla",["_active","_fires"]],"usv":["M08_AccionesBatalla",["_active"]],
    "loitering":["A03_AccionesBatalla",["_effects"]],"ucav":["A04_AccionesBatalla",["_effects"]],
    "missile_boat":["M02_AccionesBatalla",["_effects"]],"submarine":["M06_AccionesBatalla",["_effects"]]}
# The board of the story has none of those drivers: there this moves, turns
# and poses every role by itself.
var carries_all := false
# Who shows each cue, settled the first time that this scene sees it: a driver
# may be done before its cue is.
var _settled := {}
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
# How each unit of the current scene stands when nobody has seen it act.
var _resting := {}

func reset() -> void:
    _active.clear()
    _hold.clear()
    _slides.clear()
    _placements.clear()
    _shaken.clear()
    _to_shake.clear()
    _resting.clear()
    _settled.clear()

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
        if role in HEADING_ONLY and cell is Vector2i and not carries_all:
            var yaw: Variant = _yaw_side(viewer).get(id, null)
            (child as Node3D).rotation.y = yaw if yaw is float else _yaw_for(default_heading(cell, dims))
            applied += 1
            continue
        if not _known(role) or not cell is Vector2i:
            continue
        var heading: Vector2i = _side(viewer).get(id, default_heading(cell, dims) if not carries_all else _facing(scene, child, cell, dims))
        _resting[id] = heading
        if carries_all:
            _side(viewer)[id] = heading
        apply_rest_heading(child, Terrain.tactical_art_role(role), heading)
        applied += 1
    return applied

# In a mission the sides may begin anywhere: everybody faces the nearest rival
# in sight, once and for all, and nobody waits with its back to the enemy.
static func _facing(scene: Node3D, model: Node3D, cell: Vector2i, dims: Vector2i) -> Vector2i:
    var way := Vector2i.ZERO
    for other in scene.get_children():
        if str(other.name).begins_with("Unidad3D_") and other.get_meta("faction") != model.get_meta("faction"):
            var gap: Vector2i = other.get_meta("cell")-cell
            if way == Vector2i.ZERO or gap.length_squared() < way.length_squared():
                way = gap
    if way == Vector2i.ZERO:
        return default_heading(cell,dims)
    return Vector2i(signi(way.x),0) if absi(way.x) >= absi(way.y) else Vector2i(0,signi(way.y))

static func _known(role: String) -> bool:
    return role in ROLES or role in HEADING_ONLY

static func _driven(scene: Node3D, id: String, role: String) -> bool:
    var model := scene.get_node_or_null(NodePath("Unidad3D_"+id)) as Node3D
    if model == null:
        return false
    for mark in MARKS.get(role,[]):
        if model.has_meta(mark):
            return true
    if LISTS.has(role):
        var driver: Node = scene.get_node_or_null(NodePath(LISTS[role][0]))
        if driver != null:
            for list in LISTS[role][1]:
                var busy: Variant = driver.get(list)
                if busy.has(id) if busy is Dictionary else busy.any(func(one: Dictionary) -> bool: return is_same(one["actor"],model)):
                    return true
    return false

# Whether this cue is shown here. "what" tells apart what one unit may be doing
# at the same time: its walk, its shot and its answer.
func _ours(scene: Node3D, id: String, role: String, cue: Dictionary, what: String) -> bool:
    if carries_all or role not in HEADING_ONLY or cue.get("told",false):
        return true
    var key: String = what+id
    if not _settled.has(key) or not is_same(_settled[key][0],cue):
        _settled[key] = [cue,not _driven(scene,id,role)]
    return _settled[key][1]

# The last heading that the player saw. Those that a driver may take over are
# also remembered as an angle.
func _face(viewer: int, id: String, role: String, heading: Vector2i) -> void:
    _side(viewer)[id] = heading
    if role in HEADING_ONLY and not carries_all:
        _yaw_side(viewer)[id] = _yaw_for(heading)

# The next picture is about to be built: whoever is still on the way, or has
# yet to fire, will stand there as if everything had been seen. "over": the
# rest goes on in the next picture, and only what has already ended counts.
func conclude(board: Control, viewer: int, over: bool = false) -> void:
    for cue in board.motion_effects:
        var path: Array = cue.get("path",[])
        if cue.get("viewer") == viewer and path.size() > 1 and path[-1] != path[-2] and (not over or float(cue["elapsed"]) >= float(cue["duration"])):
            _face(viewer,cue["id"],cue["role"],path[-1]-path[-2])
    for cue in board.combat_effects:
        if cue.get("viewer") == viewer and not cue.get("actor_id","").is_empty() and not over and _infantry(Terrain.tactical_art_role(cue["attacker_role"])):
            _side(viewer)[cue["actor_id"]] = cue["target"]-cue["origin"]

func _actor(scene: Node3D, id: String, cell: Vector2i, role: String) -> Node3D:
    if id.is_empty() or not _known(role):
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

# Stretches of one step on which somebody climbs or goes down a mountain.
const STRIDES := 5

# Where a unit is on its way. It flies straight from tile to tile; on foot or
# on wheels it follows the rock, instead of going up through the air.
static func along(scene: Node3D, cells: Dictionary, model: Node3D, point: Dictionary) -> Vector3:
    var role: String = model.get_meta("tarvoka_logical_role","")
    var from: Vector3 = Terrain.spot(cells,point.a,role)
    var to: Vector3 = Terrain.spot(cells,point.b,role)
    var here: Vector3 = from.lerp(to,point.alpha)
    var rocks: Dictionary = scene.get_meta(Terrain.StudioMountains.RELIEF,{})
    if point.a == point.b or not (rocks.has(point.a) or rocks.has(point.b)) or model.get_meta("visual_layer","") == "air":
        return here
    var stride: int = mini(int(point.alpha*STRIDES),STRIDES-1)
    var heights: Array[float] = []
    for i in [0,stride,stride+1,STRIDES]:
        var at: Vector3 = from.lerp(to,float(i)/STRIDES)
        heights.append(Terrain.surface_at(cells,rocks,at.x,at.z))
    # On top of that, what is more than ground at each end: asphalt, a yard.
    here.y = lerpf(heights[1],heights[2],point.alpha*STRIDES-stride)+lerpf(from.y-heights[0],to.y-heights[3],point.alpha)
    return here

# The kind of hit each rig can play. The rest recoil as a whole.
const EXPLOSIVE_HIT := ["tank","apc","mlrs","attack_heli"]
const PLAIN_HIT := ["uav_recon","fpv","logistics_mobile"]
# Units with no hit reaction in their own driver.
const SHAKE_ONLY := ["mlrs","mobile_aa","destroyer"]
# Recoil asked for this frame, and recoil now added to a model's position.
var _to_shake: Array = []
var _shaken: Array = []

static func hit_kind(art: String, blast: bool) -> String:
    if _infantry(art) or art in EXPLOSIVE_HIT:
        return "hit_explosive" if blast else "hit_bullet"
    return "hit" if art in PLAIN_HIT else ""

# Pushed away from the shooter, then back, with a fast fading tremble.
static func recoil(phase: float, push: Vector3, blast: bool) -> Vector3:
    var left: float = 1.0-phase
    var force: float = 0.20 if blast else 0.09
    return push*force*sin(PI*sqrt(phase)) + Vector3(sin(phase*46.0),0.45*absf(sin(phase*31.0)),cos(phase*39.0))*force*0.32*left*left

func step(scene: Node3D, cells: Dictionary, board: Control, viewer: int, feedback: Node3D = null) -> void:
    for item in _shaken:
        if is_instance_valid(item[0]):
            item[0].position -= item[1]
    _shaken.clear()
    _to_shake.clear()
    var hits: Array = feedback.hits_now() if feedback != null else []
    var strikes: Array = feedback.strikes_now() if feedback != null else []
    if hits.is_empty() and strikes.is_empty() and board.motion_effects.is_empty() and board.combat_effects.is_empty() and _active.is_empty() and _hold.is_empty() and _slides.is_empty():
        return
    var seen := {}
    var sliding := {}
    # Its tile in this scene: where its last walk ends. A soldier may get into
    # a transport and out of it, further on, in a single turn.
    var home := {}
    for cue in board.motion_effects:
        if cue.has("path"):
            home[cue.id] = cue.to
    for cue in board.motion_effects:
        if cue.get("viewer")!=viewer or not cue.has("path"):
            continue
        var id: String = cue.id
        if seen.has(id):
            continue # Its next walk begins when this one is over.
        if not _ours(scene,id,str(cue.get("role","")),cue,"walks "):
            if _turn_toward(scene,cells,cue,viewer):
                sliding[id] = true
            continue
        var model := _actor(scene,id,home[id],cue.role)
        if model==null or model.get_meta("faction")!=cue.side:
            continue
        var rest: Transform3D = _active[id].rest
        if float(cue.elapsed) < 0.0 or cue.from == cue.to:
            # Not its turn yet: it stands where it was, as it was. Somebody
            # who comes out of the fog is not there until then.
            model.transform = rest
            model.position += Terrain.spot(cells,cue.from,cue.role)-Terrain.spot(cells,home[id],cue.role)
            model.visible = float(cue.elapsed) >= 0.0 or not cue.get("enters",false)
            seen[id] = true
            continue
        if cue.get("enters",false):
            model.visible = true
        var point := Route.sample(cue)
        model.transform = rest
        Terrain.Models.pose_model(_active[id].art,model,"move",point.phase,point.heading)
        if point.heading != Vector2i.ZERO:
            _face(viewer,id,cue.role,point.heading)
            if not _infantry(_active[id].art):
                model.rotation_degrees.y = TankRig.heading_yaw(point.heading)
        model.position = rest.origin+along(scene,cells,model,point)-Terrain.spot(cells,home[id],cue.role)
        seen[id] = true
    for cue in board.combat_effects:
        if cue.get("viewer")!=viewer or not cue.has("actor_id") or float(cue.elapsed) < 0.0:
            continue
        var phase := clampf(float(cue.elapsed)/board.COMBAT_EFFECT_SECONDS,0.0,1.0)
        if _ours(scene,cue.actor_id,cue.attacker_role,cue,"fires ") and _attack(scene,cue.actor_id,cue.origin,cue.attacker_role,phase,cue.target-cue.origin,viewer):
            seen[cue.actor_id] = true
    # Everyone who is hit reacts, and a surviving defender shoots back.
    for hit in hits:
        var id: String = hit.id
        if hit.role in HEADING_ONLY and not hit.alone:
            if hit.role in SHAKE_ONLY:
                var target := scene.get_node_or_null(NodePath("Unidad3D_"+id)) as Node3D
                if target != null and target.get_meta("cell",Vector2i(-9999,-9999)) == hit.cell:
                    target.set_meta(Terrain.TOUCHED,true)
                    _to_shake.append([target,recoil(hit.phase,hit.push,hit.blast)])
                    _queue_flush()
            continue
        var model := _actor(scene,id,hit.cell,hit.role)
        if model == null:
            continue
        var rest: Transform3D = _active[id].rest
        var art: String = _active[id].art
        model.transform = rest
        var kind: String = hit_kind(art,hit.blast)
        var facing: Vector2i = _side(viewer).get(id,_resting.get(id,Vector2i.UP))
        if not kind.is_empty():
            Terrain.Models.pose_model(art,model,kind,hit.phase,facing)
            model.position = rest.origin
        model.position = rest.origin+recoil(hit.phase,hit.push,hit.blast)
        if not _infantry(art):
            model.rotation.z += (0.10 if hit.blast else 0.035)*sin(hit.phase*22.0)*(1.0-hit.phase)
        seen[id] = true
    for strike in strikes:
        if _ours(scene,strike.id,strike.role,strike.of,"answers ") and _attack(scene,strike.id,strike.cell,strike.role,strike.phase,strike.heading,viewer):
            seen[strike.id] = true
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
                actor.model.visible = true
                apply_rest_heading(actor.model, actor.art, _side(viewer).get(id, _resting.get(id, Vector2i.ZERO)))
                # A soldier whose animation ended is back to its built state
                # (test_unit_model_reuse), and soldiers are the expensive
                # models: the next scene may carry it over. Cut short by a
                # rebuild, it never gets here and is built again.
                if _infantry(actor.art):
                    actor.model.remove_meta(Terrain.TOUCHED)
            _active.erase(id)

func _attack(scene: Node3D, id: String, cell: Vector2i, role: String, phase: float, direction: Vector2i, viewer: int) -> bool:
    var model := _actor(scene,id,cell,role)
    if model == null:
        return false
    var rest: Transform3D = _active[id].rest
    model.transform = rest
    Terrain.Models.pose_model(_active[id].art,model,"attack",phase,direction)
    model.position = rest.origin
    if direction != Vector2i.ZERO and _infantry(_active[id].art):
        # Soldiers keep facing their target; vehicles keep the hull.
        _side(viewer)[id] = direction
    return true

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
        _face(viewer,id,cue.role,to - from)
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
    var pos: Vector3 = rest + along(scene,cells,model,point) - Terrain.spot(cells,to,cue.role)
    _place(model, pos, _yaw_for(heading))
    _face(viewer,id,cue.role,last_leg)
    return true

# Queue a placement for the end of this frame (after every driver ran).
func _place(model: Node3D, pos: Vector3, yaw: float, move: bool = true) -> void:
    if move:
        model.position = pos
    model.rotation.y = yaw
    _placements.append([model, pos, yaw, move])
    _queue_flush()

func _queue_flush() -> void:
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
    # On top of whatever the unit's own driver wrote this frame; taken away
    # again at the start of the next step.
    for item in _to_shake:
        if is_instance_valid(item[0]):
            item[0].position += item[1]
            _shaken.append(item)
    _to_shake.clear()
