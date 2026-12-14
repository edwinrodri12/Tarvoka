extends SceneTree
# Resource identity and CPU image-payload budgets, NOT a physical Android FPS test.
const Art=preload("res://scripts/ui/M06SubmarineV1.gd")
const OUT:String="res://build/qa/m06-gallery/resources.json"
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M06 RESOURCES: "+label)
func draw_budget(actor:Node3D)->Vector2i:
    var result:=Vector2i.ZERO
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.is_visible_in_tree():
            result.x+=1
            result.y+=part.mesh.get_faces().size()/3
    return result
func same_meshes(reference:Node3D,actor:Node3D)->void:
    for node in reference.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        var other:=actor.get_node_or_null(reference.get_path_to(part)) as MeshInstance3D
        check(other!=null and other.mesh==part.mesh,"same cached mesh "+str(part.name))
func _run()->void:
    check(Art._meshes.is_empty() and Art._textures.is_empty() and Art._fx_shaders.is_empty(),"cold process")
    var tactical:Array[Node3D]=[]
    var firsts:Dictionary={}
    var total:=Vector2i.ZERO
    var start:int=Time.get_ticks_usec()
    for i in range(32):
        var lod:int=6 if i%2==0 else 8
        var actor:=Art.build(i%8,lod)
        root.add_child(actor)
        tactical.append(actor)
        if firsts.has(lod):
            same_meshes(firsts[lod],actor)
        else:
            firsts[lod]=actor
        total+=draw_budget(actor)
    var tactical_us:int=Time.get_ticks_usec()-start
    check(total==Vector2i(368,23936),"32-actor tactical visible geometry")
    check(Art._textures.is_empty() and Art._fx_shaders.is_empty(),"no inspection textures or shader allocation in tactical-only process")
    var tactical_meshes:Dictionary=Art._meshes.duplicate()
    var paint0:=tactical[0].get_node("Body/Hull") as MeshInstance3D
    var paint2:=tactical[2].get_node("Body/Hull") as MeshInstance3D
    var saved_color:Color=paint2.material_override.albedo_color
    check(paint0.material_override!=paint2.material_override,"instance-local tactical materials")
    check(Art.repaint(tactical[0],7) and paint2.material_override.albedo_color==saved_color,"repaint never mutates another actor")
    var node_counts:Dictionary={}
    for actor in tactical:
        node_counts[actor.get_instance_id()]=actor.find_children("*","MeshInstance3D",true,false).size()
    start=Time.get_ticks_usec()
    for cycle in range(8):
        for phase in [0.0,0.25,0.5,0.75,1.0]:
            for actor in tactical:
                check(Art.pose(actor,"move" if cycle%2==0 else "impact",phase,cycle%4),"valid fleet pose")
    var pose_us:int=Time.get_ticks_usec()-start
    for actor in tactical:
        check(actor.find_children("*","MeshInstance3D",true,false).size()==node_counts[actor.get_instance_id()],"no per-pose mesh node allocation")
        Art.pose(actor,"idle",0.0,0)
    check(Art._meshes==tactical_meshes and Art._textures.is_empty() and Art._fx_shaders.is_empty(),"pose cache remains unchanged")
    start=Time.get_ticks_usec()
    var hero:=Art.build(-1,13)
    root.add_child(hero)
    var cold_hero_us:int=Time.get_ticks_usec()-start
    check(draw_budget(hero)==Vector2i(44,5784),"inspection geometry budget")
    var hero_meshes:Dictionary=Art._meshes.duplicate()
    var hero_textures:Dictionary=Art._textures.duplicate()
    var shader_cache:Dictionary=Art._fx_shaders.duplicate()
    var heroes:Array[Node3D]=[hero]
    start=Time.get_ticks_usec()
    for faction in range(8):
        var actor:=Art.build(faction,13)
        root.add_child(actor)
        heroes.append(actor)
        same_meshes(hero,actor)
        check(draw_budget(actor)==Vector2i(44,5784),"inspection faction geometry parity")
        var hull:=actor.get_node("Body/Hull") as MeshInstance3D
        var reference:=hero.get_node("Body/Hull") as MeshInstance3D
        check(hull.material_override!=reference.material_override,"independent hero paint")
        for field in ["albedo_texture","normal_texture","roughness_texture"]:
            check(hull.material_override.get(field)==reference.material_override.get(field),"shared hero texture "+field)
    var warm_hero_us:int=Time.get_ticks_usec()-start
    check(Art._meshes==hero_meshes and Art._textures==hero_textures and Art._fx_shaders==shader_cache,"no resource cache growth for eight additional inspection variants")
    check(Art._fx_shaders.size()==2,"two shared authored shaders")
    var first:=hero.get_node("Body/Damage/Smoke/Puff_0") as MeshInstance3D
    var second:=heroes[1].get_node("Body/Damage/Smoke/Puff_0") as MeshInstance3D
    check(first.material_override!=second.material_override and first.material_override.shader==second.material_override.shader,"shared shader, isolated phase uniforms")
    Art.pose(hero,"idle",0.37,3)
    check(is_equal_approx(float(first.material_override.get_shader_parameter("phase")),0.37) and is_equal_approx(float(second.material_override.get_shader_parameter("phase")),0.0),"independent hero animation phases")
    Art.pose(hero,"idle",0.0,0)
    var image_bytes:int=0
    var unique:Dictionary={}
    for key in Art._textures:
        var texture:ImageTexture=Art._textures[key]
        if unique.has(texture.get_instance_id()):
            continue
        unique[texture.get_instance_id()]=true
        var image:Image=texture.get_image()
        check(image!=null and image.has_mipmaps(),"actual cached texture payload")
        if image!=null:
            image_bytes+=image.get_data().size()
    check(image_bytes>0 and image_bytes<=2621440,"bounded inspection image payload")
    var report:Dictionary={"revision":Art.REVISION,"source_commit":OS.get_environment("GITHUB_SHA"),"tactical_actors":32,"tactical_visible_meshes":total.x,"tactical_visible_triangles":total.y,"tactical_texture_count":0,"tactical_shader_count":0,"inspection_unique_texture_count":unique.size(),"inspection_image_payload_bytes":image_bytes,"inspection_shared_shaders":Art._fx_shaders.size(),"cached_meshes_tactical":tactical_meshes.size(),"cached_meshes_with_inspection":hero_meshes.size(),"timing_us":{"tactical_32_cold":tactical_us,"tactical_1280_poses":pose_us,"inspection_first":cold_hero_us,"inspection_8_warm":warm_hero_us},"physical_android_validation":false,"scope":"native software-renderer resource identity and CPU image bytes, not FPS or GPU allocation","failures":failures}
    var f:=FileAccess.open(OUT,FileAccess.WRITE)
    check(f!=null,"resource receipt")
    if f!=null:
        f.store_string(JSON.stringify(report,"  "))
        f.close()
    for actor in tactical:
        actor.free()
    for actor in heroes:
        actor.free()
    if failures==0:
        print("PASS M06 RESOURCES: 32 tactical actors, nine inspection variants, cached maps and isolated uniforms")
    quit(0 if failures==0 else 1)
