extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const Identity=preload("res://scripts/ui/FactionIdentity.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 battle: "+label)

func sea()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows

func read_model(scene:Node3D,id:String)->Node3D:
    return scene.get_node_or_null("Unidad3D_"+id) as Node3D

func stage(hp:int)->int:
    return 0 if hp>=9 else (1 if hp>=6 else (2 if hp>=3 else 3))

func capture(scene:Node3D,label:String,focus:Vector3)->void:
    var view:=SubViewport.new()
    view.size=Vector2i(900,650)
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    scene.reparent(view,false)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263a48")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.75
    world.environment=env
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.size=7.0
    view.add_child(cam)
    cam.position=focus+Vector3(5,8,6)
    cam.look_at(focus)
    cam.current=true
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-battle")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"battle capture directory")
    check(image!=null and not image.is_empty() and image.get_size()==Vector2i(900,650),"actual battle framebuffer "+label)
    if image!=null and not image.is_empty():
        check(image.save_png(folder+"/"+label+".png")==OK,"archive battle framebuffer "+label)
    view.free()

func check_tactical_glazing(model:Node3D)->void:
    if model==null:
        check(false,"missing actual tactical model for glazing")
        return
    check(model.get_meta("m03_tactical_glazing_batched",false)==true,"actual battlefield uses approved glazing batch")
    var batch:=model.get_node_or_null("Buque/LoteEstatico_0") as MeshInstance3D
    check(batch!=null and batch.mesh!=null,"actual tactical combined mesh")
    if batch==null or batch.mesh==null:
        return
    check(batch.mesh.get_faces().size()==180 and batch.transform==Transform3D.IDENTITY,"five boxes preserve 60 triangles")
    var labels:Array=batch.get_meta("m03_static_batch_sources",[])
    var expected:Array[String]=["Ventana_-1","Ventana_0","Ventana_1","CristalLateral_-1","CristalLateral_1"]
    check(labels.size()==5,"exact five sources")
    for name in expected:
        check(name in labels and not model.has_node("Buque/"+name),"only selected glazing combined "+name)

func _run()->void:
    var map:Array=sea()
    var units:Array=[]
    var health:Array[int]=[12,9,8,6,5,3,2,1,12,12]
    for i in range(10):
        var u:Dictionary=Roles.make_unit("C%d"%i,0,Vector2i(i,2),"corvette")
        u["hp"]=health[i]
        units.append(u)
    units.append(Roles.make_unit("enemy",1,Vector2i(9,6),"corvette"))
    units.append(Roles.make_unit("landing",0,Vector2i(5,3),"landing_ship"))
    units.append(Roles.make_unit("patrol",0,Vector2i(6,3),"patrol"))
    units.append(Roles.make_unit("air",0,Vector2i(5,2),"fighter"))
    var state:Dictionary=Session.start(units,map)
    state["visual_factions"]={"0":"dominio_turquesa","1":"confederacion_solar"}
    var dead:Dictionary=Roles.make_unit("dead",1,Vector2i(8,6),"corvette")
    dead["hp"]=0
    state["units"].append(dead)
    var before:Dictionary=state.duplicate(true)
    var scene:Node3D=Terrain.build(state,"C0",0)
    check(scene!=null,"actual fleet scene")
    if scene==null:
        quit(1)
        return
    root.add_child(scene)
    var stats:Dictionary=scene.get_meta("render_stats",{}).get("units",{})
    check(stats.get("m03_visible")==11 and stats.get("m03_lod8")==8,"eight detailed slots and eleven actual corvettes")
    check(read_model(scene,"dead")==null,"dead model not exposed")
    var hulls:Dictionary={}
    for i in range(10):
        var model:Node3D=read_model(scene,"C%d"%i)
        check(model!=null and model.get_meta("m03_art_revision","")=="1.39","actual authored model")
        if model==null or not model.has_meta("m03_art_revision"):
            continue
        check(int(model.get_meta("m03_lod"))==(8 if i<8 else 6),"bounded LOD")
        check(int(model.get_meta("m03_damage"))==stage(health[i]),"public HP cosmetic stage")
        check(model.get_meta("tarvoka_m03_game_role")=="corvette","existing role unchanged")
        check(model.get_meta("cell")==Vector2i(i,2) and model.get_meta("visual_layer")=="surface","public cell and layer")
        check(model.get_meta("selected")== (i==0),"selection metadata")
        check(model.position.is_equal_approx(Terrain.world_at(Vector2i(i,2))+Vector3(0,Terrain.WATER_LEVEL-0.04,0)),"waterline")
        var wake:MeshInstance3D=model.get_node("Estela/Espuma_1") as MeshInstance3D
        var foam_y:float=(wake.global_transform*wake.get_aabb().position).y
        check(foam_y>Terrain.WATER_LEVEL+0.01 and foam_y<Terrain.WATER_LEVEL+0.04,"tactical wake clears water without lifting hull")
        var hull:MeshInstance3D=model.get_node("Buque/Casco") as MeshInstance3D
        hulls[hull.mesh.get_instance_id()]=true
        check(hull.get_aabb().size.z*model.scale.z<Terrain.CELL and hull.get_aabb().size.x*model.scale.x<Terrain.CELL,"fits logical tile")
        var band:MeshInstance3D=model.get_node("Buque/PanelFaccion_1") as MeshInstance3D
        check((band.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Style.faction_color(Identity.index_for("dominio_turquesa"))),"actual faction paint")
        check((model.get_node("Buque/Dano/Humo") as Node3D).visible==(stage(health[i])>=2),"damage smoke follows public HP")
        check_tactical_glazing(model)
    check(hulls.size()==1,"shared immutable hull across tactical LODs")
    var enemy:Node3D=read_model(scene,"enemy")
    check(enemy!=null and int(enemy.get_meta("m03_lod"))==6 and int(enemy.get_meta("tarvoka_m03_visual_faction"))==Identity.index_for("confederacion_solar"),"opposing faction beyond slots")
    check_tactical_glazing(enemy)
    check(read_model(scene,"landing").has_meta("m07_art_revision") and read_model(scene,"patrol").has_meta("patrol_art_revision"),"other naval art preserved")
    check(read_model(scene,"air").position.y>read_model(scene,"C5").position.y+1.0,"air layer separated")
    check(state==before,"fleet renderer is read-only")
    await capture(scene,"fleet",Terrain.world_at(Vector2i(5,2)))
    check(state==before,"actual capture read-only")

    for viewer in [0,1]:
        var own:Dictionary=Roles.make_unit("own",viewer,Vector2i(1,2),"corvette")
        own["hp"]=2
        var hidden:Dictionary=Roles.make_unit("hidden",1-viewer,Vector2i(9,7),"corvette")
        hidden["hp"]=1
        var fog:Dictionary=Session.start([own,hidden],map,viewer,true)
        var frozen:Dictionary=fog.duplicate(true)
        var fog_scene:Node3D=Terrain.build(fog,"own",viewer)
        check(fog_scene!=null,"fog scene")
        if fog_scene!=null:
            root.add_child(fog_scene)
            check(read_model(fog_scene,"own")!=null and read_model(fog_scene,"hidden")==null,"no hidden corvette model")
            var fog_stats:Dictionary=fog_scene.get_meta("render_stats",{}).get("units",{})
            check(fog_stats.get("m03_visible")==1 and fog_stats.get("m03_lod8")==1,"hidden actor uses no detailed slot")
            check_tactical_glazing(read_model(fog_scene,"own"))
            check(fog==frozen,"fog state unchanged")
            fog_scene.free()

    var attacker:Dictionary=Roles.make_unit("attack",0,Vector2i(2,2),"corvette")
    var defender:Dictionary=Roles.make_unit("target",1,Vector2i(4,2),"corvette")
    var playable:Dictionary=Session.start([attacker,defender],map)
    var profile:Dictionary=Arsenal.profile("corvette")
    check(profile["hp"]==12 and profile["move_points"]==4 and profile["attack"]==6 and profile["cost"]==1000 and profile["target_domains"]==["naval","air"],"existing profile unchanged")
    check(not Session.move(playable,"attack",Vector2i(2,0))["valid"],"existing land movement denied")
    var moved:Dictionary=Session.move(playable,"attack",Vector2i(3,2))
    check(moved.get("valid",false),"actual water order accepted")
    if moved.get("valid",false):
        var hit:Dictionary=Session.attack(moved["state"],"attack","target")
        check(hit.get("valid",false),"actual corvette attack accepted")
        if hit.get("valid",false):
            var current:Dictionary=hit["state"]
            var snapshot:Dictionary=current.duplicate(true)
            var battle:Node3D=Terrain.build(current,"attack",0)
            check(battle!=null,"actual post-combat scene")
            if battle!=null:
                root.add_child(battle)
                for u in current["units"]:
                    var model:Node3D=read_model(battle,str(u["id"]))
                    if int(u["hp"])>0:
                        check(model!=null and model.get_meta("cell")==u["pos"] and int(model.get_meta("m03_damage"))==stage(int(u["hp"])),"confirmed position and HP reproduced")
                        check_tactical_glazing(model)
                    else:
                        check(model==null,"defeated unit omitted")
                await capture(battle,"combat",Terrain.world_at(Vector2i(3,2)))
                check(current==snapshot,"postcombat renderer read-only")
    if failures==0:
        print("PASS M03 tactical: existing role, fleet LOD, two fog viewers, actual water move and combat, two captures")
    quit(0 if failures==0 else 1)
