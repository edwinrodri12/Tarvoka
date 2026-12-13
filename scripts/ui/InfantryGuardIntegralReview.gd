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
const HEAD_FLAGS:Array[String]=[Head.Curved.FLAG,Head.Ear.FLAG,Shell.Shell.FLAG,Shell.Collar.FLAG,Helmet.FLAG,Ear.FLAG,Lens.FLAG]
const HEAD_BANKS:Array[String]=[Head.BANK,Shell.BANK,Helmet.BANK,Ear.BANK,Lens.BANK]

static func eligible(actor:Node3D)->bool:
    return Body._eligible(actor) and not actor.has_meta(Jaw.FLAG) and not actor.has_meta(Mask.FLAG) and Modes.mode(actor)==0

static func evidence(actor:Node3D)->Dictionary:
    if not eligible(actor) or Body.mask(actor)!=Body.FULL:return {}
    for key in HEAD_FLAGS:
        if actor.get_meta(key,false)!=true:return {}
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
        if not Head._opaque(part,head) or part.visible!=(i!=7) or part.mesh.get_faces().size()!=expected[i]*3:return {}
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
    if body.get("parts",[]).size()!=29 or body.get("unique_textures")!=39:return {}
    return {"actor":str(actor.get_instance_id()),"body_mask":Body.FULL,"body_textures":39,"head_textures":textures.size(),"parts":rows}

static func apply(actor:Node3D)->bool:
    if not eligible(actor):return false
    if not evidence(actor).is_empty():return true
    # Do not override a user's partially active head comparison. Warm banks
    # without flags are allowed; each existing selector validates its bank.
    for key in HEAD_FLAGS:
        if actor.has_meta(key):return false
    var mask:int=Body.mask(actor)
    if mask<0 or (actor.has_meta(Body.FLAG) and mask!=Body.FULL):return false
    var prior:Dictionary=Body._snapshot(actor)
    var head_meta:Dictionary={}
    for key in HEAD_FLAGS+HEAD_BANKS:
        if actor.has_meta(key):head_meta[key]=actor.get_meta(key)
    var ok:bool=mask==Body.FULL or Body.toggle(actor)
    if ok:ok=Head.select(actor,true)
    if ok:ok=Shell.select(actor,true)
    if ok:ok=Helmet.select(actor,true)
    if ok:ok=Ear.select(actor,true)
    if ok:ok=Lens.select(actor,true)
    if ok:ok=not evidence(actor).is_empty()
    if ok:return true
    # All component selectors only swap mesh/material resources on existing
    # nodes. Restore all live meshes and exact prior metadata on any failure.
    Body._restore(actor,prior)
    for key in HEAD_FLAGS+HEAD_BANKS:
        if head_meta.has(key):actor.set_meta(key,head_meta[key])
        elif actor.has_meta(key):actor.remove_meta(key)
    return false
