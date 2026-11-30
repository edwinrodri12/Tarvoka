extends SceneTree

# A01 V11 regression: actual closed mesh topology, no floating rectangular
# faction bands, same 8 factions and two LODs, visual D4->repair, and six
# authentic Godot camera renders. Not a physical Android FPS benchmark.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const V1=preload("res://scripts/ui/A01ReconDroneV1.gd")
const V2=preload("res://scripts/ui/A01ReconFinishV2.gd")
const V10=preload("res://scripts/ui/A01ReconNoseOpticsV10.gd")
const V11=preload("res://scripts/ui/A01ReconAirframeV11.gd")
const Damage=preload("res://scripts/ui/A01ReconDamageV6.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const OUT="res://build/qa/a01-v11"
var failures:int=0
var shared_pigment:Texture2D
var shared_finish:Texture2D
var shared_livery:Texture2D

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("A01 V11 QA: "+message)

func _key(p:Vector3)->String:
    return "%0.4f,%0.4f,%0.4f" % [p.x,p.y,p.z]

func _closed(mesh:Mesh)->bool:
    if not (mesh is ArrayMesh):
        return false
    var points:PackedVector3Array=mesh.get_faces()
    if points.is_empty() or points.size()%3!=0:
        return false
    var counts:Dictionary={}
    var directions:Dictionary={}
    for i in range(0,points.size(),3):
        var a:Vector3=points[i]
        var b:Vector3=points[i+1]
        var c:Vector3=points[i+2]
        if (b-a).cross(c-a).length_squared()<=0.000000000001:
            return false
        for pair in [[a,b],[b,c],[c,a]]:
            var u:String=_key(pair[0])
            var v:String=_key(pair[1])
            if u==v:
                return false
            var edge:String=(u+"|"+v) if u<v else (v+"|"+u)
            counts[edge]=int(counts.get(edge,0))+1
            directions[edge]=int(directions.get(edge,0))+(1 if u<v else -1)
    for edge in counts:
        if int(counts[edge])!=2 or int(directions[edge])!=0:
            return false
    return true

func _visible_meshes(model:Node3D)->int:
    var visible:int=0
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part==null or not part.is_visible_in_tree():
            continue
        visible+=1
        check(part.mesh!=null,"no empty visible V11 mesh")
        var material:=part.material_override as StandardMaterial3D
        check(material!=null and
            material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,
            "every visible surface is PBR opaque")
    return visible

func _initialize()->void:
    call_deferred("_run")

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,
        "create output directory")
    var profile:Dictionary=Arsenal.profile("uav_recon").duplicate(true)
    check(int(profile.get("attack",-1))==0,"UAV stays without attack")
    var visual_count:int=0
    for team in range(8):
        for lod in [8,13]:
            var model:Node3D=Models.build("uav_recon",team,true,lod)
            check(model!=null,"build team %d LOD%d" % [team,lod])
            if model==null:
                continue
            root.add_child(model)
            check(V10.has_model(model) and V11.has_model(model),
                "new V11 is ADDITIVE to real existing V10 recon UAV")
            check(int(model.get_meta("tarvoka_a01_v11_lod",-1))==lod,
                "V11 LOD equals real build requested")
            check(bool(model.get_meta("tarvoka_a01_v11_visual_only",false)),
                "new finish cannot touch fog, attack or economy")
            var expected:Color=Models.faction_paint_color(team)
            check(bool(model.get_meta("tarvoka_a01_v28_continuous_enamel",false)),
                "V28 enamel transition on original continuous hull")
            var crown:Color=V11._hull_pigment(V11._body_surface(0.14,90.0),expected)
            var underside:Color=V11._hull_pigment(V11._body_surface(0.14,270.0),expected)
            check(Vector3(crown.r,crown.g,crown.b).distance_to(Vector3(expected.r,expected.g,expected.b))<0.20,
                "V28 crown pigment approaches authentic faction enamel")
            check(underside.is_equal_approx(Color("#627580")),
                "V28 underside stays neutral and readable in every faction")
            for name in [V11.HULL,V11.CREST,V11.WING_L,V11.WING_R,V11.ANTENNA]:
                var part:=model.find_child(name,true,false) as MeshInstance3D
                check(part!=null and part.visible and part.mesh!=null,
                    "%s visible physical model for team %d LOD%d" % [name,team,lod])
                if part==null:
                    continue
                var mat:=part.material_override as StandardMaterial3D
                check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,
                    "physical V11 mesh materials are completely opaque")
                if name==V11.HULL and part.mesh is ArrayMesh and mat!=null:
                    check(mat.vertex_color_use_as_albedo,
                        "V19 hull pigment is integrated on the original solid mesh")
                    check(bool(model.get_meta("tarvoka_a01_v31_ornamental_surface",false)),
                        "V31 decorative art surface is part of the original hull")
                    check(bool(model.get_meta("tarvoka_a01_v36_underbody_art",false)),"V36 shared underside decorative finish")
                    check(mat.albedo_texture!=null and mat.roughness_texture!=null and
                        is_equal_approx(mat.roughness,1.0) and is_equal_approx(mat.metallic_specular,0.20),
                        "V31 opaque pigment and spatially varying matte finish")
                    if shared_pigment==null and mat.albedo_texture!=null and mat.roughness_texture!=null:
                        shared_pigment=mat.albedo_texture
                        shared_finish=mat.roughness_texture
                        var pigment_image:Image=shared_pigment.get_image()
                        var finish_image:Image=shared_finish.get_image()
                        check(pigment_image.get_size()==Vector2i(256,128) and finish_image.get_size()==Vector2i(256,128),
                            "V31 compact shared atlas pair")
                        check(pigment_image.has_mipmaps() and finish_image.has_mipmaps(),"V31 mipmapped surfaces")
                        check(absf(pigment_image.get_pixel(5,5).r-1.0)<0.009 and
                            absf(pigment_image.get_pixel(76,70).r-0.925)<0.009 and
                            absf(finish_image.get_pixel(5,5).r-0.91)<0.009 and
                            absf(finish_image.get_pixel(76,70).r-0.70)<0.009,"V31 authored pigment and roughness fields")
                        check(absf(pigment_image.get_pixel(76,24).r-0.80)<0.009 and
                            absf(pigment_image.get_pixel(76,15).r-0.62)<0.009 and
                            absf(finish_image.get_pixel(76,24).r-0.80)<0.009 and
                            absf(pigment_image.get_pixel(128,24).r-1.0)<0.009,
                            "V36 distinct broad lower graphics, border and neutral gap")
                        for image in [pigment_image,finish_image]:
                            for y in range(0,128,7):
                                for x in range(0,256,7):
                                    check(image.get_pixel(x,y).a>=0.999,"V31 atlas is opaque")
                    check(mat.albedo_texture==shared_pigment and mat.roughness_texture==shared_finish,
                        "V31 texture resources shared across factions and LODs")
                    var arrays:Array=part.mesh.surface_get_arrays(0)
                    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
                    var uv_vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                    check(uv.size()==uv_vertices.size() and not uv.is_empty(),"V31 authored UV coverage")
                    if uv.size()==uv_vertices.size():
                        for i in range(uv.size()):
                            check(uv[i].distance_to(V11._v31_hull_uv(uv_vertices[i]))<0.0001,
                                "V31 deterministic UV on unchanged sealed artwork")
                    var pigment:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
                    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                    check(pigment.size()==vertices.size() and not pigment.is_empty(),
                        "V19 every hull vertex has opaque composite pigment")
                    var tones:Dictionary={}
                    for i in range(pigment.size()):
                        var shade:Color=pigment[i]
                        tones[shade.to_html()]=true
                        var wanted:Color=V11._hull_pigment(vertices[i],expected)
                        # Godot may quantize vertex colors to 8-bit channels.
                        check(shade.a>=0.999 and absf(shade.r-wanted.r)<0.009 and
                            absf(shade.g-wanted.g)<0.009 and absf(shade.b-wanted.b)<0.009,
                            "V19 pigment matches geometry and official faction")
                    check(tones.size()>=8,"V19 hull has visible two-tone variation")
                    check(bool(model.get_meta("tarvoka_a01_v19_integrated_composite_pigment",false)),
                        "V19 native finish present in both LODs")
                if name!=V11.ANTENNA:
                    check(_closed(part.mesh),"sealed non-degenerate manifold: "+name)
                if name in [V11.CREST,V11.WING_L,V11.WING_R]:
                    check(mat!=null and mat.albedo_color.is_equal_approx(expected),
                        "dorsal and wing enamel use authentic team paint")
                    check(bool(model.get_meta("tarvoka_a01_v32_livery_art",false)),"V32 authored livery on existing artwork")
                    if mat!=null and part.mesh is ArrayMesh:
                        check(mat.albedo_texture!=null and is_equal_approx(mat.roughness,0.84) and is_equal_approx(mat.metallic_specular,0.18),"V32 matte enamel artwork")
                        if shared_livery==null and mat.albedo_texture!=null:
                            shared_livery=mat.albedo_texture
                            var image:Image=shared_livery.get_image()
                            check(image.get_size()==Vector2i(256,128) and image.has_mipmaps(),"V32 compact mipmapped artwork")
                            check(absf(image.get_pixel(0,0).r-1.0)<0.009 and image.get_pixel(128,7).r<0.75 and image.get_pixel(76,64).r<0.90,"V32 border and interior graphics")
                            for y in range(0,128,5):
                                for x in range(0,256,5):
                                    check(image.get_pixel(x,y).a>=0.999,"V32 opaque artwork")
                        check(mat.albedo_texture==shared_livery,"V32 same artwork resource in eight factions and two LODs")
                        var panel_arrays:Array=part.mesh.surface_get_arrays(0)
                        var panel_uv:PackedVector2Array=panel_arrays[Mesh.ARRAY_TEX_UV]
                        var panel_vertices:PackedVector3Array=panel_arrays[Mesh.ARRAY_VERTEX]
                        check(panel_uv.size()==panel_vertices.size() and not panel_uv.is_empty(),"V32 artwork UV inventory")
                        var uv_min:=Vector2.ONE
                        var uv_max:=Vector2.ZERO
                        for coordinate in panel_uv:
                            check(coordinate.x>=0.0 and coordinate.x<=1.0 and coordinate.y>=0.0 and coordinate.y<=1.0,"V32 bounded artwork UV")
                            uv_min=Vector2(minf(uv_min.x,coordinate.x),minf(uv_min.y,coordinate.y))
                            uv_max=Vector2(maxf(uv_max.x,coordinate.x),maxf(uv_max.y,coordinate.y))
                        check(uv_min.is_equal_approx(Vector2.ZERO) and uv_max.is_equal_approx(Vector2.ONE),"V32 entire artwork domain")
                    if name==V11.WING_L or name==V11.WING_R:
                        var vertices:PackedVector3Array=part.mesh.get_faces()
                        var correct_side:bool=true
                        for vertex in vertices:
                            if name==V11.WING_L and vertex.x>=-1.20:
                                correct_side=false
                            if name==V11.WING_R and vertex.x<=1.20:
                                correct_side=false
                        check(correct_side,"no mirrored/interior wing-tip paint")
            var body:=model.find_child(V1.BODY,true,false) as Node3D
            check(bool(model.get_meta("tarvoka_a01_v23_service_finish",false)),
                "V23 final service finish applied")
            for panel_name in ["A01_V2_NoseCompositeSeam","A01_V2_ProtectedAirIntake",
                    "A01_V2_SensorIdentificationPlate"]:
                var panel:=body.find_child(panel_name,false,false) as MeshInstance3D
                if lod==13:
                    check(panel!=null and panel.visible and panel.mesh is ArrayMesh,
                        "V23 replaces raised box with closed hull skin: "+panel_name)
                    if panel!=null and panel.mesh is ArrayMesh:
                        check(_closed(panel.mesh) and panel.position.is_equal_approx(Vector3.ZERO),
                            "V23 panel uses true hull coordinates and closed geometry")
                        if panel_name=="A01_V2_SensorIdentificationPlate":
                            var badge_faces:PackedVector3Array=panel.mesh.get_faces()
                            check(badge_faces.size()==96,"V36 same 32-triangle closed decorative badge")
                            var desired_y:float=V11._body_surface(-0.940,270.0).y-0.0165
                            var center_found:bool=false
                            for vertex in badge_faces:
                                if absf(vertex.x)<0.0001 and absf(vertex.z+0.940)<0.0001 and absf(vertex.y-desired_y)<0.0001:
                                    center_found=true
                            check(center_found,"V36 bounded existing badge embossment")
                            var badge_arrays:Array=panel.mesh.surface_get_arrays(0)
                            var badge_uv:PackedVector2Array=badge_arrays[Mesh.ARRAY_TEX_UV]
                            var badge_vertices:PackedVector3Array=badge_arrays[Mesh.ARRAY_VERTEX]
                            check(not badge_uv.is_empty() and badge_uv.size()==badge_vertices.size(),"V36 printed artwork on closed badge")
                            var badge_material:=panel.material_override as StandardMaterial3D
                            check(badge_material!=null and badge_material.albedo_texture==shared_livery,
                                "V36 badge shares existing faction artwork resource")
                else:
                    check(panel==null,"V23 no extra hero panel in Android LOD8")
            var crest:=body.find_child(V11.CREST,false,false) as MeshInstance3D
            check(bool(model.get_meta("tarvoka_a01_v34_decorative_relief",false))==(lod==13),
                "V34 inspection-only sculpted decoration")
            if crest!=null and crest.mesh is ArrayMesh:
                var relief_faces:PackedVector3Array=crest.mesh.get_faces()
                check(relief_faces.size()==(528 if lod==13 else 168),"V34 exact ornamental triangle count")
                var maximum:float=0.0
                var peak_count:int=0
                for point in relief_faces:
                    var dimensions:Vector2=V11._body_dimensions(point.z)
                    # Only the centreline can contain the new embossed motifs.
                    if absf(point.x)<0.0001:
                        var offset:float=point.y-(V11._center_y(point.z)+dimensions.y)
                        maximum=maxf(maximum,offset)
                        if offset>0.017:
                            peak_count+=1
                check(absf(maximum-(0.0245 if lod==13 else 0.0025))<0.0001,
                    "V34 bounded decorative height and unchanged Android")
                check((peak_count>0)==(lod==13),"V34 visible relief only in inspection mesh")
                for z in [-0.570,0.570,0.760]:
                    check(is_zero_approx(V11._v34_relief_height(z,90.0,true)),
                        "V34 preserved decorative ends and damage area")
                for angle in [45.0,67.5,112.5,135.0]:
                    check(is_zero_approx(V11._v34_relief_height(-0.280,angle,true)),
                        "V34 original perimeter and lateral artwork preserved")
            if crest!=null and crest.material_override is StandardMaterial3D:
                var enamel:=crest.material_override as StandardMaterial3D
                check(enamel.roughness>=0.60 and enamel.metallic<=0.15,
                    "V23 matte enamel retains team color without harsh reflections")
            var hidden:Array=[
                "A01_V1_SealedCompositeFuselage","A01_V1_FactionSpine",
                "A01_V1_AntennaSpine",
                V1.COLOR_MARK+"_L",V1.COLOR_MARK+"_R",
                "A01_V1_WingtipID_-1","A01_V1_WingtipID_1",
                V2.FACTION_STRIPE+"_Port",V2.FACTION_STRIPE+"_Starboard"
            ]
            if lod==13:
                hidden.append("A01_V3_AntennaTip")
            for name in hidden:
                var old:=body.find_child(str(name),false,false) as MeshInstance3D
                check(old!=null and not old.visible,"obsolete float/duplicate hidden: "+str(name))
            var before:int=_visible_meshes(model)
            check(before<= (70 if lod==8 else 95),"D0 model stays within LOD mesh limit")
            check(Damage.set_stage(model,4),"D4 remains available")
            check(_visible_meshes(model)<= (70 if lod==8 else 95),
                "D4 model stays within LOD mesh limit")
            check(Damage.repair(model) and Damage.stage(model)==0,
                "exact D4 to D0 restoration after V11 sculpt")
            check(_visible_meshes(model)==before,"D0 mesh count restored")
            visual_count+=1
            root.remove_child(model)
            model.free()

    var vp:=SubViewport.new()
    vp.size=Vector2i(900,630)
    vp.own_world_3d=true
    vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(vp)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#152b3a")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#e9f4ff")
    env.ambient_light_energy=0.71
    world.environment=env
    vp.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-48,-25,0)
    light.light_energy=1.8
    vp.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    # Frame 3.5 m wingspan tightly enough for meaningful visual review.
    camera.size=4.5
    vp.add_child(camera)
    camera.current=true
    var shots:Array=[
        ["isometrica",Vector3(4.3,3.7,5.0),0,13],
        ["frontal",Vector3(0,1.55,-7),0,13],
        ["lateral",Vector3(7,2.4,0.1),0,13],
        ["superior",Vector3(0,8,-0.001),0,13],
        ["inferior",Vector3(5,-4,3),0,13],
        ["android-f7",Vector3(5,4,6),7,8],
        ["v31-close-side",Vector3(4,1.8,0.10),0,13,1.85],
        ["v31-close-crown",Vector3(0,8,-0.001),0,13,1.85],
        ["v31-close-neutral",Vector3(4,-2,1),7,13,1.85],
        ["v36-close-belly",Vector3(0,-8,-0.001),0,13,2.5],
        ["v36-close-belly-android",Vector3(1.2,-7,0.4),7,8,2.5]
    ]
    var captures:int=0
    for shot in shots:
        var model:Node3D=Models.build("uav_recon",int(shot[2]),true,int(shot[3]))
        check(model!=null,"prepare real 3D camera capture "+str(shot[0]))
        if model==null:
            continue
        vp.add_child(model)
        camera.size=float(shot[4]) if shot.size()>4 else 4.5
        camera.position=shot[1]
        camera.look_at(Vector3(0,0.98,0),
            Vector3.FORWARD if str(shot[0]) in ["superior","v31-close-crown","v36-close-belly"] else Vector3.UP)
        await process_frame
        await process_frame
        await process_frame
        var picture:Image=vp.get_texture().get_image()
        check(picture!=null and not picture.is_empty(),"real Godot pixels "+str(shot[0]))
        if picture!=null and not picture.is_empty():
            if picture.save_png(OUT+"/a01-v11-"+str(shot[0])+".png")==OK:
                captures+=1
        vp.remove_child(model)
        model.free()
    check(captures==11,"six full views plus five real native surface detail captures")
    check(visual_count==16,"all eight team paints in two visual LODs")
    check(Arsenal.profile("uav_recon")==profile,"recon combat, sight and economy unchanged")
    vp.queue_free()
    if failures==0:
        print("PASS A01 V11 AERODYNAMIC BODY: 16 faction/LOD closed hulls, watertight wing/dorsal skins, D4 repair, six genuine Godot renders")
        quit(0)
    else:
        printerr("FAIL A01 V11 AERODYNAMIC BODY: %d issues" % failures)
        quit(1)
