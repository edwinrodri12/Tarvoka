extends RefCounted
class_name TarvokaM03TacticalMaterialPool

# Per-scene candidate. The caller owns the pool; no static resource lifetime.
# Do not share mutable FX, inspection finishes, custom resources or node state.
# Exact stored material properties and immutable texture identities are used.
const IDENTITY_PROPERTIES:Array[String]=["resource_name","resource_path","resource_local_to_scene","resource_scene_unique_id","script"]

static func physical_path(path:String)->bool:
    return path.begins_with("Buque/") and not path.begins_with("Buque/Dano/") and not path.begins_with("Buque/Impacto/") and not path.begins_with("Buque/TorreProa/DestelloProa/")

static func signature(mat:StandardMaterial3D)->Dictionary:
    if mat==null or mat.resource_local_to_scene or not mat.resource_path.is_empty() or not mat.resource_name.is_empty() or mat.get_script()!=null or not mat.get_meta_list().is_empty():
        return {}
    if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or not is_equal_approx(mat.albedo_color.a,1.0):
        return {}
    var actual:Array=[]
    var key:Array=[]
    for item in mat.get_property_list():
        if (int(item["usage"])&PROPERTY_USAGE_STORAGE)==0:
            continue
        var name:String=str(item["name"])
        if name in IDENTITY_PROPERTIES:
            continue
        var value:Variant=mat.get(name)
        actual.append([name,value])
        if value is Object:
            if not value is Texture2D:
                return {}
            key.append([name,"texture",value.get_instance_id()])
        else:
            key.append([name,"value",value])
    if actual.is_empty():
        return {}
    return {"key":var_to_bytes(key).hex_encode(),"actual":actual}

static func share(model:Node3D,pool:Dictionary,only_paths:Array[String]=[])->Dictionary:
    var result:Dictionary={"eligible":0,"reused":0,"unique":pool.size()}
    if not is_instance_valid(model) or not model.has_meta("m03_art_revision") or int(model.get_meta("m03_lod",13)) not in [6,8] or not model.has_node("Buque"):
        return result
    var excluded:Dictionary={}
    var selected:Dictionary={}
    var parts:Array[MeshInstance3D]=[]
    for child in model.find_children("*","MeshInstance3D",true,false):
        var part:=child as MeshInstance3D
        var material:Material=part.material_override
        if material==null:
            continue
        var path:String=str(model.get_path_to(part))
        if not physical_path(path):
            excluded[material.get_instance_id()]=true
        else:
            parts.append(part)
            if path in only_paths:
                selected[material.get_instance_id()]=true
    # A resource shared with any excluded node must stay model-local.
    # Compute each material signature once per model, not once per mesh.
    var resolved:Dictionary={}
    for part in parts:
        var mat:=part.material_override as StandardMaterial3D
        if mat==null or excluded.has(mat.get_instance_id()):
            continue
        var id:int=mat.get_instance_id()
        if not only_paths.is_empty() and not selected.has(id):
            continue
        if not resolved.has(id):
            var sig:Dictionary=signature(mat)
            if sig.is_empty():
                resolved[id]=null
                continue
            var key:String=sig["key"]
            if pool.has(key):
                var entry:Dictionary=pool[key]
                if entry.get("actual",[])!=sig["actual"] or not entry.get("material") is StandardMaterial3D:
                    resolved[id]=null
                    continue
                resolved[id]=entry["material"]
            else:
                pool[key]={"actual":sig["actual"],"material":mat}
                resolved[id]=mat
        var canonical:Variant=resolved[id]
        if not canonical is StandardMaterial3D:
            continue
        result["eligible"]+=1
        if canonical!=mat:
            part.material_override=canonical
            result["reused"]+=1
    result["unique"]=pool.size()
    return result
