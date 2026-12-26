extends SceneTree
const Rules=preload("res://scripts/core/Rules.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Identity=preload("res://scripts/ui/FactionIdentity.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const Motion=preload("res://scripts/ui/M08BattleMotionV1.gd")
var failures:int=0

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M08 map: "+message)

func _initialize()->void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("run")

func run()->void:
    var sea:Array=[]
    for y in range(18):
        var row:Array=[]
        for x in range(24):
            row.append("plain" if y==0 else "water")
        sea.append(row)
    check(Rules.valid_terrain(sea),"supported map fixture")
    var fleet:Array=[]
    for i in range(10):
        var u:Dictionary=Roles.make_unit("usv-%d"%i,0,Vector2i(i+1,2),"usv")
        u["hp"]=3-i%3
        fleet.append(u)
    fleet.append(Roles.make_unit("enemy-visible",1,Vector2i(4,3),"usv"))
    fleet.append(Roles.make_unit("enemy-hidden",1,Vector2i(23,17),"usv"))
    var state:Dictionary=Session.start(fleet,sea,0,true)
    state["visual_factions"]={"0":"dominio_turquesa","1":"confederacion_solar"}
    var dead:Dictionary=Roles.make_unit("dead",0,Vector2i(2,4),"usv")
    dead["hp"]=0
    state["units"].append(dead)
    check(Visibility.is_unit_visible(state,0,"enemy-visible") and not Visibility.is_unit_visible(state,0,"enemy-hidden"),"actual fog fixture")
    var before:Dictionary=state.duplicate(true)
    var scene:Node3D=Terrain.build(state,"usv-0",0)
    check(scene!=null,"actual battle terrain builds")
    if scene==null:
        quit(1)
        return
    root.add_child(scene)
    var stats:Dictionary=scene.get_meta("render_stats",{}).get("units",{})
    check(int(stats.get("m08_visible",-1))==11 and int(stats.get("m08_lod8",-1))==8,"bounded real models")
    check(not scene.has_node("Unidad3D_enemy-hidden") and not scene.has_node("Unidad3D_dead"),"fog and defeated actor excluded")
    var shared:Mesh
    for i in range(10):
        var model:Node3D=scene.get_node_or_null("Unidad3D_usv-%d"%i) as Node3D
        check(model!=null and model.has_meta("m08_art_revision"),"dedicated M08 model")
        if model==null or not model.has_meta("m08_art_revision"):
            continue
        check(model.get_meta("m08_art_revision","")=="1.3" and Motion.public_model(scene,"usv-%d"%i)==model,"released tactical identity accepted for every public LOD")
        var expected_lod:int=8 if i<8 else 6
        var expected_stage:int=[0,1,3][i%3]
        check(int(model.get_meta("m08_lod"))==expected_lod and int(model.get_meta("m08_damage"))==expected_stage,"LOD and HP mapping")
        check(str(model.get_meta("tarvoka_m08_game_role",""))=="usv" and str(model.get_meta("visual_layer",""))=="surface","existing role and layer")
        check(int(model.get_meta("tarvoka_m08_visual_faction"))==Identity.index_for("dominio_turquesa"),"visual faction")
        check(model.get_meta("cell")==Vector2i(i+1,2) and bool(model.get_meta("selected"))==(i==0),"cell and selection")
        check(model.position.is_equal_approx(Terrain.world_at(Vector2i(i+1,2))+Vector3(0,Terrain.WATER_LEVEL,0)),"waterline")
        var hull:=model.get_node("Buque/Casco") as MeshInstance3D
        if shared==null:
            shared=hull.mesh
        check(hull.mesh==shared,"immutable hull shared")
        check(hull.get_aabb().size.z*model.scale.z<Terrain.CELL and hull.get_aabb().size.x*model.scale.x<Terrain.CELL,"fits tactical cell")
        var band:=model.get_node("Buque/Pigmento_1") as MeshInstance3D
        check((band.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Style.faction_color(Identity.index_for("dominio_turquesa"))),"authored faction pigment")
        var wake:Node3D=model.get_node("Estela")
        check(not wake.visible and not model.get_node("Buque/Impacto").visible,"no unconfirmed order effects")
        for item in wake.get_children():
            var foam:=item as MeshInstance3D
            check(foam!=null and foam.mesh!=null,"actual foam geometry")
            if foam!=null and foam.mesh!=null:
                var bottom:float=foam.to_global(foam.get_aabb().position).y
                check(is_equal_approx(bottom,Terrain.WATER_LEVEL+.025),"foam above public water")
        if i==0:
            Art.pose(model,"move",.37)
            check(wake.visible,"actual navigation shows aligned foam")
            for item in wake.get_children():
                var foam:=item as MeshInstance3D
                check(is_equal_approx(foam.to_global(foam.get_aabb().position).y,Terrain.WATER_LEVEL+.025),"motion preserves surface alignment")
            Art.pose(model,"idle",0.0)
            check(not wake.visible,"stop hides foam")
        check(model.get_node("Buque/Dano/Fuego").visible==(expected_stage==3),"damage visual")
    var enemy:=scene.get_node_or_null("Unidad3D_enemy-visible") as Node3D
    check(enemy!=null and enemy.has_meta("m08_art_revision") and int(enemy.get_meta("m08_lod",-1))==6 and int(enemy.get_meta("tarvoka_m08_visual_faction",-1))==Identity.index_for("confederacion_solar"),"visible opposing faction")
    check(enemy!=null and Motion.public_model(scene,"enemy-visible")==enemy and Motion.public_model(scene,"enemy-hidden")==null and Motion.public_model(scene,"dead")==null,"public opponent accepted; hidden and defeated remain excluded")
    check(state==before,"authoritative state untouched")
    var battle_view:=SubViewport.new()
    battle_view.size=Vector2i(900,650)
    battle_view.own_world_3d=true
    battle_view.transparent_bg=false
    battle_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(battle_view)
    scene.reparent(battle_view,false)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263a48")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=.75
    world.environment=env
    battle_view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    battle_view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=8.0
    battle_view.add_child(camera)
    var focus:Vector3=Terrain.world_at(Vector2i(4,2))
    camera.position=focus+Vector3(5,8,6)
    camera.look_at(focus)
    camera.current=true
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var frame:Image=battle_view.get_texture().get_image()
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m08-tactical")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"tactical capture folder")
    check(frame!=null and not frame.is_empty() and frame.get_size()==Vector2i(900,650),"actual tactical raster")
    if frame!=null and not frame.is_empty():
        check(frame.save_png(folder+"/m08-battle-fleet.png")==OK,"save actual fleet")
    check(state==before,"GPU readback preserves authoritative state")
    battle_view.free()
    if failures==0:
        print("PASS M08 tactical map: dedicated role, fleet LOD, HP, faction, fog and read-only state")
    quit(0 if failures==0 else 1)
