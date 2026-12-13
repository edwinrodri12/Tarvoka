extends RefCounted
## Complete inspection candidate: preserve all certified component modules.
const Machined=preload("res://scripts/ui/A08MachinedAirframeReview.gd")
const Optical=preload("res://scripts/ui/A08CanopyOpticalFinishPrototype.gd")
const BANK:String="a08_integral_airframe_bank"
static func clean(root:Node3D)->bool:
    return is_instance_valid(root) and not root.has_meta(BANK) and not root.has_meta(Optical.BANK) and not root.has_meta("a08_wing_latch_geometry_bank") and Machined.clean(root)

static func _valid(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK):return false
    var p:Dictionary=root.get_meta(BANK)
    var geometry:=Machined.evidence(root)
    var coating:=Optical.evidence(root)
    if not root.has_meta(Optical.BANK):return false
    var saved:Dictionary=root.get_meta(Optical.BANK)
    if saved.get("mesh")==null or saved.get("material")==null:return false
    return not geometry.is_empty() and not coating.is_empty() and p.get("machined")==geometry and p.get("optical")==coating

static func apply(root:Node3D)->bool:
    if not clean(root) or not Machined.apply(root):return false
    var geometry:=Machined.evidence(root)
    if not Optical.apply(root):
        if not Machined.restore(root):push_error("A08 integral: optical failure rollback rejected")
        return false
    var coating:=Optical.evidence(root)
    if geometry.get("triangles_added")!=744 or geometry.get("decoded_texture_bytes_added")!=174760 or coating.get("triangle_delta")!=0 or coating.get("mesh_delta")!=0 or coating.get("material_delta")!=0 or coating.get("texture_delta")!=2 or coating.get("decoded_texture_bytes")!=174760:
        if not Optical.restore(root) or not Machined.restore(root):push_error("A08 integral: budget rollback rejected")
        return false
    root.set_meta(BANK,{"machined":geometry,"optical":coating,"triangles_added":744,"mesh_delta":0,"material_delta":1,"texture_delta":4,"decoded_texture_bytes_added":349520})
    return true

static func restore(root:Node3D)->bool:
    if not _valid(root) or root.has_meta("a08_spine_finish_bank") or root.has_meta("a08_wing_latch_geometry_bank"):return false
    if not Optical.restore(root) or not Machined.restore(root):
        push_error("A08 integral: preflighted rollback unexpectedly failed")
        return false
    root.remove_meta(BANK)
    return clean(root)

static func evidence(root:Node3D)->Dictionary:
    if not _valid(root):return {}
    var p:Dictionary=root.get_meta(BANK)
    return p.duplicate(true)
