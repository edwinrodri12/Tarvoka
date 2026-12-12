extends "res://tests/test_guard_visor_laminate_review.gd"
const BastionRef=preload("res://scripts/ui/APCClosedTiresV25.gd")
const Chest=preload("res://scripts/ui/InfantryGuardChestPanelReview.gd")
const Textile=preload("res://scripts/ui/InfantryGuardPackTextileReview.gd")
const MATRIX_OUT:String="res://build/qa/guard-complete-pbr-matrix"
const MATRIX_MODES:Array[String]=["base","complete","restored"]
const MATRIX_VIEWS:Array[String]=["body","rear","face"]

func _matrix_corners(actor:Node3D,only_head:bool)->PackedVector3Array:
    var corners:=PackedVector3Array()
    var parent:Node3D=actor.find_child("CabezaRig",true,false) as Node3D if only_head else actor
    if parent==null:return corners
    for node in parent.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():continue
        var bounds:AABB=part.mesh.get_aabb()
        for i in range(8):corners.append(part.global_transform*bounds.get_endpoint(i))
    return corners

func _matrix_metrics(actor:Node3D)->Dictionary:
    var textures:Dictionary={}
    var materials:Dictionary={}
    var meshes:int=0
    var transparent:int=0
    var normal_mapped:int=0
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():continue
        meshes+=1
        var normal:bool=false
        var clear:bool=false
        for surface in range(part.mesh.get_surface_count()):
            var mat:=part.get_active_material(surface) as StandardMaterial3D
            if mat==null:continue
            materials[mat.get_instance_id()]=true
            clear=clear or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<.999
            normal=normal or (mat.normal_enabled and mat.normal_texture!=null)
            for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
                if tex!=null and not textures.has(tex.get_instance_id()):
                    var img:Image=tex.get_image()
                    textures[tex.get_instance_id()]=img.get_data().size() if img!=null else 0
        if clear:transparent+=1
        if normal:normal_mapped+=1
    var bytes:int=0
    for n in textures.values():bytes+=int(n)
    return {"meshes":meshes,"triangles":_visible_triangles(actor),"materials":materials.size(),"transparent_meshes":transparent,"normal_mapped_meshes":normal_mapped,"unique_textures":textures.size(),"image_payload_bytes":bytes}

func _matrix_frame(studio:Control,actor:Node3D,reference:PackedVector3Array,tag:String,view_name:String,head_only:bool)->Dictionary:
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var live:PackedVector3Array=_matrix_corners(actor,head_only)
    if reference.is_empty() or live.is_empty() or view.size.x<=0 or view.size.y<=0:
        check(false,"nonempty native geometry "+tag)
        return {}
    var bounds:=AABB(reference[0],Vector3.ZERO)
    for p in reference:bounds=bounds.expand(p)
    var center:Vector3=bounds.get_center()
    var direction:=Vector3(0,0,-1) if view_name=="face" else (Vector3(5.3,4.2,6.3).normalized() if view_name=="rear" else Vector3(5.3,4.2,-6.3).normalized())
    var distance:float=maxf(8.0,bounds.size.length()*3.0)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    camera.near=.05
    camera.far=maxf(100.0,distance*3.0)
    camera.global_position=center+direction*distance
    camera.look_at(center,Vector3.UP)
    var aspect:float=float(view.size.x)/float(view.size.y)
    var half_x:float=0.0
    var half_y:float=0.0
    for p in reference:
        var local:Vector3=camera.to_local(p)
        half_x=maxf(half_x,absf(local.x))
        half_y=maxf(half_y,absf(local.y))
    camera.size=2.0*maxf(half_y,half_x/aspect)*1.18
    for p in live:
        var local:Vector3=camera.to_local(p)
        check(absf(local.x)<camera.size*aspect*.5 and absf(local.y)<camera.size*.5 and -local.z>camera.near and -local.z<camera.far,"no clipping "+tag)
    var head_rect:Rect2i=_head_rect(actor,camera,view.size) if actor.find_child("CabezaRig",true,false)!=null else Rect2i()
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"real frame "+tag)
        return {}
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(MATRIX_OUT+"/"+tag+".png")==OK,"capture "+tag)
    return {"camera":str(camera.global_transform),"size":camera.size,"width":im.get_width(),"height":im.get_height(),"head_rect":[head_rect.position.x,head_rect.position.y,head_rect.end.x,head_rect.end.y]}

func _matrix_lighting(studio:Control)->Dictionary:
    var camera:Camera3D=studio.camera
    var view:SubViewport=studio.preview
    var saved:Dictionary={"environment":camera.environment,"lamps":{}}
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#253743")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=.76
    camera.environment=env
    var lamps:Dictionary={}
    for node in view.find_children("*","Light3D",true,false):
        var lamp:=node as Light3D
        lamps[lamp]=lamp.visible
        lamp.hide()
    saved["lamps"]=lamps
    var key:=DirectionalLight3D.new()
    key.light_energy=1.20
    key.rotation_degrees=Vector3(-52,-35,0)
    view.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.light_energy=.38
    fill.rotation_degrees=Vector3(-22,145,0)
    view.add_child(fill)
    saved["added"]=[key,fill]
    return saved

func _matrix_restore_lighting(studio:Control,saved:Dictionary)->void:
    studio.camera.environment=saved["environment"]
    for lamp in saved["added"]:
        if is_instance_valid(lamp):lamp.free()
    for lamp in saved["lamps"]:
        if is_instance_valid(lamp):lamp.visible=saved["lamps"][lamp]

func _matrix_select(studio:Control,role:String,faction:int)->void:
    var picker:OptionButton=studio.role_picker
    var index:int=Models.ROLES.find(role)
    check(index>=0 and index<picker.item_count,"actual catalog role "+role)
    if index<0 or index>=picker.item_count:return
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    studio.faction_picker.select(faction)
    studio.faction_picker.item_selected.emit(faction)
    studio.damage_picker.select(0)
    studio.damage_picker.item_selected.emit(0)
    await process_frame
    studio.call("_studio_run_animation","stop")

func _matrix_press(studio:Control,label:String)->bool:
    var buttons:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:Button=node as Button
        if b.text==label:buttons.append(b)
    if buttons.size()!=1 or not buttons[0].is_visible_in_tree() or buttons[0].disabled:return false
    buttons[0].pressed.emit()
    return true

func _complete(studio:Control,enabled:bool)->bool:
    var actor:Node3D=studio.model_root
    var labels:Array[String]=["Cristal óptico","Coraza PBR","Mochila PBR"]
    var flags:Array[String]=[Lens.FLAG,Chest.FLAG,Textile.FLAG]
    if not enabled:
        labels.reverse()
        flags.reverse()
    for i in range(labels.size()):
        if actor.has_meta(flags[i])==enabled:continue
        if not _matrix_press(studio,labels[i]) or actor.has_meta(flags[i])!=enabled:return false
    return true

func _finish_resources(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    for label in [Face.VISOR,HelmetBoot.HELMET,Face.EAR%-1,Face.EAR%1,Chest.PLATE,Textile.BODY]:
        var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        if not is_instance_valid(part) or part.mesh==null or part.material_override==null:return {}
        result[label]=[part.mesh.get_instance_id(),part.material_override.get_instance_id()]
    return result

func _run()->void:
    root.size=Vector2i(1280,720)
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MATRIX_OUT))==OK,"matrix directory")
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    await _matrix_select(studio,"apc",0)
    var actor:Node3D=studio.model_root
    check(actor.has_meta(BastionRef.FLAG),"actual Bastion V25")
    studio.set_process(false)
    actor.rotation_degrees.y=0.0
    var lighting:Dictionary=_matrix_lighting(studio)
    var bastion:Dictionary={"metrics":_matrix_metrics(actor),"frames":{}}
    var ref:PackedVector3Array=_matrix_corners(actor,false)
    for view_name in MATRIX_VIEWS:
        bastion["frames"][view_name]=await _matrix_frame(studio,actor,ref,"bastion_"+view_name,view_name,false)
    _matrix_restore_lighting(studio,lighting)
    studio.set_process(true)
    var rows:Array[Dictionary]=[]
    var colors:Dictionary={}
    for faction in range(8):
        await _matrix_select(studio,"line",faction)
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual mask entry")
        actor=studio.model_root
        actor.rotation_degrees.y=0.0
        check(HeadComparison.select(actor,true) and LowerBody.select(actor,true) and MaskShellReview.select(actor,true) and HelmetDetail.select(actor,true) and EarPanel.select(actor,true),"certified three-layer baseline")
        for i in range(3):check(LensModes.cycle(actor),"mask cycle")
        check(LensModes.mode(actor)==3,"manufactured mask active")
        var identity:MeshInstance3D=actor.find_child("V2_FaccionCasco",true,false) as MeshInstance3D
        if identity==null or not identity.material_override is StandardMaterial3D:
            check(false,"physical faction identity")
            continue
        var color:Color=(identity.material_override as StandardMaterial3D).albedo_color
        colors[color.to_html()]=true
        studio.set_process(false)
        lighting=_matrix_lighting(studio)
        var references:Dictionary={"body":_matrix_corners(actor,false),"rear":_matrix_corners(actor,false),"face":_matrix_corners(actor,true)}
        var original:Dictionary=_state(actor)
        var modes:Dictionary={}
        for mode in MATRIX_MODES:
            if mode=="complete":
                check(_complete(studio,true),"actual three native surface controls")
            elif mode=="restored":
                check(_complete(studio,false) and _state(actor)==original,"exact original resources")
            var metric:Dictionary=_matrix_metrics(actor)
            check(metric["transparent_meshes"]==0,"opaque Guard")
            var frames:Dictionary={}
            for view_name in MATRIX_VIEWS:
                frames[view_name]=await _matrix_frame(studio,actor,references[view_name],"f%d_%s_%s"%[faction,mode,view_name],view_name,view_name=="face")
                if mode!="base":
                    var baseline:Dictionary=modes["base"]["frames"][view_name]
                    var now:Dictionary=frames[view_name]
                    check(now["camera"]==baseline["camera"] and now["size"]==baseline["size"] and now["width"]==baseline["width"] and now["height"]==baseline["height"],"same camera within faction "+mode)
            modes[mode]={"metrics":metric,"frames":frames}
        var base:Dictionary=modes["base"]["metrics"]
        var complete:Dictionary=modes["complete"]["metrics"]
        for key in ["meshes","triangles","transparent_meshes"]:
            check(complete[key]==base[key],"unchanged render geometry "+key)
        check(base["triangles"]==5804 and base["meshes"]==67,"certified full-detail topology")
        check(complete["normal_mapped_meshes"]==base["normal_mapped_meshes"]+2,"only chest and textile add normal maps")
        check(complete["materials"]>=base["materials"] and complete["materials"]<=base["materials"]+3,"bounded material count")
        check(complete["unique_textures"]==base["unique_textures"]+8 and complete["image_payload_bytes"]==base["image_payload_bytes"]+480594,"exact combined atlas payload")
        check(modes["restored"]["metrics"]==base and _state(actor)==original,"exact restored resources")
        check(_complete(studio,true) and _matrix_metrics(actor)==complete,"warm combined resources")
        var resources:Dictionary=_finish_resources(actor)
        check(resources.size()==6,"six finished pieces")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"full finish pose")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"full finish grip")
                    check(_finish_resources(actor)==resources and LensModes.mode(actor)==3,"full finish retained in pose")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage) and _finish_resources(actor)==resources,"full finish retained under damage")
        check(Family.set_damage(actor,0),"restore damage")
        _matrix_restore_lighting(studio,lighting)
        studio.set_process(true)
        rows.append({"faction":faction,"color":color.to_html(),"modes":modes,"restored":true,"poses":poses,"damage":5,"finished_pieces":6})
    check(rows.size()==8 and colors.size()==8,"eight actual faction palettes")
    var f:FileAccess=FileAccess.open(MATRIX_OUT+"/metrics.json",FileAccess.WRITE)
    if f==null:
        check(false,"matrix receipt")
    else:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"bastion":bastion,"frames":75,"lighting":"same neutral environment/key/fill; normalized framing, not equal world scale","failures":failures},"  "))
        f.close()
    studio.free()
    if failures==0:print("PASS GUARD COMPLETE PBR MATRIX")
    quit(0 if failures==0 else 1)
