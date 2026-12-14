extends Control
# Disposable on-device GLES3 rendering and resource test. Not the playable
# Main scene, not the Studio UI, not an ARM64 physical performance claim.
const SOURCE_COMMIT:="EXACT_SOURCE_SHA"
const OUT:="user://guard-android-visual/"
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Family=preload("res://scripts/ui/InfantryFamilyV1.gd")
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Equipment=preload("res://scripts/ui/InfantryGuardEquipmentReview.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Body=preload("res://scripts/ui/InfantryGuardBodyPreset.gd")
const Battle=preload("res://scripts/ui/BattleTerrain3D.gd")
const ReviewView=preload("res://scripts/ui/Battle3DMapView.gd")
const Context=preload("res://scripts/ui/G11BattleContextV25.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Biomes=preload("res://scripts/ui/WinterBattleBiome.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const FULL_TEXTURES:int=39
const FULL_BYTES:int=1987895
const FULL_DELTA:int=212
var failures:Array[String]=[]
var view:SubViewport
var cam:Camera3D
var status:Label

func _ready()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->bool:
    if not ok:
        failures.append(message)
        push_error("GUARD_ANDROID_CHECK: "+message)
    return ok

# Exercise the real production-candidate transaction, not a duplicate
# implementation of the individual art layers in a QA harness.
func _set_all(actor:Node3D,on:bool)->bool:
    var wanted:int=Body.FULL if on else 0
    if Body.mask(actor)==wanted and actor.has_meta(Body.FLAG)==on:return true
    if on and (Body.mask(actor)!=0 or actor.has_meta(Body.FLAG)):return false
    if not on and (Body.mask(actor)!=Body.FULL or not actor.has_meta(Body.FLAG)):return false
    return Body.toggle(actor) and Body.mask(actor)==wanted and actor.has_meta(Body.FLAG)==on

func _actor(faction:int,pos:Vector3=Vector3.ZERO)->Node3D:
    var actor:Node3D=Models.build("line",faction,true,8)
    if actor==null:return null
    view.add_child(actor)
    actor.position=pos
    if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
        actor.free()
        return null
    if Body.mask(actor)!=0 or not Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)):
        actor.free()
        return null
    return actor

func _state(actor:Node3D)->Dictionary:
    var out:Dictionary={}
    for n in actor.find_children("*","MeshInstance3D",true,false):
        var p:MeshInstance3D=n as MeshInstance3D
        if p.mesh==null:continue
        out[str(actor.get_path_to(p))]=[p.mesh.get_instance_id(),p.material_override.get_instance_id() if p.material_override!=null else 0,p.transform,p.visible]
    return out

func _triangles(actor:Node3D)->int:
    var result:int=0
    for n in actor.find_children("*","MeshInstance3D",true,false):
        var p:MeshInstance3D=n as MeshInstance3D
        if p.mesh!=null and p.is_visible_in_tree():result+=int(p.mesh.get_faces().size()/3)
    return result

func _resource_ids(actor:Node3D,base:Dictionary)->Dictionary:
    var result:Dictionary={}
    var textures:Dictionary={}
    var bytes:int=0
    for key in base:
        var p:MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
        var old:Array=base[key]
        if p.mesh.get_instance_id()!=old[0]:result[p.mesh.get_instance_id()]=weakref(p.mesh)
        var mat:StandardMaterial3D=p.material_override as StandardMaterial3D
        if mat==null or mat.get_instance_id()==old[1]:continue
        result[mat.get_instance_id()]=weakref(mat)
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            if tex==null or textures.has(tex.get_instance_id()):continue
            textures[tex.get_instance_id()]=true
            result[tex.get_instance_id()]=weakref(tex)
            var im:Image=tex.get_image()
            if im==null or im.get_size()!=Vector2i(128,128) or not im.has_mipmaps():return {}
            bytes+=im.get_data().size()
    return {"resources":result,"textures":textures.size(),"bytes":bytes}

func _contact(actor:Node3D)->bool:
    var rig:Dictionary=Grip._parts(actor)
    if rig.is_empty():return false
    var gun:Node3D=rig["gun"] as Node3D
    for row in rig["rows"]:
        var arm:Node3D=row["arm"] as Node3D
        var forearm:MeshInstance3D=row["forearm"] as MeshInstance3D
        var palm:MeshInstance3D=row["palm"] as MeshInstance3D
        var b:AABB=row["bounds"]
        var center:Vector3=b.get_center()
        var wrist:Vector3=gun.to_global(Grip._target(row))
        if wrist.distance_to(palm.global_position)>=1e-5 or wrist.distance_to(forearm.to_global(Vector3(center.x,b.position.y,center.z)))>=1e-5:return false
        if arm.to_global(Grip.ELBOW).distance_to(forearm.to_global(Vector3(center.x,b.end.y,center.z)))>=1e-5:return false
    return true

# Verify a destroyed rig with the full twelve-layer transaction active.
# Late notifications must neither move it nor resurrect firing effects.
func _terminal(actor:Node3D,faction:int)->Dictionary:
    var start:int=failures.size()
    var rig:Node3D=actor.find_child("Infanteria_3D",true,false) as Node3D
    var flash:Node3D=actor.find_child("V2_DestelloDisparo3D",true,false) as Node3D
    var casing:Node3D=actor.find_child("V2_CasquilloFisico",true,false) as Node3D
    # The tactical LOD8 model has a muzzle flash but not the hero-only casing.
    var casing_absent:bool=casing==null and not actor.get_meta("tarvoka_infantry_v2_hero",true) and int(actor.get_meta("tarvoka_infantry_lod",0))==8
    if not check(rig!=null and flash!=null and casing_absent,"terminal tactical rig and LOD effect contract"):
        return {"passed":false,"late_actions":0,"exact_raster":false,"casing_absent":casing_absent}
    var prefix:String="f%d_terminal_"%faction
    check(Family.set_damage(actor,2) and Models.pose_model("line",actor,"attack",.375,Vector2i(1,0)) and flash.visible,"living attack effects")
    var attack:PackedByteArray=await _frame(prefix+"attack")
    check(Models.pose_model("line",actor,"damage",1.0,Vector2i(1,0)) and Family.damage_stage(actor)==4 and is_equal_approx(rig.rotation_degrees.z,-74.0) and is_equal_approx(rig.position.y,-.22) and not flash.visible,"same-frame terminal rest")
    var fallen:PackedByteArray=await _frame(prefix+"fallen")
    check(not attack.is_empty() and not fallen.is_empty() and attack!=fallen,"visible terminal transition")
    var expected:Dictionary=Grip._pose_snapshot(actor)["nodes"]
    for row in Grip._parts(actor).get("rows",[]):
        for label in ["palm","forearm"]:
            var part:Node3D=row[label]
            expected[part]=[part.transform,part.visible]
    var count:int=0
    var late_exact:bool=false
    for kind in ["idle","move","aim","attack","capture","work","repair","damage","damaged","hit_bullet","hit_explosive"]:
        for phase in [0.0,.375,1.0]:
            check(Models.pose_model("line",actor,kind,phase,Vector2i(-1,0)),"late action "+kind)
            var stable:bool=Family.damage_stage(actor)==4 and not flash.visible
            for node in expected:
                stable=stable and is_instance_valid(node) and node.transform.is_equal_approx(expected[node][0]) and node.visible==expected[node][1]
            check(stable and _contact(actor) and Body.mask(actor)==Body.FULL,"terminal stable full rig "+kind)
            if kind=="attack" and phase==.375:
                var late:PackedByteArray=await _frame(prefix+"late")
                late_exact=not late.is_empty() and late==fallen
            count+=1
    check(late_exact,"late attack does not change fallen raster")
    check(Family.set_damage(actor,2) and Models.pose_model("line",actor,"attack",.375,Vector2i(1,0)) and flash.visible and is_zero_approx(rig.rotation_degrees.z),"explicit fixture reset only")
    var recovered:PackedByteArray=await _frame(prefix+"recovered")
    var recovered_exact:bool=not recovered.is_empty() and recovered==attack
    check(recovered_exact,"explicit fixture reset restores living attack raster")
    check(actor.find_child("V2_CasquilloFisico",true,false)==null,"no hero FX allocation during terminal transition")
    return {"passed":failures.size()==start,"late_actions":count,"exact_raster":late_exact and recovered_exact,"casing_absent":casing_absent}

func _frame(label:String)->PackedByteArray:
    for i in range(3):
        await get_tree().process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.get_size()==view.size and im.save_png(OUT+label+".png")==OK,"actual Android frame "+label)
    return im.get_data()

func _camera(target:Vector3,zoom:float)->void:
    cam.position=target+Vector3(3.0,2.0,-6.0)
    cam.look_at(target,Vector3.UP)
    cam.size=zoom

func _frames(actors:Array[Node3D],animated:bool)->Array[float]:
    var timings:Array[float]=[]
    for i in range(36):
        var start:int=Time.get_ticks_usec()
        if animated:
            for j in range(actors.size()):
                var actor:Node3D=actors[j]
                check(Models.pose_model("line",actor,"move",float((i+j)%24)/24.0,Vector2i(0,-1)) and _contact(actor),"concurrent pose")
        await get_tree().process_frame
        await RenderingServer.frame_post_draw
        if i>=6:timings.append(float(Time.get_ticks_usec()-start)/1000.0)
    return timings


# Real tactical factory, one map at a time to bound emulator memory.
func _tactical_project_actor(actor: Node3D,cam: Camera3D,size: Vector2i)->Rect2i:
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for item in actor.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        for corner in range(8):
            var world: Vector3=part.to_global(part.mesh.get_aabb().get_endpoint(corner))
            if cam.is_position_behind(world):
                return Rect2i()
            var point: Vector2=cam.unproject_position(world)
            if not point.is_finite():
                return Rect2i()
            lo=lo.min(point)
            hi=hi.max(point)
    if not lo.is_finite() or not hi.is_finite():
        return Rect2i()
    # Small padding covers raster edge sampling, not an arbitrary screen region.
    var a:=Vector2i(int(floor(lo.x))-4,int(floor(lo.y))-4)
    var b:=Vector2i(int(ceil(hi.x))+5,int(ceil(hi.y))+5)
    return Rect2i(a,b-a).intersection(Rect2i(Vector2i.ZERO,size))


func _tactical_map(state:Dictionary,selected:bool)->Node3D:
    return Battle.build(state,"guard_art",0,true,true,true,true,true,selected)

func _tactical_owner_clear(map:Node3D,actor:Node3D)->bool:
    var result:Dictionary=Battle.sync_selected_guard_body(map,"",0)
    return result.get("accepted")==true and result.get("active")=="" and Body.mask(actor)==0 and not Body.has_review_state(actor)

func _tactical_owner_on(map:Node3D,actor:Node3D)->bool:
    var result:Dictionary=Battle.sync_selected_guard_body(map,"guard_art",0)
    return result.get("accepted")==true and result.get("active")=="guard_art" and Body.mask(actor)==Body.FULL

# Keep only WeakRefs: the evidence itself must not retain candidate textures.
func _tactical_texture_refs(actor:Node3D)->Array[WeakRef]:
    var refs:Array[WeakRef]=[]
    var ids:Dictionary={}
    for item in Body.part_evidence(actor).get("parts",[]):
        var part:MeshInstance3D=actor.find_child(item["name"],true,false) as MeshInstance3D
        if part==null or not part.material_override is StandardMaterial3D:continue
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            if tex!=null and not ids.has(tex.get_instance_id()):
                ids[tex.get_instance_id()]=true
                refs.append(weakref(tex))
    return refs

func _tactical_retained(refs:Array[WeakRef])->int:
    var retained:int=0
    for ref in refs:
        if ref.get_ref()!=null:retained+=1
    return retained

# Each activation must independently prove the complete budget and grip.
func _tactical_activation_inventory(actor:Node3D)->Dictionary:
    var inventory:Dictionary=Body.part_evidence(actor)
    var row:Dictionary={"textures":int(inventory.get("unique_textures",-1)),"parts":inventory.get("parts",[]).size(),"contacts":_contact(actor)}
    check(row["textures"]==39 and row["parts"]==29 and row["contacts"],"Android tactical activation resource and contact budget")
    return row

func _tactical_proof()->Dictionary:
    if not check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT+"tactical"))==OK,"tactical output"):return {}
    var state:Dictionary=Context.make_state(0,Biomes.TEMPERATE)
    state["units"]=[Roles.make_unit("guard_art",0,Vector2i(3,3),"line")]
    for y in range(2,5):
        for x in range(2,5):state["terrain"][y][x]="plain"
    state["visual_factions"]={"0":Style.FACTIONS[5]["key"],"1":Style.FACTIONS[0]["key"]}
    var saved:Dictionary=state.duplicate(true)
    var map:Node3D=_tactical_map(state,false)
    if not check(map!=null,"tactical public factory"):return {}
    view.add_child(map)
    var actor:Node3D=map.get_node_or_null("Unidad3D_guard_art") as Node3D
    if not check(actor!=null,"tactical original actor"):map.free();return {}
    var focus:Vector3=Battle.world_at(Vector2i(3,3))+Vector3(0,1,0)
    cam.position=focus+Vector3(2,2.5,-5)
    cam.look_at(focus)
    cam.size=4.2
    var reference_camera:=Camera3D.new()
    var default_far:float=reference_camera.far
    reference_camera.free()
    cam.far=ReviewView.guard_review_far(cam.position,map.get_meta("board_size"),default_far)
    check(cam.far>cam.near and cam.far<default_far,"Android tactical depth precision")
    var depth:Dictionary={"near":cam.near,"far":cam.far,"default_far":default_far}
    var masks:Array[int]=[Body.mask(actor)]
    var resources:Dictionary=_state(actor)
    var pose:Transform3D=actor.global_transform
    var region:Rect2i=_tactical_project_actor(actor,cam,view.size)
    var original:PackedByteArray=await _frame("tactical/map_original")
    check(_tactical_owner_on(map,actor),"Android tactical first cold activation")
    masks.append(Body.mask(actor))
    region=region.merge(_tactical_project_actor(actor,cam,view.size))
    var activation_inventory:Array[Dictionary]=[_tactical_activation_inventory(actor)]
    var textures:int=activation_inventory[0]["textures"]
    var parts:int=activation_inventory[0]["parts"]
    var refs:Array[WeakRef]=_tactical_texture_refs(actor)
    var texture_retirements:Array[int]=[refs.size()]
    var retained_textures:Array[int]=[]
    var active:PackedByteArray=await _frame("tactical/map_active")
    var released:bool=_tactical_owner_clear(map,actor)
    masks.append(Body.mask(actor))
    var same:bool=_state(actor)==resources and actor.global_transform==pose
    # Keep just two reference rasters and reuse one temporary buffer.
    var frame:PackedByteArray=await _frame("tactical/map_restored")
    var exact:bool=not original.is_empty() and original!=active and frame==original
    frame=PackedByteArray()
    retained_textures.append(_tactical_retained(refs))
    check(_tactical_owner_on(map,actor),"Android tactical second cold activation")
    masks.append(Body.mask(actor))
    refs=_tactical_texture_refs(actor)
    texture_retirements.append(refs.size())
    activation_inventory.append(_tactical_activation_inventory(actor))
    frame=await _frame("tactical/map_reactivated")
    exact=exact and frame==active
    frame=PackedByteArray()
    released=_tactical_owner_clear(map,actor) and released
    masks.append(Body.mask(actor))
    same=same and _state(actor)==resources and actor.global_transform==pose
    frame=await _frame("tactical/map_final")
    exact=exact and frame==original
    frame=PackedByteArray()
    retained_textures.append(_tactical_retained(refs))
    check(exact and same and released,"Android exact same-actor tactical replay")
    map.free()
    map=_tactical_map(state,false)
    if not check(map!=null,"Android tactical independent map"):return {}
    view.add_child(map)
    actor=map.get_node_or_null("Unidad3D_guard_art") as Node3D
    if not check(actor!=null,"Android tactical independent actor"):map.free();return {}
    masks.append(Body.mask(actor))
    frame=await _frame("tactical/map_peer")
    var peer_exact:bool=frame==original and not frame.is_empty() and not Body.has_review_state(actor)
    frame=PackedByteArray()
    check(peer_exact,"Android independent unmodified raster")
    map.free()
    map=_tactical_map(state,true)
    if not check(map!=null,"Android tactical selected map"):return {}
    view.add_child(map)
    actor=map.get_node_or_null("Unidad3D_guard_art") as Node3D
    if not check(actor!=null,"Android tactical selected actor"):map.free();return {}
    masks.append(Body.mask(actor))
    region=region.merge(_tactical_project_actor(actor,cam,view.size))
    refs=_tactical_texture_refs(actor)
    texture_retirements.append(refs.size())
    activation_inventory.append(_tactical_activation_inventory(actor))
    frame=await _frame("tactical/map_selected")
    var selected_exact:bool=frame==active and not frame.is_empty()
    frame=PackedByteArray()
    released=_tactical_owner_clear(map,actor) and released
    masks.append(Body.mask(actor))
    frame=await _frame("tactical/map_selected_restored")
    selected_exact=selected_exact and frame==original
    frame=PackedByteArray()
    retained_textures.append(_tactical_retained(refs))
    check(selected_exact and released and region.has_area(),"Android exact selected-factory raster and clear")
    # Leave only the restored map visible for the host ADB screenshot.
    # All candidate banks and textures must already have been retired.
    check(texture_retirements==[39,39,39] and retained_textures==[0,0,0],"Android three tactical texture banks retired")
    check(state==saved,"Android tactical state unchanged")
    check(masks==[0,4095,0,4095,0,0,4095,0],"Android tactical mask sequence")
    return {"state_unchanged":state==saved,"same_resources":same,"banks_released":released,"exact_restore":exact,"peer_exact":peer_exact,"selected_exact":selected_exact,"masks":masks,"textures":textures,"parts":parts,"texture_retirements":texture_retirements,"retained_textures":retained_textures,"activation_inventory":activation_inventory,"depth_clip":depth,"actor_bbox":[region.position.x,region.position.y,region.end.x,region.end.y]}

func _run()->void:
    check(OS.get_name()=="Android" and OS.has_feature("android"),"native Android runtime")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    var container:=SubViewportContainer.new()
    container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    container.stretch=true
    add_child(container)
    view=SubViewport.new()
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    container.add_child(view)
    var env_node:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263f50")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#dce8ef")
    env.ambient_light_energy=.55
    env_node.environment=env
    view.add_child(env_node)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-56,-36,0)
    light.light_energy=1.0
    view.add_child(light)
    cam=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.keep_aspect=Camera3D.KEEP_HEIGHT
    cam.near=.05
    cam.far=100.0
    view.add_child(cam)
    cam.current=true
    status=Label.new()
    status.position=Vector2(12,8)
    status.text="TARVOKA | GUARD ANDROID VISUAL QA"
    status.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(status)
    await get_tree().process_frame
    await get_tree().process_frame
    check(view.size.x>view.size.y and view.size.y>=300,"landscape native viewport")
    _camera(Vector3(0,.92,0),3.6)
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=_actor(faction)
        if not check(actor!=null,"build faction "+str(faction)):continue
        var base:Dictionary=_state(actor)
        var tri:int=_triangles(actor)
        var original:PackedByteArray=await _frame("f%d_original"%faction)
        if not check(_set_all(actor,true),"actual twelve-layer transaction"):actor.free();continue
        var active:Dictionary=_state(actor)
        var resources:Dictionary=_resource_ids(actor,base)
        if not check(not resources.is_empty(),"resource inventory"):actor.free();continue
        var inventory:Dictionary=Body.part_evidence(actor)
        var triangle_delta:int=_triangles(actor)-tri
        check(triangle_delta==FULL_DELTA and inventory.get("parts",[]).size()==29 and inventory.get("unique_textures")==FULL_TEXTURES and resources["resources"].size()>=FULL_TEXTURES and resources["textures"]==FULL_TEXTURES and resources["bytes"]==FULL_BYTES,"exact twelve-layer budget")
        var candidate:PackedByteArray=await _frame("f%d_candidate"%faction)
        check(not original.is_empty() and candidate!=original,"visible change")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Family.set_damage(actor,2),"reset sample damage")
                    check(Models.pose_model("line",actor,kind,phase,heading) and _contact(actor),"pose contact")
                    check(Body.mask(actor)==Body.FULL,"animation retains full body")
                    poses+=1
        var terminal:Dictionary=await _terminal(actor,faction)
        for damage in range(5):check(Family.set_damage(actor,damage),"damage")
        check(Family.set_damage(actor,0) and Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)),"return idle")
        check(_set_all(actor,false),"restore layers")
        # Animation may recompute the same pose; compare exact mesh/material IDs
        # independently, and capture a fresh stable baseline before warm switch.
        var restored_state:Dictionary=_state(actor)
        for key in base:check(restored_state[key][0]==base[key][0] and restored_state[key][1]==base[key][1],"restore mesh/material")
        check(_set_all(actor,true),"warm layers")
        var warm_state:Dictionary=_state(actor)
        for key in active:check(warm_state[key][0]==active[key][0] and warm_state[key][1]==active[key][1],"reuse same resources")
        # Compare warm on/off at a fixed post-animation pose.
        var warm:PackedByteArray=await _frame("f%d_warm"%faction)
        check(_set_all(actor,false),"restore warm")
        var restored:PackedByteArray=await _frame("f%d_restored"%faction)
        check(_set_all(actor,true),"second warm")
        var warm_again:PackedByteArray=await _frame("f%d_warm_again"%faction)
        check(warm==warm_again and restored==original and candidate==warm and restored!=warm and not warm.is_empty(),"exact same-idle original and warm raster")
        check(Body.part_evidence(actor)==inventory,"warm exact inventory")
        check(_set_all(actor,false) and Body.Arm.select(actor,true) and Body.mask(actor)==2048,"isolated arm first")
        var arm:PackedByteArray=await _frame("f%d_arm"%faction)
        var arm_inventory:Dictionary=Body.part_evidence(actor)
        check(arm_inventory.get("unique_textures")==6 and Body.toggle(actor) and Body.mask(actor)==Body.FULL,"preset from arm-only")
        var mixed_full:PackedByteArray=await _frame("f%d_mixed_full"%faction)
        check(Body.part_evidence(actor)==inventory and mixed_full==candidate and arm!=original and arm!=candidate,"full finish exact from partial")
        check(Body.toggle(actor) and Body.mask(actor)==2048 and Body.part_evidence(actor)==arm_inventory,"restore exact prior arm-only inventory")
        var mixed_restored:PackedByteArray=await _frame("f%d_mixed_restored"%faction)
        check(mixed_restored==arm and Body.Arm.select(actor,false) and Body.mask(actor)==0,"restore exact prior arm-only raster")
        var final_frame:PackedByteArray=await _frame("f%d_final"%faction)
        check(final_frame==original and not final_frame.is_empty(),"exact final original raster")
        var refs:Dictionary=resources["resources"]
        actor.free()
        await get_tree().process_frame
        await get_tree().process_frame
        var retained:int=0
        for id in refs:
            if refs[id].get_ref()!=null:retained+=1
        check(retained==0,"released native actor resources")
        rows.append({"faction":faction,"poses":poses,"damage":5,"triangle_delta":triangle_delta,"terminal":terminal,"parts":inventory.get("parts",[]).size(),"exact_mixed":mixed_restored==arm and mixed_full==candidate and final_frame==original,"tracked":refs.size(),"textures":resources["textures"],"texture_bytes":resources["bytes"],"retained":retained,"exact_warm":warm==warm_again and restored==original and candidate==warm and not warm.is_empty()})
    var actors:Array[Node3D]=[]
    var weak:Dictionary={}
    var decoded:int=0
    var tracked_total:int=0
    for faction in range(8):
        var actor:Node3D=_actor(faction,Vector3(float(faction%4-1.5)*1.25,0,float(floori(float(faction)/4.0))*1.55))
        if check(actor!=null,"concurrent actor"):actors.append(actor)
    _camera(Vector3(0,1.0,.78),5.1)
    for actor in actors:check(Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)) and _contact(actor),"group stable original pose")
    var base_frame:PackedByteArray=await _frame("eight_original")
    var base_times:Array[float]=await _frames(actors,true)
    for actor in actors:
        check(Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)) and _contact(actor),"same group pose before activation")
        var original:Dictionary=_state(actor)
        if not check(_set_all(actor,true),"concurrent all layers"):continue
        var res:Dictionary=_resource_ids(actor,original)
        if not check(not res.is_empty(),"concurrent resources"):continue
        for id in res["resources"]:
            check(not weak.has(id),"no mutable bank shared across actors")
            weak[id]=res["resources"][id]
        check(res["textures"]==FULL_TEXTURES and res["bytes"]==FULL_BYTES,"concurrent exact texture budget")
        tracked_total+=res["resources"].size()
        decoded+=int(res["bytes"])
    var candidate_frame:PackedByteArray=await _frame("eight_candidate")
    var candidate_times:Array[float]=await _frames(actors,true)
    check(actors.size()==8 and weak.size()==tracked_total and tracked_total>=8*FULL_TEXTURES and decoded==8*FULL_BYTES and base_frame!=candidate_frame,"eight live actors")
    for actor in actors:
        check(Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)) and _set_all(actor,false),"group exact idle restoration")
    var restored_group:PackedByteArray=await _frame("eight_restored")
    check(restored_group==base_frame and not base_frame.is_empty(),"group exact rendered return")
    var actual_actors:int=actors.size()
    for actor in actors:actor.free()
    actors.clear()
    await get_tree().process_frame
    await get_tree().process_frame
    var retained:int=0
    for id in weak:
        if weak[id].get_ref()!=null:retained+=1
    check(retained==0,"all candidate resources released")
    var group_exact:bool=restored_group==base_frame and not base_frame.is_empty()
    base_frame=PackedByteArray()
    candidate_frame=PackedByteArray()
    restored_group=PackedByteArray()
    var tactical:Dictionary=await _tactical_proof()
    # Keep the restored tactical scene available for the host screenshot;
    # the disposable QA app never changes the production scene.
    var receipt:Dictionary={"source_commit":SOURCE_COMMIT,"platform":OS.get_name(),"architecture":"x86_64" if OS.has_feature("x86_64") else "unknown","engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"viewport":[view.size.x,view.size.y],"rows":rows,"group":{"actors":actual_actors,"tracked":weak.size(),"retained":retained,"texture_bytes":decoded,"exact_return":group_exact,"base_frame_ms":base_times,"candidate_frame_ms":candidate_times},"tactical":tactical,"failures":failures,"scope":"Android emulator, actual native GLES compatibility renderer, isolated art and tactical factory scenes; wall-clock sample not physical ARM64 performance"}
    var file:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(receipt,"  "))
        file.close()
    else:check(false,"receipt")
    status.text="TARVOKA GUARD ANDROID QA | "+("PASS" if failures.is_empty() else "FAIL")
    print("GUARD_ANDROID_VISUAL_PASS" if failures.is_empty() else "GUARD_ANDROID_VISUAL_FAIL")
