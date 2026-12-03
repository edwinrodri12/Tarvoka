extends RefCounted
# Experimental A08-only static batching. Test dependency, not active in production.
# Keep all animated/visibility-driven nodes intact. No transforms, paint, or rules
# are changed; opaque, untextured surfaces retain original normals and triangles.
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const MAX_BATCHES:int=64
static var _cache:Dictionary={}

static func _collect(anchor:Node3D, parent:Node3D, relative:Transform3D, buckets:Dictionary) -> void:
    for child in parent.get_children():
        if not child is Node3D:
            continue
        var part:=child as Node3D
        var label:=str(part.name)
        var local:Transform3D=relative*part.transform
        if part is MeshInstance3D:
            if label in ["OuterWing","Scorch","WingScorch"]:
                continue
            var source:=part as MeshInstance3D
            var mat:=source.material_override as StandardMaterial3D
            if source.mesh==null or mat==null or not source.visible or mat.albedo_texture!=null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
                continue
            var id:int=mat.get_instance_id()
            if not buckets.has(id):
                buckets[id]={"material":mat,"sources":[],"transforms":[]}
            buckets[id]["sources"].append(source)
            buckets[id]["transforms"].append(local)
        elif anchor.name=="Airframe" and parent==anchor and (label.begins_with("Fin_") or label.begins_with("Nacelle_") or label=="Bay"):
            _collect(anchor,part,local,buckets)
        # Other groups (wings, controls, bay doors, effects) are dynamic.

static func _merge(sources:Array, transforms:Array) -> ArrayMesh:
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(sources.size()):
        var source:=sources[i] as MeshInstance3D
        var transform:Transform3D=transforms[i]
        if transform.basis.determinant()<=0.0:
            return null
        var normals_basis:Basis=transform.basis.inverse().transposed()
        for s in range(source.mesh.get_surface_count()):
            var a:Array=source.mesh.surface_get_arrays(s)
            var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
            if vertices.is_empty() or normals.size()!=vertices.size():
                return null
            var indices:PackedInt32Array=PackedInt32Array()
            if a[Mesh.ARRAY_INDEX]!=null:
                indices=a[Mesh.ARRAY_INDEX]
            var count:int=indices.size() if not indices.is_empty() else vertices.size()
            if count%3!=0:
                return null
            for j in range(count):
                var k:int=indices[j] if not indices.is_empty() else j
                if k<0 or k>=vertices.size():
                    return null
                st.set_normal((normals_basis*normals[k]).normalized())
                st.add_vertex(transform*vertices[k])
    return st.commit()

static func apply(model:Node3D) -> int:
    if not Art.has_model(model) or model.has_meta("a08_experimental_batches") or str(model.get_meta("a08_revision"))!=Art.REVISION:
        return 0
    if int(model.get_meta("a08_lod")) not in [6,8]:
        return 0
    var body:=model.get_node("Airframe") as Node3D
    var anchors:Array[Node3D]=[body,body.get_node("Wing_-1") as Node3D,body.get_node("Wing_1") as Node3D]
    var saved:int=0
    for anchor in anchors:
        var buckets:Dictionary={}
        _collect(anchor,anchor,Transform3D.IDENTITY,buckets)
        var sequence:int=0
        for bucket in buckets.values():
            var sources:Array=bucket["sources"]
            var transforms:Array=bucket["transforms"]
            if sources.size()<2:
                continue
            var key:String=Art.REVISION+":"+str(model.get_meta("a08_lod"))+":"+str(anchor.name)
            var faces:int=0
            for i in range(sources.size()):
                var source:=sources[i] as MeshInstance3D
                key+="|"+str(anchor.get_path_to(source))+":"+str(transforms[i])
                faces+=source.mesh.get_faces().size()
            var mesh:=_cache.get(key) as ArrayMesh
            if mesh==null:
                mesh=_merge(sources,transforms)
            if mesh==null or mesh.get_faces().size()!=faces:
                continue
            if _cache.size()<MAX_BATCHES:
                _cache[key]=mesh
            var batch:=MeshInstance3D.new()
            batch.name="RigidBatch_%d"%sequence
            sequence+=1
            batch.mesh=mesh
            batch.material_override=bucket["material"]
            anchor.add_child(batch)
            for source in sources:
                (source as MeshInstance3D).visible=false
            saved+=sources.size()-1
    model.set_meta("a08_experimental_batches",saved)
    return saved

static func cached_batches() -> int:
    return _cache.size()
