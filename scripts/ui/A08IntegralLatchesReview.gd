extends RefCounted
## Seventh optional Studio layer: exact dorsal assembly plus four physical catches.
## Never used by tactical LODs; restore the top layer before its predecessors.
const Dorsal=preload("res://scripts/ui/A08IntegralDorsalReview.gd")
const Latch=preload("res://scripts/ui/A08WingLatchGeometryPrototype.gd")
const BANK:String="a08_integral_latches_bank"

static func clean(root:Node3D)->bool:
    return is_instance_valid(root) and not root.has_meta(BANK) and not root.has_meta(Latch.BANK) and Dorsal.clean(root)

static func _valid(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK) or not root.has_meta(Latch.BANK):return false
    var saved:Dictionary=root.get_meta(BANK)
    var dorsal:=Dorsal.evidence(root)
    var catches:=Latch.evidence(root)
    return not dorsal.is_empty() and not catches.is_empty() and saved.get("dorsal")==dorsal and saved.get("latches")==catches

static func apply(root:Node3D)->bool:
    if not clean(root) or not Dorsal.apply(root):return false
    var dorsal:=Dorsal.evidence(root)
    if not Latch.apply(root):
        if not Dorsal.restore(root):push_error("A08 latch assembly: dorsal rollback rejected")
        return false
    var catches:=Latch.evidence(root)
    if dorsal.get("triangles_added")!=744 or dorsal.get("material_delta")!=2 or dorsal.get("texture_delta")!=6 or dorsal.get("decoded_texture_bytes_added")!=524296 or catches.get("triangles_added")!=256 or catches.get("mesh_delta")!=0 or catches.get("material_delta")!=0 or catches.get("texture_delta")!=0 or catches.get("latches",[]).size()!=4:
        if not Latch.restore(root) or not Dorsal.restore(root):push_error("A08 latch assembly: budget rollback rejected")
        return false
    root.set_meta(BANK,{"dorsal":dorsal,"latches":catches,"triangles_added":1000,"mesh_delta":0,"material_delta":2,"texture_delta":6,"decoded_texture_bytes_added":524296})
    return true

static func restore(root:Node3D)->bool:
    if not _valid(root) or root.has_meta("a08_wing_panel_coating_bank"):return false
    if not Latch.restore(root,true) or not Dorsal.restore(root):
        push_error("A08 latch assembly: preflighted restore unexpectedly failed")
        return false
    root.remove_meta(BANK)
    return clean(root)

static func evidence(root:Node3D)->Dictionary:
    if not _valid(root):return {}
    var saved:Dictionary=root.get_meta(BANK)
    return saved.duplicate(true)
