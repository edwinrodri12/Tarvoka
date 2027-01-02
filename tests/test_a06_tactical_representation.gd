extends SceneTree
## A06 battle-only visual contract. Existing gameplay profile and transport
## mechanics are deliberately unchanged. Run on the combined staging tree.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const Identity=preload("res://scripts/ui/FactionIdentity.gd")
const Art=preload("res://scripts/ui/A06TransportHelicopterV1.gd")
const Motion=preload("res://scripts/ui/A06BattleMotion.gd")
const Batch=preload("res://scripts/ui/A06TacticalBatch.gd")
var failures:int=0

func _initialize()->void:
    preload("res://tests/reduced_models.gd").units()
    _run.call_deferred()

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A06 battle: "+label)

func plain()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):row.append("plain")
        rows.append(row)
    return rows

func read_model(scene:Node3D,id:String)->Node3D:
    return scene.get_node_or_null("Unidad3D_"+id) as Node3D

func damage(hp:int)->int:
    return 0 if hp>=7 else (1 if hp>=5 else (2 if hp>=3 else 3))

func footprint(actor:Node3D)->float:
    var radius:float=0.0
    var inverse:Transform3D=actor.global_transform.affine_inverse()
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.is_visible_in_tree():continue
        var local:Transform3D=inverse*part.global_transform
        for i in range(8):
            var p:Vector3=local*part.get_aabb().get_endpoint(i)
            radius=maxf(radius,Vector2(p.x*actor.scale.x,p.z*actor.scale.z).length())
    return radius

func verify_actor(actor:Node3D,lod:int,hp:int,art_faction:int,cell:Vector2i,selected:bool)->void:
    check(actor!=null and actor.has_meta(Art.FLAG),"authored transport, not fallback disc")
    if actor==null or not actor.has_meta(Art.FLAG):return
    check(actor.get_meta("a06_lod")==lod and actor.get_meta("a06_damage")==damage(hp),"public HP and bounded tactical LOD")
    check(actor.get_meta("tarvoka_a06_game_role")=="transport_heli" and actor.get_meta("tarvoka_a06_visual_faction")==art_faction,"game role and faction identity")
    check(actor.get_meta("a06_faction")==art_faction and actor.get_meta("selected")==selected,"actor metadata")
    check(actor.get_meta("cell")==cell and actor.get_meta("visual_layer")=="air","real cell and air layer")
    check(actor.scale.is_equal_approx(Vector3.ONE*0.38),"bounded scale")
    check(int(actor.get_meta(Batch.FLAG,0))>=15,"real rigid draw-slot reduction")
    var paint:=actor.get_meta(Art.PAINT) as StandardMaterial3D
    check(paint!=null and paint.albedo_color.is_equal_approx(Art._enamel(art_faction)),"actual enamel from selected faction")
    var livery:=actor.get_meta(Art.LIVERY) as StandardMaterial3D
    check(livery!=null and (livery.albedo_texture!=null)==(lod==8),"LOD6 uses lightweight paint")
    check((actor.get_node("Airframe/Effects/Smoke") as Node3D).visible==(damage(hp)>=2),"public damage smoke")
    check((actor.get_node("Airframe/Effects/Fire") as Node3D).visible==(damage(hp)>=3),"public damage fire")
    var main:=actor.get_node("Airframe/MainRotor") as Node3D
    var tail:=actor.get_node("Airframe/TailRotor") as Node3D
    var initial_main:Vector3=main.rotation
    var initial_tail:Vector3=tail.rotation
    var maximum:float=0.0
    for i in range(32):
        main.rotation.y=TAU*float(i)/32.0
        tail.rotation.x=TAU*float(i)/32.0
        maximum=maxf(maximum,footprint(actor))
    main.rotation=initial_main
    tail.rotation=initial_tail
    check(maximum<Terrain.CELL*0.5,"rotor envelope inside tile at every sampled phase")

func _run()->void:
    var profile:Dictionary=Arsenal.profile("transport_heli")
    check(profile["code"]=="A06" and profile["hp"]==9 and profile["move_points"]==6 and profile["attack"]==0 and profile["cost"]==500 and profile["domain"]=="air" and profile["target_domains"].is_empty(),"unchanged unarmed playable profile")
    var map:Array=plain()
    var units:Array=[]
    var health:Array[int]=[9,7,6,5,4,3,2,1,9,8]
    for i in range(10):
        var u:Dictionary=Roles.make_unit("T%d"%i,0,Vector2i(i,2),"transport_heli")
        u["hp"]=health[i]
        units.append(u)
    units.append(Roles.make_unit("enemy",1,Vector2i(9,6),"transport_heli"))
    units.append(Roles.make_unit("ground",0,Vector2i(5,2),"line"))
    var state:Dictionary=Session.start(units,map)
    state["visual_factions"]={"0":"dominio_turquesa","1":"confederacion_solar"}
    var dead:Dictionary=Roles.make_unit("dead",1,Vector2i(8,6),"transport_heli")
    dead["hp"]=0
    state["units"].append(dead)
    var before:Dictionary=state.duplicate(true)
    var scene:Node3D=Terrain.build(state,"T0",0)
    check(scene!=null,"actual fleet scene")
    if scene==null:
        quit(1)
        return
    root.add_child(scene)
    var stats:Dictionary=scene.get_meta("render_stats",{}).get("units",{})
    check(stats.get("a06_visible")==11 and stats.get("a06_lod8")==8,"eleven real helicopters and eight detail slots")
    check(read_model(scene,"dead")==null,"dead unit not rendered")
    check(int(stats.get("a06_draw_slots_saved",0))>=11*15,"fleet rigid draw-slot reduction")
    for i in range(10):
        verify_actor(read_model(scene,"T%d"%i),8 if i<8 else 6,health[i],Identity.index_for("dominio_turquesa"),Vector2i(i,2),i==0)
    verify_actor(read_model(scene,"enemy"),6,9,Identity.index_for("confederacion_solar"),Vector2i(9,6),false)
    var ground:=read_model(scene,"ground")
    var air:=read_model(scene,"T5")
    check(ground!=null and air!=null and air.position.y>ground.position.y+1.0,"air above ground on shared cell")
    check(state==before,"battle rendering and inspection are read-only")
    var controller:=scene.get_node_or_null("A06_AccionesBatalla") as Motion
    check(controller!=null and not controller.active(),"one scene-owned controller")
    if controller!=null:
        check(not controller.play("T0","attack",Vector3.ZERO,Vector2i.ONE),"no transport weapon playback")
        check(not controller.play("dead","move",Vector3.ZERO,Vector2i.ONE),"no dead actor playback")
    scene.free()

    for viewer in [0,1]:
        var own:Dictionary=Roles.make_unit("own",viewer,Vector2i(1,1),"transport_heli")
        own["hp"]=2
        var hidden:Dictionary=Roles.make_unit("hidden",1-viewer,Vector2i(9,7),"transport_heli")
        var fog:Dictionary=Session.start([own,hidden],map,viewer,true)
        var frozen:Dictionary=fog.duplicate(true)
        var fog_scene:Node3D=Terrain.build(fog,"own",viewer)
        check(fog_scene!=null,"fog scene")
        if fog_scene==null:continue
        root.add_child(fog_scene)
        check(read_model(fog_scene,"own")!=null and read_model(fog_scene,"hidden")==null,"hidden enemy receives no actor")
        var fog_stats:Dictionary=fog_scene.get_meta("render_stats",{}).get("units",{})
        check(fog_stats.get("a06_visible")==1 and fog_stats.get("a06_lod8")==1,"hidden unit consumes no detail slot")
        var fog_motion:=fog_scene.get_node_or_null("A06_AccionesBatalla") as Motion
        check(fog_motion!=null and not fog_motion.play("hidden","move",Vector3.ZERO,Vector2i.ONE),"no hidden actor playback")
        check(fog==frozen,"fog state unchanged")
        fog_scene.free()
    var moving:Dictionary=Roles.make_unit("move",0,Vector2i(2,2),"transport_heli")
    var target:Dictionary=Roles.make_unit("target",1,Vector2i(3,2),"line")
    var order_state:Dictionary=Session.start([moving,target],map)
    check(not Session.attack(order_state,"move","target").get("valid",false),"transport cannot attack")
    var moved:Dictionary=Session.move(order_state,"move",Vector2i(2,3))
    check(moved.get("valid",false),"existing air move accepted")
    if moved.get("valid",false):
        var current:Dictionary=moved["state"]
        var snapshot:Dictionary=current.duplicate(true)
        var battle:Node3D=Terrain.build(current,"move",0)
        check(battle!=null,"actual moved scene")
        if battle!=null:
            root.add_child(battle)
            var aircraft:=read_model(battle,"move")
            check(aircraft!=null and aircraft.get_meta("cell")==Vector2i(2,3),"committed cell visually reproduced")
            var motion:=battle.get_node_or_null("A06_AccionesBatalla") as Motion
            check(motion!=null,"confirmed movement controller")
            if aircraft!=null and motion!=null:
                var destination:Vector3=aircraft.position
                var initial_rotation:Vector3=aircraft.rotation
                var origin:Vector3=Terrain.world_at(Vector2i(2,2))
                origin.y=destination.y
                var rotor:=aircraft.get_node("Airframe/MainRotor") as Node3D
                var initial_rotor:Vector3=rotor.rotation
                check(not motion.play("move","move",origin+Vector3(0.5,0,0),Vector2i.DOWN),"stale origin rejected")
                check(motion.play("move","move",origin,Vector2i.DOWN),"confirmed real actor playback")
                check(aircraft.position.is_equal_approx(origin) and motion.active(),"starts at old public cell")
                motion.advance(Motion.MOVE_TIME*0.37)
                check(aircraft.position.distance_to(origin)>0.01 and aircraft.position.distance_to(destination)>0.01,"visible interpolated flight")
                check(not rotor.rotation.is_equal_approx(initial_rotor),"actual rotor motion")
                motion.advance(Motion.MOVE_TIME)
                check(not motion.active() and not aircraft.has_meta(Motion.FLAG),"playback retired")
                check(aircraft.position.is_equal_approx(destination) and aircraft.rotation.is_equal_approx(initial_rotation) and rotor.rotation.is_equal_approx(initial_rotor),"exact committed transform restoration")
            check(current==snapshot,"postmove state unchanged")
            if aircraft!=null and motion!=null:
                check(not motion.play_move("move",Vector2i(2,2),Vector3.ZERO,true),"own actor cannot use enemy authorization")
            battle.free()
    if failures==0:print("PASS A06 TACTICAL REPRESENTATION: fleet, 2 fog viewers, unarmed role and committed air movement")
    quit(0 if failures==0 else 1)
