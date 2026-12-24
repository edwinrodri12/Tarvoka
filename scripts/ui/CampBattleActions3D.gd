extends Node3D
class_name TarvokaCampBattleActions3D

# Isolated visual playback for a committed structural order. The caller
# captures a PUBLIC target before rebuilding the scene, then supplies the
# real Session result to the controller of the rebuilt visual-only scene.
# No battle dictionaries are edited and no gameplay actor is manufactured.
const Art=preload("res://scripts/ui/CampModels3DV1.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const DEPLOY_TIME:float=0.85
const HIT_TIME:float=0.55
const DESTROY_TIME:float=1.25
const MAX_ACTIVE:int=2
const FLAG:String="tarvoka_camp_action_visual"
var _active:Array[Dictionary]=[]
var _sphere:SphereMesh
var _flash:StandardMaterial3D
var _smoke:StandardMaterial3D

func _ready()->void:
    set_process(not _active.is_empty())

static func _camp_at(state:Dictionary,cell:Vector2i)->Dictionary:
    var result:Dictionary={}
    if not state.get("camps",[]) is Array:
        return result
    for camp in state.get("camps",[]):
        if not camp is Dictionary or not camp.get("pos") is Vector2i or camp["pos"]!=cell:
            continue
        if not result.is_empty():
            return {}
        result=camp
    return result

static func _public_tile(scene:Node,cell:Vector2i,viewer:int)->bool:
    if not is_instance_valid(scene) or not bool(scene.get_meta("visual_only",false)) or scene.get_meta("viewer",-1)!=viewer:
        return false
    var cells:Variant=scene.get_meta("public_cells",{})
    if not cells is Dictionary:
        return false
    var tile:Variant=cells.get(cell,{})
    return tile is Dictionary and bool(tile.get("seen",false)) and bool(tile.get("visible",false))

static func _public_model(scene:Node,cell:Vector2i,kind:String,owner:int,viewer:int)->Node3D:
    if not _public_tile(scene,cell,viewer):
        return null
    var name:String="CampamentoTactico_%s_%d_%d" % [kind,cell.x,cell.y]
    var model:Node3D=scene.get_node_or_null(name) as Node3D
    if not is_instance_valid(model) or model.is_queued_for_deletion():
        return null
    if not bool(model.get_meta("camp_native_battle",false)) or model.get_meta("owner_public",-1)!=owner or model.get_meta("battle_cell")!=cell:
        return null
    if model.get_meta("camp_kind","")!=kind or int(model.get_meta("visual_lod",0)) not in [8,13]:
        return null
    return model

static func _visible(state:Dictionary,cell:Vector2i,viewer:int)->bool:
    return viewer in [0,1] and (not Visibility.enabled(state) or Visibility.visible_cells(state,viewer).has(cell))

# Capture only position and footprint from an existing public battle
# mesh, never a private origin, hidden HP or an unbuilt camp.
static func capture_public_target(scene:Node,before:Dictionary,cell:Vector2i,viewer:int)->Dictionary:
    if not _visible(before,cell,viewer):
        return {}
    var camp:Dictionary=_camp_at(before,cell)
    if camp.is_empty() or not camp.get("kind") is String or not camp.get("owner") is int:
        return {}
    var model:Node3D=_public_model(scene,cell,camp["kind"],camp["owner"],viewer)
    if model==null:
        return {}
    var footprint:Variant=model.get_meta("camp_visual_footprint")
    if not footprint is Vector2 or not footprint.is_finite() or footprint.x<=0.0 or footprint.y<=0.0 or not model.position.is_finite():
        return {}
    return {"cell":cell,"kind":camp["kind"],"owner":camp["owner"],"viewer":viewer,
        "position":model.position,"footprint":footprint}

func active_count()->int:
    return _active.size()

# No caller-provided timing, cost or damage is used to decide a game
# action. Validate the structural transition against the real result,
# then play only an effect at the public target.
func play_committed(action:String,before:Dictionary,result:Dictionary,viewer:int,prior_public:Dictionary={})->bool:
    var scene:Node=get_parent()
    if not is_instance_valid(scene) or not bool(scene.get_meta("visual_only",false)):
        return false
    if viewer not in [0,1] or not result.get("valid",false) or not result.get("state") is Dictionary:
        return false
    if not result.get("camp_pos") is Vector2i or not result.get("camp_kind") is String:
        return false
    var cell:Vector2i=result["camp_pos"]
    var kind:String=result["camp_kind"]
    if kind not in Art.CAMPS or not _public_tile(scene,cell,viewer):
        return false
    var after:Dictionary=result["state"]
    var old:Dictionary=_camp_at(before,cell)
    var current:Dictionary=_camp_at(after,cell)
    if action=="deploy_camp":
        if not old.is_empty() or current.is_empty() or current.get("kind")!=kind or not current.get("owner") is int:
            return false
        if current["owner"]!=before.get("faction",-1) or not _visible(after,cell,viewer):
            return false
        var deployed:Node3D=_public_model(scene,cell,kind,current["owner"],viewer)
        if deployed==null:
            return false
        # Replaying an event replaces its existing entry, not its mesh.
        _remove_target(cell)
        _make_room()
        if not Art.pose_deploy(deployed,0.0):
            Art.pose_deploy(deployed,1.0)
            return false
        deployed.set_meta(FLAG,true)
        _active.append({"cell":cell,"kind":"deploy","model":deployed,"elapsed":0.0,"duration":DEPLOY_TIME})
        set_process(true)
        return true
    if action!="attack_camp" or old.is_empty() or old.get("kind")!=kind or not _visible(before,cell,viewer):
        return false
    if not old.get("owner") is int or not old.get("hp") is int or old["hp"]<=0:
        return false
    if not prior_public.get("viewer") is int or prior_public["viewer"]!=viewer or not prior_public.get("cell") is Vector2i or prior_public["cell"]!=cell or prior_public.get("kind")!=kind or prior_public.get("owner")!=old["owner"]:
        return false
    if not prior_public.get("position") is Vector3 or not prior_public.get("footprint") is Vector2:
        return false
    var remaining:int=0
    if not current.is_empty():
        if current.get("kind")!=kind or current.get("owner")!=old["owner"] or not current.get("hp") is int:
            return false
        remaining=current["hp"]
    var damage:int=old["hp"]-remaining
    if damage<=0 or remaining<0 or result.get("damage")!=damage or result.get("remaining_hp")!=remaining or result.get("destroyed")!=(remaining==0):
        return false
    if remaining>0 and _public_model(scene,cell,kind,old["owner"],viewer)==null:
        return false
    if remaining==0 and not current.is_empty():
        return false
    var footprint:Vector2=prior_public["footprint"]
    if not footprint.is_finite() or footprint.x<=0.0 or footprint.y<=0.0:
        return false
    var position:Vector3=prior_public["position"]
    if not position.is_finite():
        return false
    _remove_target(cell)
    _make_room()
    _resources()
    var burst:=Node3D.new()
    burst.name="CampImpactoVisual"
    burst.set_meta(FLAG,true)
    burst.set_meta("visual_only",true)
    burst.set_meta("structural_damage",damage)
    burst.set_meta("destroyed",remaining==0)
    burst.position=position+Vector3(0.0,0.18,0.0)
    add_child(burst)
    var flash:MeshInstance3D=_particle(burst,"Destello",_flash)
    var smoke:MeshInstance3D=_particle(burst,"Humo",_smoke)
    var radius:float=clampf(minf(footprint.x,footprint.y)*0.46,0.10,0.60)
    _active.append({"cell":cell,"kind":"impact","effect":burst,"flash":flash,
        "smoke":smoke,"radius":radius,"elapsed":0.0,
        "duration":DESTROY_TIME if remaining==0 else HIT_TIME})
    _pose(_active.back(),0.0)
    set_process(true)
    return true

func _resources()->void:
    if _sphere!=null:
        return
    _sphere=SphereMesh.new()
    _sphere.radial_segments=8
    _sphere.rings=4
    _flash=StandardMaterial3D.new()
    _flash.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    _flash.albedo_color=Color("#FFBD65")
    _smoke=StandardMaterial3D.new()
    _smoke.albedo_color=Color("#535052")
    _smoke.roughness=1.0

func _particle(parent:Node3D,label:String,material:StandardMaterial3D)->MeshInstance3D:
    var part:=MeshInstance3D.new()
    part.name=label
    part.mesh=_sphere
    part.material_override=material
    part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(part)
    return part

func _remove_target(cell:Vector2i)->void:
    for i in range(_active.size()-1,-1,-1):
        if _active[i]["cell"]==cell:
            _finish(_active[i])
            _active.remove_at(i)

func _make_room()->void:
    while _active.size()>=MAX_ACTIVE:
        _finish(_active.pop_front())

func _pose(entry:Dictionary,t:float)->void:
    if entry["kind"]=="deploy":
        var model:Variant=entry["model"]
        if is_instance_valid(model):
            Art.pose_deploy(model,smoothstep(0.0,1.0,t))
        return
    if not is_instance_valid(entry["effect"]):
        return
    var flash:MeshInstance3D=entry["flash"]
    var smoke:MeshInstance3D=entry["smoke"]
    var radius:float=entry["radius"]
    var blast:float=1.0-clampf(t*3.0,0.0,1.0)
    flash.visible=blast>0.0
    flash.scale=Vector3.ONE*maxf(0.01,radius*(0.6+1.6*t)*blast)
    smoke.visible=t>0.06
    smoke.position=Vector3.UP*(radius*(0.4+2.0*t))
    smoke.scale=Vector3.ONE*maxf(0.01,radius*(0.5+t)*(1.0-t))

func _finish(entry:Dictionary)->void:
    if entry["kind"]=="deploy":
        var model:Variant=entry["model"]
        if is_instance_valid(model):
            Art.pose_deploy(model,1.0)
            model.remove_meta(FLAG)
    elif is_instance_valid(entry["effect"]):
        var effect:Node3D=entry["effect"]
        if effect.get_parent()==self:
            remove_child(effect)
        effect.queue_free()

func advance(delta:float,preserve_first_frame:bool=false)->void:
    if not is_finite(delta) or delta<=0.0:
        return
    for i in range(_active.size()-1,-1,-1):
        var entry:Dictionary=_active[i]
        var duration:float=float(entry["duration"])
        var elapsed:float=float(entry["elapsed"])
        var next:float=elapsed+delta
        # A slow first mobile frame must not skip the entire deployment or
        # the flash phase. Bound only that first rendered step; later frames
        # (and explicit deterministic advance calls) retain normal expiry.
        if preserve_first_frame and elapsed==0.0:
            if entry["kind"]=="deploy" and next>=duration:
                next=duration*0.5
            elif entry["kind"]=="impact" and next>=duration/3.0:
                next=duration*0.15
        entry["elapsed"]=next
        var t:float=clampf(next/duration,0.0,1.0)
        if t>=1.0:
            _finish(entry)
            _active.remove_at(i)
        else:
            _pose(entry,t)
    set_process(not _active.is_empty())

func stop()->void:
    while not _active.is_empty():
        _finish(_active.pop_back())
    set_process(false)

func _process(delta:float)->void:
    advance(delta,true)
