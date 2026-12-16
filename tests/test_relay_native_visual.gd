extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const Identity=preload("res://scripts/ui/FactionIdentity.gd")
const Relay=preload("res://scripts/core/RelayControl.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("FAIL RELAY ART: "+label)
func triangles(mesh:ArrayMesh)->int:
    var total:int=0
    for i in range(mesh.get_surface_count()):
        var arrays:Array=mesh.surface_get_arrays(i)
        var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        total+=int((indices.size() if not indices.is_empty() else vertices.size())/3.0)
    return total
func check_model(actor:MeshInstance3D,expected:Color,detail:int)->void:
    check(actor.has_meta("relay_visual_revision") and actor.mesh is ArrayMesh,"native relay model")
    check(actor.get_meta("relay_detail")==detail,"detail profile")
    check(actor.get_meta("relay_public_color")==expected,"public faction identity")
    var mesh:ArrayMesh=actor.mesh
    check(mesh.get_surface_count()==3 and mesh.get_aabb().is_finite(),"three finite material surfaces")
    var bounds:AABB=mesh.get_aabb()
    check(bounds.size.x<=1.10 and bounds.size.z<=1.10 and bounds.size.y<1.90 and absf(bounds.position.y)<0.01,"compact grounded footprint")
    var material:StandardMaterial3D=actor.get_active_material(2) as StandardMaterial3D
    check(material!=null and material.albedo_color==expected and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"actual opaque ownership material")
    var base_material:StandardMaterial3D=mesh.surface_get_material(2) as StandardMaterial3D
    check(base_material!=null and base_material.albedo_color==Color("#A9ADA5")
        and material!=base_material,"shared geometry retains neutral immutable ownership material")
    check(triangles(mesh)<=720,"bounded triangles")
func _run()->void:
    var map:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):row.append("plain")
        map.append(row)
    var fixture:Dictionary=Session.start([Roles.make_unit("friendly",0,Vector2i(1,1),"line"),Roles.make_unit("rival",1,Vector2i(8,6),"line")],map,0,false,true,false,false)
    fixture["control"]=Relay.create(map)
    var cell:Vector2i=fixture["control"]["nodes"][0]["pos"]
    var other:Vector2i=fixture["control"]["nodes"][1]["pos"]
    fixture["control"]["nodes"][0]["owner"]=0
    fixture["control"]["nodes"][1]["owner"]=1
    var sight:Dictionary={"explored":{cell:true,other:true},"visible":{cell:true,other:true}}
    # All eight faction choices appear on actual public terrain.
    var name:String="Instalacion3D_relay_%d_%d"%[cell.x,cell.y]
    var other_name:String="Instalacion3D_relay_%d_%d"%[other.x,other.y]
    for faction in range(8):
        fixture[Identity.STATE_FIELD]={"0":Style.FACTIONS[faction]["key"],"1":Style.FACTIONS[(faction+1)%8]["key"]}
        var before:Dictionary=fixture.duplicate(true)
        for detail in [8,13]:
            var scene:Node3D=Terrain.build(fixture,"",0,false,false,false,false,false,detail==13,sight)
            check(scene!=null and scene.get_meta("render_stats")["sites"]==2,"real tactical objective count")
            if scene==null:continue
            var actor:MeshInstance3D=scene.get_node_or_null(name) as MeshInstance3D
            var rival:MeshInstance3D=scene.get_node_or_null(other_name) as MeshInstance3D
            if actor==null or rival==null:
                check(false,"actual relay nodes");scene.free();continue
            check_model(actor,Style.faction_color(faction),detail)
            check_model(rival,Style.faction_color((faction+1)%8),detail)
            check(actor.mesh==rival.mesh and actor.get_active_material(2)!=rival.get_active_material(2),
                "both real objectives share geometry but not ownership material")
            check(actor.get_meta("owner_public")==0 and rival.get_meta("owner_public")==1,"actual owner metadata")
            check(scene.get_meta("render_stats")["missing_site_models"]==0,"no missing model")
            root.add_child(scene)
            await RenderingServer.frame_post_draw
            await process_frame
            scene.free()
            await process_frame
        check(fixture==before,"read-only fixture")
    var hidden:Dictionary={"explored":{cell:true},"visible":{}}
    fixture["units"][1]["pos"]=cell
    var fog_scene:Node3D=Terrain.build(fixture,"",0,false,false,false,false,false,false,hidden)
    var fog_actor:MeshInstance3D=fog_scene.get_node_or_null(name) as MeshInstance3D
    check(fog_actor!=null and fog_actor.get_meta("owner_public")==-1,"fog masks actual ownership")
    if fog_actor!=null:
        check_model(fog_actor,Color("#A9ADA5"),8)
        check(not fog_actor.get_meta("relay_occupied_public") and fog_actor.scale==Vector3.ONE,"fog masks hidden occupancy")
    check(fog_scene.get_node_or_null(other_name)==null,"unexplored relay absent")
    root.add_child(fog_scene)
    await process_frame
    fog_scene.free()
    fixture["units"][0]["pos"]=cell
    fixture["units"][1]["pos"]=Vector2i(8,6)
    var visible:Node3D=Terrain.build(fixture,"",0,false,false,false,false,false,true,sight)
    var occupied:MeshInstance3D=visible.get_node(name) as MeshInstance3D
    check(occupied.get_meta("relay_occupied_public") and occupied.scale==Vector3.ONE*0.72,"public occupant preserves readable relay")
    var world_box:AABB=occupied.transform*occupied.get_aabb()
    var center:Vector3=Terrain.world_at(cell)
    check(absf(world_box.position.z-center.z)<=Terrain.CELL*0.5 and absf(world_box.end.z-center.z)<=Terrain.CELL*0.5,"occupied model remains inside tile")
    root.add_child(visible)
    await process_frame
    visible.free()
    await process_frame
    var low:MeshInstance3D=Terrain.build_relay_visual(Color("#A9ADA5"),false)
    var hero:MeshInstance3D=Terrain.build_relay_visual(Style.faction_color(6),true,low.mesh as ArrayMesh)
    check(hero.mesh!=low.mesh and triangles(hero.mesh)>triangles(low.mesh),
        "wrong-detail shared mesh is rejected; hero adds geometric detail")
    var peer:MeshInstance3D=Terrain.build_relay_visual(Style.faction_color(3),true,hero.mesh as ArrayMesh)
    check(peer.mesh==hero.mesh and peer.get_active_material(2)!=hero.get_active_material(2),
        "same-detail instances share the native ArrayMesh only")
    var peer_material:StandardMaterial3D=peer.get_active_material(2) as StandardMaterial3D
    peer_material.albedo_color=Color.WHITE
    check_model(hero,Style.faction_color(6),13)
    root.add_child(peer)
    await process_frame
    peer.free()
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/qa/relay-visual"))
    var view:=SubViewport.new()
    view.size=Vector2i(800,600)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#172934")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color.WHITE
    env.environment.ambient_light_energy=0.65
    view.add_child(env)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-45,-35,0)
    light.light_energy=1.4
    view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=3.5
    view.add_child(camera)
    camera.position=Vector3(3,2.6,4)
    camera.look_at(Vector3(0,0.85,0))
    camera.current=true
    view.add_child(low)
    view.add_child(hero)
    low.position.x=-0.65
    hero.position.x=0.65
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"real framebuffer")
    if image!=null and not image.is_empty():
        check(image.save_png("res://build/qa/relay-visual/relay-comparison.png")==OK,"save native comparison")
    view.free()
    if failures==0:print("PASS RELAY ART: eight factions, two LODs, public fog and occupancy, native capture")
    quit(int(failures>0))
