extends "res://tests/test_guard_equipment_shell_review.gd"
const BUDGET_OUT:String="res://build/qa/guard-body-resource-budget"

func _budget(actor:Node3D,labels:Array[String],original:Dictionary)->Dictionary:
    var textures:Dictionary={}
    var atlas:Dictionary={}
    var materials:Dictionary={}
    var candidate_meshes:Dictionary={}
    var weak:Array[WeakRef]=[]
    var payload:int=0
    for label in labels:
        var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        if not is_instance_valid(part) or not part.material_override is StandardMaterial3D:return {}
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        var key:String=str(actor.get_path_to(part))
        if not original.has(key) or mat.get_instance_id()==original[key]["material"] or not mat.normal_enabled:return {}
        var mat_id:int=mat.get_instance_id()
        if not materials.has(mat_id):
            materials[mat_id]=true
            weak.append(weakref(mat))
        var mesh_id:int=part.mesh.get_instance_id()
        if mesh_id!=original[key]["mesh"] and not candidate_meshes.has(mesh_id):
            candidate_meshes[mesh_id]=true
            weak.append(weakref(part.mesh))
        var ids:Array[int]=[]
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            if not is_instance_valid(tex):return {}
            var id:int=tex.get_instance_id()
            ids.append(id)
            if textures.has(id):continue
            var im:Image=tex.get_image()
            if im==null or im.get_size()!=Vector2i(128,128) or not im.has_mipmaps():return {}
            var bytes:int=im.get_data().size()
            textures[id]=bytes
            payload+=bytes
            weak.append(weakref(tex))
        var signature:String="%d:%d:%d"%ids
        atlas[signature]=true
    if textures.size()!=atlas.size()*3 or payload!=atlas.size()*152915:return {}
    return {"bytes":payload,"atlases":atlas.keys(),"textures":textures.keys(),"materials":materials.size(),"meshes":candidate_meshes.size(),"weak":weak}

func _roughness_sets(actor:Node3D,labels:Array[String])->int:
    var values:Dictionary={}
    for label in labels:
        var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        if not is_instance_valid(p) or not p.material_override is StandardMaterial3D:return -1
        var mat:StandardMaterial3D=p.material_override as StandardMaterial3D
        values[mat.roughness]=true
    return values.size()

# Two concurrently live factions must not share mutable review resources.
# The first actor may be retired while the second still uses its complete bank.
func _paired_budget(labels:Array[String])->Dictionary:
    var a:Node3D=Models.build("line",0,true,8)
    var b:Node3D=Models.build("line",7,true,8)
    root.add_child(a)
    root.add_child(b)
    for actor in [a,b]:
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
            check(false,"paired certified base");a.free();b.free();return {}
    var original_a:Dictionary=_state(a)
    var original_b:Dictionary=_state(b)
    for actor in [a,b]:
        if not Panels.select(actor,true) or not Soles.select(actor,true) or not Exterior.select(actor,true):
            check(false,"paired combined finishes");a.free();b.free();return {}
    var active_b:Dictionary=_state(b)
    var ra:Dictionary=_budget(a,labels,original_a)
    var rb:Dictionary=_budget(b,labels,original_b)
    if ra.is_empty() or rb.is_empty():
        check(false,"paired accounting");a.free();b.free();return {}
    var shared:int=0
    for id in ra["textures"]:
        if id in rb["textures"]:shared+=1
    check(shared==0,"actor-local texture banks")
    check(ra["bytes"]==611660 and rb["bytes"]==611660,"paired payload")
    check(Panels.select(a,false) and Soles.select(a,false) and Exterior.select(a,false),"paired restore")
    check(_state(a)==original_a and _state(b)==active_b,"other actor unaffected")
    var refs_a:Array=ra["weak"]
    var refs_b:Array=rb["weak"]
    a.free()
    await process_frame
    await process_frame
    var retired:int=0
    var live:int=0
    for item in refs_a:
        if item.get_ref()!=null:retired+=1
    for item in refs_b:
        if item.get_ref()!=null:live+=1
    check(retired==0 and live==26 and _state(b)==active_b,"retired bank released; live bank preserved")
    var warm:Dictionary=_budget(b,labels,original_b)
    check(not warm.is_empty() and warm.get("textures")==rb["textures"] and warm.get("bytes")==rb["bytes"],"live bank after peer retirement")
    b.free()
    await process_frame
    await process_frame
    var remaining:int=0
    for item in refs_b:
        if item.get_ref()!=null:remaining+=1
    check(remaining==0,"second bank released")
    return {"factions":[0,7],"shared_textures":shared,"combined_payload_bytes":ra["bytes"]+rb["bytes"],"first_retained":retired,"second_live_after_first_retired":live,"second_retained":remaining}

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BUDGET_OUT))==OK,"output")
    var rows:Array[Dictionary]=[]
    var labels:Array[String]=[]
    labels.append_array(Panels.PIECES)
    labels.append_array(Soles.PIECES)
    labels.append_array(Exterior.PIECES)
    labels.append(Exterior.CONTACT)
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
            check(false,"certified base");actor.free();continue
        var original:Dictionary=_state(actor)
        var original_triangles:int=_visible_triangles(actor)
        var expected:int=_roughness_sets(actor,Panels.PIECES)+_roughness_sets(actor,Soles.PIECES)+_roughness_sets(actor,Exterior.PIECES)+1
        if not Panels.select(actor,true) or not Soles.select(actor,true) or not Exterior.select(actor,true):
            check(false,"combined finishes");actor.free();continue
        var active:Dictionary=_state(actor)
        var receipt:Dictionary=_budget(actor,labels,original)
        if receipt.is_empty():
            check(false,"missing exact resource accounting");actor.free();continue
        check(expected==4 and receipt["atlases"].size()==4 and receipt["textures"].size()==12 and receipt["bytes"]==611660 and receipt["materials"]==7 and receipt["meshes"]==7,"exact atlas, material and candidate mesh budget")
        check(_visible_triangles(actor)==original_triangles+Exterior.EXTRA_TRIANGLES,"bounded triangle delta")
        var switches:int=0
        for order in [[0,1,2],[2,0,1],[1,2,0]]:
            for index in order:
                match index:
                    0:check(Panels.select(actor,false),"shoulder disable")
                    1:check(Soles.select(actor,false),"sole disable")
                    2:check(Exterior.select(actor,false),"equipment disable")
                switches+=1
            check(_state(actor)==original,"all original resources restored")
            for index in order:
                match index:
                    0:check(Panels.select(actor,true),"shoulder reenable")
                    1:check(Soles.select(actor,true),"sole reenable")
                    2:check(Exterior.select(actor,true),"equipment reenable")
                switches+=1
            check(_state(actor)==active,"warm bank resources reused")
            var warm:Dictionary=_budget(actor,labels,original)
            check(not warm.is_empty() and warm.get("textures")==receipt["textures"] and warm.get("atlases")==receipt["atlases"] and warm.get("bytes")==receipt["bytes"],"same texture allocation across cycles")
        var refs:Array=receipt["weak"]
        var tracked:int=refs.size()
        check(tracked==26,"exact tracked resource count")
        actor.free()
        await process_frame
        await process_frame
        var retained:int=0
        for item in refs:
            if item.get_ref()!=null:retained+=1
        check(retained==0,"retired actor review resources released")
        rows.append({"faction":faction,"atlases":receipt["atlases"].size(),"texture_count":receipt["textures"].size(),"texture_payload_bytes":receipt["bytes"],"materials":receipt["materials"],"candidate_meshes":receipt["meshes"],"switches":switches,"tracked_resources":tracked,"retained_resources":retained,"triangle_delta":Exterior.EXTRA_TRIANGLES})
    var paired:Dictionary=await _paired_budget(labels)
    var file:FileAccess=FileAccess.open(BUDGET_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"paired":paired,"failures":failures,"scope":"unique decoded mipmapped texture payload, not GPU VRAM or device FPS"},"  "))
        file.close()
    if failures==0:print("PASS GUARD COMBINED BODY RESOURCE BUDGET")
    quit(0 if failures==0 else 1)
