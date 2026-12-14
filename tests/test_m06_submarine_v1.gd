extends SceneTree
const Art=preload("res://scripts/ui/M06SubmarineV1.gd")
var failures: int=0
var scene: Node3D
var view: SubViewport
const OUT="res://build/qa/m06-v1/"

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("M06 QA: "+label)

func mesh_key(v: Vector3) -> String:
    return "%d,%d,%d"%[roundi(v.x*100000),roundi(v.y*100000),roundi(v.z*100000)]

func closed(mesh: Mesh) -> void:
    var faces: PackedVector3Array=mesh.get_faces()
    var edges: Dictionary={}
    for i in range(0,faces.size(),3):
        var a:=faces[i]
        var b:=faces[i+1]
        var c:=faces[i+2]
        check(a.is_finite() and b.is_finite() and c.is_finite() and (b-a).cross(c-a).length()>0.0000001,"finite nondegenerate face")
        for pair in [[a,b],[b,c],[c,a]]:
            var keys: Array[String]=[mesh_key(pair[0]),mesh_key(pair[1])]
            keys.sort()
            var key: String=keys[0]+"|"+keys[1]
            edges[key]=int(edges.get(key,0))+1
    for key in edges:
        check(edges[key]==2,"closed edge")

func counts(actor: Node3D) -> Vector2i:
    var result:=Vector2i.ZERO
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.is_visible_in_tree():
            result.x+=1
            result.y+=part.mesh.get_faces().size()/3
    return result

func fitted(actor: Node3D) -> void:
    var hull:=actor.get_node("Body/Hull") as MeshInstance3D
    var previous: Array[MeshInstance3D]=[]
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.has_meta("m06_relief_side"):
            continue
        var side: int=int(part.get_meta("m06_relief_side"))
        var bounds: Rect2=part.get_meta("m06_relief_bounds")
        for prior in previous:
            if int(prior.get_meta("m06_relief_side"))==side:
                var other: Rect2=prior.get_meta("m06_relief_bounds")
                check(not bounds.intersects(other),"no coplanar overlapping reliefs")
        previous.append(part)
        var outward:=Vector3.UP if side==2 else Vector3(side,0,0)
        for vertex in part.mesh.get_faces():
            var uv:=Vector2(vertex.x,vertex.z) if side==2 else Vector2(vertex.z,vertex.y)
            var support:=Art._surface(hull.mesh,uv.x,uv.y,side)
            var depth: float=(vertex-support).dot(outward)
            check(support.is_finite() and (absf(depth-0.023)<0.0002 or absf(depth+0.032)<0.0002),"relief fitted vertex")
        closed(part.mesh)

func water_poses(actor: Node3D,lod: int,baseline: Vector2i) -> void:
    var water:=actor.get_node("WaterFX") as Node3D
    var wake:=water.get_node("Wake") as Node3D
    var foam:=water.get_node("Disturbance") as Node3D
    var bubbles:=water.get_node("Bubbles") as Node3D
    check(water.get_parent()==actor,"water stays independent of diving body")
    check(wake.get_child_count()==(6 if lod==13 else 4) and foam.get_child_count()==(8 if lod==13 else 4) and bubbles.get_child_count()==(8 if lod==13 else 4),"bounded FX allocations")
    var crest_mesh: Mesh=(wake.get_child(0) as MeshInstance3D).mesh
    for group in [wake,foam]:
        for node in group.get_children():
            check((node as MeshInstance3D).mesh==crest_mesh,"shared foam mesh")
    var bubble_mesh: Mesh=(bubbles.get_child(0) as MeshInstance3D).mesh
    for node in bubbles.get_children():
        check((node as MeshInstance3D).mesh==bubble_mesh,"shared bubble mesh")
    for step in range(33):
        var phase: float=float(step)/32.0
        Art.pose(actor,"move",phase,0)
        check(wake.visible and not foam.visible and not bubbles.visible,"distinct move wake")
        check(counts(actor)==baseline+Vector2i(wake.get_child_count(),wake.get_child_count()*64),"wake visible budget")
        for part in wake.get_children():
            check(is_equal_approx(part.position.y,Art.WATER_Y),"wake fixed surface")
        for action in ["dive","surface","impact","sink"]:
            Art.pose(actor,action,phase,4 if action=="sink" else 0)
            var active: bool=step>0 and step<32
            check(not wake.visible and foam.visible==active and bubbles.visible==active,"bounded transient surface effects")
            if active:
                for part in foam.get_children():
                    check(part.transform.is_finite() and is_equal_approx(part.position.y,Art.WATER_Y),"foam independent of body depth")
                for part in bubbles.get_children():
                    check(part.transform.is_finite() and part.position.y<=Art.WATER_Y+0.011,"bubbles remain below surface")
    Art.pose(actor,"dive",0.62,0)
    var saved: Transform3D=foam.get_child(0).transform
    Art.pose(actor,"impact",0.24,2)
    Art.pose(actor,"dive",0.62,0)
    check(foam.get_child(0).transform.is_equal_approx(saved),"deterministic scrub")
    Art.pose(actor,"sink",1.0,4)
    check(not wake.visible and not foam.visible and not bubbles.visible,"completed wreck clears FX")
    Art.pose(actor,"idle",0.0,0)
    check(counts(actor)==baseline and not wake.visible and not foam.visible and not bubbles.visible,"restored D0 clears water")

func capture(label: String) -> void:
    await process_frame
    await RenderingServer.frame_post_draw
    var image:=view.get_texture().get_image()
    check(not image.is_empty(),"real raster "+label)
    check(image.save_png(OUT+label+".png")==OK,"save "+label)

func _run() -> void:
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
    view=SubViewport.new()
    view.size=Vector2i(960,720)
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    view.own_world_3d=true
    root.add_child(view)
    scene=Node3D.new()
    view.add_child(scene)
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#293541")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color.WHITE
    env.environment.ambient_light_energy=0.65
    scene.add_child(env)
    for angle in [Vector3(-45,-35,0),Vector3(-35,145,0)]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=angle
        light.light_energy=0.85
        scene.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=6.9
    scene.add_child(camera)
    camera.position=Vector3(6,4.5,-7)
    camera.look_at(Vector3(0,0.35,0))
    camera.current=true
    var variants: Array=[]
    var previous:=Vector2i.ZERO
    for lod in [6,8,13]:
        var baseline:=Vector2i.ZERO
        for faction in range(-1,8):
            var actor:=Art.build(faction,lod)
            check(Art.has_model(actor),"identity")
            scene.add_child(actor)
            var budget:=counts(actor)
            if faction==-1:
                baseline=budget
                check(budget.x>0 and budget.y>previous.y,"LOD progression")
                previous=budget
                fitted(actor)
                water_poses(actor,lod,baseline)
                for part in actor.find_children("*","MeshInstance3D",true,false):
                    if (part as MeshInstance3D).mesh is ArrayMesh:
                        closed(part.mesh)
            else:
                check(budget==baseline,"faction topology parity")
            for stage in range(5):
                for action in ["idle","move","dive","surface","impact","sink"]:
                    for t in [0.0,0.25,0.5,0.75,1.0]:
                        check(Art.pose(actor,action,t,stage),"valid pose")
                        check((actor.get_node("Body") as Node3D).transform.is_finite(),"finite body")
            Art.pose(actor,"idle",0.0,0)
            check((actor.get_node("Body") as Node3D).transform.is_equal_approx(Transform3D.IDENTITY),"restored body")
            check(counts(actor)==baseline,"restored budget")
            if lod==13:
                await capture("faction_%d"%faction)
            variants.append({"lod":lod,"faction":faction,"meshes":budget.x,"triangles":budget.y})
            scene.remove_child(actor)
            actor.free()
    var hero:=Art.build(-1,13)
    scene.add_child(hero)
    var angles: Array[Vector3]=[Vector3(6,4.5,-7),Vector3(-6,4.5,7),Vector3(8,0.6,0),Vector3(-8,0.6,0),Vector3(0,8,0.01),Vector3(0,-8,0.01)]
    for i in range(angles.size()):
        camera.position=angles[i]
        camera.look_at(Vector3(0,0.32,0))
        await capture("view_%d"%i)
    camera.position=angles[0]
    camera.look_at(Vector3(0,0.0,0))
    for action in ["move","dive","surface","impact","sink"]:
        Art.pose(hero,action,0.65,4 if action=="sink" else 0)
        await capture("action_"+action)
    Art.pose(hero,"sink",1.0,4)
    await capture("settled_sink")
    for stage in range(1,5):
        Art.pose(hero,"idle",0.0,stage)
        await capture("damage_%d"%stage)
    camera.position=angles[1]
    camera.look_at(Vector3(0,0.0,0))
    for stage in [1,2,3]:
        Art.pose(hero,"idle",0.0,stage)
        await capture("reverse_damage_%d"%stage)
    camera.position=angles[0]
    camera.look_at(Vector3(0,0.0,0))
    Art.pose(hero,"idle",0.0,0)
    await capture("restored")
    var receipt:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    receipt.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"revision":Art.REVISION,"variants":variants,"failures":failures}, "  "))
    receipt.close()
    scene.remove_child(hero)
    hero.free()
    view.queue_free()
    if failures==0:
        print("PASS M06 NATIVE V1: closed geometry, factions, LOD, poses and real PNG")
    quit(0 if failures==0 else 1)
