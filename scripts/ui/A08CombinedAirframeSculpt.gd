extends RefCounted
## Transactional composition of the three independently certified
## inspection sculpts. No changes to the original tactical build.
const Profile=preload("res://scripts/ui/A08ForwardProfilePrototype.gd")
const Seam=preload("res://scripts/ui/A08NoseSeamPrototype.gd")
const Fin=preload("res://scripts/ui/A08ConformalFinPanelsPrototype.gd")
const Stack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const BANK:String="a08_combined_airframe_sculpt"
const TRIANGLE_DELTA:int=744

static func clean(root:Node3D)->bool:
    return is_instance_valid(root) and not root.has_meta(BANK) and not root.has_meta(Profile.BANK) and not root.has_meta(Seam.BANK) and not root.has_meta(Fin.BANK)

static func _chain_valid(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(Profile.BANK) or not root.has_meta(Seam.BANK) or not root.has_meta(Fin.BANK):return false
    var p:Dictionary=root.get_meta(Profile.BANK)
    var s:Dictionary=root.get_meta(Seam.BANK)
    var f:Array=root.get_meta(Fin.BANK)
    var nose:=root.get_node_or_null("Airframe/NoseCap") as MeshInstance3D
    if nose==null or f.size()!=2 or p.get("original")==null or p.get("candidate")==null or s.get("original")!=p.get("candidate") or nose.mesh!=s.get("candidate") or nose.material_override!=p.get("material") or nose.material_override!=s.get("material"):return false
    for entry in f:
        var stripe:=root.get_node_or_null(entry.get("path",NodePath(""))) as MeshInstance3D
        if stripe==null or entry.get("original")==null or stripe.mesh!=entry.get("candidate") or stripe.material_override!=entry.get("material"):return false
    return true

static func apply(root:Node3D)->bool:
    if not clean(root) or root.get_meta("a08_lod",0)!=13 or root.get_meta("a08_damage",-1)!=0 or Stack.level(root)!=6:return false
    if not Profile.apply(root):return false
    var profile_proof:Dictionary=Profile.evidence(root)
    if not Seam.apply(root):
        if not Profile.restore(root):push_error("A08 sculpt: failed profile rollback")
        return false
    if not Fin.apply(root):
        if not Seam.restore(root) or not Profile.restore(root):push_error("A08 sculpt: failed seam/profile rollback")
        return false
    var seam_proof:Dictionary=Seam.evidence(root)
    var fin_proof:Dictionary=Fin.evidence(root)
    var delta:int=int(profile_proof.get("triangles_added",0))+int(seam_proof.get("triangles_added",0))+int(fin_proof.get("triangles_added",0))
    if not _chain_valid(root) or delta!=TRIANGLE_DELTA or profile_proof.get("triangles_added")!=416 or seam_proof.get("triangles_added")!=224 or fin_proof.get("triangles_added")!=104:
        if not Fin.restore(root) or not Seam.restore(root) or not Profile.restore(root):push_error("A08 sculpt: failed budget rollback")
        return false
    root.set_meta(BANK,{"profile":profile_proof,"seam":seam_proof,"fin":fin_proof,"triangles_added":delta,"mesh_delta":0,"material_delta":0,"texture_delta":0})
    return true

static func restore(root:Node3D)->bool:
    # Preflight the entire transaction, so a corrupted later resource cannot
    # cause a partially restored earlier resource.
    if not is_instance_valid(root) or not root.has_meta(BANK) or not _chain_valid(root):return false
    if not Fin.restore(root) or not Seam.restore(root) or not Profile.restore(root):
        push_error("A08 sculpt: preflighted transaction unexpectedly failed")
        return false
    root.remove_meta(BANK)
    return clean(root)

static func evidence(root:Node3D)->Dictionary:
    if not is_instance_valid(root) or not root.has_meta(BANK) or not _chain_valid(root):return {}
    var proof:Dictionary=root.get_meta(BANK)
    if proof.get("seam")!=Seam.evidence(root) or proof.get("fin")!=Fin.evidence(root):return {}
    return proof.duplicate(true)
