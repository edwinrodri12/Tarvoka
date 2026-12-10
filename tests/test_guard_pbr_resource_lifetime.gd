extends "res://tests/test_guard_helmet_panel_studio.gd"
const LIFETIME_OUT:String="res://build/qa/guard-pbr-resource-lifetime"

# Keep weak handles only. Resource object lifetime is not a claim about
# driver residency, Android frame time, or total process memory.
func _weak_resources(actor:Node3D)->Dictionary:
    var out:Dictionary={}
    for label in [HelmetBoot.HELMET,Jaw.CHIN]:
        var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        if not is_instance_valid(part) or not part.mesh is ArrayMesh or not part.material_override is StandardMaterial3D:return {}
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        if not mat.normal_enabled or mat.albedo_texture==null or mat.roughness_texture==null or mat.normal_texture==null:return {}
        for pair in [["mesh",part.mesh],["material",mat],["albedo",mat.albedo_texture],["normal",mat.normal_texture],["roughness",mat.roughness_texture]]:
            var key:String=label+"/"+str(pair[0])
            var resource:Resource=pair[1] as Resource
            if resource==null:return {}
            out[key]={"ref":weakref(resource),"id":str(resource.get_instance_id())}
    return out

func _alive(rows:Dictionary)->int:
    var count:int=0
    for key in rows:
        var w:WeakRef=rows[key]["ref"]
        var resource:Variant=w.get_ref()
        if resource!=null:
            check(str(resource.get_instance_id())==rows[key]["id"],"same private resource identity")
            count+=1
    return count

func _same_resources(a:Dictionary,b:Dictionary)->bool:
    if a.size()!=10 or b.size()!=10:return false
    for key in a:
        if not b.has(key) or a[key]["id"]!=b[key]["id"]:return false
    return true

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LIFETIME_OUT))==OK,"output")
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var rows:Array[Dictionary]=[]
    var unique:Dictionary={}
    var archived:Array[Dictionary]=[]
    for faction in range(8):
        studio.call("_display_role","line")
        studio.faction_picker.select(faction)
        studio.faction_picker.item_selected.emit(faction)
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"real guard entry")
        await process_frame
        var actor:Node3D=studio.model_root
        _panel_press(studio,"Casco curvo · comparar")
        _panel_press(studio,"Carcasa y cuello · comparar")
        var baseline:Dictionary=_state(actor)
        _panel_press(studio,"Casco PBR · comparar")
        for i in range(3):_panel_press(studio,"Máscara 3D · comparar")
        check(actor.has_meta(HelmetDetail.FLAG) and MaskModesLive.mode(actor)==3,"both actual PBR layers active")
        var resources:Dictionary=_weak_resources(actor)
        check(resources.size()==10 and _alive(resources)==10,"ten actual private resources")
        for key in resources:
            var id:String=resources[key]["id"]
            check(not unique.has(id),"not aliased across actor or resource types")
            unique[id]=true
        var candidate:Dictionary=_state(actor)
        # Turn both off and back on three times without rebuilding the actor.
        for cycle in range(3):
            _panel_press(studio,"Máscara 3D · comparar")
            _panel_press(studio,"Casco PBR · comparar")
            check(_state(actor)==baseline and _alive(resources)==10,"inactive actor-owned cache retained")
            _panel_press(studio,"Casco PBR · comparar")
            for i in range(3):_panel_press(studio,"Máscara 3D · comparar")
            check(_state(actor)==candidate and _same_resources(resources,_weak_resources(actor)),"exact warm mesh/material/texture identities")
        var actor_ref:WeakRef=weakref(actor)
        # Half the actors leave while active; half leave with warm inactive
        # banks, so both paths must release every private resource.
        if faction%2==1:
            _panel_press(studio,"Máscara 3D · comparar")
            _panel_press(studio,"Casco PBR · comparar")
            check(_state(actor)==baseline and _alive(resources)==10,"inactive cache before role change")
        studio.call("_display_role","infantry_engineer")
        await process_frame
        await process_frame
        var retained:int=_alive(resources)
        check(actor_ref.get_ref()==null and retained==0,"actor and all ten resources released")
        archived.append(resources)
        rows.append({"faction":faction,"resources":resources.size(),"warm_cycles":3,"leave_active":faction%2==0,"retained":retained})
    studio.free()
    await process_frame
    await process_frame
    var retained:int=0
    for resources in archived:retained+=_alive(resources)
    check(unique.size()==80 and retained==0,"80 distinct resources, no retained private objects")
    var file:FileAccess=FileAccess.open(LIFETIME_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"unique_resources":unique.size(),"retained":retained,"failures":failures,"scope":"Godot resource objects only, not physical GPU memory"},"  "))
        file.close()
    if failures==0:print("PASS GUARD PBR PRIVATE RESOURCE LIFETIME")
    quit(0 if failures==0 else 1)
