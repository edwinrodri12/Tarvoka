extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/A02FpvArtV1.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
var failures:int=0
var workload:Array[Dictionary]=[]
var v19_shared_livery:Texture2D=null
var v20_shared_roughness:Texture2D=null

# Count visible render resources, not GPU frame time or Android memory.
func _inventory(model:Node3D)->Dictionary:
    var instances:int=0
    var triangles:int=0
    var meshes:Dictionary={}
    var materials:Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var piece:=node as MeshInstance3D
        if not piece.is_visible_in_tree() or piece.mesh==null:
            continue
        instances+=1
        triangles+=int(piece.mesh.get_faces().size()/3)
        meshes[piece.mesh.get_instance_id()]=true
        if piece.material_override!=null:
            materials[piece.material_override.get_instance_id()]=true
    return {"instances":instances,"triangles":triangles,
        "unique_meshes":meshes.size(),"unique_materials":materials.size()}

func check(ok:bool,msg:String)->void:
    if not ok:
        failures+=1
        push_error("A02 V1: "+msg)

func _closed(mesh:Mesh)->bool:
    var faces:PackedVector3Array=mesh.get_faces()
    var edges:Dictionary={}
    var volume:float=0.0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        if (b-a).cross(c-a).length_squared()<0.0000000001:
            return false
        volume+=a.dot(b.cross(c))
        var keys:Array[String]=[str(a.snapped(Vector3.ONE*0.00001)),
            str(b.snapped(Vector3.ONE*0.00001)),str(c.snapped(Vector3.ONE*0.00001))]
        for k in range(3):
            var first:String=keys[k]
            var last:String=keys[(k+1)%3]
            var key:String=first+"|"+last if first<last else last+"|"+first
            edges[key]=int(edges.get(key,0))+1
    for value in edges.values():
        if int(value)!=2:
            return false
    return volume<0.0

func _initialize()->void:
    call_deferred("_run")

func _run()->void:
    var profile:Dictionary=Arsenal.profile("fpv").duplicate(true)
    check(profile.get("code","")=="A02","catalogue identity")
    var vp:=SubViewport.new()
    vp.size=Vector2i(960,680)
    vp.own_world_3d=true
    vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(vp)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#172b3a")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#edf5fc")
    env.ambient_light_energy=0.72
    world.environment=env
    vp.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-45,-30,0)
    light.light_energy=1.7
    vp.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=2.35
    camera.position=Vector3(3.3,3.2,-4)
    vp.add_child(camera)
    camera.look_at(Vector3(0,0.95,0),Vector3.UP)
    camera.current=true
    var out:String="res://build/qa/a02-v1"
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))==OK,"capture directory")
    var count:int=0
    for faction in range(8):
        for lod in [8,13]:
            var model:Node3D=Models.build("fpv",faction,true,lod)
            check(model!=null,"native A02 factory")
            if model==null:
                continue
            vp.add_child(model)
            check(bool(model.get_meta(Art.FLAG,false)) and int(model.get_meta("tarvoka_a02_lod",0))==lod,"correct LOD")
            var paint:=model.find_child(Art.PAINT,true,false) as MeshInstance3D
            check(paint!=null and paint.material_override is StandardMaterial3D,"faction crown")
            if paint!=null and paint.material_override is StandardMaterial3D:
                check((paint.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Models.faction_paint_color(faction)),"official color")
            check(bool(model.get_meta("tarvoka_a02_v2_beveled_visual_shell",false)),"V2 sculpted casing")
            for tag in ["A02_ClosedCentralShell",Art.PAINT,"A02_SealedUndershell","A02_SculptedShoulder_0"]:
                var part:=model.find_child(tag,true,false) as MeshInstance3D
                check(part!=null and part.mesh is ArrayMesh,"V2 bevel mesh "+tag)
                if part!=null and part.mesh is ArrayMesh:
                    check(_closed(part.mesh),"V2 sealed clockwise shell "+tag)
            for index in range(4):
                var guard:=model.find_child("A02_ClosedRotorGuard_"+str(index),true,false) as MeshInstance3D
                check(guard!=null and guard.mesh is ArrayMesh,"V2 integrated guard paint")
                if guard!=null and guard.mesh is ArrayMesh:
                    var arrays:Array=guard.mesh.surface_get_arrays(0)
                    var pigment:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
                    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                    var tones:Dictionary={}
                    check(pigment.size()==vertices.size(),"pigment per vertex")
                    for color in pigment:
                        tones[color.to_html()]=true
                        check(color.a>=0.999,"opaque pigment")
                    check(tones.size()>=3,"graduated faction and neutral tones")
                    var neutral:=Color("#394650")
                    var colored_count:int=0
                    var neutral_count:int=0
                    var official:Color=Models.faction_paint_color(faction)
                    var official_rgb:=Vector3(official.r,official.g,official.b)
                    for color in pigment:
                        var c:=Vector3(color.r,color.g,color.b)
                        var n:=Vector3(neutral.r,neutral.g,neutral.b)
                        if c.distance_to(n)<0.10:
                            neutral_count+=1
                        if c.distance_to(official_rgb)<n.distance_to(official_rgb)*0.50:
                            colored_count+=1
                    check(neutral_count>0 and colored_count>0,"V25 both neutral and faction graphic fields survive")
                    # V32: sample broad opposing ornamental fields at matching
                    # upper heights; verify actual pigment hierarchy at both LODs.
                    var positive_distance:float=0.0
                    var negative_distance:float=0.0
                    var positive_count:int=0
                    var negative_count:int=0
                    for k in range(vertices.size()):
                        var v:Vector3=vertices[k]
                        if v.y<0.05:
                            continue
                        var field:float=cos(atan2(v.z,v.x)*2.0)
                        var rgb:=Vector3(pigment[k].r,pigment[k].g,pigment[k].b)
                        if field>0.5:
                            positive_distance+=rgb.distance_to(official_rgb)
                            positive_count+=1
                        elif field<-0.5:
                            negative_distance+=rgb.distance_to(official_rgb)
                            negative_count+=1
                    check(positive_count>0 and negative_count>0,"V32 both broad upper ornamental fields sampled")
                    if positive_count>0 and negative_count>0:
                        check(negative_distance/float(negative_count)-positive_distance/float(positive_count)>Vector3(neutral.r,neutral.g,neutral.b).distance_to(official_rgb)*0.15,"V32 distinct broad neutral and faction fields")
                    var guard_material:=guard.material_override as StandardMaterial3D
                    check(guard_material!=null,"V29 actual ring material")
                    if guard_material!=null:
                        check(is_equal_approx(guard_material.roughness,0.96) and is_equal_approx(guard_material.metallic_specular,0.12),"V29 restrained matte ornamental finish")
                        check(guard_material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and guard_material.vertex_color_use_as_albedo,"V29 opaque baked ring color")
            check(bool(model.get_meta("tarvoka_a02_v4_surface_normals",false)),"V4 deliberate face shading")
            check(bool(model.get_meta("tarvoka_a02_v17_surface_finish",false)),"V17 satin sculpt finish")
            check(bool(model.get_meta("tarvoka_a02_v19_graphic_livery",false)),"V19 authored opaque decorative paint")
            check(bool(model.get_meta("tarvoka_a02_v20_surface_atlas",false)),"V20 four-face ornamental atlas")
            check(bool(model.get_meta("tarvoka_a02_v20_material_relief",false)),"V20 ornamental relief and varied material finish")
            check(bool(model.get_meta("tarvoka_a02_v21_distinct_end_art",false)),"V21 distinct front and rear graphic artwork")
            check(bool(model.get_meta("tarvoka_a02_v22_outer_surface_finish",false)),"V22 coordinated outer finish")
            check(bool(model.get_meta("tarvoka_a02_v23_palette_coherence",false)),"V23 satin palette identity")
            check(bool(model.get_meta("tarvoka_a02_v24_matte_art_finish",false)),"V24 restrained ornamental sheen")
            check(bool(model.get_meta("tarvoka_a02_v25_graphic_hierarchy",false)),"V25 coordinated graphic hierarchy")
            check(bool(model.get_meta("tarvoka_a02_v27_tonal_surface_depth",false)),"V27 layered tonal ornamental depth")
            check(bool(model.get_meta("tarvoka_a02_v28_ornamental_fields",false)),"V28 face-specific ornamental fields")
            check(bool(model.get_meta("tarvoka_a02_v29_ring_pigment_finish",false)),"V29 ring pigment finish")
            check(bool(model.get_meta("tarvoka_a02_v30_neutral_coherence",false)),"V30 neutral surface coherence")
            check(bool(model.get_meta("tarvoka_a02_v31_graphic_contrast",false)),"V31 layered graphic contrast")
            check(bool(model.get_meta("tarvoka_a02_v32_clean_fields",false)),"V32 clean ornamental fields")
            check(bool(model.get_meta("tarvoka_a02_v33_damage_palette",false)),"V33 distinct visual damage palette")
            check(bool(model.get_meta("tarvoka_a02_v34_plume_art",false)),"V34 compact decorative plume")
            check(bool(model.get_meta("tarvoka_a02_v35_wreck_transition",false)),"V35 authored wreck transition")
            check(bool(model.get_meta("tarvoka_a02_v36_face_finish",false)),"V36 contrasting opaque face finish")
            check(bool(model.get_meta("tarvoka_a02_v37_closure_art",false)),"V37 sculpted ornament and plume art")
            check(bool(model.get_meta("tarvoka_a02_v26_central_graphic_identity",false)),"V26 opaque central graphic identity")
            if paint!=null and paint.mesh is ArrayMesh:
                var paint_data:Array=paint.mesh.surface_get_arrays(0)
                var paint_vertices:PackedVector3Array=paint_data[Mesh.ARRAY_VERTEX]
                var paint_uv:PackedVector2Array=paint_data[Mesh.ARRAY_TEX_UV]
                check(paint_uv.size()==paint_vertices.size(),"V19 complete UV coordinates")
                var uv_indices:PackedInt32Array=paint_data[Mesh.ARRAY_INDEX]
                var atlas_tiles:Dictionary={}
                check(uv_indices.size()==180,"V20 indexed 60-triangle sculpt")
                if paint_uv.size()==paint_vertices.size():
                    for i in range(0,uv_indices.size(),3):
                        var a:Vector2=paint_uv[uv_indices[i]]
                        var b:Vector2=paint_uv[uv_indices[i+1]]
                        var c:Vector2=paint_uv[uv_indices[i+2]]
                        var grid:=Vector2(4,2)
                        var tile:Vector2=(a*grid).floor()
                        atlas_tiles[str(tile)]=true
                        check(tile==(b*grid).floor() and tile==(c*grid).floor(),
                            "V20 no triangle crosses an atlas seam")
                        check(absf((b-a).cross(c-a))>0.000001,"V20 nondegenerate UV face")
                        for uv in [a,b,c]:
                            var local_uv:Vector2=uv*grid-tile
                            check(local_uv.x>=0.03 and local_uv.x<=0.97 and local_uv.y>=0.03 and local_uv.y<=0.97,
                                "V20 padded atlas tile")
                    check(atlas_tiles.size()==5 and atlas_tiles.has(str(Vector2(1,1))) and atlas_tiles.has(str(Vector2(2,1))),"V21 five occupied tiles including distinct ends")
                var painted:=paint.material_override as StandardMaterial3D
                check(painted.albedo_texture!=null,"V19 actual paint texture")
                check(painted.roughness_texture!=null and painted.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_RED,
                    "V20 actual varied material sheen")
                if painted.roughness_texture!=null:
                    if v20_shared_roughness==null:
                        v20_shared_roughness=painted.roughness_texture
                        var rough_image:=v20_shared_roughness.get_image()
                        check(rough_image!=null and rough_image.get_size()==Vector2i(512,256) and rough_image.has_mipmaps(),
                            "V20 compact mipmapped roughness resource")
                        if rough_image!=null:
                            var low:float=1.0
                            var high:float=0.0
                            for y in range(rough_image.get_height()):
                                for x in range(rough_image.get_width()):
                                    var pigment:Color=rough_image.get_pixel(x,y)
                                    low=minf(low,pigment.r)
                                    high=maxf(high,pigment.r)
                                    check(is_equal_approx(pigment.r,pigment.g) and is_equal_approx(pigment.r,pigment.b)
                                        and pigment.a>=0.999,"V20 opaque grayscale roughness")
                            check(low>=0.67 and high<=1.0 and high-low>=0.12,"V20 meaningful restrained contrast")
                    check(painted.roughness_texture==v20_shared_roughness,"V20 reuse roughness across factions and LODs")
                if painted.albedo_texture!=null:
                    if v19_shared_livery==null:
                        v19_shared_livery=painted.albedo_texture
                        var image:=v19_shared_livery.get_image()
                        check(image!=null and image.get_size()==Vector2i(512,256) and image.has_mipmaps(),"V19 compact mipmapped texture")
                        if image!=null:
                            var shades:Dictionary={}
                            for y in range(image.get_height()):
                                for x in range(image.get_width()):
                                    var pigment:Color=image.get_pixel(x,y)
                                    check(pigment.a>=0.999,"V19 fully opaque graphic pigment")
                                    shades[pigment.to_html()]=true
                            check(shades.size()>=6,"V19 deliberate multi-tone authored pattern")
                            var fingerprints:Dictionary={}
                            for tile in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(1,1),Vector2i(2,1)]:
                                var tile_image:=image.get_region(Rect2i(tile*128,Vector2i(128,128)))
                                fingerprints[hash(tile_image.get_data())]=true
                            check(fingerprints.size()==5,"V21 five distinct face-family graphic patterns")
                            var plaque_dark:Color=image.get_pixel(45,82)
                            var glyph_light:Color=image.get_pixel(49,85)
                            check(plaque_dark.is_equal_approx(Color("#747f87")) and glyph_light.is_equal_approx(Color("#f8fafb")),"V26 contrasting printed identity artwork")
                            var light_pixels:int=0
                            for y in range(85,95):
                                for x in range(47,81):
                                    if image.get_pixel(x,y).get_luminance()>0.90:
                                        light_pixels+=1
                            check(light_pixels>=150 and light_pixels<=240,"V26 legible bitmap graphic coverage")
                            for pair in [Vector4i(22,175,22,208),Vector4i(150,33,150,94),Vector4i(152,176,152,213),Vector4i(282,171,282,214)]:
                                var high_ink:Color=image.get_pixel(pair.x,pair.y)
                                var low_ink:Color=image.get_pixel(pair.z,pair.w)
                                check(high_ink.is_equal_approx(Color("#f0f2f3")) and low_ink.is_equal_approx(Color("#aebbc3")),"V27 exact paired ornamental ink tones")
                                check(high_ink.get_luminance()>low_ink.get_luminance()+0.20,"V27 ornamental tonal separation")
                            for point in [Vector2i(16,56),Vector2i(108,56)]:
                                check(image.get_pixelv(point).is_equal_approx(Color("#8998a2")),"V28 symmetrical crown ink")
                            for point in [Vector2i(168,45),Vector2i(301,205)]:
                                check(image.get_pixelv(point).is_equal_approx(Color("#8a9aa5")),"V28 distinct broad ink fields")
                            for point in [Vector2i(159,196),Vector2i(218,196),Vector2i(291,188),Vector2i(343,188)]:
                                check(image.get_pixelv(point).is_equal_approx(Color("#84949f")),"V28 distinct end accents")
                            check(image.get_pixel(46,45).is_equal_approx(Color("#75848f")),"V31 dark printed crown frame")
                            check(image.get_pixel(50,49).is_equal_approx(Color("#c5cfd6")),"V31 lighter inset printed field")
                            check(image.get_pixel(54,53).is_equal_approx(Color("#a0aeb8")),"V31 middle printed tone")
                            for point in [Vector2i(27,55),Vector2i(89,55)]:
                                check(image.get_pixelv(point).is_equal_approx(Color("#7e8d98")),"V31 balanced side graphics")
                            for point in [Vector2i(30,166),Vector2i(158,166),Vector2i(278,237)]:
                                check(image.get_pixelv(point).is_equal_approx(Color("#788892")),"V31 outer ornamental stripe")
                            check(image.get_pixel(50,49).get_luminance()>image.get_pixel(46,45).get_luminance()+0.18,"V31 visible tonal hierarchy")
                    check(painted.albedo_texture==v19_shared_livery,"V19 shared texture across factions and LODs")
                var paint_normals:PackedVector3Array=paint_data[Mesh.ARRAY_NORMAL]
                var paint_colors:PackedColorArray=paint_data[Mesh.ARRAY_COLOR]
                check(paint_vertices.size()==paint_normals.size() and paint_vertices.size()==paint_colors.size(),
                    "V4 normals and opaque pigment per crown vertex")
                var flat_top:int=0
                var flat_bottom:int=0
                var wall:int=0
                var wall_normals:Dictionary={}
                check(paint.mesh.get_faces().size()==180,"V17 original 60-triangle sculpt topology")
                check(is_equal_approx((paint.material_override as StandardMaterial3D).roughness,0.88) and
                    is_equal_approx((paint.material_override as StandardMaterial3D).metallic_specular,0.25),
                    "V24 matte crown finish")
                for j in range(paint_normals.size()):
                    var normal:Vector3=paint_normals[j]
                    check(absf(normal.length()-1.0)<0.001,"V4 unit-length normals")
                    if normal.y>0.999:
                        flat_top+=1
                        check(absf(paint_vertices[j].y-0.5)<0.001 and paint_colors[j].is_equal_approx(Color.WHITE),
                            "V4 flat crown keeps authentic faction pigment")
                    elif normal.y< -0.999:
                        flat_bottom+=1
                    elif absf(normal.y)<0.001:
                        wall+=1
                        wall_normals[str(normal.snapped(Vector3.ONE*0.001))]=true
                    if absf(normal.y)<0.999:
                        var horizontal:=Vector3(normal.x,0,normal.z)
                        var radial:=Vector3(paint_vertices[j].x,0,paint_vertices[j].z)
                        check(horizontal.dot(radial)>0.0,"V17 side and bevel normals point outward")
                    check(paint_colors[j].a>=0.999,"V4 opaque crown")
                check(flat_top>=8 and flat_bottom>=8 and wall>=8,"V4 distinct planar crown, base and side normals")
                check(wall_normals.size()>=12,"V17 softened corner normals without changing vertices")
            check(bool(model.get_meta("tarvoka_a02_v3_surface_finish",false)),"V3 finish active")
            var casing:=model.find_child("A02_ClosedCentralShell",true,false) as MeshInstance3D
            var frame:=model.find_child("A02_VisorFrame",true,false) as MeshInstance3D
            var face:=model.find_child("A02_FrontVisor",true,false) as MeshInstance3D
            check(casing!=null and frame!=null and face!=null,"V3 continuous ornamental front")
            if casing!=null and frame!=null and face!=null:
                check(frame.mesh is ArrayMesh and face.mesh is ArrayMesh and _closed(frame.mesh) and _closed(face.mesh),
                    "V3 sealed faceplate and frame")
                var outer:AABB=frame.transform*frame.mesh.get_aabb()
                var inner:AABB=face.transform*face.mesh.get_aabb()
                var hull:AABB=casing.transform*casing.mesh.get_aabb()
                check(outer.intersects(hull) and outer.intersects(inner),
                    "V3 decorative surfaces overlap without detached components")
                check(inner.size.x<outer.size.x and inner.size.y<outer.size.y,
                    "V3 dark surround remains visible")
                var material:=casing.material_override as StandardMaterial3D
                check(material!=null and material.vertex_color_use_as_albedo and material.vertex_color_is_srgb,
                    "V3 opaque tonal shell pigment")
                check(material!=null and material.albedo_texture==v19_shared_livery and material.roughness_texture==v20_shared_roughness,"V20 upper and side finish shares material textures")
                check(material!=null and is_equal_approx(material.roughness,0.92) and is_equal_approx(material.metallic_specular,0.17),"V30 coordinated matte neutral shell")
                for i in range(4):
                    var ornament:=model.find_child("A02_SculptedShoulder_"+str(i),true,false) as MeshInstance3D
                    check(ornament!=null and ornament.mesh==casing.mesh and ornament.material_override==material,
                        "V22 shared closed shell pigment and sheen on every ornamental surface")
                var arrays:Array=casing.mesh.surface_get_arrays(0)
                var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
                var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                check(colors.size()==vertices.size(),"V3 pigment per vertex")
                var upper_samples:int=0
                var lower_samples:int=0
                for index in range(colors.size()):
                    var shade:Color=colors[index]
                    check(shade.a>=0.999,"V3 opaque shell")
                    if is_equal_approx(vertices[index].y,0.5):
                        upper_samples+=1
                        check(shade.is_equal_approx(Color("#6a7c87")),"V30 exact upper neutral pigment")
                    elif is_equal_approx(vertices[index].y,-0.5):
                        lower_samples+=1
                        check(shade.is_equal_approx(Color("#394650")),"V30 exact lower neutral pigment")
                check(upper_samples>0 and lower_samples>0,"V30 neutral endpoint coverage")
            check(bool(model.get_meta("tarvoka_a02_v5_decorative_identity",false)),
                "V5 ornamental identity")
            var insignia:=model.find_child("A02_V5_CrownInsignia",true,false) as MeshInstance3D
            var badge:=model.find_child("A02_V5_RearBadge",true,false) as MeshInstance3D
            check(insignia!=null and badge!=null,"V5 decorations in both LODs")
            if insignia!=null and badge!=null and paint!=null and casing!=null:
                check(_closed(insignia.mesh) and _closed(badge.mesh),"V5 closed decorative relief")
                check((insignia.transform*insignia.mesh.get_aabb()).intersects(
                    paint.transform*paint.mesh.get_aabb()),"V5 crown relief embedded")
                check((badge.transform*badge.mesh.get_aabb()).intersects(
                    casing.transform*casing.mesh.get_aabb()),"V5 rear relief embedded")
            var belly:=model.find_child("A02_V5_BellyInsignia",true,false) as MeshInstance3D
            check((belly!=null)==(lod==13),"V5 fine underside decoration hero only")
            if belly!=null:
                var underside:=model.find_child("A02_SealedUndershell",true,false) as MeshInstance3D
                check(underside!=null and _closed(belly.mesh) and
                    (belly.transform*belly.mesh.get_aabb()).intersects(
                        underside.transform*underside.mesh.get_aabb()),"V5 underside relief embedded")
            check(bool(model.get_meta("tarvoka_a02_v18_undershell_finish",false)),"V18 lower finish")
            var lower_shell:=model.find_child("A02_SealedUndershell",true,false) as MeshInstance3D
            check(lower_shell!=null and casing!=null and lower_shell.mesh!=casing.mesh,
                "V18 distinct lower pigment resource")
            if lower_shell!=null and casing!=null:
                check(_closed(lower_shell.mesh) and lower_shell.mesh.get_faces()==casing.mesh.get_faces(),
                    "V18 lower pigment leaves sealed topology unchanged")
                var lower_material:=lower_shell.material_override as StandardMaterial3D
                check(lower_material!=null and lower_material.albedo_texture==v19_shared_livery and lower_material.roughness_texture==v20_shared_roughness,"V20 lower finish shares material textures")
                check(lower_material==casing.material_override,"V30 shared neutral material")
                var lower_arrays:Array=lower_shell.mesh.surface_get_arrays(0)
                var lower_vertices:PackedVector3Array=lower_arrays[Mesh.ARRAY_VERTEX]
                var lower_colors:PackedColorArray=lower_arrays[Mesh.ARRAY_COLOR]
                check(lower_vertices.size()==lower_colors.size(),"V30 lower pigment inventory")
                for index in range(lower_vertices.size()):
                    if is_equal_approx(lower_vertices[index].y,0.5):
                        check(lower_colors[index].is_equal_approx(Color("#687b86")),"V30 exact lower-shell upper pigment")
                    elif is_equal_approx(lower_vertices[index].y,-0.5):
                        check(lower_colors[index].is_equal_approx(Color("#53616a")),"V30 exact lower-shell base pigment")
            var accents:=model.find_children("A02_V18_LowerAccent_*","MeshInstance3D",true,false)
            check(accents.size()==(2 if lod==13 else 0),"V18 ornaments only at inspection LOD")
            if accents.size()==2 and lower_shell!=null:
                var left:=accents[0] as MeshInstance3D
                var right:=accents[1] as MeshInstance3D
                check(left.mesh==right.mesh and left.material_override==right.material_override,
                    "V18 shared ornamental resources")
                check(is_equal_approx(left.position.x,-right.position.x),"V18 mirrored decorative finish")
                var lower_bounds:AABB=lower_shell.transform*lower_shell.mesh.get_aabb()
                for accent_node in accents:
                    var accent:=accent_node as MeshInstance3D
                    check(_closed(accent.mesh) and lower_bounds.intersects(accent.transform*accent.mesh.get_aabb()),
                        "V18 sealed and embedded lower relief")
                    check(accent.position.y<lower_shell.position.y,"V18 underside only")
                check(belly!=null and insignia!=null and belly.material_override==insignia.material_override,
                    "V18 matching contrasting neutral insignia")
            var crest:=model.find_child("A02_V20_OrnamentalCrest",true,false) as MeshInstance3D
            check((crest!=null)==(lod==13),"V20 sculpted ornament only at high detail")
            if crest!=null and paint!=null:
                check(crest.mesh is ArrayMesh and crest.mesh.get_faces().size()==1080 and _closed(crest.mesh),
                    "V37 six closed ornamental reliefs batched into one instance")
                var crest_bounds:AABB=crest.transform*crest.mesh.get_aabb()
                var crown_bounds:AABB=paint.transform*paint.mesh.get_aabb()
                check(crest_bounds.intersects(crown_bounds) and crest_bounds.end.y>crown_bounds.end.y
                    and crest_bounds.position.y<crown_bounds.end.y,"V20 visible ornament embedded in crown")
                var crest_faces:PackedVector3Array=crest.mesh.get_faces()
                for relief in range(6):
                    if crest_faces.size()!=1080:
                        break
                    var relief_bounds:=AABB(crest_faces[relief*180],Vector3.ZERO)
                    for vertex_index in range(relief*180,(relief+1)*180):
                        relief_bounds=relief_bounds.expand(crest_faces[vertex_index])
                    var placed:AABB=crest.transform*relief_bounds
                    check(placed.intersects(crown_bounds) and placed.position.y<crown_bounds.end.y and placed.end.y>crown_bounds.end.y,"V37 each decorative relief embedded")
            check(bool(model.get_meta("tarvoka_a02_v6_material_coherence",false)),"V6 material coherence")
            var first_guard:=model.find_child("A02_ClosedRotorGuard_0",true,false) as MeshInstance3D
            if first_guard!=null:
                var finish:=first_guard.material_override as StandardMaterial3D
                check(finish!=null and is_equal_approx(finish.roughness,0.96) and is_equal_approx(finish.metallic_specular,0.12),"V29 shared restrained outer ornament sheen")
                for i in range(1,4):
                    var other_guard:=model.find_child("A02_ClosedRotorGuard_"+str(i),true,false) as MeshInstance3D
                    check(other_guard!=null and other_guard.mesh==first_guard.mesh and
                        other_guard.material_override==first_guard.material_override,"V6 shares identical ornamental resources")
            if insignia!=null and paint!=null:
                var graphic_material:=insignia.material_override as StandardMaterial3D
                var crown_material:=paint.material_override as StandardMaterial3D
                check(graphic_material!=null and crown_material!=null and
                    absf(graphic_material.albedo_color.get_luminance()-crown_material.albedo_color.get_luminance())>=0.25,
                    "V6 neutral insignia contrast with official faction paint")
            for tag in ["A02_VisorFrame","A02_FrontVisor"]:
                var ornamental:=model.find_child(tag,true,false) as MeshInstance3D
                if ornamental!=null and ornamental.mesh is ArrayMesh:
                    var finish:=ornamental.material_override as StandardMaterial3D
                    check(finish!=null and finish.vertex_color_use_as_albedo and finish.vertex_color_is_srgb,
                        "V6 opaque face pigment")
                    var data:Array=ornamental.mesh.surface_get_arrays(0)
                    var colors:PackedColorArray=data[Mesh.ARRAY_COLOR]
                    var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
                    var tones:Dictionary={}
                    check(colors.size()==verts.size() and not colors.is_empty(),"V6 face color per vertex")
                    for color in colors:
                        tones[color.to_html()]=true
                        check(color.a>=0.999,"V6 fully opaque decorative surface")
                    check(tones.size()>=3,"V6 distinct surface tones")
                    var is_face:bool=tag=="A02_FrontVisor"
                    var expected_upper:Color=Color("#72939f") if is_face else Color("#3b4851")
                    var expected_lower:Color=Color("#304953") if is_face else Color("#202c33")
                    var upper_count:int=0
                    var lower_count:int=0
                    for j in range(verts.size()):
                        if is_equal_approx(verts[j].y,0.5):
                            upper_count+=1
                            # ArrayMesh stores vertex color in normalized 8-bit channels.
                            # Allow at most one quantization step, not a broad color tolerance.
                            var upper_actual:Color=colors[j]
                            check(absf(upper_actual.r-expected_upper.r)<=1.0/255.0+0.0001 and absf(upper_actual.g-expected_upper.g)<=1.0/255.0+0.0001 and absf(upper_actual.b-expected_upper.b)<=1.0/255.0+0.0001 and upper_actual.a>=0.999,"V36 quantized upper face pigment "+upper_actual.to_html()+" expected "+expected_upper.to_html())
                        elif is_equal_approx(verts[j].y,-0.5):
                            lower_count+=1
                            var lower_actual:Color=colors[j]
                            check(absf(lower_actual.r-expected_lower.r)<=1.0/255.0+0.0001 and absf(lower_actual.g-expected_lower.g)<=1.0/255.0+0.0001 and absf(lower_actual.b-expected_lower.b)<=1.0/255.0+0.0001 and lower_actual.a>=0.999,"V36 quantized lower face pigment "+lower_actual.to_html()+" expected "+expected_lower.to_html())
                    check(upper_count>0 and lower_count>0,"V36 both pigment endpoints sampled")
                    if finish!=null:
                        check(is_equal_approx(finish.roughness,0.58 if is_face else 0.92),"V36 differentiated satin and matte roughness")
                        check(is_equal_approx(finish.metallic_specular,0.28 if is_face else 0.12),"V36 differentiated restrained specular finish")
                        check(finish.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"V36 decorative face stays opaque")
            var tris:int=0
            for child in model.find_children("*","MeshInstance3D",true,false):
                var part:=child as MeshInstance3D
                check(part.mesh!=null and part.material_override is StandardMaterial3D,"native mesh")
                if part.mesh!=null:
                    tris+=part.mesh.get_faces().size()/3
                if part.material_override is StandardMaterial3D:
                    check((part.material_override as StandardMaterial3D).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque")
            check(tris<=(12000 if lod==8 else 24000),"initial triangle budget")
            for i in range(4):
                check(model.find_child("A02_ClosedRotorGuard_"+str(i),true,false)!=null and model.find_child("A02_VisualRotor_"+str(i),true,false)!=null,"four rotor assemblies")
            check(bool(model.get_meta("tarvoka_a02_v7_visual_pose",false)),"V7 visual pose")
            var visual_body:=model.find_child(Art.BODY,false,false) as Node3D
            check(visual_body!=null,"V7 visual body")
            if visual_body!=null:
                for kind in ["move","hover","hit"]:
                    for progress in [0.0,0.31,0.57,1.0]:
                        check(Models.pose_model("fpv",model,kind,progress),"V7 pose "+kind)
                        if progress==0.0 or progress==1.0:
                            check(visual_body.position.is_zero_approx() and visual_body.rotation.is_zero_approx(),"V7 exact rest endpoints")
                        else:
                            check(not visual_body.position.is_zero_approx(),"V7 visible intermediate pose")
                    check(Models.pose_model("fpv",model,kind,0.31),"V7 restart")
                    Models.restore_model_pose("fpv",model)
                    check(visual_body.position.is_zero_approx() and visual_body.rotation.is_zero_approx(),"V7 reset after interruption")
                    for i in range(4):
                        var pivot:=visual_body.find_child("A02_VisualRotor_"+str(i),false,false) as Node3D
                        check(pivot!=null and pivot.rotation.is_zero_approx(),"V7 reset visual pivot")
            check(bool(model.get_meta("tarvoka_a02_v9_damage_finish",false)),"V9 damage presentation")
            check(bool(model.get_meta("tarvoka_a02_v8_damage_art",false)),"V8 damage art")
            if paint!=null and visual_body!=null:
                var pristine:Material=paint.material_override
                var original_materials:Dictionary={}
                for node in visual_body.find_children("*","MeshInstance3D",true,false):
                    var piece:=node as MeshInstance3D
                    if piece.has_meta(Art.BASE_MATERIAL):
                        original_materials[piece]=piece.material_override
                var effects:=visual_body.find_child(Art.EFFECT,false,false) as Node3D
                check(effects!=null,"V8 presentation effects")
                check(bool(model.get_meta("tarvoka_a02_v12_smoke_finish",false)),"V12 plume finish")
                check(bool(model.get_meta("tarvoka_a02_v16_damage_presentation",false)),"V16 presentation active")
                if effects!=null and effects.get_child_count()==3:
                    var first:=effects.get_child(0) as MeshInstance3D
                    var second:=effects.get_child(1) as MeshInstance3D
                    var third:=effects.get_child(2) as MeshInstance3D
                    check(first.mesh==second.mesh and second.mesh==third.mesh,"V12 shared effect resource")
                    for i in range(3):
                        var layer:=effects.get_child(i) as MeshInstance3D
                        var layer_material:=layer.material_override as StandardMaterial3D
                        check(layer_material!=null and layer_material.albedo_color.is_equal_approx(Color("#30383d").lerp(Color("#545e64"),float(i)/2.0)),"V34 restrained charcoal-to-ash gradient")
                        check(layer_material!=null and layer_material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and layer_material.vertex_color_use_as_albedo,"V37 opaque sculpted plume pigment")
                    var sphere:=SphereMesh.new()
                    sphere.radius=0.5
                    sphere.height=1.0
                    sphere.radial_segments=16 if lod==13 else 10
                    sphere.rings=8 if lod==13 else 4
                    check(first.mesh is ArrayMesh and first.mesh.get_faces().size()==sphere.get_faces().size(),"V37 original effect triangle budget")
                    if first.mesh is ArrayMesh:
                        var source_arrays:Array=sphere.get_mesh_arrays()
                        var plume_arrays:Array=first.mesh.surface_get_arrays(0)
                        var source_vertices:PackedVector3Array=source_arrays[Mesh.ARRAY_VERTEX]
                        var plume_vertices:PackedVector3Array=plume_arrays[Mesh.ARRAY_VERTEX]
                        var plume_colors:PackedColorArray=plume_arrays[Mesh.ARRAY_COLOR]
                        check(source_vertices.size()==plume_vertices.size() and plume_vertices.size()==plume_colors.size(),"V37 unchanged effect vertex inventory")
                        check(source_arrays[Mesh.ARRAY_INDEX]==plume_arrays[Mesh.ARRAY_INDEX],"V37 unchanged effect index topology")
                        var sculpted:int=0
                        var shades:Dictionary={}
                        if source_vertices.size()==plume_vertices.size() and plume_vertices.size()==plume_colors.size():
                            for j in range(plume_vertices.size()):
                                var displacement:float=source_vertices[j].distance_to(plume_vertices[j])
                                check(displacement<=0.081,"V37 bounded artistic cloud contour")
                                if displacement>0.005:
                                    sculpted+=1
                                var color:Color=plume_colors[j]
                                check(color.a>=0.999 and absf(color.r-color.g)<0.005 and absf(color.r-color.b)<0.005,"V37 opaque neutral cloud pigment")
                                shades[color.to_html()]=true
                        check(sculpted>0 and shades.size()>=4,"V37 visible sculpt and tonal variation")
                    check((first.transform*first.mesh.get_aabb()).intersects(second.transform*second.mesh.get_aabb())
                        and (second.transform*second.mesh.get_aabb()).intersects(third.transform*third.mesh.get_aabb()),
                        "V12 overlapping decorative plume")
                    check(first.position.is_equal_approx(Vector3(0.08,1.27,0.12)) and second.position.is_equal_approx(Vector3(0.035,1.335,0.13)) and third.position.is_equal_approx(Vector3(-0.035,1.39,0.10)),"V34 exact compact decorative placement")
                    check(first.scale.is_equal_approx(Vector3(0.20,0.18,0.19)) and second.scale.is_equal_approx(Vector3(0.29,0.23,0.25)) and third.scale.is_equal_approx(Vector3(0.36,0.25,0.31)),"V34 exact flattened decorative volumes")
                    check(first.position.y<second.position.y and second.position.y<third.position.y,
                        "V16 ascending decorative layers")
                    check(first.position.x>second.position.x and second.position.x>third.position.x
                        and first.scale.x<second.scale.x and second.scale.x<third.scale.x,
                        "V16 asymmetric widening plume")
                    check(first.rotation.z<0.0 and second.rotation.z>0.0 and third.rotation.z<0.0,
                        "V16 alternating decorative tilt")
                for damage in range(5):
                    check(Art.set_stage(model,damage) and Art.stage(model)==damage,"V8 stage")
                    var inventory:Dictionary=_inventory(model)
                    workload.append({"faction":faction,"lod":lod,"damage":damage,"resources":inventory})
                    check(int(inventory.instances)<=40,"V10 visible instance ceiling")
                    if damage==0:
                        check(int(inventory.instances)==(27 if lod==8 else 37),"V18 exact intact mesh count")
                        check(int(inventory.triangles)==(2436 if lod==8 else 6168),"V37 exact intact triangle count")
                    var expected_triangles:int=[2436,2436,2536,2636,2736][damage] if lod==8 else [6168,6168,6456,6744,7032][damage]
                    check(int(inventory.triangles)==expected_triangles,"V37 exact per-stage geometry budget")
                    check(int(inventory.triangles)<=(12000 if lod==8 else 24000),"V10 visible triangle ceiling")
                    check(int(inventory.unique_meshes)<=int(inventory.instances),"V10 valid mesh resource count")
                    check(int(inventory.unique_materials)<=int(inventory.instances),"V10 valid material resource count")
                    # Test every existing visual material, not just the crown.
                    for piece in original_materials:
                        var base_material:=original_materials[piece] as StandardMaterial3D
                        var stage_material:=piece.material_override as StandardMaterial3D
                        check(base_material!=null and stage_material!=null,"V33 actual stage materials")
                        if base_material==null or stage_material==null:
                            continue
                        var amount:float=[0.0,0.20,0.38,0.64,0.88][damage]
                        if (str(piece.name).begins_with("A02_V5_") or piece.name==Art.PAINT) and damage<4:
                            amount*=0.82
                        check(stage_material.albedo_color.is_equal_approx(base_material.albedo_color.lerp(Color("#242a2d"),amount)),"V33 exact stage pigment")
                        check(is_equal_approx(stage_material.roughness,lerpf(base_material.roughness,0.98,float(damage)/4.0)),"V33 exact stage roughness")
                        check(stage_material.albedo_texture==base_material.albedo_texture and stage_material.roughness_texture==base_material.roughness_texture,"V33 stage preserves shared textures")
                        check(stage_material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"V33 opaque damage material")
                    var current:=paint.material_override as StandardMaterial3D
                    if current!=null:
                        if damage>0:
                            # Distance to final neutral shade decreases monotonically,
                            # including faction colors darker than the neutral shade.
                            var base:Color=(pristine as StandardMaterial3D).albedo_color
                            var dist:float=Vector3(current.albedo_color.r-0.141,current.albedo_color.g-0.165,current.albedo_color.b-0.176).length()
                            var original_dist:float=Vector3(base.r-0.141,base.g-0.165,base.b-0.176).length()
                            check(dist<=original_dist+0.001,"V8 cumulative neutral tint")
                        check(current.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"V8 opaque material")
                    if effects!=null:
                        for i in range(effects.get_child_count()):
                            check((effects.get_child(i) as Node3D).visible==(damage>=i+2),"V8 staged stylized effect")
                    Models.restore_model_pose("fpv",model)
                    check(Art.stage(model)==damage,"V8 stop preserves damage")
                    check(not Art.set_stage(model,-1) and not Art.set_stage(model,5)
                        and Art.stage(model)==damage,"V16 invalid presentation state is non-mutating")
                    for i in range(4):
                        var parked:=visual_body.find_child("A02_VisualRotor_"+str(i),false,false) as Node3D
                        check(parked!=null and parked.visible and parked.rotation.is_zero_approx(),
                            "V16 stationary visible parts after restore")
                    check(Models.pose_model("fpv",model,"move",0.31)==(damage<4),"V8 wreck pose lock")
                check(Art.pose_wreck(model,0.0) and visual_body.position.is_zero_approx(),"V9 wreck start")
                check(Art.pose_wreck(model,0.5) and visual_body.position.y<0.0 and visual_body.position.y> -0.40,"V9 wreck midpoint")
                if effects!=null and effects.get_child_count()==3:
                    var animated_puff:=effects.get_child(1) as Node3D
                    var rest_rotation:Vector3=animated_puff.get_meta("tarvoka_a02_v16_rest_rotation")
                    check(not animated_puff.rotation.is_equal_approx(rest_rotation),"V16 animated decorative tilt")
                # V35: check endpoint preservation, deterministic scrubbing and
                # authored intermediate rotation independently of game state.
                var previous_y:float=0.0
                for sample in [0.0,0.25,0.5,0.75,1.0]:
                    check(Art.pose_wreck(model,sample),"V35 preview sample")
                    var position_sample:Vector3=visual_body.position
                    var rotation_sample:Vector3=visual_body.rotation_degrees
                    check(position_sample.y<=previous_y+0.0001,"V35 monotonic authored descent")
                    check(is_zero_approx(position_sample.x) and is_zero_approx(position_sample.z),"V35 no lateral displacement")
                    previous_y=position_sample.y
                    check(Art.pose_wreck(model,0.13) and Art.pose_wreck(model,sample),"V35 nonsequential preview scrubbing")
                    check(visual_body.position.is_equal_approx(position_sample) and visual_body.rotation_degrees.is_equal_approx(rotation_sample),"V35 deterministic authored preview")
                    if sample==0.0 or sample==1.0:
                        check(absf(rotation_sample.x)<0.001,"V35 preserves endpoint pitch")
                    else:
                        check(rotation_sample.x< -0.1,"V35 intermediate decorative pitch")
                check(Art.pose_wreck(model,1.0) and is_equal_approx(visual_body.position.y,-0.40),"V9 wreck endpoint")
                check(visual_body.rotation_degrees.is_equal_approx(Vector3(0.0,0.0,14.0)),"V35 exact original final rotation")
                check(Art.set_stage(model,0),"V8 repair")
                check(not Art.pose_wreck(model,0.5),"V9 intact model rejects wreck preview")
                for piece in original_materials:
                    check(piece.material_override==original_materials[piece],"V9 exact restore of every original material")
                if effects!=null:
                    for child in effects.get_children():
                        var puff:=child as Node3D
                        check(puff.scale.is_equal_approx(puff.get_meta("tarvoka_a02_v9_rest_scale")) and
                            puff.position.is_equal_approx(puff.get_meta("tarvoka_a02_v9_rest_position")) and
                            puff.rotation.is_equal_approx(puff.get_meta("tarvoka_a02_v16_rest_rotation")),
                            "V16 effect returns to exact authored transform")
                check(paint.material_override==pristine and visual_body.position.is_zero_approx() and visual_body.rotation.is_zero_approx(),"V8 exact original material and pose")
                for i in range(4):
                    var pivot:=visual_body.find_child("A02_VisualRotor_"+str(i),false,false) as Node3D
                    check(pivot!=null and pivot.visible,"V8 repair restores visibility")
            Art.restore(model)
            await process_frame
            await process_frame
            await process_frame
            var pixels:Image=vp.get_texture().get_image()
            if pixels!=null and not pixels.is_empty() and pixels.save_png(out+"/a02-f%d-lod%d.png"%[faction,lod])==OK:
                count+=1
            vp.remove_child(model)
            model.free()
    check(count==16,"16 authentic faction/LOD captures")
    var inspection:Node3D=Models.build("fpv",0,true,13)
    check(inspection!=null,"V2 inspection model")
    if inspection!=null:
        vp.add_child(inspection)
        var views:Array=[
            ["front",Vector3(0,1.7,-4.0),Vector3.UP],
            ["rear",Vector3(0,1.7,4.0),Vector3.UP],
            ["top",Vector3(0,5.0,0),Vector3.FORWARD],
            ["bottom",Vector3(2.2,-3.0,2.8),Vector3.UP],
            ["front-detail",Vector3(1.1,1.45,-3.0),Vector3.UP],
            ["rear-iso",Vector3(-3.0,3.0,4.0),Vector3.UP],
            ["side",Vector3(4.0,1.75,0),Vector3.UP]]
        var captures:int=0
        for view in views:
            camera.position=view[1]
            camera.size=1.55 if str(view[0])=="front-detail" else 2.35
            camera.look_at(Vector3(0,0.95,0),view[2])
            await process_frame
            await process_frame
            await process_frame
            var image:Image=vp.get_texture().get_image()
            if image!=null and not image.is_empty() and image.save_png(out+"/a02-v2-"+str(view[0])+".png")==OK:
                captures+=1
        check(captures==7,"V4 seven real Godot inspection angles")
        # Macro crops deliberately focus on the artistic finish, not the
        # full silhouette. Match the kind of close inspection used for P06.
        var macro_count:int=0
        for view in [
            ["crown",Vector3(0,5,0),Vector3.FORWARD,Art.PAINT],
            ["front",Vector3(1.6,2.5,-3.5),Vector3.UP,"A02_FrontVisor"],
            ["rear",Vector3(-1.6,2.5,3.5),Vector3.UP,"A02_V5_RearBadge"]]:
            var detail:=inspection.find_child(str(view[3]),true,false) as MeshInstance3D
            var central:=inspection.find_child("A02_ClosedCentralShell",true,false) as MeshInstance3D
            check(detail!=null and central!=null,"V21 named macro target exists")
            if detail==null or central==null:
                continue
            # Use the actual world-space model after factory transforms.
            # Center the subject, not an assumed author-space Y coordinate.
            var bounds:AABB=detail.global_transform*detail.mesh.get_aabb()
            if str(view[0])!="crown":
                bounds=bounds.merge(central.global_transform*central.mesh.get_aabb())
            var target:Vector3=bounds.get_center()
            var direction:Vector3=view[1]
            camera.position=target+direction
            camera.size=1.35 if str(view[0])=="crown" else 1.65
            camera.look_at(target,view[2])
            await process_frame
            await process_frame
            await process_frame
            for i in range(8):
                var projected:Vector2=camera.unproject_position(bounds.get_endpoint(i))
                check(projected.x>=12.0 and projected.x<=float(vp.size.x)-12.0 and
                    projected.y>=12.0 and projected.y<=float(vp.size.y)-12.0,
                    "V21 intended macro subject is not clipped")
            var image:Image=vp.get_texture().get_image()
            if image!=null and not image.is_empty() and image.save_png(out+"/a02-v19-macro-"+str(view[0])+".png")==OK:
                macro_count+=1
        check(macro_count==3,"V19 three native artistic macro crops")
        camera.position=Vector3(3.3,3.2,-4)
        camera.size=2.75
        camera.look_at(Vector3(0,0.90,0),Vector3.UP)
        var damage_captures:int=0
        for damage in range(5):
            check(Art.set_stage(inspection,damage),"V8 capture stage")
            await process_frame
            await process_frame
            await process_frame
            var image:Image=vp.get_texture().get_image()
            if image!=null and not image.is_empty() and image.save_png(out+"/a02-v8-d%d.png"%damage)==OK:
                damage_captures+=1
        check(damage_captures==5,"V8 five native damage renders")
        check(Art.set_stage(inspection,0),"V14 intact turntable")
        var turntable_count:int=0
        camera.size=2.75
        for angle in range(0,360,30):
            var radians:float=deg_to_rad(float(angle))
            camera.position=Vector3(sin(radians)*4.5,2.65,cos(radians)*4.5)
            camera.look_at(Vector3(0,0.95,0),Vector3.UP)
            await process_frame
            await process_frame
            await process_frame
            var frame:Image=vp.get_texture().get_image()
            if frame!=null and not frame.is_empty() and frame.save_png(out+"/a02-v14-orbit-%03d.png"%angle)==OK:
                turntable_count+=1
        check(turntable_count==12,"V14 full 360 degree native turntable")
        camera.position=Vector3(3.3,3.2,-4)
        camera.look_at(Vector3(0,0.90,0),Vector3.UP)
        var animation_count:int=0
        for kind in ["move","hover","hit"]:
            for step in range(3):
                var progress:float=[0.25,0.5,0.75][step]
                check(Models.pose_model("fpv",inspection,kind,progress),"V14 animation capture "+kind)
                await process_frame
                await process_frame
                await process_frame
                var frame:Image=vp.get_texture().get_image()
                if frame!=null and not frame.is_empty() and frame.save_png(out+"/a02-v14-%s-%d.png"%[kind,step])==OK:
                    animation_count+=1
            Models.restore_model_pose("fpv",inspection)
        check(Art.set_stage(inspection,4),"V14 wreck capture stage")
        for step in range(3):
            var progress:float=[0.0,0.5,1.0][step]
            check(Art.pose_wreck(inspection,progress),"V14 wreck capture pose")
            await process_frame
            await process_frame
            await process_frame
            var frame:Image=vp.get_texture().get_image()
            if frame!=null and not frame.is_empty() and frame.save_png(out+"/a02-v14-wreck-%d.png"%step)==OK:
                animation_count+=1
        check(animation_count==12,"V14 twelve native animation frames")
        check(Art.set_stage(inspection,0),"V14 restore after capture")
        Models.restore_model_pose("fpv",inspection)
        vp.remove_child(inspection)
        inspection.free()
    check(workload.size()==80,"V10 complete 8x2x5 workload")
    var report:=FileAccess.open(out+"/a02-v10-workload.json",FileAccess.WRITE)
    check(report!=null,"V10 resource report created")
    if report!=null:
        report.store_string(JSON.stringify({"revision":"V37","measurement":"visible native Godot mesh resources; not FPS or RAM","states":workload},"  "))
        report.close()
    check(Arsenal.profile("fpv")==profile,"no catalogue changes")
    vp.queue_free()
    if failures==0:
        print("PASS A02 FPV ART V1: 8 factions, 2 LODs, 16 Godot renders")
    quit(0 if failures==0 else 1)
