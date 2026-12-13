extends "res://tests/test_a08_integral_bastion_matrix.gd"
const Production=preload("res://scripts/ui/A08ProductionArt.gd")
const RELEASE_OUT:String="res://build/qa/a08-production"
const STUDIO_ADAPTER_PATH:String="res://scripts/ui/BastionStudioAdapter.gd"

# Resolve ancestor motion/visibility without global_transform: these factory
# variants are deliberately off-tree and no renderer is needed for the digest.
func relative_state(actor:Node3D,part:MeshInstance3D)->Array:
    var transform:Transform3D=Transform3D.IDENTITY
    var visible:bool=true
    var current:Node3D=part
    while current!=actor:
        if current==null:
            check(false,"mesh outside actor hierarchy")
            return []
        transform=current.transform*transform
        visible=visible and current.visible
        current=current.get_parent() as Node3D
    return [transform,visible]

# Hash actual meshes, their geometry and material properties, including
# complete texture pixels, independently of resource object identities.
func visual_digest(actor:Node3D)->String:
    var h:=HashingContext.new()
    check(h.start(HashingContext.HASH_SHA256)==OK,"digest start")
    var textures:Dictionary={}
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        var mat:=part.material_override as StandardMaterial3D
        if mat==null or part.mesh==null:
            check(false,"missing production resource")
            continue
        var arrays:Array=[]
        for i in range(part.mesh.get_surface_count()):arrays.append(part.mesh.surface_get_arrays(i))
        var properties:Dictionary={}
        for descriptor in mat.get_property_list():
            if int(descriptor.usage)&PROPERTY_USAGE_STORAGE:
                var key:String=str(descriptor.name)
                var value:Variant=mat.get(key)
                if value is Texture2D:
                    if not textures.has(value):
                        var image:Image=value.get_image()
                        var image_hash:=HashingContext.new()
                        check(image_hash.start(HashingContext.HASH_SHA256)==OK and image_hash.update(image.get_data())==OK,"texture digest")
                        textures[value]=[image.get_size(),image.get_format(),image.has_mipmaps(),image_hash.finish().hex_encode()]
                    properties[key]=textures[value]
                elif typeof(value)==TYPE_OBJECT:
                    check(value==null,"unexpected production material object "+key)
                    properties[key]=null
                else:properties[key]=value
        check(h.update(var_to_bytes([str(actor.get_path_to(part)),part.transform,part.visible,relative_state(actor,part),arrays,properties]))==OK,"digest part and ancestor state")
    return h.finish().hex_encode()

func actual_variants()->Array[Dictionary]:
    var rows:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var official:=Models.build("bomber",faction,true,lod)
            var reference:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true) if lod==13 else Art.build(faction,lod)
            if lod==13:check(Production.Stack.set_level(reference,6) and Production.Coated.apply(reference),"certified predecessor")
            check(Production.valid(official),"production identity")
            if official==null:
                reference.free()
                continue
            var expected:=visual_digest(reference)
            check(visual_digest(official)==expected,"exact accepted geometry and textures")
            if lod<13:
                var official_batches:int=Art.batch_tactical(official)
                var reference_batches:int=Art.batch_tactical(reference)
                var batched_digest:String=visual_digest(reference)
                check(official_batches==reference_batches and official_batches>0 and visual_digest(official)==batched_digest,"exact nonzero tactical batching")
                # Poses restore the actor in its current representation.
                # Keep the accepted unbatched digest above, but compare the
                # subsequent idle restoration to the actual batched rest.
                expected=batched_digest
            for action in [["idle",0.0,1],["idle",0.0,2],["idle",0.0,3],["idle",0.0,4],["move",0.25,0],["attack",0.5,0],["impact",0.3,1],["destroy",1.0,4],["idle",0.0,0]]:
                check(Art.pose(official,action[0],action[1],action[2]) and Art.pose(reference,action[0],action[1],action[2]),"actual pose")
                var posed_digest:String=visual_digest(official)
                check(posed_digest==visual_digest(reference),"exact production action "+str(action))
                var pristine:bool=action[0]=="idle" and action[2]==0
                check((posed_digest==expected)==pristine,"pose changes actual visible geometry or ancestor transforms "+str(action))
                check(Production.valid(official),"identity through damage")
            check(Art.repaint(official,(faction+2)%8) and Art.repaint(reference,(faction+2)%8) and visual_digest(official)==visual_digest(reference),"exact faction repaint")
            rows.append({"faction":faction,"lod":lod,"reference":expected,"production":Production.evidence(official)})
            official.free()
            reference.free()
    return rows

func actual_role(studio:Control,role:String)->void:
    var picker:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find(role)
    check(index>=0,"catalog role")
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame

func _run()->void:
    # Certify the actual A08 Studio depth range, not an artificial 100-unit frustum.
    # Android-only CI deliberately removes the web Studio adapter before
    # importing resources. Keep this script importable there, but require
    # the actual adapter (and its real constants) when this QA is executed.
    if not ResourceLoader.exists(STUDIO_ADAPTER_PATH):
        check(false,"actual Studio adapter required for production QA")
        quit(1)
        return
    var adapter:=load(STUDIO_ADAPTER_PATH) as Script
    if adapter==null:
        check(false,"actual Studio adapter failed to load")
        quit(1)
        return
    var constants: Dictionary=adapter.get_script_constant_map()
    if not constants.has("A08_REVIEW_NEAR") or not constants.has("A08_REVIEW_FAR"):
        check(false,"actual Studio clipping constants missing")
        quit(1)
        return
    _matrix_clip_override=Vector2(float(constants["A08_REVIEW_NEAR"]),float(constants["A08_REVIEW_FAR"]))
    check(_matrix_clip_override==Vector2(0.5,24.0),"certified actual Studio clipping planes")
    var folder:String=ProjectSettings.globalize_path(RELEASE_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var variants:=actual_variants()
    check(variants.size()==27,"complete production variants")
    root.size=Vector2i(1280,720)
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await actual_role(studio,"apc")
    var model:=studio.get("model_root") as Node3D
    studio.set_process(false)
    model.rotation_degrees.y=0.0
    var bastion:=await matrix_capture(studio,model,_world_corners(model),"bastion",folder)
    studio.set_process(true)
    await actual_role(studio,"bomber")
    studio.set_process(false)
    model=studio.get("model_root") as Node3D
    model.rotation_degrees.y=0.0
    check(Production.valid(model) and model.has_meta(Production.FLAG),"default real Studio hero")
    check((studio.get("detail_label") as Label).text.contains("V"+Production.RELEASE+" FINAL"),"honest final label")
    var e:Dictionary=studio.call("_a08_entry_evidence")
    check(e.get("production")==Production.evidence(model) and not e.has("review") and not e.has("integral_coated"),"single production receipt")
    check(e.get("triangles")==6756 and e.get("visible_meshes")==128 and e.get("transparent")==0,"exact final visible inventory")
    var reference:=_world_corners(model)
    var digest:=visual_digest(model)
    var final:=await matrix_capture(studio,model,reference,"final",folder)
    check(studio.call("_a08_set_review_mode","satin") and studio.call("_a08_set_coated_review",true),"explicit historical comparison")
    model=studio.get("model_root") as Node3D
    model.rotation_degrees.y=0.0
    check(visual_digest(model)==digest,"same previously approved eight layers")
    var approved:=await matrix_capture(studio,model,reference,"approved",folder)
    check(final==approved,"exact same camera and resources")
    check(studio.call("_a08_set_production"),"return to official")
    model=studio.get("model_root") as Node3D
    for lod in [6,8,13]:
        studio.call("_studio_run_animation","a08_lod%d"%lod)
        model=studio.get("model_root") as Node3D
        check(Production.valid(model) and model.get_meta("a08_lod")==lod,"actual LOD selection")
        check(model.has_meta(Production.FLAG)==(lod==13),"hero never enters battle LOD")
        var state:Dictionary=studio.call("_a08_entry_evidence")
        check(state.get("production")==Production.evidence(model),"actual selected production receipt")
    for stage in range(1,5):
        studio.call("_studio_run_animation","damage_%d"%stage)
        check(Production.valid(model) and Art.stage(model)==stage,"official damage")
    studio.call("_studio_run_animation","damage_0")
    check(Art.stage(model)==0 and visual_digest(model)==digest,"official exact repair")
    await actual_role(studio,"line")
    await actual_role(studio,"bomber")
    model=studio.get("model_root") as Node3D
    check(Production.valid(model) and model.has_meta(Production.FLAG),"production reselected by default")
    var f:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(f!=null,"receipt")
    if f!=null:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"variants":variants,"bastion":bastion,"final":final,"approved":approved,"failures":failures},"  "))
        f.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 PRODUCTION DEFAULT, 27 VARIANTS AND LIVE CATALOG")
    quit(0 if failures==0 else 1)
