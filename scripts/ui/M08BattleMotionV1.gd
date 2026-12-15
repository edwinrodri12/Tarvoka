extends Node
class_name TarvokaM08BattleMotionV1

# Presentation only. Receipts must be validated against a committed order
# before calling these methods. The current scene is the only actor source.
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
# Exact released tactical and high-quality battle identities; do not
# accept an arbitrary inspection model or loosen receipt/fog checks.
const TACTICAL_REVISION:="1.3"
const MOVE_TIME:=.85
const HIT_TIME:=.65
const RETIRE_TIME:=1.20
const HIT_SFX_MARKER:=.20
const SINK_SFX_MARKER:=.20
const MAX_ACTIVE:=4
const MAX_RETIRED:=2
var cell_span:float=0.0
var _active:Dictionary={}
var _retired:Array[Dictionary]=[]

static func visible_water(scene:Node3D,cell:Variant)->bool:
    if not is_instance_valid(scene) or not bool(scene.get_meta("visual_only",false)) or scene.get_meta("viewer",-1) not in [0,1] or not cell is Vector2i:
        return false
    var cells:Dictionary=scene.get_meta("public_cells",{})
    var tile:Dictionary=cells.get(cell,{})
    return tile.get("kind")=="water" and tile.get("seen")==true and tile.get("visible")==true

static func _released_art(scene:Node3D,model:Node3D)->bool:
    var lod:int=int(model.get_meta("m08_lod",-1))
    var revision:String=str(model.get_meta("m08_art_revision",""))
    if lod in [6,8]:
        return revision==TACTICAL_REVISION
    # Full art is accepted ONLY from the actual high-quality battle factory,
    # not from detached Studio inspection or mismatched revision metadata.
    return lod==13 and revision=="1.7" and bool(scene.get_meta("render_stats",{}).get("high_quality",false)) and bool(model.get_meta("tarvoka_high_quality_requested",false))

static func public_model(scene:Node3D,id:String)->Node3D:
    if not is_instance_valid(scene) or id.is_empty():
        return null
    # No wildcard or NodePath interpretation of an authoritative unit ID.
    for child in scene.get_children():
        if not child is Node3D or str(child.name)!="Unidad3D_"+id:
            continue
        var model:Node3D=child
        if model.is_queued_for_deletion() or not model.visible or model.get_meta("faction",-1) not in [0,1] or model.get_meta("tarvoka_m08_game_role","")!="usv" or not _released_art(scene,model) or model.get_meta("m08_damage",-1) not in [0,1,2,3] or not model.has_meta("cell") or not visible_water(scene,model.get_meta("cell")):
            return null
        for p in ["Buque","Buque/Impacto","Buque/SensorGiratorio","Buque/Propulsor_-1/Rotor","Buque/Propulsor_1/Rotor","Buque/Dano/Humo","Buque/Dano/Fuego","Estela"]:
            if not model.get_node_or_null(p) is Node3D:
                return null
        return model
    return null

func _scene()->Node3D:
    return get_parent() as Node3D

func _ready()->void:
    _refresh()

func _refresh()->void:
    set_process(not _active.is_empty() or not _retired.is_empty())

func _owned(model:Variant)->bool:
    return is_instance_valid(model) and model is Node3D and model.get_parent()==_scene() and not model.is_queued_for_deletion()

func play_move(id:String,origin:Vector2i,from_position:Vector3,observed_enemy:bool)->bool:
    var scene:Node3D=_scene()
    var model:Node3D=public_model(scene,id)
    if model==null or _active.has(id) or _active.size()>=MAX_ACTIVE or not is_finite(cell_span) or cell_span<=0.0 or not from_position.is_finite() or not visible_water(scene,origin):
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
    Art.pose(model,"move",0.0)
    _refresh()
    return true

func bind_confirmed_move_sfx(id:String,audio:Node,owner:Control)->void:
    var entry:Dictionary=_active.get(id,{})
    if entry.get("kind")!="move" or entry.has("sfx") or float(entry.get("elapsed",-1.0))!=0.0 or public_model(_scene(),id)!=entry.get("model"):
        return
    var lease:=SfxLease.new()
    if lease.bind(audio,owner):
        entry["sfx"]=lease

func play_hit(id:String)->bool:
    var model:Node3D=public_model(_scene(),id)
    if model==null or _active.has(id) or _active.size()>=MAX_ACTIVE:
        return false
    _active[id]={"kind":"hit","model":model,"elapsed":0.0}
    Art.pose_impact(model,0.0)
    _refresh()
    return true

func bind_confirmed_hit_sfx(id:String,audio:Node,owner:Control,cue:String)->void:
    var entry:Dictionary=_active.get(id,{})
    if cue.is_empty() or entry.get("kind")!="hit" or entry.has("sfx") or float(entry.get("elapsed",-1.0))!=0.0 or public_model(_scene(),id)!=entry.get("model"):
        return
    var lease:=SfxLease.new()
    if lease.bind(audio,owner):
        entry["sfx"]=lease
        entry["sfx_cue"]=cue

func bind_confirmed_wreck_sfx(model:Node3D,audio:Node,owner:Control)->void:
    for entry in _retired:
        if entry.get("model")==model and not entry.get("consumed",true) and float(entry.get("elapsed",-1.0))==0.0 and not entry.has("sfx") and _owned(model) and visible_water(_scene(),entry.get("cell")):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                entry["sfx"]=lease
            return

func _advance_hit_audio(entry:Dictionary,model:Node3D,phase:float,remaining:float)->void:
    if not entry.has("sfx"):
        return
    var lease=entry["sfx"]
    if not model.is_visible_in_tree():
        lease.cancel()
        return
    if not lease.live() or phase>=1.0:
        return
    var flash:=model.get_node_or_null("Buque/Impacto") as Node3D
    if flash!=null and flash.is_visible_in_tree():
        lease.once_at(phase,HIT_SFX_MARKER,str(entry["sfx_cue"]),-12.0)
    if phase>=.20:
        lease.fire_if_visible(model,NodePath("Buque/Dano/Fuego"),remaining)

func _advance_sink_audio(entry:Dictionary,model:Node3D,phase:float,remaining:float)->void:
    if not entry.has("sfx"):
        return
    var lease=entry["sfx"]
    if not model.is_visible_in_tree():
        lease.cancel()
        return
    if not lease.live() or phase>=1.0:
        return
    var ship:=model.get_node_or_null("Buque") as Node3D
    if ship!=null and ship.is_visible_in_tree():
        lease.once_at(phase,SINK_SFX_MARKER,"sinking_hull",-14.0)
        if phase<.75:
            lease.fire_if_visible(model,NodePath("Buque/Dano/Fuego"),minf(remaining,RETIRE_TIME*(.75-phase)))
        else:
            lease.stop_fire()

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
            Art.pose(model,"idle",0.0)
        else:
            Art.pose_impact(model,1.0)
    _active.erase(id)

# Extract only an already-public actor after the receipt checked its exact
# defeat/consumption. It becomes a non-selectable, local cosmetic node.
func take_retired(id:String,consumed:bool)->Dictionary:
    var scene:Node3D=_scene()
    var model:Node3D=public_model(scene,id)
    if model==null:
        return {}
    var cell:Vector2i=model.get_meta("cell")
    var faction:int=model.get_meta("faction")
    var viewer:int=scene.get_meta("viewer")
    _stop(id)
    scene.remove_child(model)
    model.name="EfectoRetiroM08_"+id
    for key in ["cell","faction","selected","visual_layer","tarvoka_m08_game_role","tarvoka_m08_visual_faction"]:
        if model.has_meta(key):
            model.remove_meta(key)
    model.set_meta("m08_retired_visual",true)
    Art.pose(model,"idle",0.0)
    return {"model":model,"id":id,"cell":cell,"faction":faction,"viewer":viewer,"consumed":consumed}

func adopt_retired(entry:Dictionary)->bool:
    var scene:Node3D=_scene()
    var model:Variant=entry.get("model")
    if scene==null or not is_instance_valid(model) or not model is Node3D or model.get_parent()!=null or model.is_queued_for_deletion() or _retired.size()>=MAX_RETIRED:
        return false
    var id:Variant=entry.get("id")
    var cell:Variant=entry.get("cell")
    if not id is String or id.is_empty() or not cell is Vector2i or not entry.get("consumed") is bool or entry.get("viewer")!=scene.get_meta("viewer") or entry.get("faction") not in [0,1] or not visible_water(scene,cell):
        return false
    if model.get_meta("m08_retired_visual",false)!=true or str(model.name)!="EfectoRetiroM08_"+id or not model.has_node("Buque/Impacto"):
        return false
    for child in scene.get_children():
        if str(child.name) in ["Unidad3D_"+id,str(model.name)]:
            return false
    for key in ["cell","faction","selected","visual_layer","tarvoka_m08_game_role"]:
        if model.has_meta(key):
            return false
    if not is_finite(cell_span) or cell_span<=0 or not model.position.is_finite() or not Vector2(model.position.x,model.position.z).is_equal_approx(Vector2(cell)*cell_span):
        return false
    var raw_elapsed:Variant=entry.get("elapsed",0.0)
    if not (raw_elapsed is float or raw_elapsed is int) or not is_finite(float(raw_elapsed)) or float(raw_elapsed)<0.0 or float(raw_elapsed)>=RETIRE_TIME:
        return false
    scene.add_child(model)
    # Consumed drone: only a short retirement at its original public cell,
    # not a fabricated incoming hit or trajectory. Defeat: authored sinking.
    var elapsed:float=float(entry.get("elapsed",0.0))
    if not entry["consumed"]:
        Art.set_damage(model,4,elapsed/RETIRE_TIME)
    var adopted:Dictionary={"model":model,"id":id,"cell":cell,"faction":entry["faction"],"viewer":entry["viewer"],"consumed":entry["consumed"],"elapsed":elapsed}
    if not entry["consumed"] and entry.has("sfx"):
        adopted["sfx"]=entry["sfx"]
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
    for entry in _retired:
        SfxLease.cancel_record(entry)
        if _owned(entry["model"]):
            entry["model"].queue_free()
    _retired.clear()
    _refresh()

func _exit_tree()->void:
    cancel_all()

func _process(delta:float)->void:
    if not is_finite(delta) or delta<=0.0:
        return
    for id in _active.keys():
        var e:Dictionary=_active[id]
        if public_model(_scene(),id)!=e["model"] or (e["kind"]=="move" and not visible_water(_scene(),e["origin"])):
            _stop(id)
            continue
        var duration:float=MOVE_TIME if e["kind"]=="move" else HIT_TIME
        var elapsed:float=minf(duration,float(e["elapsed"])+delta)
        if elapsed>=duration:
            var pending_hit:bool=e["kind"]=="hit" and e.has("sfx") and float(e["elapsed"])<duration*HIT_SFX_MARKER and e["sfx"].live()
            if float(e["elapsed"])==0.0 or pending_hit:
                elapsed=duration*.5
        e["elapsed"]=elapsed
        var t:float=elapsed/duration
        var model:Node3D=e["model"]
        if e["kind"]=="move":
            model.position=e["start"].lerp(e["end"],smoothstep(0.0,1.0,t))
            Art.pose(model,"move",t)
            if e.has("sfx") and not bool(e.get("sfx_started",false)) and t<1.0:
                var wake:=model.get_node_or_null("Estela") as Node3D
                if wake!=null and wake.is_visible_in_tree():
                    e["sfx_started"]=true
                    e["sfx"].loop("boat_light",-20.0,maxf(0.0,MOVE_TIME-elapsed))
        else:
            Art.pose_impact(model,t)
            _advance_hit_audio(e,model,t,maxf(0.0,HIT_TIME-elapsed))
        if t>=1.0:
            _stop(id)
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
        if elapsed>=RETIRE_TIME:
            var pending_sink:bool=not e["consumed"] and e.has("sfx") and float(e["elapsed"])<RETIRE_TIME*SINK_SFX_MARKER and e["sfx"].live()
            if float(e["elapsed"])==0.0 or pending_sink:
                elapsed=RETIRE_TIME*.5
        e["elapsed"]=elapsed
        var t:float=elapsed/RETIRE_TIME
        if e["consumed"]:
            # No impact flash and no new damage claim. Retire the old model
            # at its original cell using a simple visual scale transition.
            var ship:=model.get_node("Buque") as Node3D
            ship.scale=Vector3.ONE*(1.0-smoothstep(0.0,1.0,t))
        else:
            Art.set_damage(model,4,t)
            _advance_sink_audio(e,model,t,maxf(0.0,RETIRE_TIME-elapsed))
        if t>=1.0:
            SfxLease.cancel_record(e)
            model.queue_free()
            _retired.remove_at(i)
    _refresh()
