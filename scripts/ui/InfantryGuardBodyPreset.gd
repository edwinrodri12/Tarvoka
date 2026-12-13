extends RefCounted
class_name TarvokaInfantryGuardBodyPreset

# Optional Studio-only body preset. No actor rebuild or tactical default changes.
# Each existing layer remains independently reversible. A failed transaction
# restores the exact prior mesh/material identities, transforms and bank metadata.
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Lower=preload("res://scripts/ui/InfantryGuardLowerBodyReview.gd")
const Panels=preload("res://scripts/ui/InfantryGuardShoulderPanelReview.gd")
const Soles=preload("res://scripts/ui/InfantryGuardSoleSurfaceReview.gd")
const Exterior=preload("res://scripts/ui/InfantryGuardEquipmentShellReview.gd")
const Chest=preload("res://scripts/ui/InfantryGuardChestPanelReview.gd")
const Textile=preload("res://scripts/ui/InfantryGuardPackTextileReview.gd")
const Legs=preload("res://scripts/ui/InfantryGuardLegPanelReview.gd")
const Cloth=preload("res://scripts/ui/InfantryGuardUniformTextileReview.gd")
const Knee=preload("res://scripts/ui/InfantryGuardKneeBadgeReview.gd")
const Upper=preload("res://scripts/ui/InfantryGuardBootUpperReview.gd")
const Toe=preload("res://scripts/ui/InfantryGuardToeCapReview.gd")
const Arm=preload("res://scripts/ui/InfantryGuardArmTextileReview.gd")
const FLAG:String="tarvoka_guard_body_preset"
const FLAGS:Array[String]=[Lower.FLAG,Panels.FLAG,Soles.FLAG,Exterior.FLAG,Chest.FLAG,Textile.FLAG,Legs.FLAG,Cloth.FLAG,Knee.FLAG,Upper.FLAG,Toe.FLAG,Arm.FLAG]
const BANKS:Array[String]=[Lower.BANK,Panels.BANK,Soles.BANK,Exterior.BANK,Chest.BANK,Textile.BANK,Legs.BANK,Cloth.BANK,Knee.BANK,Upper.BANK,Toe.BANK,Arm.BANK]
const FULL:int=(1<<12)-1

static func mask(actor:Node3D)->int:
    if not is_instance_valid(actor) or actor.is_queued_for_deletion():return -1
    var value:int=0
    for i in range(FLAGS.size()):
        if actor.has_meta(FLAGS[i]):
            var flag:Variant=actor.get_meta(FLAGS[i])
            if typeof(flag)!=TYPE_BOOL or not flag:return -1
            value|=1<<i
    # Legs PBR must be backed by the lower-body beveled mesh.
    if (value&(1<<6))!=0 and (value&1)==0:return -1
    return value

# Read-only exact resource inventory for the on-demand Studio entry report.
# Overlapping geometry/PBR ownership is represented by a bit mask, not
# duplicate rows. Godot 64-bit resource identities travel as strings.
static func part_evidence(actor:Node3D)->Dictionary:
    if not _eligible(actor):return {}
    var groups:Array=[Lower.PIECES.keys(),Panels.PIECES,Soles.PIECES,Exterior.PIECES+[Exterior.CONTACT],[Chest.PLATE],[Textile.BODY],Legs.PIECES,Cloth.PIECES,Knee.PIECES,Upper.PIECES,Toe.PIECES,Arm.PIECES]
    var owners:Dictionary={}
    for i in range(groups.size()):
        for label in groups[i]:owners[label]=int(owners.get(label,0))|(1<<i)
    var names:Array=owners.keys()
    names.sort()
    var rows:Array[Dictionary]=[]
    var textures:Dictionary={}
    for label in names:
        var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        if not is_instance_valid(part) or part.mesh==null or not part.visible or not part.material_override is StandardMaterial3D:return {}
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        var maps:Array[String]=[]
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            var identity:String=str(tex.get_instance_id()) if is_instance_valid(tex) else ""
            maps.append(identity)
            if not identity.is_empty():textures[identity]=true
        var bounds:AABB=part.mesh.get_aabb()
        rows.append({"name":label,"owner_mask":owners[label],"id":str(part.get_instance_id()),"mesh":str(part.mesh.get_instance_id()),"material":str(mat.get_instance_id()),"maps":maps,"normal_enabled":mat.normal_enabled,"opaque":mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a>=.999,"triangles":int(part.mesh.get_faces().size()/3),"position":[part.position.x,part.position.y,part.position.z],"size":[bounds.size.x,bounds.size.y,bounds.size.z],"color":[mat.albedo_color.r,mat.albedo_color.g,mat.albedo_color.b,mat.albedo_color.a]})
    return {"actor":str(actor.get_instance_id()),"mask":mask(actor),"parts":rows,"unique_textures":textures.size()}

static func _eligible(actor:Node3D)->bool:
    return is_instance_valid(actor) and not actor.is_queued_for_deletion() and str(actor.get_meta("tarvoka_infantry_role",""))=="line" and int(actor.get_meta("tarvoka_infantry_lod",0))==8 and actor.get_meta(Grip.FLAG,false)==true and actor.get_meta(Face.FLAG,false)==true

# Cheap read-only structural guard for the selected battle owner's fast path.
# This is not a substitute for each layer's full validation when retiring.
# Do not touch textures, geometry, transforms or flags during a repeated click.
static func _owner_part(actor:Node3D,row:Variant,old_key:String,new_key:String,label:String)->MeshInstance3D:
    if not row is Dictionary or typeof(row.get("id"))!=TYPE_INT or int(row["id"])<=0:return null
    var part:MeshInstance3D=instance_from_id(int(row["id"])) as MeshInstance3D
    if not is_instance_valid(part) or part.is_queued_for_deletion() or not actor.is_ancestor_of(part) or str(part.name)!=label or not part.visible:return null
    if not row.get(old_key) is Mesh or not row.get(new_key) is Mesh or not row.get("material") is Material:return null
    return part

static func cold_owner_bank_shape(actor:Node3D)->bool:
    if not _eligible(actor) or mask(actor)!=FULL or not actor.has_meta(FLAG):return false
    var saved:Variant=actor.get_meta(FLAG)
    if not saved is Dictionary or typeof(saved.get("actor"))!=TYPE_INT or saved.get("actor")!=actor.get_instance_id() or typeof(saved.get("mask"))!=TYPE_INT or saved.get("mask")!=0:return false
    var groups:Array=[Lower.PIECES.keys(),Panels.PIECES,Soles.PIECES,Exterior.PIECES,[Chest.PLATE],[Textile.BODY],Legs.PIECES,Cloth.PIECES,Knee.PIECES,Upper.PIECES,Toe.PIECES,Arm.PIECES]
    var lower_rows:Dictionary={}
    for i in range(BANKS.size()):
        if not actor.has_meta(BANKS[i]):return false
        var bank:Variant=actor.get_meta(BANKS[i])
        var rows:Variant
        if i==0:
            rows=bank
        elif not bank is Dictionary:
            return false
        elif i in [4,5]:
            rows=[bank]
        else:
            rows=bank.get("rows")
        if not rows is Array or rows.size()!=groups[i].size():return false
        var seen:Dictionary={}
        for j in range(rows.size()):
            var row:Variant=rows[j]
            if not row is Dictionary:return false
            var label:String=str(row.get("label","")) if i==0 else str(groups[i][j])
            if not groups[i].has(label) or seen.has(label):return false
            seen[label]=true
            var part:MeshInstance3D=_owner_part(actor,row,"original" if i==0 else "mesh","candidate" if i==0 else "next",label)
            if part==null:return false
            if i==0:
                lower_rows[label]=row
                # Leg panels cover four lower meshes; their source must
                # still be the exact bevel and original material in this bank.
                if Legs.PIECES.has(label):continue
                if part.mesh!=row["candidate"] or part.material_override!=row["material"]:return false
            else:
                if part.mesh!=row["next"]:return false
                if i in [8,10]:
                    if part.material_override!=row["material"]:return false
                else:
                    if not row.get("coat") is Material or part.material_override!=row["coat"]:return false
                if i==6:
                    if not lower_rows.has(label):return false
                    var lower:Dictionary=lower_rows[label]
                    if row["mesh"]!=lower["candidate"] or row["material"]!=lower["material"]:return false
        if i==3:
            var contact:Variant=bank.get("contact")
            var part:MeshInstance3D=_owner_part(actor,contact,"mesh","mesh",Exterior.CONTACT)
            if part==null or not contact.get("coat") is Material or part.mesh!=contact["mesh"] or part.material_override!=contact["coat"]:return false
    return true

# The detached tactical selection owns these banks exclusively. If its
# owner marker is missing, never mistake a live or warm bank for a clean actor.
static func has_review_state(actor:Node3D)->bool:
    if not is_instance_valid(actor):return false
    if actor.has_meta(FLAG):return true
    for key in FLAGS+BANKS:
        if actor.has_meta(key):return true
    return false

# Human-readable status is derived from actual actor metadata, never the
# last clicked button. Keep the saved combination separate from live state.
static func layer_count(value:int)->int:
    if value<0 or value>FULL:return -1
    var count:int=0
    for i in range(FLAGS.size()):
        if (value&(1<<i))!=0:count+=1
    return count

static func status_text(actor:Node3D)->String:
    if not _eligible(actor):return "Acabados · activa protección facial"
    var live:int=mask(actor)
    if live<0:return "Acabados · estado no válido"
    var current:String="Acabados: %d/%d"%[layer_count(live),FLAGS.size()]
    if not actor.has_meta(FLAG):return current+" · selección libre"
    var saved:Variant=actor.get_meta(FLAG)
    if not saved is Dictionary or typeof(saved.get("actor"))!=TYPE_INT or saved.get("actor")!=actor.get_instance_id() or typeof(saved.get("mask"))!=TYPE_INT:return current+" · restauración no válida"
    var prior:int=int(saved["mask"])
    if prior<0 or prior>FULL or ((prior&(1<<6))!=0 and (prior&1)==0):return current+" · restauración no válida"
    return current+" · restaurar %d"%layer_count(prior)

static func _snapshot(actor:Node3D)->Dictionary:
    var rows:Array[Dictionary]=[]
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var p:MeshInstance3D=node as MeshInstance3D
        rows.append({"part":p,"mesh":p.mesh,"material":p.material_override,"transform":p.transform,"visible":p.visible})
    var meta:Dictionary={}
    for key in FLAGS+BANKS+[FLAG]:
        if actor.has_meta(key):meta[key]=actor.get_meta(key)
    return {"parts":rows,"meta":meta}

static func _restore(actor:Node3D,snapshot:Dictionary)->void:
    for row in snapshot["parts"]:
        var p:MeshInstance3D=row["part"] as MeshInstance3D
        if not is_instance_valid(p):continue
        p.mesh=row["mesh"]
        p.material_override=row["material"]
        p.transform=row["transform"]
        p.visible=row["visible"]
    for key in FLAGS+BANKS+[FLAG]:
        if snapshot["meta"].has(key):actor.set_meta(key,snapshot["meta"][key])
        elif actor.has_meta(key):actor.remove_meta(key)

static func _set_layer(actor:Node3D,index:int,on:bool)->bool:
    match index:
        0:return Lower.select(actor,on)
        1:return Panels.select(actor,on)
        2:return Soles.select(actor,on)
        3:return Exterior.select(actor,on)
        4:return Chest.select(actor,on)
        5:return Textile.select(actor,on)
        6:return Legs.select(actor,on)
        7:return Cloth.select(actor,on)
        8:return Knee.select(actor,on)
        9:return Upper.select(actor,on)
        10:return Toe.select(actor,on)
        11:return Arm.select(actor,on)
    return false

static func _apply(actor:Node3D,target:int)->bool:
    # Leg PBR owns the four beveled pocket/knee meshes and their materials.
    # Uncover the underlying bevel before revalidating Lower.select(), even
    # when the target retains both layers. The outer transaction restores
    # the snapshot if either the detach or subsequent reattachment fails.
    if actor.has_meta(Legs.FLAG) and (target&1)!=0:
        if not Legs.select(actor,false):return false
    # Disable dependents before lower-body geometry; enable that geometry first.
    for i in range(FLAGS.size()-1,-1,-1):
        if (target&(1<<i))==0 and actor.has_meta(FLAGS[i]):
            if not _set_layer(actor,i,false):return false
    for i in range(FLAGS.size()):
        if (target&(1<<i))!=0:
            if not _set_layer(actor,i,true):return false
    return mask(actor)==target

static func toggle(actor:Node3D)->bool:
    if not _eligible(actor):return false
    var before:int=mask(actor)
    if before<0:return false
    var restore:bool=actor.has_meta(FLAG)
    var target:int=FULL
    if restore:
        var saved:Variant=actor.get_meta(FLAG)
        if not saved is Dictionary or typeof(saved.get("actor"))!=TYPE_INT or saved.get("actor")!=actor.get_instance_id() or typeof(saved.get("mask"))!=TYPE_INT:return false
        target=int(saved["mask"])
        if target<0 or target>FULL or ((target&(1<<6))!=0 and (target&1)==0):return false
    var snapshot:Dictionary=_snapshot(actor)
    if not _apply(actor,target):
        _restore(actor,snapshot)
        return false
    if restore:actor.remove_meta(FLAG)
    else:actor.set_meta(FLAG,{"actor":actor.get_instance_id(),"mask":before})
    return true
