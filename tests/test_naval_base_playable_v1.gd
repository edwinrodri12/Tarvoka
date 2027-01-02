extends SceneTree

# Real native Godot 4.3 coastal gameplay: 2 existing shipyard producers,
# not separate buildings, with visually correct NAVAL BASE models.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Naval=preload("res://scripts/ui/NavalBaseBattle3D.gd")
const Model=preload("res://scripts/ui/NavalBaseTactical3D.gd")
const LOD=preload("res://scripts/ui/NavalBaseBattleLOD.gd")
const Economy=preload("res://scripts/core/UrbanEconomy.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Scenarios=preload("res://scripts/core/Scenarios.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Logistics=preload("res://scripts/core/Logistics.gd")
const OUTPUT:String="res://artifacts/naval_base_battle_v1"

func _initialize() -> void:
    preload("res://tests/reduced_models.gd").buildings()
    call_deferred("_run")

static func find_naval(scene:Node3D,cell:Vector2i) -> Node3D:
    return scene.find_child(
        "Instalacion3D_shipyard_%d_%d" % [cell.x,cell.y],
        true,false) as Node3D

func capture(view:SubViewport,key:String) -> void:
    for _i in range(4):
        await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    assert(image!=null and image.get_size()==view.size)
    assert(image.save_png(OUTPUT+"/"+key+".png")==OK)

# Exercise the existing shipyard authority and actual M07 render branch
# across purchase, serialization, two turn changes and legal navigation.
# No cargo behavior or new tactical rule is assumed.
func check_m07_production(sea:Array) -> Array:
    var outcomes:Array=[]
    for side in [0,1]:
        var game:Dictionary=Session.start([
            Roles.make_unit("AL",0,Vector2i(1,2),"line"),
            Roles.make_unit("EN",1,Vector2i(8,5),"line")
        ],sea,side,false,false,true,true)
        var dock:=Vector2i(0,0) if side==0 else Vector2i(9,0)
        var other_dock:=Vector2i(9,0) if side==0 else Vector2i(0,0)
        var destination:=dock+Vector2i(1 if side==0 else -1,0)
        var dry:=dock+Vector2i(0,1)
        var before:Dictionary=game.duplicate(true)
        assert(not Session.purchase(game,other_dock,"landing_ship")["valid"])
        assert(Economy.can_purchase(game,dock,"landing_ship"))
        var purchase:Dictionary=Session.purchase(game,dock,"landing_ship")
        assert(purchase.get("valid",false) and purchase["cost"]==900)
        assert(game==before,"M07 purchase mutated original state")
        var state:Dictionary=purchase["state"]
        var uid:String=purchase["unit_id"]
        var recruit:Dictionary=state["units"].back()
        assert(recruit["id"]==uid and recruit["role"]=="landing_ship")
        assert(recruit["faction"]==side and recruit["pos"]==dock)
        assert(recruit["hp"]==14 and recruit["attack"]==0)
        assert(recruit["acted"] and recruit["moved"])
        assert(state["economy"]["credits"][side]==before["economy"]["credits"][side]-900)
        assert(not Session.purchase(state,dock,"landing_ship")["valid"])
        assert(not Session.move(state,uid,destination)["valid"],"New M07 cannot move in production turn")
        var restored:Dictionary=Codec.decode(Codec.encode(state))
        assert(restored==state,"M07 purchase must round-trip in existing save format")
        var scene:Node3D=Terrain.build(restored,uid,side)
        var model:=scene.get_node_or_null("Unidad3D_"+uid) as Node3D
        assert(model!=null and model.get_meta("tarvoka_m07_game_role")=="landing_ship")
        assert(model.get_meta("cell")==dock and model.get_meta("faction")==side)
        assert(int(model.get_meta("m07_damage",-1))==0)
        assert(find_naval(scene,dock)!=null,"M07 uses existing naval facility")
        assert(restored==state,"M07 scene mutated the saved production state")
        scene.free()
        for _turn in range(2):
            var next:Dictionary=Session.end_turn(state)
            assert(next.get("valid",false))
            state=next["state"]
        assert(state["faction"]==side)
        var ready:Dictionary=state.duplicate(true)
        assert(not Session.move(state,uid,dry)["valid"],"M07 cannot navigate onto dry land")
        var sailed:Dictionary=Session.move(state,uid,destination)
        assert(sailed.get("valid",false),"Existing M07 can navigate after the next turn")
        assert(state==ready,"M07 movement mutated input state")
        var final_state:Dictionary=sailed["state"]
        assert(Codec.decode(Codec.encode(final_state))==final_state)
        var final_copy:Dictionary=final_state.duplicate(true)
        scene=Terrain.build(final_state,uid,side)
        model=scene.get_node_or_null("Unidad3D_"+uid) as Node3D
        assert(model!=null and model.get_meta("cell")==destination)
        assert(model.get_meta("tarvoka_m07_game_role")=="landing_ship" and model.get_meta("faction")==side)
        assert(final_state==final_copy)
        scene.free()
        outcomes.append({"side":side,"role":"landing_ship","cost":purchase["cost"],
            "save_roundtrip":true,"rendered_at_dock":true,"rendered_after_move":true})
    assert(outcomes.size()==2)
    print("PASS M07 SHIPYARD LIFECYCLE: both factions, purchase lock, save, water-only move and native models")
    return outcomes

# The M07 already participates in the modern fuel system. Exercise its
# existing naval authority without adding passenger or cargo mechanics.
func check_m07_supply(sea:Array) -> Array:
    var outcomes:Array=[]
    for side in [0,1]:
        var dock:=Vector2i(0,0) if side==0 else Vector2i(9,0)
        var hostile_dock:=Vector2i(9,0) if side==0 else Vector2i(0,0)
        var delta:=Vector2i(1 if side==0 else -1,0)
        var offshore:=dock+delta
        var enemy_cell:=hostile_dock-delta
        var state:Dictionary=Session.start([
            Roles.make_unit("M07-service",side,dock,"landing_ship"),
            Roles.make_unit("M07-truck",side,offshore+Vector2i(0,1),"logistics"),
            Roles.make_unit("M07-enemy",1-side,enemy_cell,"patrol")
        ],sea,side,false,false,true,true)
        var cap:int=Logistics.fuel_capacity("landing_ship")
        assert(cap>0 and state["units"][0]["fuel"]==cap and state["units"][0]["ammo"]==0)
        assert(not Logistics.quote(state,"M07-service")["valid"],"Full M07 cannot buy phantom ammo")
        state["units"][0]["fuel"]=0
        assert(not Session.move(state,"M07-service",offshore)["valid"])
        var full:Dictionary=state.duplicate(true)
        full["economy"]["credits"][side]=cap*Logistics.FUEL_PRICE
        var original:Dictionary=full.duplicate(true)
        var supplied:Dictionary=Session.resupply(full,"M07-service")
        assert(supplied["valid"] and supplied["source_kind"]=="base")
        assert(supplied["fuel"]==cap and supplied["ammo"]==0 and supplied["cost"]==cap*Logistics.FUEL_PRICE)
        assert(supplied["state"]["economy"]["credits"][side]==0 and full==original)
        assert(Codec.decode(Codec.encode(supplied["state"]))==supplied["state"])

        state["economy"]["credits"][side]=Logistics.MIN_SERVICE_PRICE
        var before:Dictionary=state.duplicate(true)
        var partial:Dictionary=Session.resupply(state,"M07-service")
        var delivered:int=Logistics.MIN_SERVICE_PRICE/Logistics.FUEL_PRICE
        assert(partial["valid"] and partial["fuel"]==delivered and partial["ammo"]==0)
        assert(partial["cost"]==Logistics.MIN_SERVICE_PRICE and state==before)
        state=partial["state"]
        assert(state["units"][0]["fuel"]==delivered and state["units"][0]["hp"]==14)
        assert(state["economy"]["credits"][side]==0)
        assert(not Session.resupply(state,"M07-service")["valid"])
        assert(not Session.move(state,"M07-service",offshore)["valid"],"Resupply consumes action")
        for _turn in range(2):
            var next:Dictionary=Session.end_turn(state)
            assert(next["valid"])
            state=next["state"]
        assert(state["faction"]==side and state["units"][0]["fuel"]==delivered)
        assert(state["units"][0]["hp"]==14,"Friendly dock prevents upkeep, not free refueling")
        assert(Codec.decode(Codec.encode(state))==state)
        var sailed:Dictionary=Session.move(state,"M07-service",offshore)
        assert(sailed["valid"])
        state=sailed["state"]
        assert(state["units"][0]["fuel"]==delivered-1)
        assert(not Logistics.quote(state,"M07-service")["valid"],"Adjacent ground truck cannot supply naval vessel")
        var at_sea:Dictionary=Session.end_turn(state)
        assert(at_sea["valid"] and at_sea["state"]["units"][0]["fuel"]==delivered-2)
        var next_own:Dictionary=Session.end_turn(at_sea["state"])
        assert(next_own["valid"])
        state=next_own["state"]
        assert(state["faction"]==side and state["units"][0]["fuel"]==delivered-2)
        state["units"][0]["fuel"]=0
        var stranded:Dictionary=state.duplicate(true)
        assert(not Session.move(state,"M07-service",dock)["valid"])
        assert(not Logistics.quote(state,"M07-service")["valid"])
        var worn:Dictionary=Session.end_turn(state)
        assert(worn["valid"] and state==stranded)
        assert(worn["state"]["units"][0]["hp"]==14-Logistics.STRANDING_DAMAGE)
        assert(Codec.decode(Codec.encode(worn["state"]))==worn["state"])

        # Attrition is an authoritative rule, not a visual-only damage event.
        # Cross a damage threshold and then exhaust HP on a separate state.
        var critical:Dictionary=stranded.duplicate(true)
        critical["units"][0]["hp"]=4
        var hurt:Dictionary=Session.end_turn(critical)
        assert(hurt["valid"] and critical["units"][0]["hp"]==4)
        assert(hurt["state"]["units"][0]["hp"]==4-Logistics.STRANDING_DAMAGE)
        var hurt_copy:Dictionary=hurt["state"].duplicate(true)
        var damaged_scene:Node3D=Terrain.build(hurt["state"],"",side)
        var damaged_model:=damaged_scene.get_node_or_null("Unidad3D_M07-service") as Node3D
        assert(damaged_model!=null and int(damaged_model.get_meta("m07_damage",-1))==3)
        assert(damaged_model.get_meta("cell")==offshore and hurt["state"]==hurt_copy)
        damaged_scene.free()
        var doomed:Dictionary=stranded.duplicate(true)
        doomed["units"][0]["hp"]=Logistics.STRANDING_DAMAGE
        var lost:Dictionary=Session.end_turn(doomed)
        assert(lost["valid"] and lost["state"]["units"][0]["hp"]==0)
        assert(lost["state"]["winner"]==-1,"Friendly ground reserve remains alive")
        assert(doomed["units"][0]["hp"]==Logistics.STRANDING_DAMAGE)
        var loss_save:Dictionary=Codec.decode(Codec.encode(lost["state"]))
        assert(loss_save==lost["state"])
        var lost_scene:Node3D=Terrain.build(loss_save,"",side)
        assert(lost_scene.get_node_or_null("Unidad3D_M07-service")==null,"Stranded vessel has no living model")
        assert(loss_save==lost["state"])
        lost_scene.free()

        var hostile:Dictionary=stranded.duplicate(true)
        hostile["units"][0]["pos"]=hostile_dock
        hostile["economy"]["credits"][side]=1000
        assert(not Logistics.quote(hostile,"M07-service")["valid"],"Enemy dock cannot refuel M07")
        assert(not Session.attack(hostile,"M07-service","M07-enemy")["valid"],"M07 has no naval attack")
        assert(Codec.decode(Codec.encode(hostile))==hostile)
        outcomes.append({"side":side,"fuel_capacity":cap,"partial_fuel":delivered,
            "dock_upkeep_protected":true,"field_supply_rejected":true,"stranding_damage":Logistics.STRANDING_DAMAGE,
            "critical_damage_rendered":true,"defeated_model_removed":true,"defeat_save_roundtrip":true})
    assert(outcomes.size()==2)
    print("PASS M07 SUPPLY LIFECYCLE: both sides, dock fuel, partial service, upkeep, stranding, no hostile supply")
    return outcomes

func _run() -> void:
    assert(DirAccess.make_dir_recursive_absolute(
        ProjectSettings.globalize_path(OUTPUT))==OK)
    assert(Naval.build(1,-2,0)==null)
    assert(Naval.build(1,8,0)==null)
    assert(Naval.build(1,1,5)==null)
    assert(Naval.build_site({},{"kind":"factory"},0)==null)
    assert(LOD.choose(116,0)==1)
    assert(LOD.choose(115,0)==0)
    assert(LOD.choose(85,1)==0)
    assert(LOD.choose(86,1)==1)

    var combos:int=0
    for tier in [1,2,3]:
        for damage in [0,1,2,3,4]:
            for faction in range(8):
                var distant:Node3D=Naval.build(tier,faction,damage)
                var close:Node3D=Naval.build(
                    tier,faction,damage,Naval.PROFILE_CLOSE)
                assert(distant!=null and close!=null)
                var dm:MeshInstance3D=distant.get_node(Naval.CHILD_NAME)
                var cm:MeshInstance3D=close.get_node(Naval.CHILD_NAME)
                assert(dm.mesh.get_surface_count()==4)
                assert(cm.mesh.get_surface_count()==(
                    5 if damage<=2 else 4))
                assert(cm.mesh.get_faces().size()>dm.mesh.get_faces().size())
                assert(bool(close.get_meta("game_visual_only",false)))
                distant.free()
                close.free()
                combos+=1
    assert(combos==120)
    var neutral:Node3D=Naval.build(3,-1,4,Naval.PROFILE_CLOSE)
    assert(neutral!=null and int(neutral.get_meta(
        "visual_faction",99))==-1)
    neutral.free()

    # The same game terrain without a sea MUST have zero naval facilities.
    var land:Dictionary=Session.start(Roles.experimental_armies(),
        Scenarios.terrain(0),0,false,false,true,true)
    assert(Economy.site_at(land["economy"],Vector2i(0,0)).is_empty())
    var land3d:Node3D=Terrain.build(land,"",0)
    assert(land3d!=null)
    assert(land3d.get_node_or_null("BaseNavalLOD_Camara")==null)
    land3d.free()

    var sea:Array=Scenarios.terrain(3)
    var m07_production:Array=check_m07_production(sea)
    var m07_supply:Array=check_m07_supply(sea)
    var game:Dictionary=Session.start(Roles.experimental_armies(),
        sea,0,false,false,true,true)
    assert(bool(game["economy"].get("modern",false)))
    var shipyards:Array=[]
    for site in game["economy"]["sites"]:
        if str(site.get("kind",""))=="shipyard":
            shipyards.append(site["pos"])
            assert(str(sea[site["pos"].y][site["pos"].x])=="water")
    assert(shipyards.size()==2)
    var original:Dictionary=game.duplicate(true)
    var board:Node3D=Terrain.build(game,"",0)
    assert(board!=null)
    var driver:Node=board.get_node_or_null("BaseNavalLOD_Camara")
    assert(driver!=null)
    assert(driver.registered_count()==2)
    var roots:Array=driver.get("_sites")
    assert(roots.size()==2)
    for cell in shipyards:
        var built:Node3D=find_naval(board,cell)
        assert(built!=null,"Real coastal shipyard missing 3D Naval Base")
        assert(built.get_meta("kind")=="shipyard")
        assert(str(built.get_meta("production_authority",""))
            =="UrbanEconomy")
        assert(built.get_meta("battle_cell")==cell)
        assert(int(built.get_meta("mesh_surface_count",99))==4)
        assert(built.get_node_or_null(Naval.CHILD_NAME)!=null)
    assert(original==game,"Sea visuals mutated production state")
    
    # Zoom changes ONLY render mesh, not map position, turn, owner or money.
    var viewport:=SubViewport.new()
    viewport.name="PuertoRealMapaTARVOKA"
    viewport.size=Vector2i(960,540)
    viewport.own_world_3d=true
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var environment:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#2b4258")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#c3d5dd")
    env.ambient_light_energy=0.61
    environment.environment=env
    viewport.add_child(environment)
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-48,-28,0)
    sun.light_energy=1.12
    viewport.add_child(sun)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.far=170
    camera.near=0.1
    viewport.add_child(camera)
    camera.current=true
    viewport.add_child(board)
    driver.set_process(false)
    var poses:Array=[]
    var identities:Array=[]
    for site in roots:
        poses.append(site.position)
        identities.append(site.get_instance_id())
    var center:Vector3=(roots[0] as Node3D).global_position
    camera.position=center+Vector3(9,13,10)
    camera.look_at(center,Vector3.UP)
    var outcomes:Array=[]
    for spec in [
        {"label":"far","zoom":70.0,"profile":Naval.PROFILE_DISTANT},
        {"label":"close","zoom":6.0,"profile":Naval.PROFILE_CLOSE},
        {"label":"return_far","zoom":70.0,"profile":Naval.PROFILE_DISTANT}
    ]:
        camera.size=spec["zoom"]
        var switches:int=0
        for _k in range(8):
            var changed:int=driver.update_budgeted(camera)
            assert(changed<=1,"Android LOD exceeded rebuild budget")
            switches+=changed
            if not driver._pending:
                break
        for i in range(roots.size()):
            var site:Node3D=roots[i]
            assert(site.get_instance_id()==identities[i])
            assert(site.position.is_equal_approx(poses[i]))
            assert(int(site.get_meta("naval_mobile_profile",-1))
                ==int(spec["profile"]))
            assert(int(site.get_meta("mesh_surface_count",99))==(
                5 if int(spec["profile"])==1 else 4))
        assert(game==original,"Zoom touched canonical battle state")
        outcomes.append({"phase":spec["label"],"changes":switches,
            "peak_cpu_step_ms":driver.peak_step_ms})
        if spec["label"] in ["far","close"]:
            await capture(viewport,spec["label"])
    assert(outcomes[1]["changes"]==2)
    assert(outcomes[2]["changes"]==2)
    # Fog: no unobserved enemy naval ownership, upgrades or damage leak.
    var fog:Dictionary=Session.start([
        Roles.make_unit("AL",0,Vector2i(1,2),"line"),
        Roles.make_unit("EN",1,Vector2i(8,5),"line")
    ],sea,0,true,false,true,true)
    var enemy:Vector2i=shipyards[1]
    var hidden:Node3D=Terrain.build(fog,"",0)
    assert(find_naval(hidden,enemy)==null)
    hidden.free()
    fog["explored"]["0"].append(enemy)
    var rival:Dictionary=Economy.site_at(fog["economy"],enemy)
    rival["visual_level"]=3
    rival["visual_damage_stage"]=4
    var prior:Dictionary=fog.duplicate(true)
    var explored:Node3D=Terrain.build(fog,"",0)
    var grey:Node3D=find_naval(explored,enemy)
    assert(grey!=null)
    assert(int(grey.get_meta("visual_faction",99))==-1)
    assert(int(grey.get_meta("visual_level",99))==1)
    assert(int(grey.get_meta("visual_damage_stage",99))==0)
    assert(fog==prior)
    explored.free()

    var report:Dictionary={
        "engine":"Godot 4.3 native Mesa GL Compat",
        "android_hardware_fps_measured":false,
        "real_coastal_producers":shipyards.size(),
        "land_producers":0,
        "variants":combos,
        "battle_state_unchanged":game==original,
        "naval_camera_lod":outcomes,
        "m07_production_lifecycle":m07_production,
        "m07_supply_lifecycle":m07_supply
    }
    var file:=FileAccess.open(OUTPUT+"/report.json",FileAccess.WRITE)
    assert(file!=null)
    file.store_string(JSON.stringify(report,"  "))
    file.close()
    viewport.queue_free()
    print("PASS NAVAL BASE PLAYABLE 3D: two real water-based producers, ",
        combos," variants, 4/5 surfaces, camera LOD with <=1 swap,",
        " fog privacy, unchanged economy, 2 native PNGs")
    quit(0)
