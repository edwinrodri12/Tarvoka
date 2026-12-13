extends RefCounted
class_name TarvokaInfantryGuardIntegralReview

# Optional Studio finish: compose the existing native art layers, without
# changing the tactical factory or retaining an actor/snapshot in metadata.
const Body=preload("res://scripts/ui/InfantryGuardBodyPreset.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const Shell=preload("res://scripts/ui/InfantryGuardShellComparison.gd")
const Helmet=preload("res://scripts/ui/InfantryGuardHelmetPanelReview.gd")
const Ear=preload("res://scripts/ui/InfantryGuardEarPanelReview.gd")
const Lens=preload("res://scripts/ui/InfantryGuardVisorLaminateReview.gd")
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const Modes=preload("res://scripts/ui/InfantryGuardMaskStudioModes.gd")
const Lower=preload("res://scripts/ui/InfantryGuardIntegralMaskReview.gd")
# Only scalar ownership/selection metadata persists; no resource snapshots.
const FLAG:String="tarvoka_guard_integral_selection"
const HEAD_FLAGS:Array[String]=[Head.Curved.FLAG,Head.Ear.FLAG,Shell.Shell.FLAG,Shell.Collar.FLAG,Helmet.FLAG,Ear.FLAG,Lens.FLAG]
const HEAD_BANKS:Array[String]=[Head.BANK,Shell.BANK,Helmet.BANK,Ear.BANK,Lens.BANK]

static func eligible(actor:Node3D)->bool:
    return Body._eligible(actor) and not actor.has_meta(Jaw.FLAG) and not actor.has_meta(Mask.FLAG) and Modes.mode(actor)==0

# Check the actual layered resource chain, not just its metadata flags.
static func _head_resource_bound(actor:Node3D,part:MeshInstance3D,index:int)->bool:
    var bank:Variant=actor.get_meta(Shell.BANK if index<3 else Head.BANK,null)
    if not bank is Array or bank.size()!=(3 if index<3 else 5):return false
    var base:Variant=bank[index if index<3 else index-3]
    if not base is Dictionary or base.get("id")!=part.get_instance_id() or base.get("transform")!=part.transform or not base.get("candidate") is Mesh or not base.get("original") is Mesh or not base.get("material") is StandardMaterial3D:return false
    if index not in [0,4,5,6]:
        return part.mesh==base.get("candidate") and part.material_override==base.get("material")
    var coat:Variant
    if index==0:coat=actor.get_meta(Helmet.BANK,null)
    elif index==4:coat=actor.get_meta(Lens.BANK,null)
    else:
        var ears:Variant=actor.get_meta(Ear.BANK,null)
        if not ears is Array or ears.size()!=2:return false
        coat=ears[index-5]
    return coat is Dictionary and coat.get("id")==part.get_instance_id() and coat.get("transform")==part.transform and coat.get("mesh")==base.get("candidate") and coat.get("material")==base.get("material") and coat.get("next")==part.mesh and coat.get("coat")==part.material_override

static func evidence(actor:Node3D)->Dictionary:
    if not eligible(actor) or Body.mask(actor)!=Body.FULL:return {}
    for key in HEAD_FLAGS:
        if typeof(actor.get_meta(key,false))!=TYPE_BOOL or actor.get_meta(key,false)!=true:return {}
    for key in HEAD_BANKS:
        if not actor.has_meta(key):return {}
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):return {}
    var names:Array[String]=[Shell.LABELS[0],Shell.LABELS[1],Shell.LABELS[2],Head.LABELS[0],Head.LABELS[1],Head.LABELS[2],Head.LABELS[3],Head.LABELS[4]]
    var expected:Array[int]=[320,176,264,112,112,160,160,12]
    var rows:Array[Dictionary]=[]
    var textures:Dictionary={}
    for i in range(names.size()):
        var part:MeshInstance3D=head.get_node_or_null(NodePath(names[i])) as MeshInstance3D
        if not Head._opaque(part,head) or part.visible!=(i!=7) or part.mesh.get_faces().size()!=expected[i]*3 or not _head_resource_bound(actor,part,i):return {}
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        if i in [0,4,5,6]:
            if mat.albedo_texture==null or mat.roughness_texture==null:return {}
            if i==4:
                if not mat.clearcoat_enabled or mat.normal_enabled or mat.emission_enabled:return {}
            elif not mat.normal_enabled or mat.normal_texture==null:return {}
            for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
                if tex!=null:textures[tex.get_instance_id()]=true
        rows.append({"name":names[i],"triangles":expected[i],"visible":part.visible,"mesh":str(part.mesh.get_instance_id()),"material":str(mat.get_instance_id())})
    var body:Dictionary=Body.part_evidence(actor)
    if body.get("parts",[]).size()!=29 or body.get("unique_textures")!=39 or textures.size() not in [8,11]:return {}
    for row in body["parts"]:
        if row.get("opaque")!=true:return {}
    var result:Dictionary={"actor":str(actor.get_instance_id()),"body_mask":Body.FULL,"body_textures":39,"head_textures":textures.size(),"parts":rows}
    if actor.has_meta(Lower.FLAG):
        var lower:Dictionary=Lower.evidence(actor)
        if lower.is_empty():return {}
        result["lower_mask"]=lower
    return result

# This is a separate comparison, not the default integral geometry.
static func mask_select(actor:Node3D,enabled:bool)->bool:
    if not eligible(actor) or _saved(actor).is_empty():return false
    if enabled and evidence(actor).is_empty():return false
    return Lower.select(actor,enabled)

static func _valid_mask(value:Variant)->bool:
    return typeof(value)==TYPE_INT and value>=0 and value<=Body.FULL and ((value&(1<<6))==0 or (value&1)!=0)

static func _valid_body_receipt(actor:Node3D,value:Variant)->bool:
    return value is Dictionary and value.size()==2 and typeof(value.get("actor"))==TYPE_INT and value.get("actor")==actor.get_instance_id() and _valid_mask(value.get("mask"))

static func _saved(actor:Node3D)->Dictionary:
    if not is_instance_valid(actor) or not actor.has_meta(FLAG):return {}
    var value:Variant=actor.get_meta(FLAG)
    if not value is Dictionary or value.size()!=3 or not value.has("body") or typeof(value.get("actor"))!=TYPE_INT or value.get("actor")!=actor.get_instance_id() or not _valid_mask(value.get("mask")):return {}
    var body:Variant=value.get("body")
    if body!=null and not _valid_body_receipt(actor,body):return {}
    return value

static func _head_snapshot(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    for key in HEAD_FLAGS+HEAD_BANKS+[FLAG,Lower.FLAG,Lower.BANK]:
        if actor.has_meta(key):result[key]=actor.get_meta(key)
    return result

static func _rollback(actor:Node3D,body:Dictionary,head:Dictionary)->void:
    Body._restore(actor,body)
    for key in HEAD_FLAGS+HEAD_BANKS+[FLAG,Lower.FLAG,Lower.BANK]:
        if head.has(key):actor.set_meta(key,head[key])
        elif actor.has_meta(key):actor.remove_meta(key)

static func restore(actor:Node3D)->bool:
    if not eligible(actor):return false
    var saved:Dictionary=_saved(actor)
    if saved.is_empty() or Body.mask(actor)<0:return false
    # Refuse malformed paired geometry or flags before touching any resource.
    for key in HEAD_FLAGS:
        if actor.has_meta(key) and (typeof(actor.get_meta(key))!=TYPE_BOOL or actor.get_meta(key)!=true):return false
    if actor.has_meta(Head.Curved.FLAG)!=actor.has_meta(Head.Ear.FLAG) or actor.has_meta(Shell.Shell.FLAG)!=actor.has_meta(Shell.Collar.FLAG):return false
    if actor.has_meta(Body.FLAG) and not _valid_body_receipt(actor,actor.get_meta(Body.FLAG)):return false
    var prior:Dictionary=Body._snapshot(actor)
    var head_meta:Dictionary=_head_snapshot(actor)
    var ok:bool=true
    if actor.has_meta(Lower.FLAG):ok=Lower.select(actor,false)
    if ok and actor.has_meta(Lens.FLAG):ok=Lens.select(actor,false)
    if ok and actor.has_meta(Ear.FLAG):ok=Ear.select(actor,false)
    if ok and actor.has_meta(Helmet.FLAG):ok=Helmet.select(actor,false)
    if ok and Head.active(actor):ok=Head.select(actor,false)
    if ok and Shell.active(actor):ok=Shell.select(actor,false)
    if ok:ok=Body._apply(actor,int(saved["mask"]))
    if ok:
        for key in HEAD_FLAGS:
            if actor.has_meta(key):ok=false
    if not ok:
        _rollback(actor,prior,head_meta)
        return false
    if saved["body"]==null:
        if actor.has_meta(Body.FLAG):actor.remove_meta(Body.FLAG)
    else:actor.set_meta(Body.FLAG,(saved["body"] as Dictionary).duplicate(true))
    if actor.has_meta(Lower.BANK):actor.remove_meta(Lower.BANK)
    actor.remove_meta(FLAG)
    return true

static func apply(actor:Node3D)->bool:
    if not eligible(actor):return false
    # A manually assembled finish has no integral rollback owner. Never
    # report successful ownership or silently adopt that combination.
    if not evidence(actor).is_empty():return not _saved(actor).is_empty()
    if actor.has_meta(FLAG) or actor.has_meta(Lower.FLAG) or actor.has_meta(Lower.BANK):return false
    # Do not override a user's partially active head comparison. Warm banks
    # without flags are allowed; each existing selector validates its bank.
    for key in HEAD_FLAGS:
        if actor.has_meta(key):return false
    var mask:int=Body.mask(actor)
    if mask<0 or (actor.has_meta(Body.FLAG) and mask!=Body.FULL):return false
    var body_receipt:Variant=null
    if actor.has_meta(Body.FLAG):
        body_receipt=actor.get_meta(Body.FLAG)
        if not _valid_body_receipt(actor,body_receipt):return false
        body_receipt=(body_receipt as Dictionary).duplicate(true)
    var prior:Dictionary=Body._snapshot(actor)
    var head_meta:Dictionary=_head_snapshot(actor)
    var ok:bool=mask==Body.FULL or Body.toggle(actor)
    if ok:ok=Head.select(actor,true)
    if ok:ok=Shell.select(actor,true)
    if ok:ok=Helmet.select(actor,true)
    if ok:ok=Ear.select(actor,true)
    if ok:ok=Lens.select(actor,true)
    if ok:ok=not evidence(actor).is_empty()
    if ok:
        actor.set_meta(FLAG,{"actor":actor.get_instance_id(),"mask":mask,"body":body_receipt})
        return true
    # All selectors only swap resources on existing nodes.
    _rollback(actor,prior,head_meta)
    return false
