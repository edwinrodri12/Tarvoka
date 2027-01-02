extends Node3D
## Bounded, visual-only pulse at a confirmed public A08 attack target.
## No projectile path is inferred, no splash damage or new combat state.
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Anchor=preload("res://scripts/ui/A08PayloadAnchor.gd")
const FxArt=preload("res://scripts/ui/A08PayloadFxArt.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Domains=preload("res://scripts/core/Domains.gd")
const CONTROLLER:String="A08_ImpactoObjetivo"
const PULSE_TIME:float=0.20
const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
var _sfx_lease:=SfxLease.new()
const MAX_SURFACE_HEIGHT:float=Terrain.CELL*1.5
const CLEARANCE:float=0.24
var _delay:float=0.0
var _elapsed:float=0.0
var _shown:bool=false
var _origin:Vector2i
var _target:Vector2i
var _viewer:int=-1
var _flash:MeshInstance3D
var _smoke:MeshInstance3D

static func _public(cells:Dictionary,cell:Vector2i) -> bool:
    var tile:Variant=cells.get(cell)
    return tile is Dictionary and bool(tile.get("seen",false)) and bool(tile.get("visible",false))

static func _unique(state:Dictionary,id:String) -> Dictionary:
    var found:Dictionary={}
    for unit in state.get("units",[]):
        if unit is Dictionary and unit.get("id")==id:
            if not found.is_empty():
                return {}
            found=unit
    return found

# Exact synchronous player commit, not a prediction or a second engine call.
static func capture_player(events:Array[Dictionary],order:Dictionary,before:Dictionary,after:Dictionary,scene:Node3D,viewer:int) -> Dictionary:
    if viewer not in [0,1] or order.get("kind")!="attack" or events.size()!=1 or not is_instance_valid(scene) or scene.get_meta("viewer",-1)!=viewer:
        return {}
    var event:Dictionary=events[0]
    var result:Variant=event.get("result")
    if event.get("kind")!="attack" or not result is Dictionary or result.get("valid")!=true or not result.get("state") is Dictionary or result["state"]!=after:
        return {}
    var source:Variant=order.get("unit_id")
    var target:Variant=order.get("target_id")
    if not source is String or not target is String or source.is_empty() or target.is_empty() or source==target or event.get("unit_id")!=source or result.get("attacker_id")!=source or result.get("defender_id")!=target:
        return {}
    if before.get("terrain")!=after.get("terrain") or before.get("faction")!=viewer or after.get("faction")!=viewer:
        return {}
    var old_source:Dictionary=_unique(before,source)
    var new_source:Dictionary=_unique(after,source)
    var old_target:Dictionary=_unique(before,target)
    var new_target:Dictionary=_unique(after,target)
    if old_source.get("role")!="bomber" or new_source.get("role")!="bomber" or old_source.get("faction")!=viewer or new_source.get("faction")!=viewer or old_target.get("faction")!=1-viewer or new_target.get("faction")!=1-viewer:
        return {}
    var origin:Variant=old_source.get("pos")
    var cell:Variant=old_target.get("pos")
    if not origin is Vector2i or not cell is Vector2i or origin==cell or new_source.get("pos")!=origin or new_target.get("pos")!=cell or order.get("cell")!=cell:
        return {}
    if not old_source.get("hp") is int or not new_source.get("hp") is int or old_source["hp"]<=0 or new_source["hp"]<=0:
        return {}
    if not old_target.get("hp") is int or not new_target.get("hp") is int or not result.get("damage") is int:
        return {}
    var loss:int=old_target["hp"]-new_target["hp"]
    if loss<=0 or new_target["hp"]<0 or loss>int(result["damage"]):
        return {}
    var domain:String=Domains.domain(old_target)
    if domain not in ["ground","naval"] or Domains.domain(new_target)!=domain:
        return {}
    for state in [before,after]:
        var visible_cells:Dictionary=Visibility.visible_cells(state,viewer)
        if not visible_cells.has(origin) or not visible_cells.has(cell):
            return {}
    var actor:=scene.get_node_or_null("Unidad3D_"+source) as Node3D
    if not Art.has_model(actor) or not actor.visible or actor.get_meta("cell")!=origin or actor.get_meta("faction",-1)!=viewer:
        return {}
    var anchor:Dictionary=Anchor.capture(scene,target,cell,1-viewer,viewer)
    if anchor.is_empty():
        return {}
    anchor["after_hp"]=new_target["hp"]
    return {"source":source,"origin":origin,"target":cell,"domain":domain,"viewer":viewer,"target_anchor":anchor}

static func start(scene:Node3D,source_id:String,origin:Vector2i,target:Vector2i,domain:String,primary_time:float,anchor:Dictionary,source_side:int=1,viewer:int=0) -> Node3D:
    if not is_instance_valid(scene) or scene.is_queued_for_deletion() or not bool(scene.get_meta("visual_only",false)) or viewer not in [0,1] or source_side not in [0,1] or scene.get_meta("viewer",-1)!=viewer:
        return null
    if scene.has_node(CONTROLLER) or source_id.is_empty() or origin==target or domain not in ["ground","naval"] or not is_finite(primary_time) or primary_time<=0.0 or primary_time>(1.10 if source_side==viewer else 0.60):
        return null
    var cells:Variant=scene.get_meta("public_cells",{})
    if not cells is Dictionary or not _public(cells,origin) or not _public(cells,target):
        return null
    var actor:=scene.get_node_or_null("Unidad3D_"+source_id) as Node3D
    if not Art.has_model(actor) or actor.is_queued_for_deletion() or not actor.visible or actor.get_meta("cell")!=origin or actor.get_meta("faction",-1)!=source_side or actor.get_meta("tarvoka_a08_live_action","")!="attack":
        return null
    if not anchor.get("id") is String or anchor["id"].is_empty() or anchor.get("cell")!=target or anchor.get("side")!=1-source_side or anchor.get("viewer")!=viewer or not anchor.get("after_hp") is int or anchor["after_hp"]<0:
        return null
    if not (anchor.get("top") is float or anchor.get("top") is int) or not is_finite(float(anchor["top"])):
        return null
    var top:float=float(anchor["top"])
    var target_model:=scene.get_node_or_null("Unidad3D_"+anchor["id"]) as Node3D
    if anchor["after_hp"]>0:
        var current:Dictionary=Anchor.capture(scene,anchor["id"],target,1-source_side,viewer)
        if current.is_empty():
            return null
        top=maxf(top,float(current["top"]))
    elif target_model!=null:
        return null
    var ground:float=Terrain.model_surface_y(cells,target)
    if top<ground-0.25 or top>ground+MAX_SURFACE_HEIGHT:
        return null
    var effect:Node3D=load("res://scripts/ui/A08PayloadImpact3D.gd").new()
    effect.name=CONTROLLER
    effect.set_meta("visual_only",true)
    effect.set_meta("tarvoka_a08_payload_effect",true)
    var at:Vector2=anchor.get("at",Vector2(target)*Terrain.CELL)
    effect.position=Vector3(at.x,top+CLEARANCE,at.y)
    scene.add_child(effect)
    effect.call("_configure",primary_time*0.5,origin,target,viewer)
    return effect

func _configure(delay:float,origin:Vector2i,target:Vector2i,viewer:int) -> void:
    _delay=delay
    _origin=origin
    _target=target
    _viewer=viewer
    _flash=_part("Destello",FxArt.flash_mesh(),true)
    _smoke=_part("Humo",FxArt.smoke_mesh(),false)
    visible=false
    set_process(true)

func _part(label:String,mesh:Mesh,flash:bool) -> MeshInstance3D:
    var part:=MeshInstance3D.new()
    part.name=label
    part.mesh=mesh
    part.material_override=FxArt.material(flash)
    part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(part)
    return part

func _still_public() -> bool:
    var scene:=get_parent() as Node3D
    if not is_instance_valid(scene) or scene.is_queued_for_deletion() or not scene.is_inside_tree() or not bool(scene.get_meta("visual_only",false)) or scene.get_meta("viewer",-1)!=_viewer:
        return false
    var cells:Variant=scene.get_meta("public_cells",{})
    return cells is Dictionary and _public(cells,_origin) and _public(cells,_target)

func bind_confirmed_sfx(audio: Node,owner: Control) -> void:
    if not _shown and _still_public():
        _sfx_lease.bind(audio,owner)

func _exit_tree() -> void:
    _sfx_lease.cancel()

func _retire() -> void:
    _sfx_lease.cancel()
    visible=false
    set_process(false)
    queue_free()

func advance(delta:float,preserve_first_visible_frame:bool=false) -> void:
    if not is_finite(delta) or delta<0.0 or is_queued_for_deletion():
        return
    if not _still_public():
        _retire()
        return
    _elapsed+=delta
    if _elapsed<_delay:
        return
    var t:float=clampf((_elapsed-_delay)/PULSE_TIME,0.0,1.0)
    if t>=1.0:
        _retire()
        return
    # A delayed Android frame can skip the whole flash phase while the
    # pulse is still active. Render one early pose on that first frame,
    # but retain real elapsed time and NEVER extend the expiry deadline.
    if preserve_first_visible_frame and not _shown:
        t=minf(t,0.25)
    var first_frame: bool=not _shown
    _shown=true
    visible=true
    _flash.visible=t<0.55
    _flash.scale=Vector3.ONE*maxf(0.01,0.52*(0.75+1.2*t)*(1.0-t))
    _smoke.visible=t>0.08
    # Hold a recognizable three-lobe silhouette through the smoke-only
    # phase, then collapse it inside the original 0.20 s pulse deadline.
    var cloud:float=smoothstep(0.08,0.42,t)*(1.0-smoothstep(0.78,1.0,t))
    _smoke.position=Vector3.UP*(0.09+0.22*t)
    _smoke.scale=Vector3.ONE*maxf(0.01,0.42*cloud)
    # Publish the actual visible pose before emitting audio; an expired or
    # smoke-only first frame must not invent a flash that was never shown.
    if first_frame and _flash.is_visible_in_tree():
        _sfx_lease.cue("explosion_light",-11.0)

func _process(delta:float) -> void:
    advance(delta,true)
