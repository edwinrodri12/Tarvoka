extends RefCounted
## Sixth inspection layer, independent of all previously certified choices.
const Integral=preload("res://scripts/ui/A08IntegralAirframeReview.gd")
const Spine=preload("res://scripts/ui/A08DorsalSpineFinishPrototype.gd")
const BANK:String="a08_integral_dorsal_bank"

static func clean(root:Node3D)->bool:
    return is_instance_valid(root) and not root.has_meta(BANK) and not root.has_meta(Spine.BANK) and Integral.clean(root)

static func _valid(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK) or not root.has_meta(Spine.BANK):return false
    var proof:Dictionary=root.get_meta(BANK)
    var core:Dictionary=Integral.evidence(root)
    var dorsal:Dictionary=Spine.evidence(root)
    var saved:Dictionary=root.get_meta(Spine.BANK)
    return not core.is_empty() and not dorsal.is_empty() and saved.get("mesh")!=null and saved.get("material")!=null and proof.get("integral")==core and proof.get("dorsal")==dorsal

static func apply(root:Node3D)->bool:
    if not clean(root) or not Integral.apply(root):return false
    var core:=Integral.evidence(root)
    if not Spine.apply(root):
        if not Integral.restore(root):push_error("A08 dorsal assembly: integral rollback rejected")
        return false
    var dorsal:=Spine.evidence(root)
    if core.get("triangles_added")!=744 or core.get("decoded_texture_bytes_added")!=349520 or dorsal.get("triangle_delta")!=0 or dorsal.get("mesh_delta")!=0 or dorsal.get("material_delta")!=1 or dorsal.get("texture_delta")!=2 or dorsal.get("decoded_texture_bytes")!=174776:
        if not Spine.restore(root) or not Integral.restore(root):push_error("A08 dorsal assembly: budget rollback rejected")
        return false
    root.set_meta(BANK,{"integral":core,"dorsal":dorsal,"triangles_added":744,"mesh_delta":0,"material_delta":2,"texture_delta":6,"decoded_texture_bytes_added":524296})
    return true

static func restore(root:Node3D)->bool:
    if not _valid(root) or root.has_meta("a08_wing_latch_geometry_bank"):return false
    if not Spine.restore(root,true) or not Integral.restore(root):
        push_error("A08 dorsal assembly: preflighted restore unexpectedly failed")
        return false
    root.remove_meta(BANK)
    return clean(root)

static func evidence(root:Node3D)->Dictionary:
    if not _valid(root):return {}
    var proof:Dictionary=root.get_meta(BANK)
    return proof.duplicate(true)
