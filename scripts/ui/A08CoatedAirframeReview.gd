extends RefCounted
## Eighth optional Studio layer. Preserve the seven-layer predecessor and
## add only the verified wing paint finish; never enter tactical LODs.
const Assembly=preload("res://scripts/ui/A08IntegralLatchesReview.gd")
const Coating=preload("res://scripts/ui/A08WingPanelCoatingPrototype.gd")
const BANK:String="a08_coated_airframe_bank"

static func clean(root:Node3D)->bool:
    return is_instance_valid(root) and not root.has_meta(BANK) and not root.has_meta(Coating.BANK) and Assembly.clean(root)

static func _valid(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK) or not root.has_meta(Coating.BANK):return false
    var saved:Dictionary=root.get_meta(BANK)
    var assembly:=Assembly.evidence(root)
    var coat:=Coating.evidence(root)
    return not assembly.is_empty() and not coat.is_empty() and saved.get("assembly")==assembly and saved.get("coating")==coat

static func apply(root:Node3D)->bool:
    if not clean(root) or not Assembly.apply(root):return false
    var assembly:=Assembly.evidence(root)
    if not Coating.apply(root):
        if not Assembly.restore(root):push_error("A08 coated airframe: assembly rollback rejected")
        return false
    var coat:=Coating.evidence(root)
    if assembly.get("triangles_added")!=1000 or assembly.get("material_delta")!=2 or assembly.get("texture_delta")!=6 or assembly.get("decoded_texture_bytes_added")!=524296 or coat.get("triangles_added")!=0 or coat.get("mesh_delta")!=0 or coat.get("material_delta")!=0 or coat.get("active_texture_delta")!=0 or coat.get("active_decoded_bytes_delta")!=0 or coat.get("additional_shared_cache_bytes")!=699048:
        if not Coating.restore(root) or not Assembly.restore(root):push_error("A08 coated airframe: budget rollback rejected")
        return false
    root.set_meta(BANK,{"assembly":assembly,"coating":coat,"triangles_added":1000,"mesh_delta":0,"material_delta":2,"texture_delta":6,"decoded_texture_bytes_added":524296,"additional_shared_cache_bytes":699048})
    return true

static func restore(root:Node3D)->bool:
    if not _valid(root):return false
    if not Coating.restore(root,true) or not Assembly.restore(root):
        push_error("A08 coated airframe: preflighted restore unexpectedly failed")
        return false
    root.remove_meta(BANK)
    return clean(root)

static func evidence(root:Node3D)->Dictionary:
    if not _valid(root):return {}
    var saved:Dictionary=root.get_meta(BANK)
    return saved.duplicate(true)
