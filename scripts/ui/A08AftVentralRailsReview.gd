extends RefCounted
## Inspection-only aft reinforcement: two conformal longitudinal rails.
## The certified forward grilles remain unchanged. No tactical or default path.
const Ventral=preload("res://scripts/ui/A08VentralServiceReview.gd")
const Relief=preload("res://scripts/ui/A08VentralReliefReview.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const FLAG:String="a08_aft_rails_review"
const NAMES:Array[String]=["ReviewAftRailL","ReviewAftRailR"]
const SIZE:=Vector2(0.115,0.31)
const RIB_SIZE:=Vector2(0.033,0.19)
const TRIANGLES:int=192
const MAX_CACHE:int=4
static var _cache:Dictionary={}

static func center_for(index:int)->Vector2:
    return Vector2(-0.232 if index==0 else 0.232,0.93)

static func parts(root:Node3D)->Array[MeshInstance3D]:
    var result:Array[MeshInstance3D]=[]
    if not is_instance_valid(root):return result
    var hull:=root.get_node_or_null("Airframe/Fuselage") as MeshInstance3D
    if hull==null:return result
    for label in NAMES:
        var part:=hull.get_node_or_null(NodePath(label)) as MeshInstance3D
        if part!=null and part.get_meta("a08_aft_rail_support","")=="Fuselage":result.append(part)
    return result

static func _combined(hull:MeshInstance3D,center:Vector2)->ArrayMesh:
    var key:Array=[hull.mesh,hull.transform,center]
    var cached:=_cache.get(key) as ArrayMesh
    if cached!=null:return cached
    var base:=Ventral._panel(hull,center,SIZE)
    if base==null:return null
    var support:=MeshInstance3D.new()
    support.mesh=base
    var ribs:Array[ArrayMesh]=[]
    for offset in [-0.025,0.025]:
        var rib_center:=center+Vector2(float(offset),0)
        var rib:=Ventral._panel(support,rib_center,RIB_SIZE)
        if rib==null:
            support.free()
            return null
        var surface:float=Finish.structural_surface_y(support,rib_center.x,rib_center.y,-1.0)
        if not is_finite(surface) or rib.get_aabb().position.y>=surface:
            support.free()
            return null
        ribs.append(rib)
    support.free()
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.append_from(base,0,Transform3D.IDENTITY)
    for rib in ribs:
        var arrays:Array=rib.surface_get_arrays(0)
        var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
        # Neutral dark metallic side strip from the existing shared atlas.
        for i in range(uv.size()):uv[i]=Vector2(0.035,0.5)
        arrays[Mesh.ARRAY_TEX_UV]=uv
        var dark:=ArrayMesh.new()
        dark.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        st.append_from(dark,0,Transform3D.IDENTITY)
    var mesh:=st.commit()
    if mesh==null or mesh.get_faces().size()!=288 or mesh.get_surface_count()!=1:return null
    if _cache.size()<MAX_CACHE:_cache[key]=mesh
    return mesh

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(Relief.FLAG) or root.has_meta(FLAG):return false
    var body:=root.get_node_or_null("Airframe") as Node3D
    if body==null:return false
    var hull:=body.get_node_or_null("Fuselage") as MeshInstance3D
    var plates:=Ventral.parts(root)
    var grilles:=Relief.parts(root)
    if hull==null or hull.mesh==null or not hull.transform.is_equal_approx(Transform3D.IDENTITY) or plates.size()!=4 or grilles.size()!=2:return false
    var material:=plates[0].material_override as StandardMaterial3D
    if material==null or material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return false
    var existing:Array[MeshInstance3D]=[]
    existing.append_array(plates)
    existing.append_array(grilles)
    for part in existing:
        if part.material_override!=material or part.mesh==null:return false
    var span:=Ventral.bay_span(body)
    if not span.is_finite() or span.x>=span.y:return false
    var meshes:Array[ArrayMesh]=[]
    for i in range(NAMES.size()):
        if hull.has_node(NodePath(NAMES[i])):return false
        var center:=center_for(i)
        if center.y-SIZE.y*0.5<span.y+Ventral.GAP:return false
        var mesh:=_combined(hull,center)
        if mesh==null:return false
        var bounds:=mesh.get_aabb()
        for part in existing:
            var other:=part.mesh.get_aabb()
            if bounds.position.x<other.end.x+0.015 and bounds.end.x>other.position.x-0.015 and bounds.position.z<other.end.z+0.015 and bounds.end.z>other.position.z-0.015:return false
        meshes.append(mesh)
    for i in range(NAMES.size()):
        var part:=MeshInstance3D.new()
        part.name=NAMES[i]
        part.mesh=meshes[i]
        part.material_override=material
        part.set_meta("a08_aft_rail_support","Fuselage")
        hull.add_child(part)
    root.set_meta(FLAG,true)
    root.set_meta("a08_aft_rail_triangles",TRIANGLES)
    return true

static func remove(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(FLAG):return false
    if root.has_meta("a08_ventral_skin_review"):return false
    var live:=parts(root)
    if live.size()!=NAMES.size():return false
    for part in live:part.free()
    root.remove_meta(FLAG)
    root.remove_meta("a08_aft_rail_triangles")
    return true
