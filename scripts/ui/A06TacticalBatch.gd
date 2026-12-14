extends RefCounted
## Battle-only rigid batching. Keep actor-owned materials, exact source
## meshes and all articulated channels; the Studio never calls this.
const Art=preload("res://scripts/ui/A06TransportHelicopterV1.gd")
const FLAG:String="a06_static_batches"
const MAX_CACHE:int=32
static var _cache:Dictionary={}

static func _collect(actor:Node3D,parent:Node3D,relative:Transform3D,buckets:Dictionary)->void:
    for child in parent.get_children():
        if not child is Node3D:continue
        var part:=child as Node3D
        var local:Transform3D=relative*part.transform
        if part is MeshInstance3D:
            var mesh:=part as MeshInstance3D
            var mat:=mesh.material_override as StandardMaterial3D
            if mesh.mesh==null or mat==null or not mesh.visible or mat.albedo_texture!=null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:continue
            # At neutral LOD8 the emblem texture is null, but repaint may
            # attach it later. Never merge those UV-dependent panels.
            if mat==actor.get_meta(Art.LIVERY) and mat!=actor.get_meta(Art.PAINT):continue
            var id:int=mat.get_instance_id()
            if not buckets.has(id):buckets[id]={"material":mat,"sources":[],"transforms":[]}
            buckets[id]["sources"].append(mesh)
            buckets[id]["transforms"].append(local)
        else:
            var label:String=str(part.name)
            if label=="CargoInterior" or label.begins_with("Bench_") or label.begins_with("Intake_") or label.begins_with("Exhaust_"):
                _collect(actor,part,local,buckets)

static func _merge(sources:Array,transforms:Array)->ArrayMesh:
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var count:int=0
    for i in range(sources.size()):
        var source:=sources[i] as MeshInstance3D
        var tr:Transform3D=transforms[i]
        if tr.basis.determinant()<=0.0:return null
        var normal_basis:Basis=tr.basis.inverse().transposed()
        for s in range(source.mesh.get_surface_count()):
            var a:Array=source.mesh.surface_get_arrays(s)
            var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
            if verts.is_empty() or normals.size()!=verts.size():return null
            var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
            var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
            var length:int=indices.size() if not indices.is_empty() else verts.size()
            if length%3!=0:return null
            for j in range(length):
                var k:int=indices[j] if not indices.is_empty() else j
                if k<0 or k>=verts.size():return null
                st.set_normal((normal_basis*normals[k]).normalized())
                st.set_uv(uv[k] if uv.size()==verts.size() else Vector2.ZERO)
                st.add_vertex(tr*verts[k])
                count+=1
    if count==0:return null
    var merged:=st.commit()
    if merged==null or merged.get_faces().size()!=count:return null
    return merged

static func apply(actor:Node3D)->int:
    if not is_instance_valid(actor) or not actor.has_meta(Art.FLAG) or actor.has_meta(FLAG) or actor.get_meta("a06_lod") not in [6,8]:return 0
    var body:=actor.get_node_or_null("Airframe") as Node3D
    if body==null:return 0
    var buckets:Dictionary={}
    _collect(actor,body,Transform3D.IDENTITY,buckets)
    var saved:int=0
    var sequence:int=0
    for bucket in buckets.values():
        var sources:Array=bucket["sources"]
        var transforms:Array=bucket["transforms"]
        if sources.size()<2:continue
        var key:String=str(actor.get_meta("a06_lod"))
        var faces:int=0
        for i in range(sources.size()):
            var source:=sources[i] as MeshInstance3D
            # Mesh identity is shared by the art cache, not by materials.
            key+="|"+str(source.mesh.get_instance_id())+":"+var_to_str(transforms[i])
            faces+=source.mesh.get_faces().size()
        var merged:=_cache.get(key) as ArrayMesh
        if merged==null:merged=_merge(sources,transforms)
        if merged==null or merged.get_faces().size()!=faces:continue
        if _cache.size()<MAX_CACHE:_cache[key]=merged
        var batch:=MeshInstance3D.new()
        batch.name="A06RigidBatch_%d"%sequence
        batch.mesh=merged
        batch.material_override=bucket["material"]
        batch.set_meta("a06_batch",true)
        body.add_child(batch)
        for source in sources:
            (source as MeshInstance3D).set_meta("a06_batch_source",true)
            (source as MeshInstance3D).hide()
        saved+=sources.size()-1
        sequence+=1
    actor.set_meta(FLAG,saved)
    return saved

static func cached_batches()->int:
    return _cache.size()
