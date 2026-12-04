extends SceneTree
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")

func _initialize() -> void:
    call_deferred("_run")

func _camp(kind:String,cell:Vector2i,side:int,hp:int=5) -> Dictionary:
    return {"kind":kind,"pos":cell,"owner":side,"hp":hp,"max_hp":5,"vision":2 if kind=="reconocimiento" else 0}

# Verify the actual battle scene across occupation, two structural hits,
# removal and restoration, mirrored for both sides. Aircraft overhead are
# not ground occupants and must not shrink the camp into the rear strip.
func _check_render_lifecycle(map:Array)->void:
    for side in [0,1]:
        var cell:=Vector2i(4 if side==0 else 5,2)
        var attack_cell:=cell+Vector2i(-1 if side==0 else 1,0)
        var friendly_cell:=Vector2i(1 if side==0 else 8,6)
        var state:Dictionary=Session.start([
            Roles.make_unit("attacker",side,attack_cell,"line"),
            Roles.make_unit("reserve",1-side,friendly_cell,"line"),
            Roles.make_unit("overhead",1-side,cell,"fighter")
        ],map,side,false,false,true,true)
        state["camps"]=[{"kind":"defensivo","pos":cell,"owner":1-side,
            "hp":10,"max_hp":10,"vision":0}]
        assert(Camps.valid(state))
        var before:Dictionary=state.duplicate(true)
        var name:String="CampamentoTactico_defensivo_%d_%d" % [cell.x,cell.y]
        var initial:Node3D=Terrain.build(state,"",side)
        assert(initial.get_meta("render_stats")["camps"]==1)
        var model:Node3D=initial.get_node(name)
        assert(model.get_meta("owner_public")==1-side)
        assert(not model.get_meta("camp_occupied_public"))
        assert(int(model.get_meta("visual_damage"))==0)
        var footprint:Vector2=model.get_meta("camp_visual_footprint")
        initial.free()
        var occupied:Dictionary=state.duplicate(true)
        occupied["units"][1]["pos"]=cell
        var occupied_scene:Node3D=Terrain.build(occupied,"",1-side)
        var occupied_model:Node3D=occupied_scene.get_node(name)
        assert(occupied_model.get_meta("camp_occupied_public"))
        assert(occupied_model.get_meta("camp_visual_footprint").y<=Terrain.CELL*0.30+0.0001)
        occupied_scene.free()
        var shot:Dictionary=Session.attack_camp(state,"attacker",cell)
        assert(shot["valid"] and not shot["destroyed"] and state==before)
        var damaged:Dictionary=shot["state"]
        assert(damaged["camps"][0]["hp"]==5)
        var damaged_scene:Node3D=Terrain.build(damaged,"",side)
        assert(int(damaged_scene.get_node(name).get_meta("visual_damage"))==1)
        assert(not damaged_scene.get_node(name).get_meta("camp_occupied_public"))
        damaged_scene.free()
        var next:Dictionary=Session.end_turn(damaged)["state"]
        next=Session.end_turn(next)["state"]
        var second:Dictionary=Session.attack_camp(next,"attacker",cell)
        assert(second["valid"] and second["destroyed"])
        var destroyed:Node3D=Terrain.build(second["state"],"",side)
        assert(destroyed.get_meta("render_stats")["camps"]==0)
        assert(destroyed.get_node_or_null(name)==null)
        assert(destroyed.find_child("Unidad3D_overhead",true,false)!=null)
        destroyed.free()
        var restored:Dictionary=Codec.decode(Codec.encode(before))
        assert(restored==before)
        var restored_scene:Node3D=Terrain.build(restored,"",1-side)
        var restored_model:Node3D=restored_scene.get_node(name)
        assert(int(restored_model.get_meta("visual_damage"))==0)
        assert(restored_model.get_meta("camp_visual_footprint")==footprint)
        assert(not restored_model.get_meta("camp_occupied_public"))
        restored_scene.free()
        assert(state==before)
    print("PASS camp native lifecycle: both factions, air layer, ground occupancy, damage, removal and restore")


func _run() -> void:
    var map: Array=[]
    for y in range(8):
        var row: Array=[]
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var state: Dictionary=Session.start([
        Roles.make_unit("guard",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"tank")
    ],map,0,false,false,true,true)
    state["camps"]=[
        _camp("suministros",Vector2i(3,2),0),
        _camp("medico",Vector2i(4,2),0,2),
        _camp("defensivo",Vector2i(6,3),1,3),
        _camp("reconocimiento",Vector2i(8,6),1)
    ]
    assert(Camps.valid(state))
    var original: Dictionary=state.duplicate(true)
    var scene: Node3D=Terrain.build(state,"",0)
    assert(scene!=null and scene.get_meta("render_stats")["camps"]==4)
    var model: Node3D=scene.get_node("CampamentoTactico_suministros_3_2")
    assert(model.get_meta("camp_native_battle") and model.get_meta("camp_occupied_public"))
    assert(int(model.get_meta("visual_lod"))==8)
    assert(model.get_meta("visual_deploy_progress")==1.0)
    assert(model.get_meta("owner_public")==0)
    var occupied_size: Vector2=model.get_meta("camp_visual_footprint")
    assert(occupied_size.y<=Terrain.CELL*0.30+0.0001)
    var medical: Node3D=scene.get_node("CampamentoTactico_medico_4_2")
    assert(not medical.get_meta("camp_occupied_public"))
    assert(int(medical.get_meta("visual_damage"))==1)
    var footprint: Vector2=medical.get_meta("camp_visual_footprint")
    assert(footprint.x<=Terrain.CELL*0.87+0.0001 and footprint.y<=Terrain.CELL*0.87+0.0001)
    assert(scene.find_child("Unidad3D_guard",true,false)!=null)
    assert(state==original)
    if DisplayServer.get_name()!="headless":
        var holder:=SubViewportContainer.new()
        holder.size=Vector2(1024,640)
        root.add_child(holder)
        var view:=SubViewport.new()
        view.size=Vector2i(1024,640)
        view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
        holder.add_child(view)
        view.add_child(scene)
        var camera:=Camera3D.new()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=27.0
        view.add_child(camera)
        camera.position=Vector3(23,28,30)
        camera.look_at(Vector3(10.8,0.0,8.4),Vector3.UP)
        camera.current=true
        var sun:=DirectionalLight3D.new()
        sun.rotation_degrees=Vector3(-55,24,0)
        sun.light_energy=1.5
        view.add_child(sun)
        for frame in range(12):
            await process_frame
        var image: Image=view.get_texture().get_image()
        assert(image!=null and not image.is_empty())
        var colors: Dictionary={}
        for y in range(0,image.get_height(),24):
            for x in range(0,image.get_width(),24):
                colors[image.get_pixel(x,y).to_html()]=true
        assert(colors.size()>8)
        assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))==OK)
        assert(image.save_png("res://artifacts/tarvoka_native_camps_v1.png")==OK)
        holder.queue_free()
        await process_frame
    else:
        scene.free()
    var fog: Dictionary=state.duplicate(true)
    fog["fog_enabled"]=true
    fog=Visibility.update_exploration(fog)
    # A stale explored enemy tile is not proof that a camp still exists.
    fog["explored"]["0"].append(Vector2i(8,6))
    var masked: Node3D=Terrain.build(fog,"",0)
    assert(masked.get_node_or_null("CampamentoTactico_reconocimiento_8_6")==null)
    assert(masked.get_node_or_null("CampamentoTactico_suministros_3_2")!=null)
    assert(masked.get_meta("render_stats")["camps"]==2)
    masked.free()
    assert(state==original)
    _check_render_lifecycle(map)
    print("PASS native tactical camps: approved meshes, bounded placement, occupancy, damage and fog")
    quit(0)
