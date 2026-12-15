extends Node
class_name TarvokaM04BattleMotionV1

# Presentation only. Receipts must be validated against a committed order
# before calling these methods. The current scene is the only actor source.
const Art=preload("res://scripts/ui/M04FrigateV1.gd")
const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
const MOVE_TIME:=.85
const HIT_TIME:=.65
const RETIRE_TIME:=1.70
const FIRE_TIME:=0.55
const AMBIENT_INTERVAL:=0.125
const AMBIENT_BATCH:=8
const MAX_ACTIVE:=4
const MAX_RETIRED:=2
var cell_span:float=0.0
var _active:Dictionary={}
var _retired:Array[Dictionary]=[]
var _fires:Dictionary={}
var _ambient:Array[Node3D]=[]
var _ambient_elapsed:float=0.0
var _ambient_cursor:int=0
var _clock:float=0.0
static var _flash_mesh:SphereMesh
static var _flash_mat:StandardMaterial3D

static func damage_stage(hp:int)->int:
    return 0 if hp>=13 else (1 if hp>=9 else (2 if hp>=5 else 3))

static func visible_water(scene:Node3D,cell:Variant)->bool:
    if not is_instance_valid(scene) or not bool(scene.get_meta("visual_only",false)) or scene.get_meta("viewer",-1) not in [0,1] or not cell is Vector2i:
        return false
    var cells:Dictionary=scene.get_meta("public_cells",{})
    var tile:Dictionary=cells.get(cell,{})
    return tile.get("kind")=="water" and tile.get("seen")==true and tile.get("visible")==true

static func _released_art(scene:Node3D,model:Node3D)->bool:
    var lod:int=int(model.get_meta("m04_lod",-1))
    var revision:String=str(model.get_meta("m04_art_revision",""))
    if lod in [6,8]:
        return revision==Art.REVISION
    # Full art is accepted ONLY from the actual high-quality battle factory,
    # not from detached Studio inspection or mismatched revision metadata.
    return lod==13 and revision==Art.INSPECTION_REVISION and bool(scene.get_meta("render_stats",{}).get("high_quality",false)) and bool(model.get_meta("tarvoka_high_quality_requested",false))

static func public_model(scene:Node3D,id:String)->Node3D:
    if not is_instance_valid(scene) or id.is_empty():
        return null
    # No wildcard or NodePath interpretation of an authoritative unit ID.
    for child in scene.get_children():
        if not child is Node3D or str(child.name)!="Unidad3D_"+id:
            continue
        var model:Node3D=child
        if model.is_queued_for_deletion() or not model.visible or model.get_meta("faction",-1) not in [0,1] or model.get_meta("tarvoka_m04_game_role","")!="frigate" or not _released_art(scene,model) or model.get_meta("m04_damage",-1) not in [0,1,2,3] or not model.has_meta("cell") or not visible_water(scene,model.get_meta("cell")):
            return null
        for p in ["Buque","Buque/Impact","Buque/Sensor","Buque/Damage/Smoke","Buque/Damage/Flame","Wake"]:
            if not model.get_node_or_null(p) is Node3D:
                return null
        return model
    return null

func _scene()->Node3D:
    return get_parent() as Node3D

func _ready()->void:
    var scene:=_scene()
    if scene!=null:
        for child in scene.get_children():
            if child is Node3D and child.get_meta("tarvoka_m04_game_role","")=="frigate" and child.get_meta("m04_damage",-1)==3 and public_model(scene,str(child.name).trim_prefix("Unidad3D_"))==child:
                _ambient.append(child)
    _refresh()

func _refresh()->void:
    set_process(not _active.is_empty() or not _retired.is_empty() or not _fires.is_empty() or not _ambient.is_empty())

func _owned(model:Variant)->bool:
    return is_instance_valid(model) and model is Node3D and model.get_parent()==_scene() and not model.is_queued_for_deletion()

func play_move(id:String,origin:Vector2i,from_position:Vector3,observed_enemy:bool)->bool:
    var scene:Node3D=_scene()
    var model:Node3D=public_model(scene,id)
    if model==null or _active.has(id) or _fires.has(id) or _active.size()>=MAX_ACTIVE or not is_finite(cell_span) or cell_span<=0.0 or not from_position.is_finite() or not visible_water(scene,origin):
        return false
    var viewer:int=scene.get_meta("viewer")
    if model.get_meta("faction")!=(1-viewer if observed_enemy else viewer):
        return false
    var target:Vector2i=model.get_meta("cell")
    var step:Vector2i=target-origin
    if step==Vector2i.ZERO:
        return false
    var end:Vector3=model.position
    var expected:Vector3=end-Vector3(float(step.x)*cell_span,0,float(step.y)*cell_span)
    var adjacent:bool=absi(step.x)+absi(step.y)==1
    if not expected.is_equal_approx(from_position) or (observed_enemy and not adjacent):
        return false
    _active[id]={"kind":"move","model":model,"start":expected if adjacent else end,"end":end,"yaw":model.rotation.y,"origin":origin,"elapsed":0.0}
    model.position=_active[id]["start"]
    model.rotation.y=atan2(-float(step.x),-float(step.y))
    Art.animate_motion(model,0.0,true)
    Art.animate(model,0.0)
    _refresh()
    return true

func play_hit(id:String,heavy:bool)->bool:
    var model:Node3D=public_model(_scene(),id)
    if model==null or _active.has(id) or _active.size()>=MAX_ACTIVE:
        return false
    _active[id]={"kind":"hit","model":model,"elapsed":0.0,"heavy":heavy}
    Art.animate_impact(model,0.0,heavy)
    _refresh()
    return true

# Local stylized pulse only; no projectile or hidden target trajectory.
func play_fire(id:String)->bool:
    var model:Node3D=public_model(_scene(),id)
    if model==null or _fires.has(id) or _fires.size()>=MAX_ACTIVE or (_active.has(id) and _active[id]["kind"]=="move"):
        return false
    var body:=model.get_node("Buque") as Node3D
    if body.has_node("M04_DestelloConfirmado"):
        return false
    if _flash_mesh==null:
        _flash_mesh=SphereMesh.new()
        _flash_mesh.radius=0.13
        _flash_mesh.height=0.26
        _flash_mesh.radial_segments=6
        _flash_mesh.rings=3
        _flash_mat=StandardMaterial3D.new()
        _flash_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        _flash_mat.albedo_color=Color("#ffcb64")
    var flash:=MeshInstance3D.new()
    flash.name="M04_DestelloConfirmado"
    flash.mesh=_flash_mesh
    flash.material_override=_flash_mat
    flash.position=Vector3(0,0.50,-1.32)
    flash.scale=Vector3.ONE*0.55
    body.add_child(flash)
    _fires[id]={"model":model,"flash":flash,"elapsed":0.0}
    _refresh()
    return true

func _stop_fire(id:String)->void:
    if not _fires.has(id):
        return
    var flash:Variant=_fires[id]["flash"]
    if is_instance_valid(flash):
        flash.free()
    _fires.erase(id)

func bind_confirmed_move_sfx(id:String,audio:Node,owner:Control)->void:
    if not _active.has(id):return
    var e:Dictionary=_active[id]
    if e["kind"]!="move" or e.has("sfx") or float(e["elapsed"])!=0.0 or public_model(_scene(),id)!=e["model"]:return
    var lease:=SfxLease.new()
    if lease.bind(audio,owner):e["sfx"]=lease

func bind_confirmed_hit_sfx(id:String,audio:Node,owner:Control,cue:String)->void:
    if not _active.has(id) or cue.is_empty():return
    var e:Dictionary=_active[id]
    if e["kind"]!="hit" or e.has("sfx") or float(e["elapsed"])!=0.0 or public_model(_scene(),id)!=e["model"]:return
    var lease:=SfxLease.new()
    if lease.bind(audio,owner):
        e["sfx"]=lease
        e["cue"]=cue

func bind_confirmed_wreck_sfx(model:Node3D,audio:Node,owner:Control)->void:
    for e in _retired:
        if e["model"]==model and float(e["elapsed"])==0.0 and not e.has("sfx") and _owned(model) and visible_water(_scene(),e["cell"]):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):e["sfx"]=lease
            return

func _stop(id:String)->void:
    if not _active.has(id):
        return
    var e:Dictionary=_active[id]
    SfxLease.cancel_record(e)
    if _owned(e["model"]):
        var model:Node3D=e["model"]
        if e["kind"]=="move":
            model.position=e["end"]
            model.rotation.y=e["yaw"]
            Art.animate_motion(model,0.0,false)
            Art.animate(model,0.0)
        else:
            Art.animate_impact(model,1.0,e["heavy"])
    _active.erase(id)

# Extract only an already-public actor after the receipt checked its exact
# defeat. It becomes a non-selectable, local cosmetic node.
func take_retired(id:String)->Dictionary:
    var scene:Node3D=_scene()
    var model:Node3D=public_model(scene,id)
    if model==null:
        return {}
    var cell:Vector2i=model.get_meta("cell")
    var faction:int=model.get_meta("faction")
    var viewer:int=scene.get_meta("viewer")
    _stop(id)
    _stop_fire(id)
    _ambient.erase(model)
    scene.remove_child(model)
    model.name="EfectoHundimientoM04_"+id
    for key in ["cell","faction","selected","visual_layer","tarvoka_m04_game_role","tarvoka_m04_visual_faction"]:
        if model.has_meta(key):
            model.remove_meta(key)
    model.set_meta("m04_retired_visual",true)
    _sink(model,0.0)
    _refresh()
    return {"model":model,"id":id,"cell":cell,"faction":faction,"viewer":viewer,"elapsed":0.0}

func adopt_retired(entry:Dictionary)->bool:
    var scene:Node3D=_scene()
    var model:Variant=entry.get("model")
    if scene==null or not is_instance_valid(model) or not model is Node3D or model.get_parent()!=null or model.is_queued_for_deletion() or _retired.size()>=MAX_RETIRED:
        return false
    var id:Variant=entry.get("id")
    var cell:Variant=entry.get("cell")
    if not id is String or id.is_empty() or not cell is Vector2i or entry.get("viewer")!=scene.get_meta("viewer") or entry.get("faction") not in [0,1] or not visible_water(scene,cell):
        return false
    if model.get_meta("m04_retired_visual",false)!=true or str(model.name)!="EfectoHundimientoM04_"+id or not model.has_node("Buque/Impact") or model.get_meta("m04_damage",-1)!=4:
        return false
    for child in scene.get_children():
        if str(child.name) in ["Unidad3D_"+id,str(model.name)]:
            return false
    for key in ["cell","faction","selected","visual_layer","tarvoka_m04_game_role"]:
        if model.has_meta(key):
            return false
    if not is_finite(cell_span) or cell_span<=0 or not model.position.is_finite() or not Vector2(model.position.x,model.position.z).is_equal_approx(Vector2(cell)*cell_span):
        return false
    var raw_elapsed:Variant=entry.get("elapsed",0.0)
    if not (raw_elapsed is float or raw_elapsed is int) or not is_finite(float(raw_elapsed)) or float(raw_elapsed)<0.0 or float(raw_elapsed)>=RETIRE_TIME:
        return false
    scene.add_child(model)
    var elapsed:float=float(entry.get("elapsed",0.0))
    _sink(model,elapsed/RETIRE_TIME)
    var adopted:Dictionary={"model":model,"id":id,"cell":cell,"faction":entry["faction"],"viewer":entry["viewer"],"elapsed":elapsed}
    if entry.has("sfx"):adopted["sfx"]=entry["sfx"]
    _retired.append(adopted)
    _refresh()
    return true

# A normal scene refresh may occur while an already confirmed cosmetic
# retirement is playing. Transfer only the same public node and phase.
func take_retired_for_refresh()->Array[Dictionary]:
    var result:Array[Dictionary]=[]
    for e in _retired:
        var model:Variant=e["model"]
        if not _owned(model):
            SfxLease.cancel_record(e)
            continue
        _scene().remove_child(model)
        if visible_water(_scene(),e["cell"]):
            result.append(e.duplicate())
        else:
            SfxLease.cancel_record(e)
            model.free()
    _retired.clear()
    _refresh()
    return result

func cancel_all()->void:
    for id in _active.keys():
        _stop(id)
    for id in _fires.keys():
        _stop_fire(id)
    _ambient.clear()
    for entry in _retired:
        SfxLease.cancel_record(entry)
        if _owned(entry["model"]):
            entry["model"].queue_free()
    _retired.clear()
    _refresh()

func _exit_tree()->void:
    cancel_all()

# The retired root stays at its public cell; only the cosmetic hull sinks.
static func _sink(model:Node3D,phase:float)->void:
    Art.set_damage(model,4)
    var body:=model.get_node("Buque") as Node3D
    var t:float=smoothstep(0.0,1.0,clampf(phase,0.0,1.0))
    body.position.y=-1.65*t
    body.rotation.z=0.30*t

func _process(delta:float)->void:
    if not is_finite(delta) or delta<=0.0:
        return
    _clock=fposmod(_clock+fposmod(delta,TAU),TAU)
    for id in _active.keys():
        var e:Dictionary=_active[id]
        if public_model(_scene(),id)!=e["model"] or (e["kind"]=="move" and not visible_water(_scene(),e["origin"])):
            _stop(id)
            continue
        var duration:float=MOVE_TIME if e["kind"]=="move" else HIT_TIME
        var elapsed:float=minf(duration,float(e["elapsed"])+delta)
        if float(e["elapsed"])==0.0 and elapsed>=duration:
            elapsed=duration*.5
        e["elapsed"]=elapsed
        var t:float=elapsed/duration
        var model:Node3D=e["model"]
        if e["kind"]=="move":
            model.position=e["start"].lerp(e["end"],smoothstep(0.0,1.0,t))
            Art.animate_motion(model,t*TAU,true)
            Art.animate(model,t*TAU)
            if e.has("sfx"):
                if not bool(e.get("sfx_started",false)) and t<1.0:
                    e["sfx_started"]=true
                    e["sfx"].loop("ship_heavy",-20.0,MOVE_TIME-elapsed)
                e["sfx"].live()
        else:
            Art.animate_impact(model,t,e["heavy"])
            if e.has("sfx") and t<1.0 and (model.get_node("Buque/Impact") as Node3D).is_visible_in_tree():
                e["sfx"].once_at(t,0.0001,str(e["cue"]),-13.0)
        if t>=1.0:
            _stop(id)
    for id in _fires.keys():
        var e:Dictionary=_fires[id]
        if public_model(_scene(),id)!=e["model"] or not is_instance_valid(e["flash"]):
            _stop_fire(id)
            continue
        var elapsed:float=minf(FIRE_TIME,float(e["elapsed"])+delta)
        if float(e["elapsed"])==0.0 and elapsed>=FIRE_TIME:
            elapsed=FIRE_TIME*0.25
        e["elapsed"]=elapsed
        var phase:float=elapsed/FIRE_TIME
        var flash:MeshInstance3D=e["flash"]
        flash.visible=phase<0.65
        flash.scale=Vector3.ONE*(0.55+sin(PI*phase)*0.85)
        if phase>=1.0:
            _stop_fire(id)
    for i in range(_retired.size()-1,-1,-1):
        var e:Dictionary=_retired[i]
        var model:Variant=e["model"]
        if not _owned(model):
            SfxLease.cancel_record(e)
            _retired.remove_at(i)
            continue
        if not visible_water(_scene(),e["cell"]):
            SfxLease.cancel_record(e)
            model.queue_free()
            _retired.remove_at(i)
            continue
        var elapsed:float=minf(RETIRE_TIME,float(e["elapsed"])+delta)
        if float(e["elapsed"])==0.0 and elapsed>=RETIRE_TIME:
            elapsed=RETIRE_TIME*.5
        e["elapsed"]=elapsed
        var t:float=elapsed/RETIRE_TIME
        _sink(model,t)
        if e.has("sfx"):
            e["sfx"].fire_if_visible(model,NodePath("Buque/Damage/Flame"),maxf(0.0,RETIRE_TIME-elapsed) if t<0.75 else 0.0)
            e["sfx"].once_at(t,0.24,"sinking_hull",-15.0)
        if t>=1.0:
            SfxLease.cancel_record(e)
            model.queue_free()
            _retired.remove_at(i)
    _ambient_elapsed=minf(AMBIENT_INTERVAL,_ambient_elapsed+delta)
    if _ambient_elapsed>=AMBIENT_INTERVAL:
        _ambient_elapsed=0.0
        for i in range(mini(AMBIENT_BATCH,_ambient.size())):
            if _ambient.is_empty():
                break
            _ambient_cursor=posmod(_ambient_cursor,_ambient.size())
            var model:Node3D=_ambient[_ambient_cursor]
            if not is_instance_valid(model) or not _owned(model) or public_model(_scene(),str(model.name).trim_prefix("Unidad3D_"))!=model:
                _ambient.remove_at(_ambient_cursor)
                continue
            Art.animate(model,_clock)
            _ambient_cursor+=1
    _refresh()
