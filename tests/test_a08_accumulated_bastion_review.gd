extends "res://tests/test_a08_bastion_comparison.gd"
# Review the accumulated optional finish against the actual catalog models.
# This harness never changes the production selector or revision.
func _material_metrics(model:Node3D) -> Dictionary:
    var metrics:Dictionary=_metrics(model)
    var textures:Dictionary={}
    var normal_meshes:int=0
    var transparent_meshes:int=0
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.is_visible_in_tree(): continue
        var mat:=part.material_override as StandardMaterial3D
        if mat==null: continue
        if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED: transparent_meshes+=1
        if mat.normal_enabled and mat.normal_texture!=null: normal_meshes+=1
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            if tex!=null and not textures.has(tex):
                var img:Image=tex.get_image()
                textures[tex]=img.get_data().size() if img!=null else 0
    var bytes:int=0
    for size in textures.values(): bytes+=int(size)
    metrics["normal_mapped_meshes"]=normal_meshes
    metrics["transparent_meshes"]=transparent_meshes
    metrics["unique_texture_count"]=textures.size()
    metrics["image_payload_bytes"]=bytes
    return metrics

# Exact native render-state fingerprint for LOD6/8: includes the complete
# mesh surface arrays (vertices, normals, UVs, indices), material storage
# properties, transforms and visibility. Reject any unexpected object-backed
# material field: these tactical LODs have no textures or external resources.
func _tactical_signature(model:Node3D) -> String:
    var hash:=HashingContext.new()
    check(hash.start(HashingContext.HASH_SHA256)==OK,"signature initialization")
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        var mat:=part.material_override as StandardMaterial3D
        var arrays:Array=[]
        for index in range(part.mesh.get_surface_count()):
            arrays.append(part.mesh.surface_get_arrays(index))
        var props:Dictionary={}
        for descriptor in mat.get_property_list():
            if int(descriptor.usage)&PROPERTY_USAGE_STORAGE:
                var name:String=str(descriptor.name)
                var value:Variant=mat.get(name)
                # Godot represents an unset typed Resource property as an
                # Object variant with a null value. Canonicalize the absent
                # reference, but still reject every actual object.
                if typeof(value)==TYPE_OBJECT:
                    check(value==null,"unexpected non-null resource in tactical material "+name)
                    if value==null: props[name]=null
                else:
                    props[name]=value
        var payload:Array=[str(model.get_path_to(part)),model.global_transform.affine_inverse()*part.global_transform,part.visible,part.is_visible_in_tree(),arrays,props]
        check(hash.update(var_to_bytes(payload))==OK,"signature update")
    return hash.finish().hex_encode()

func _experiment(studio:Control,parent:Node,placement:Transform3D,lod:int,enabled:bool,tag:String,folder:String) -> Dictionary:
    var model:Node3D=Art.build(0,lod,true,true,true,true,enabled,enabled,enabled,enabled)
    parent.add_child(model)
    model.transform=placement
    check(model.has_meta(Finish.HARDWARE_FLAG)==(enabled and lod==13),"exact requested finish "+tag)
    await process_frame
    await _capture(studio,model,tag,folder)
    var metrics:Dictionary=_material_metrics(model)
    if lod<13: metrics["tactical_state_sha256"]=_tactical_signature(model)
    model.free()
    await process_frame
    return metrics

func _run() -> void:
    root.size=Vector2i(1280,720)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-surface-bastion")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"evidence directory")
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    var studio:=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var roles:=studio.get("role_picker") as OptionButton
    var factions:=studio.get("faction_picker") as OptionButton
    var damage:=studio.get("damage_picker") as OptionButton
    var result:Dictionary={}
    for role in ["apc","bomber"]:
        var index:int=Models.ROLES.find(role)
        check(index>=0 and index<roles.item_count,"actual catalog role "+role)
        if index<0 or index>=roles.item_count: continue
        roles.select(index)
        roles.item_selected.emit(index)
        await process_frame
        factions.select(0)
        factions.item_selected.emit(0)
        damage.select(0)
        damage.item_selected.emit(0)
        if role=="bomber": studio.call("_studio_run_animation","a08_lod13")
        await process_frame
        var model:=studio.get("model_root") as Node3D
        check(is_instance_valid(model),"actual selected model "+role)
        if not is_instance_valid(model): continue
        studio.call("_studio_run_animation","stop")
        studio.set_process(false)
        model.rotation_degrees.y=0.0
        if role=="apc":
            check(bool(model.get_meta(Bastion.FLAG,false)) and roles.get_item_text(index).contains("V25"),"actual Bastion V25")
            await _capture(studio,model,"bastion",folder)
            result["bastion"]=_material_metrics(model)
        else:
            check(Art.has_model(model) and model.get_meta("a08_lod",0)==13 and not model.has_meta(Finish.HARDWARE_FLAG),"unmodified published default")
            await _capture(studio,model,"published13",folder)
            result["published13"]=_material_metrics(model)
            var parent:Node=model.get_parent()
            var placement:Transform3D=model.transform
            model.hide()
            result["review13"]=await _experiment(studio,parent,placement,13,true,"review13",folder)
            for lod in [6,8]:
                # Three independently rebuilt defaults calibrate renderer
                # variability; the experimental flag is a fourth build.
                for mode in ["default","control_a","review","control_b"]:
                    var tag:String="lod%d_%s"%[lod,mode]
                    result[tag]=await _experiment(studio,parent,placement,lod,mode=="review",tag,folder)
            model.show()
        studio.set_process(true)
    check(result.size()==11,"complete eleven-model inventory")
    if result.size()==11:
        var base:Dictionary=result["published13"]
        var review:Dictionary=result["review13"]
        for key in ["visible_meshes","triangles","transparent_meshes"]:
            check(base[key]==review[key],"exact inspection topology/opacity "+key)
        check(review["normal_mapped_meshes"]>base["normal_mapped_meshes"],"normal-mapped coverage improved")
        check(review["image_payload_bytes"]<=base["image_payload_bytes"]+4*1024*1024,"bounded additional decoded image payload")
        for lod in [6,8]:
            for mode in ["control_a","review","control_b"]:
                check(result["lod%d_default"%lod]==result["lod%d_%s"%[lod,mode]],"tactical render state and material metrics identical "+mode)
    var file:=FileAccess.open(folder+"/metrics.json",FileAccess.WRITE)
    check(file!=null,"metrics receipt")
    if file!=null:
        file.store_string(JSON.stringify(result,"  "))
        file.close()
    studio.queue_free()
    await process_frame
    if failures==0: print("PASS A08 ACCUMULATED BASTION REVIEW: 33 native frames, 11 model inventories; no art score")
    quit(0 if failures==0 else 1)
