extends SceneTree

# The identical script runs in the exact baseline and candidate checkouts,
# with the same Godot binary. It hashes render data, not instance IDs.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Finish=preload("res://scripts/ui/InfantrySculptFinishV2.gd")
const ROLES := ["infantry_antitank","infantry_commando","infantry_defense","infantry_engineer","infantry_logistic","infantry_medic","infantry_sniper","infantry_urban","line","scout"]
var failures: int=0
var cache: Dictionary={}

func fail(reason: String)->void:
    failures+=1
    push_error("V95 NATIVE SIGNATURE: "+reason)

func digest(value: Variant)->String:
    var hashing:=HashingContext.new()
    if hashing.start(HashingContext.HASH_SHA256)!=OK or hashing.update(var_to_bytes(value))!=OK:
        fail("cannot hash variant")
        return ""
    return hashing.finish().hex_encode()

func canonical(value: Variant)->Variant:
    if value is Resource:
        return resource_hash(value)
    if value is Array:
        var items: Array=[]
        for item in value:
            items.append(canonical(item))
        return items
    if value is Dictionary:
        var keys: Array=value.keys()
        keys.sort_custom(func(x: Variant,y: Variant)->bool: return str(x)<str(y))
        var pairs: Array=[]
        for key in keys:
            pairs.append([canonical(key),canonical(value[key])])
        return pairs
    if typeof(value) in [TYPE_OBJECT,TYPE_RID,TYPE_CALLABLE,TYPE_SIGNAL]:
        fail("unsupported value in render payload: "+type_string(typeof(value)))
        return null
    return value

func resource_hash(resource: Resource)->String:
    if resource==null:
        return "null"
    var id: int=resource.get_instance_id()
    if cache.has(id):
        if cache[id]=="pending":
            fail("cyclic render resource")
            return ""
        return str(cache[id])
    cache[id]="pending"
    var data: Array=[resource.get_class()]
    if resource is Texture2D:
        var image: Image=resource.get_image()
        if image==null or image.is_empty():
            fail("texture without real image: "+resource.get_class())
        else:
            data.append([image.get_size(),image.get_format(),image.has_mipmaps(),digest(image.get_data())])
    elif resource is Shader:
        data.append(resource.code)
    elif resource is Material:
        var names: Array[String]=[]
        for property in resource.get_property_list():
            var name: String=str(property["name"])
            if (int(property["usage"]) & PROPERTY_USAGE_STORAGE)!=0 and not name.begins_with("metadata/") and name not in ["resource_local_to_scene","resource_path","resource_name","resource_scene_unique_id","script"]:
                names.append(name)
        names.sort()
        for name in names:
            data.append([name,canonical(resource.get(name))])
    elif resource is Mesh:
        data.append(resource.get_aabb())
        for surface in range(resource.get_surface_count()):
            data.append([resource.surface_get_primitive_type(surface),digest(resource.surface_get_arrays(surface)),resource_hash(resource.surface_get_material(surface))])
    else:
        fail("unsupported render resource: "+resource.get_class())
    var result: String=digest(data)
    cache[id]=result
    return result

func visit(node: Node,path: String,rows: Dictionary)->void:
    var data: Array=[node.get_class()]
    if node is Node3D:
        data.append([node.transform,node.visible,node.top_level])
    if node is VisualInstance3D:
        data.append([node.layers,node.sorting_offset])
    if node is GeometryInstance3D:
        data.append([node.cast_shadow,node.gi_mode,node.transparency,resource_hash(node.material_override),resource_hash(node.material_overlay)])
    if node is MeshInstance3D:
        data.append(resource_hash(node.mesh))
        if node.mesh!=null:
            for surface in range(node.mesh.get_surface_count()):
                data.append(resource_hash(node.get_active_material(surface)))
        if node.has_meta(Finish.STAGE_MATS):
            data.append(canonical(node.get_meta(Finish.STAGE_MATS)))
    elif node is MultiMeshInstance3D:
        var mm: MultiMesh=node.multimesh
        if mm!=null:
            data.append([resource_hash(mm.mesh),mm.transform_format,mm.use_colors,mm.use_custom_data,mm.instance_count,mm.visible_instance_count,digest(mm.buffer)])
    elif node is VisualInstance3D:
        fail("unhandled visual node "+path+" "+node.get_class())
    if rows.has(path):
        fail("duplicate node path "+path)
    rows[path]=digest(data)
    for index in range(node.get_child_count()):
        var child: Node=node.get_child(index)
        var name: String=str(child.name)
        if name.begins_with("@"):
            name=child.get_class()
        visit(child,path+"/%d:%s"%[index,name],rows)

func _initialize()->void:
    call_deferred("_run")

func _run()->void:
    var output: String=OS.get_environment("TARVOKA_SIGNATURE_OUTPUT")
    if output.is_empty():
        fail("output required")
        quit(1)
        return
    var models: Dictionary={}
    for role in ROLES:
        for faction in range(8):
            for lod in [8,13]:
                cache.clear()
                var model: Node3D=Models.build(role,faction,true,lod)
                if model==null:
                    fail("cannot build "+role)
                    continue
                root.add_child(model)
                var nodes: Dictionary={}
                visit(model,"root",nodes)
                models["%s:%d:%d"%[role,faction,lod]]=nodes
                model.free()
    if failures>0 or models.size()!=160:
        quit(1)
        return
    var file: FileAccess=FileAccess.open(output,FileAccess.WRITE)
    if file==null:
        fail("cannot write signature report")
        quit(1)
        return
    file.store_string(JSON.stringify({"schema":1,"models":models}))
    file.close()
    print("PASS V95 NATIVE SIGNATURES: 160 actual model render trees")
    quit(0)
