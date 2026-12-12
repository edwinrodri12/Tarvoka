extends RefCounted
## Fourth reversible layer over the unchanged, certified combined sculpt.
## Verify the entire nested chain before mutating any original resource.
const Sculpt=preload("res://scripts/ui/A08CombinedAirframeSculpt.gd")
const Finish=preload("res://scripts/ui/A08FinPanelFinishPrototype.gd")
const BANK:String="a08_machined_airframe_bank"
const TRIANGLE_DELTA:int=744

static func clean(root:Node3D)->bool:
    return is_instance_valid(root) and not root.has_meta(BANK) and not root.has_meta(Finish.BANK) and Sculpt.clean(root)

static func _chain_valid(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(Sculpt.BANK) or not root.has_meta(Finish.BANK) or not root.has_meta(Sculpt.Profile.BANK) or not root.has_meta(Sculpt.Seam.BANK) or not root.has_meta(Sculpt.Fin.BANK):return false
    var p:Dictionary=root.get_meta(Sculpt.Profile.BANK)
    var s:Dictionary=root.get_meta(Sculpt.Seam.BANK)
    var f:Array=root.get_meta(Sculpt.Fin.BANK)
    var finish:Dictionary=root.get_meta(Finish.BANK)
    var entries:Array=finish.get("entries",[])
    var nose:=root.get_node_or_null("Airframe/NoseCap") as MeshInstance3D
    if nose==null or p.get("original")==null or p.get("candidate")==null or s.get("original")!=p.get("candidate") or nose.mesh!=s.get("candidate") or nose.material_override!=p.get("material") or nose.material_override!=s.get("material"):return false
    if f.size()!=2 or entries.size()!=2 or Finish.evidence(root).is_empty():return false
    for i in range(2):
        var entry:Dictionary=entries[i]
        var underlying:Dictionary=f[i]
        if entry.get("path")!=underlying.get("path") or entry.get("mesh")!=underlying.get("candidate") or entry.get("material")!=underlying.get("material") or underlying.get("original")==null:return false
        var part:=root.get_node_or_null(entry["path"]) as MeshInstance3D
        if part==null or part.mesh!=entry.get("candidate") or part.material_override!=finish.get("active"):return false
    return true

static func apply(root:Node3D)->bool:
    if not clean(root) or not Sculpt.apply(root):return false
    var base:Dictionary=Sculpt.evidence(root)
    if not Finish.apply(root):
        if not Sculpt.restore(root):push_error("A08 machined: geometry rollback failed")
        return false
    var finish:Dictionary=Finish.evidence(root)
    if not _chain_valid(root) or base.get("triangles_added")!=TRIANGLE_DELTA or finish.get("triangle_delta")!=0 or finish.get("mesh_delta")!=0 or finish.get("material_delta")!=1 or finish.get("texture_delta")!=2 or finish.get("decoded_texture_bytes")!=174760:
        if not Finish.restore(root) or not Sculpt.restore(root):push_error("A08 machined: budget rollback failed")
        return false
    root.set_meta(BANK,{"sculpt":base,"finish":finish,"triangles_added":TRIANGLE_DELTA,"mesh_delta":0,"material_delta":1,"texture_delta":2,"decoded_texture_bytes_added":174760})
    return true

static func restore(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK) or not _chain_valid(root):return false
    if not Finish.restore(root) or not Sculpt.restore(root):
        push_error("A08 machined: preflighted rollback failed")
        return false
    root.remove_meta(BANK)
    return clean(root)

static func evidence(root:Node3D)->Dictionary:
    if not is_instance_valid(root) or not root.has_meta(BANK) or not _chain_valid(root):return {}
    var proof:Dictionary=root.get_meta(BANK)
    if proof.get("sculpt")!=root.get_meta(Sculpt.BANK) or proof.get("finish")!=Finish.evidence(root):return {}
    return proof.duplicate(true)
