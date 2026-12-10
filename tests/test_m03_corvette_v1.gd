extends SceneTree

const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
var failures:int=0
var workload:Array=[]
var resources:Dictionary={}
var instances:int=0

func _initialize()->void:
    call_deferred("_run")

# Project actual solid vertices onto the known planar midship frame.
# X is outward clearance, Y/Z are physical hull coordinates.
func hull_contact_bounds(part:MeshInstance3D,side:int,ship:Node3D)->AABB:
    var local:Transform3D=part.transform
    var ancestor:Node=part.get_parent()
    while ancestor!=ship and ancestor is Node3D:
        local=(ancestor as Node3D).transform*local
        ancestor=ancestor.get_parent()
    var first:bool=true
    var bounds:=AABB()
    for vertex in part.mesh.get_faces():
        var p:Vector3=local*vertex
        p.x=float(side)*p.x-(0.62+(p.z+0.77)*(0.67-0.62)/(0.58+0.77))
        if first:
            bounds=AABB(p,Vector3.ZERO)
            first=false
        else:
            bounds=bounds.expand(p)
    return bounds

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("M03: "+message)

func _key(v:Vector3)->String:
    return "%d,%d,%d"%[roundi(v.x*100000.0),roundi(v.y*100000.0),roundi(v.z*100000.0)]

func closed(node:MeshInstance3D,triangles:int,min_volume:float)->void:
    var faces:PackedVector3Array=node.mesh.get_faces()
    check(faces.size()==triangles*3,"closed triangle count "+str(node.name))
    var edges:Dictionary={}
    var volume:float=0.0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.000001,"nondegenerate face "+str(node.name))
        volume+=a.dot(b.cross(c))/6.0
        for pair in [[a,b],[b,c],[c,a]]:
            var u:String=_key(pair[0])
            var v:String=_key(pair[1])
            var key:String=u+"|"+v if u<v else v+"|"+u
            var direction:int=1 if u<v else -1
            edges[key]=edges.get(key,Vector2i.ZERO)+Vector2i(1,direction)
    for count in edges.values():
        check(count==Vector2i(2,0),"watertight oriented edge "+str(node.name))
    check(volume < -min_volume,"outward clockwise volume "+str(node.name))

func meshes(n:Node,out:Array[MeshInstance3D])->void:
    if n is MeshInstance3D:
        out.append(n as MeshInstance3D)
    for child in n.get_children():
        meshes(child,out)

func primary_material(n:MeshInstance3D)->StandardMaterial3D:
    if n.get_meta("m03_hull_surface_finish",false):
        return n.get_surface_override_material(0) as StandardMaterial3D
    return n.material_override as StandardMaterial3D

func counts(model:Node3D,all_meshes:Array[MeshInstance3D])->Vector4i:
    var result:=Vector4i.ZERO
    for n in all_meshes:
        check(n.mesh!=null and primary_material(n)!=null,"complete material and geometry")
        if n.mesh==null:
            continue
        var triangles:int=n.mesh.get_faces().size()/3
        check(triangles>0,"nonempty allocated mesh")
        result.x+=1
        result.y+=triangles
        if n.is_visible_in_tree():
            result.z+=1
            result.w+=triangles
        var mat:=primary_material(n)
        if n.get_meta("m03_smoke_billboard",false) or n.get_meta("m03_flame_billboard",false) or n.get_meta("m03_impact_billboard",false):
            var path:String=str(model.get_path_to(n))
            var allowed:bool=path.begins_with("Buque/Dano/Humo/NubeSuave_") if n.get_meta("m03_smoke_billboard",false) else path.begins_with("Buque/Dano/Fuego/LlamaSuave_")
            if n.get_meta("m03_impact_billboard",false):
                allowed=path in ["Buque/TorreProa/DestelloProa/Luz","Buque/Impacto/Destello","Buque/Impacto/Onda","Buque/Impacto/NubeImpacto"] or path.begins_with("Buque/Impacto/NubesExplosionV117/Lobulo_")
            check(allowed and mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA and mat.billboard_mode==BaseMaterial3D.BILLBOARD_ENABLED and mat.billboard_keep_scale and mat.albedo_color.a>0.0 and mat.albedo_color.a<1.0,"only explicit soft FX may be transparent")
        else:
            check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and is_equal_approx(mat.albedo_color.a,1.0),"opaque physical material")
    return result

func variant(faction:int,lod:int)->int:
    var m:Node3D=Art.build(faction,lod)
    root.add_child(m)
    var list:Array[MeshInstance3D]=[]
    meshes(m,list)
    var hull:MeshInstance3D=m.get_node("Buque/Casco") as MeshInstance3D
    closed(hull,200 if lod>=13 else 96,0.25)
    check(hull.get_aabb().size.z>3.4 and hull.get_aabb().size.x<1.4,"long narrow escort hull")
    for label in ["Superestructura","Puente","Techo","SoporteMastil","PlataformaProa"]:
        var expected:int=(92 if label=="Superestructura" else (76 if label in ["SoporteMastil","Techo"] else 60)) if lod>=13 else 64
        closed(m.get_node("Buque/"+label) as MeshInstance3D,expected,0.001)
    var steel_mat:StandardMaterial3D=primary_material(hull)
    check((steel_mat.albedo_texture!=null)==(lod>=13),"inspection-only hull texture")
    if lod>=13:
        check(steel_mat.albedo_texture.get_width()==256 and steel_mat.albedo_texture.get_height()==128 and steel_mat.albedo_texture.get_image().has_mipmaps() and not steel_mat.uv1_triplanar,"mipmapped authored hull UV grain")
        check(steel_mat.roughness_texture!=null and steel_mat.roughness_texture.get_image().has_mipmaps(),"real mipmapped roughness map")
        check(steel_mat.roughness>=0.90 and steel_mat.metallic<=0.15 and steel_mat.metallic_specular<=0.35 and steel_mat.normal_scale<=0.45,"matte marine coating rather than polished steel")
        check(steel_mat.normal_enabled and steel_mat.normal_texture!=null and steel_mat.normal_texture.get_image().has_mipmaps(),"real shared steel normal finish")
        var normal_image:Image=steel_mat.normal_texture.get_image()
        check(normal_image.get_width()==256 and normal_image.get_pixel(3,5)!=normal_image.get_pixel(14,9),"normal map contains relief, not a flat colour")
        var turret_body:MeshInstance3D=m.get_node("Buque/TorreProa/Carcasa")
        closed(turret_body,92,0.002)
        var turret_material:=turret_body.material_override as StandardMaterial3D
        check(turret_material.normal_texture!=steel_mat.normal_texture and turret_material.normal_texture!=null and turret_material.albedo_color!=steel_mat.albedo_color,"independent hull UV and turret microrelief")
        # Same authored profile, with the diagnostic-proven padded UV atlas.
        var raw_turret:ArrayMesh=Art._turret_profile()
        var uv_turret:=turret_body.mesh as ArrayMesh
        check(raw_turret.get_faces()==uv_turret.get_faces(),"all 92 turret triangles and silhouette preserved")
        var raw_turret_arrays:Array=raw_turret.surface_get_arrays(0)
        var turret_arrays:Array=uv_turret.surface_get_arrays(0)
        var old_normals:PackedVector3Array=raw_turret_arrays[Mesh.ARRAY_NORMAL]
        var new_normals:PackedVector3Array=turret_arrays[Mesh.ARRAY_NORMAL]
        var turret_uv:PackedVector2Array=turret_arrays[Mesh.ARRAY_TEX_UV]
        var turret_tangent:PackedFloat32Array=turret_arrays[Mesh.ARRAY_TANGENT]
        check(old_normals.size()==276 and new_normals.size()==276 and turret_uv.size()==276 and turret_tangent.size()==1104,"full turret normal UV tangent inventory")
        for j in range(mini(old_normals.size(),new_normals.size())):
            check(old_normals[j].distance_to(new_normals[j])<=0.0002 and absf(new_normals[j].length()-1.0)<=0.0002,"normal roundtrip within certified encoding tolerance")
        for j in range(turret_uv.size()):
            var uv:Vector2=turret_uv[j]
            var cell:float=fposmod(uv.x*384.0,128.0)
            check(uv.is_finite() and cell>=3.999 and cell<=124.001 and uv.y>=3.999/128.0 and uv.y<=124.001/128.0,"padded turret UV atlas coordinates")
            if j<new_normals.size() and j*4+3<turret_tangent.size():
                var direction:=Vector3(turret_tangent[j*4],turret_tangent[j*4+1],turret_tangent[j*4+2])
                check(direction.is_finite() and absf(direction.length()-1.0)<0.01 and absf(direction.dot(new_normals[j]))<0.01 and is_equal_approx(absf(turret_tangent[j*4+3]),1.0),"valid turret tangent basis")
        check(not turret_material.uv1_triplanar and turret_material.uv1_scale==Vector3.ONE and not turret_material.texture_repeat,"turret atlas sampled in authored UV space")
        check(turret_material.albedo_texture.get_size()==Vector2(384,128) and turret_material.roughness_texture.get_size()==Vector2(384,128) and turret_material.normal_texture.get_size()==Vector2(384,128),"complete padded turret texture set")
        check(turret_material.normal_enabled and is_equal_approx(turret_material.normal_scale,0.30) and is_equal_approx(turret_material.roughness,0.94) and is_equal_approx(turret_material.metallic,0.10),"diagnosed satin equipment finish")

        var turret_detail:Node3D=m.get_node("Buque/TorreProa/AcabadoTorreV16")
        var collar:MeshInstance3D=turret_detail.get_node("Manguito")
        var barrel:MeshInstance3D=m.get_node("Buque/TorreProa/Silueta")
        check(absf(collar.position.x-barrel.position.x)<0.001 and absf(collar.position.y-barrel.position.y)<0.001 and absf(collar.position.z-barrel.position.z)<0.10,"collar concentric with animated barrel")
        var muzzle:MeshInstance3D=turret_detail.get_node("Boca")
        closed(muzzle,60,0.000001)
        var muzzle_front:float=INF
        var floor_front:float=INF
        var barrel_front:float=INF
        var collar_front:float=INF
        var floor_faces:int=0
        var opening_faces:int=0
        var muzzle_faces:PackedVector3Array=muzzle.mesh.get_faces()
        for i in range(0,muzzle_faces.size(),3):
            var a:Vector3=muzzle_faces[i]
            var b:Vector3=muzzle_faces[i+1]
            var c:Vector3=muzzle_faces[i+2]
            if absf(a.y+0.006)<0.0001 and absf(b.y+0.006)<0.0001 and absf(c.y+0.006)<0.0001:
                var center:Vector3=(a+b+c)/3.0
                check(Vector2(center.x,center.z).length()>0.014,"unobstructed inspection muzzle opening")
                opening_faces+=1
            if absf(a.y-0.004)<0.0001 and absf(b.y-0.004)<0.0001 and absf(c.y-0.004)<0.0001:
                floor_faces+=1
                floor_front=minf(floor_front,(muzzle.transform*a).z)
        for point in muzzle_faces:
            muzzle_front=minf(muzzle_front,(muzzle.transform*point).z)
        for point in barrel.mesh.get_faces():
            barrel_front=minf(barrel_front,(barrel.transform*point).z)
        var muzzle_collar:MeshInstance3D=turret_detail.get_node("Collar")
        closed(muzzle_collar,28,0.00001)
        check(muzzle_collar.get_aabb().size.is_equal_approx(Vector3(0.09,0.048,0.09)),"compact collar preserves dimensions")
        var collar_arrays:Array=muzzle_collar.mesh.surface_get_arrays(0)
        var collar_vertices:PackedVector3Array=collar_arrays[Mesh.ARRAY_VERTEX]
        var collar_normals:PackedVector3Array=collar_arrays[Mesh.ARRAY_NORMAL]
        check(collar_vertices.size()==84 and collar_normals.size()==84,"compact collar explicit normals")
        for i in range(0,collar_vertices.size(),3):
            var cap:bool=is_equal_approx(collar_vertices[i].y,collar_vertices[i+1].y) and is_equal_approx(collar_vertices[i].y,collar_vertices[i+2].y)
            for j in range(i,i+3):
                var p:Vector3=collar_vertices[j]
                var n:Vector3=collar_normals[j]
                var expected_normal:Vector3=(Vector3.UP if p.y>0.0 else Vector3.DOWN) if cap else Vector3(p.x,0,p.z).normalized()
                check(n.dot(expected_normal)>0.9999 and absf(n.length()-1.0)<0.001,"collar radial or cap normal")
        check((muzzle_collar.material_override as StandardMaterial3D).uv1_triplanar,"preserve collar grain projection")

        for point in muzzle_collar.mesh.get_faces():
            collar_front=minf(collar_front,(muzzle_collar.transform*point).z)
        check(opening_faces==16 and floor_faces==6,"real open rim and integrated closed recess")
        check(is_equal_approx(muzzle_front,-0.336),"preserve inspection muzzle front envelope")
        check(floor_front-muzzle_front>0.009 and barrel_front>floor_front and collar_front>floor_front,"recessed floor not occluded by barrel or collar")
        check((muzzle.material_override as StandardMaterial3D).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque recessed muzzle")
        var finish:Node3D=m.get_node("Buque/AcabadoNavalV16")
        check(finish.get_child_count()>=40,"close maritime finish groups")
        var all_finish:Array[MeshInstance3D]=[]
        meshes(finish,all_finish)
        for part in all_finish:
            var faces:int=part.mesh.get_faces().size()/3
            closed(part,faces,0.000000001)
        for side in [-1,1]:
            var guide:MeshInstance3D=finish.get_node("GuiaAmarreProa_%d"%side)
            closed(guide,64,0.0001)
            var guide_faces:PackedVector3Array=guide.mesh.get_faces()
            for i in range(0,guide_faces.size(),3):
                var center:Vector3=(guide_faces[i]+guide_faces[i+1]+guide_faces[i+2])/3.0
                check(Vector2(center.x/0.039,center.z/0.028).length()>0.8,"actual unobstructed annular bore")
            var floor:MeshInstance3D=finish.get_node("RanuraAmarre_%d"%side)
            check(floor.position.y+floor.get_aabb().end.y<guide.position.y+guide.get_aabb().end.y-0.015,"fairlead floor recessed below real rim")
            var rail:MeshInstance3D=finish.get_node("PasamanosPopa_%d"%side)
            for i in range(3):
                var post:MeshInstance3D=finish.get_node("PostePopa_%d_%d"%[side,i])
                check(post.position.y+post.get_aabb().position.y<=0.468 and post.position.y+post.get_aabb().end.y>=rail.position.y+rail.get_aabb().position.y,"aft rail physically seated and connected")
            var hull_strip:MeshInstance3D=finish.get_node("Cintura_%d"%side)
            for point in hull_strip.mesh.get_faces():
                var p:Vector3=hull_strip.transform*point
                check(p.z>=-0.77 and p.z<=0.58 and p.y>=0.025 and p.y<=0.326,"midship trim fits known hull plane")
        for side in [-1,1]:
            var rim:MeshInstance3D=finish.get_node("BordeEscape_%d"%side)
            var floor:MeshInstance3D=finish.get_node("BocaEscape_%d"%side)
            closed(rim,64,0.0001)
            check(floor.position.y+floor.get_aabb().end.y<rim.position.y+rim.get_aabb().end.y-0.015,"exhaust floor recessed below rim")
            var exhaust_faces:PackedVector3Array=rim.mesh.get_faces()
            for i in range(0,exhaust_faces.size(),3):
                var center:Vector3=(exhaust_faces[i]+exhaust_faces[i+1]+exhaust_faces[i+2])/3.0
                check(Vector2(center.x,center.z).length()>0.039,"real annular exhaust opening")
            for end in [-1,1]:
                closed(m.get_node("Buque/FijacionMastil_%d_%d"%[side,end]),20,0.000001)
            for panel_index in range(3):
                for end in [-1,1]:
                    for edge in [-1,1]:
                        var bolt:MeshInstance3D=m.get_node("Buque/Fijacion_%d_%d_%d_%d"%[side,panel_index,end,edge])
                        closed(bolt,20,0.0000001)
                        check(absf(bolt.get_aabb().size.x-0.028)<0.001 and absf(bolt.get_aabb().size.y-0.012)<0.001,"same compact fastener mounting dimensions")
        var steel_finish:StandardMaterial3D=(finish.get_node("GoteronPuente") as MeshInstance3D).material_override
        var rubber_finish:StandardMaterial3D=(finish.get_node("BocaEscape_1") as MeshInstance3D).material_override
        check(steel_finish.metallic>0.70 and rubber_finish.metallic<0.05 and rubber_finish.roughness>0.85,"distinct metal and rubber finish")
        # Godot material scalar storage is float32; 0.90 need not round
        # upward. Check the intended values separately, with Godot's
        # approximate equality, rather than an exact binary threshold.
        check(steel_finish.albedo_color.is_equal_approx(Color("#839195")),"satin hardware tint")
        check(is_equal_approx(steel_finish.roughness,0.90),"satin hardware exact authored roughness")
        check(is_equal_approx(steel_finish.metallic_specular,0.30),"satin hardware exact authored specular")
        check(is_equal_approx(steel_finish.normal_scale,0.24),"satin hardware exact authored normal scale")
        if faction==-1:
            print("M03 SATIN MATERIAL ",JSON.stringify({"roughness":steel_finish.roughness,"specular":steel_finish.metallic_specular,"normal_scale":steel_finish.normal_scale,"metallic":steel_finish.metallic}))
        check(steel_finish.albedo_texture!=null and steel_finish.roughness_texture!=null and steel_finish.normal_enabled and steel_finish.normal_texture!=null and steel_finish.uv1_triplanar,"preserve shared mipmapped hardware grain")
        for side in [-1,1]:
            for label in ["BordeEscape_%d"%side,"CollarEscape_%d"%side,"PostePopa_%d_0"%side]:
                check((finish.get_node(label) as MeshInstance3D).material_override==steel_finish,"same satin material on real mounted hardware "+label)
        check(steel_finish.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque satin hardware")
        check(m.has_node("Buque/TorreProa/AcabadoTorreV16") and m.has_node("Buque/Radar/AcabadoRadarV16"),"hardware attached to original animated pivots")
        var sculpt:Node3D=m.get_node("Buque/AcabadoSuperestructuraV110")
        check(sculpt.get_child_count()>=29,"physical cabin and mast finish")
        var cabin:MeshInstance3D=m.get_node("Buque/Superestructura")
        var low_front:float=0.0
        var upper_front:float=0.0
        for p in cabin.mesh.get_faces():
            if p.y<-0.19:
                low_front=minf(low_front,p.z)
            if p.y>0.16:
                upper_front=minf(upper_front,p.z)
        check(low_front<-0.64 and upper_front>-0.59 and upper_front-low_front>0.06,"raked forward bulkhead")
        var grille:MeshInstance3D=sculpt.get_node("RejillaFrenteCabina")
        var rake:float=0.07/0.377
        check(absf(grille.rotation.x-atan(rake))<0.001,"grille follows inclined front plane")
        var nearest:float=INF
        var farthest:float=-INF
        for p in grille.mesh.get_faces():
            var world:Vector3=grille.transform*p
            var plane:float=-0.77+(world.y-0.425)*rake
            nearest=minf(nearest,world.z-plane)
            farthest=maxf(farthest,world.z-plane)
        check(nearest<-0.010 and farthest>0.001,"front grille fitted into structural face")
        for i in range(3):
            var slat:MeshInstance3D=sculpt.get_node("LamaFrenteCabina_%d"%i)
            check(is_equal_approx(slat.rotation.x,grille.rotation.x) and absf(slat.position.z-(-0.77+(slat.position.y-0.425)*rake))<0.02,"vent slats on fitted plane")
        for side in [-1,1]:
            var glazing:MeshInstance3D=sculpt.get_node("CristalEsquina_%d"%side)
            var frame_corner:MeshInstance3D=sculpt.get_node("MarcoCristalEsquina_%d"%side)
            check(absf(glazing.rotation.y)>0.6 and is_equal_approx(glazing.rotation.y,frame_corner.rotation.y),"glazing follows actual chamfer")
            var door:MeshInstance3D=sculpt.get_node("MarcoServicioPopa_%d"%side)
            check(door.position.z+door.get_aabb().position.z<0.505 and door.position.z+door.get_aabb().end.z>0.505,"rear access meets closed cabin")
        var detail_meshes:Array[MeshInstance3D]=[]
        meshes(sculpt,detail_meshes)
        for part in detail_meshes:
            closed(part,part.mesh.get_faces().size()/3,0.000000001)
        for side in [-1,1]:
            for i in range(3):
                var plate:MeshInstance3D=m.get_node("Buque/PanelCasco_%d_%d"%[side,i]) as MeshInstance3D
                var low:float=INF
                var high:float=-INF
                for point in plate.mesh.get_faces():
                    var p:Vector3=plate.transform*point
                    var hull_x:float=0.62+(p.z+0.77)*(0.67-0.62)/(0.58+0.77)
                    var signed:float=float(side)*p.x-hull_x
                    low=minf(low,signed)
                    high=maxf(high,signed)
                    check(p.z>=-0.77 and p.z<=0.58 and p.y>=0.025 and p.y<=0.326,"panel stays on planar hull section")
                check(low<-0.001 and high>0.005 and high<0.016,"panel embedded without floating")
                var ship_node:Node3D=m.get_node("Buque")
                var bounds:AABB=hull_contact_bounds(plate,side,ship_node)
                var seam:AABB=hull_contact_bounds(m.get_node("Buque/JuntaCasco_%d_%d"%[side,i]),side,ship_node)
                var bumper:AABB=hull_contact_bounds(m.get_node("Buque/AcabadoNavalV16/Defensa_%d"%side),side,ship_node)
                var rail:AABB=hull_contact_bounds(m.get_node("Buque/ListonCasco_%d"%side),side,ship_node)
                check(seam.end.z<bounds.position.z-0.001,"panel seam has real longitudinal clearance")
                check(bumper.end.y<bounds.position.y-0.002,"rubber bumper never overlaps coplanar plate")
                check(rail.position.y>bounds.end.y+0.002,"upper trim never overlaps coplanar plate")
                for fitting in [seam,bumper,rail]:
                    check(fitting.position.x< -0.001 and fitting.end.x>0.005 and fitting.end.x<0.016,"separated hardware still seated on hull")
                var paint:AABB=hull_contact_bounds(m.get_node("Buque/PanelFaccion_%d"%side),side,ship_node)
                var scar:AABB=hull_contact_bounds(m.get_node("Buque/Dano/Marcas/PinturaDescascada_%d"%side),side,ship_node)
                var burn:AABB=hull_contact_bounds(m.get_node("Buque/Dano/Marcas/Cicatriz_%d"%side),side,ship_node)
                check(scar.position.x<0.0 and scar.end.x>paint.end.x+0.004,"exposed damage seated and above faction plate")
                check(burn.position.x<0.0 and burn.end.x>scar.end.x+0.004,"scorch relief separated from exposed plating")
    else:
        check(not m.has_node("Buque/PanelCasco_1_0") and not m.has_node("Buque/AcabadoNavalV16"),"no close details at tactical LOD")
    if lod>=13:
        var flames:Node3D=m.get_node("Buque/Dano/Fuego")
        check(flames.get_child_count()==5 and not flames.has_node("Llama_0"),"five soft flame tongues replace cones")
        var flame_texture:Texture2D=null
        var flame_positions:Array[Vector3]=[]
        var flame_scales:Array[Vector3]=[]
        var flame_materials:Dictionary={}
        for i in range(5):
            var part:MeshInstance3D=flames.get_node("LlamaSuave_%d"%i)
            var flame_mat:=part.material_override as StandardMaterial3D
            check(part.mesh is QuadMesh and part.mesh.get_faces().size()==6 and part.get_meta("m03_flame_billboard",false),"lightweight soft flame")
            if flame_texture==null:
                flame_texture=flame_mat.albedo_texture
            check(flame_mat.albedo_texture==flame_texture,"shared flame texture")
            flame_materials[flame_mat.get_instance_id()]=true
            flame_positions.append(part.position)
            flame_scales.append(part.scale)
        check(flame_materials.size()==5 and flame_texture.get_width()==96 and flame_texture.get_height()==128 and flame_texture.get_image().has_mipmaps(),"flame materials isolated and texture mipmapped")
        var flame_image:Image=flame_texture.get_image()
        check(flame_image.get_pixel(0,0).a==0.0 and flame_image.get_pixel(95,127).a==0.0 and flame_image.get_pixel(48,86).a>0.5,"flame transparent border and visible warm core")
        Art.set_damage(m,3)
        Art.animate_damage(m,0.25)
        for i in range(5):
            var part:MeshInstance3D=flames.get_node("LlamaSuave_%d"%i)
            check(part.position!=flame_positions[i] and part.scale!=flame_scales[i],"independent flame motion")
        Art.set_damage(m,0)
        for i in range(5):
            var part:MeshInstance3D=flames.get_node("LlamaSuave_%d"%i)
            check(part.position==flame_positions[i] and part.scale==flame_scales[i] and is_equal_approx((part.material_override as StandardMaterial3D).albedo_color.a,0.92),"flame exact rest")
        var smoke:Node3D=m.get_node("Buque/Dano/Humo")
        check(smoke.get_child_count()==6 and not smoke.has_node("PlumaContinua"),"six soft puffs replace solid inspection plume")
        var texture:Texture2D=null
        var materials:Dictionary={}
        var positions:Array[Vector3]=[]
        var scales:Array[Vector3]=[]
        var colors:Array[Color]=[]
        for i in range(6):
            var cloud:MeshInstance3D=smoke.get_node("NubeSuave_%d"%i)
            var mat:=cloud.material_override as StandardMaterial3D
            check(cloud.mesh is QuadMesh and cloud.mesh.get_faces().size()==6 and cloud.get_meta("m03_smoke_billboard",false),"explicit lightweight smoke billboard")
            check(mat!=null and mat.albedo_texture!=null,"soft smoke alpha texture")
            if texture==null:
                texture=mat.albedo_texture
            check(mat.albedo_texture==texture,"shared smoke texture")
            materials[mat.get_instance_id()]=true
            positions.append(cloud.position)
            scales.append(cloud.scale)
            colors.append(mat.albedo_color)
        check(materials.size()==6 and texture.get_width()==96 and texture.get_image().has_mipmaps(),"puff material isolation and mipmaps")
        var image:Image=texture.get_image()
        check(image.get_pixel(0,0).a==0.0 and image.get_pixel(48,48).a>0.55,"soft alpha core and transparent border")
        check(image.get_pixel(48,18).a>0.0 and image.get_pixel(48,18).a<image.get_pixel(48,48).a,"graded smoke density")
        Art.set_damage(m,3)
        Art.animate_damage(m,0.25)
        for i in range(6):
            var cloud:MeshInstance3D=smoke.get_node("NubeSuave_%d"%i)
            check(cloud.position!=positions[i],"independent drifting puff")
        Art.set_damage(m,0)
        for i in range(6):
            var cloud:MeshInstance3D=smoke.get_node("NubeSuave_%d"%i)
            check(cloud.position==positions[i] and cloud.scale==scales[i] and (cloud.material_override as StandardMaterial3D).albedo_color==colors[i],"exact repair resets smoke")
    else:
        var plume:MeshInstance3D=m.get_node("Buque/Dano/Humo/PlumaContinua")
        closed(plume,14*(8 if lod>=8 else 6),0.003)
        check(plume.get_aabb().size.y<0.95 and plume.get_aabb().size.x>0.34,"unchanged tactical plume")
    if lod>=13:
        for side in [-1,1]:
            var rail:MeshInstance3D=m.get_node("Buque/EscaleraPopaRiel_%d"%side) as MeshInstance3D
            check(rail.position.z-rail.get_aabb().size.z*0.5<0.505 and rail.position.z+rail.get_aabb().size.z*0.5>0.505,"rear ladder physically attached")
    for side in [-1,1]:
        var foam:MeshInstance3D=m.get_node("Estela/Espuma_%d"%side) as MeshInstance3D
        check(foam.mesh.get_faces().size()==24,"tapered wake geometry")
    var deck_mat:=((m.get_node("Buque/CubiertaPopa") as MeshInstance3D).material_override as StandardMaterial3D)
    check((deck_mat.albedo_texture!=null)==(lod>=8),"deck grain only LOD8/13")
    if lod>=8:
        var tex:Texture2D=deck_mat.albedo_texture
        check(tex.get_width()==(128 if lod>=13 else 64) and tex.get_height()==tex.get_width() and tex.get_image().has_mipmaps() and deck_mat.uv1_triplanar,"shared mipmapped deck grain")
    var color:Color=Style.faction_color(faction) if faction>=0 else Art.STEEL
    var bridge:MeshInstance3D=m.get_node("Buque/Puente") as MeshInstance3D
    check((bridge.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Art.STEEL.lerp(color,0.60 if lod>=13 else 0.38)),"faction bridge paint by LOD")
    var glazing:StandardMaterial3D=(m.get_node("Buque/Ventana_0") as MeshInstance3D).material_override
    if lod>=13:
        var cabin:StandardMaterial3D=(m.get_node("Buque/Superestructura") as MeshInstance3D).material_override
        var roof:StandardMaterial3D=(m.get_node("Buque/Techo") as MeshInstance3D).material_override
        var raw_roof:ArrayMesh=Art._roof_profile()
        var roof_mesh:ArrayMesh=(m.get_node("Buque/Techo") as MeshInstance3D).mesh as ArrayMesh
        check(raw_roof.get_faces()==roof_mesh.get_faces() and roof_mesh.get_faces().size()==228,"all 76 roof triangles and silhouette preserved")
        var raw_roof_arrays:Array=raw_roof.surface_get_arrays(0)
        var roof_arrays:Array=roof_mesh.surface_get_arrays(0)
        var roof_old_normals:PackedVector3Array=raw_roof_arrays[Mesh.ARRAY_NORMAL]
        var roof_new_normals:PackedVector3Array=roof_arrays[Mesh.ARRAY_NORMAL]
        var roof_uv:PackedVector2Array=roof_arrays[Mesh.ARRAY_TEX_UV]
        var roof_tangent:PackedFloat32Array=roof_arrays[Mesh.ARRAY_TANGENT]
        check(roof_old_normals.size()==228 and roof_new_normals.size()==228 and roof_uv.size()==228 and roof_tangent.size()==912,"complete roof normal UV tangent inventory")
        for j in range(mini(roof_old_normals.size(),roof_new_normals.size())):
            check(roof_old_normals[j].distance_to(roof_new_normals[j])<=0.0002 and absf(roof_new_normals[j].length()-1.0)<=0.0002,"roof normal roundtrip within certified tolerance")
        for j in range(roof_uv.size()):
            var uv:Vector2=roof_uv[j]
            var cell:float=fposmod(uv.x*384.0,128.0)
            check(uv.is_finite() and cell>=3.999 and cell<=124.001 and uv.y>=3.999/128.0 and uv.y<=124.001/128.0,"padded roof UV coordinates")
            if j<roof_new_normals.size() and j*4+3<roof_tangent.size():
                var direction:=Vector3(roof_tangent[j*4],roof_tangent[j*4+1],roof_tangent[j*4+2])
                check(direction.is_finite() and absf(direction.length()-1.0)<0.01 and absf(direction.dot(roof_new_normals[j]))<0.01 and is_equal_approx(absf(roof_tangent[j*4+3]),1.0),"valid roof tangent basis")
        check(not roof.uv1_triplanar and roof.uv1_scale==Vector3.ONE and not roof.texture_repeat,"roof atlas sampled in authored UV space")
        check(roof.normal_enabled and is_equal_approx(roof.normal_scale,0.23) and is_equal_approx(roof.roughness,0.90) and is_equal_approx(roof.metallic,0.12),"diagnosed marine roof finish")
        var roof_byte_count:int=0
        for map in [roof.albedo_texture,roof.roughness_texture,roof.normal_texture]:
            check(map!=null and map.get_size()==Vector2(384,128),"complete dedicated roof map")
            if map!=null:
                var image:Image=map.get_image()
                check(image.get_format()==Image.FORMAT_RGB8 and image.has_mipmaps(),"roof RGB8 mipmaps")
                roof_byte_count+=image.get_data().size()
        check(roof_byte_count<=600000,"roof map source pixels plus mipmaps below 600 KB")

        check(cabin.albedo_texture!=(bridge.material_override as StandardMaterial3D).albedo_texture and cabin.albedo_texture!=roof.albedo_texture,"dedicated cabin face atlas, bridge and roof finishes")
        check(cabin.albedo_texture.get_width()==384 and cabin.albedo_texture.get_height()==128 and cabin.albedo_texture.get_image().has_mipmaps() and is_equal_approx(cabin.normal_scale,0.38) and not cabin.uv1_triplanar,"authored UV cabin finish")
        check(cabin.roughness>=0.93 and cabin.metallic<=0.11 and cabin.roughness_texture.get_image().has_mipmaps() and cabin.normal_texture.get_image().has_mipmaps(),"matte coating with shared PBR maps")
        var bridge_finish:StandardMaterial3D=bridge.material_override
        var mast_part:MeshInstance3D=m.get_node("Buque/SoporteMastil")
        var mast_finish:StandardMaterial3D=mast_part.material_override
        check(bridge_finish!=mast_finish and bridge_finish.albedo_texture==mast_finish.albedo_texture and bridge_finish.normal_texture==mast_finish.normal_texture and bridge_finish.roughness_texture==mast_finish.roughness_texture,"bridge and mast share dedicated equipment atlas without sharing mutable material")
        check(mast_finish.albedo_color.is_equal_approx(Art.STEEL.darkened(0.06)),"neutral marine mast coating")
        var radar_panel:MeshInstance3D=m.get_node("Buque/Radar/Panel")
        closed(radar_panel,64,0.0001)
        var radar_mat:=radar_panel.material_override as StandardMaterial3D
        check(radar_mat!=bridge_finish and radar_mat.albedo_color.is_equal_approx(Art.STEEL),"neutral separate radar coating")
        check(radar_mat.albedo_texture==bridge_finish.albedo_texture and radar_mat.roughness_texture==bridge_finish.roughness_texture and radar_mat.normal_texture==bridge_finish.normal_texture,"radar reuses all equipment maps")
        check(not radar_mat.uv1_triplanar and radar_mat.uv1_scale==Vector3.ONE and not radar_mat.texture_repeat and radar_mat.normal_enabled,"radar uses padded UV material")
        check(is_equal_approx(radar_mat.normal_scale,0.30) and is_equal_approx(radar_mat.roughness,0.94) and is_equal_approx(radar_mat.metallic,0.10),"certified radar material scalars")
        var radar_arrays:Array=radar_panel.mesh.surface_get_arrays(0)
        var radar_uv:PackedVector2Array=radar_arrays[Mesh.ARRAY_TEX_UV]
        var radar_normals:PackedVector3Array=radar_arrays[Mesh.ARRAY_NORMAL]
        var radar_tangents:PackedFloat32Array=radar_arrays[Mesh.ARRAY_TANGENT]
        check(radar_uv.size()==192 and radar_normals.size()==192 and radar_tangents.size()==768,"complete radar UV basis")
        for j in range(radar_uv.size()):
            var cell:float=fposmod(radar_uv[j].x*384.0,128.0)
            check(radar_uv[j].is_finite() and cell>=3.999 and cell<=124.001 and radar_uv[j].y>=3.999/128.0 and radar_uv[j].y<=124.001/128.0,"padded radar UV coordinates")
            if j<radar_normals.size() and j*4+3<radar_tangents.size():
                var tangent:=Vector3(radar_tangents[j*4],radar_tangents[j*4+1],radar_tangents[j*4+2])
                check(tangent.is_finite() and absf(tangent.length()-1.0)<0.01 and absf(tangent.dot(radar_normals[j]))<0.01 and is_equal_approx(absf(radar_tangents[j*4+3]),1.0),"valid radar tangent basis")
        for part in [bridge,mast_part]:
            var mat:StandardMaterial3D=part.material_override
            check(mat.albedo_texture!=cabin.albedo_texture and mat.normal_texture!=cabin.normal_texture and mat.albedo_texture.get_width()==384 and mat.albedo_texture.get_height()==128 and mat.albedo_texture.get_image().has_mipmaps(),"equipment atlas distinct from cabin")
            check(not mat.uv1_triplanar and mat.normal_enabled and is_equal_approx(mat.normal_scale,0.30) and mat.roughness>=0.93 and mat.metallic<=0.11,"matte UV equipment coating")
            var arrays:Array=part.mesh.surface_get_arrays(0)
            var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
            var pos:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            var tangent:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
            check(uv.size()==pos.size() and tangent.size()==pos.size()*4,"equipment authored UV and tangents")
            var equipment_zones:Dictionary={}
            for i in range(0,uv.size(),3):
                var zone:int=int(uv[i].x*3.0)
                equipment_zones[zone]=true
                for j in range(3):
                    check(int(uv[i+j].x*3.0)==zone and uv[i+j].x>0.0 and uv[i+j].x<1.0 and uv[i+j].y>0.0 and uv[i+j].y<1.0,"equipment padded atlas seam")
                check(absf((uv[i+1]-uv[i]).cross(uv[i+2]-uv[i]))>0.00000001,"equipment nondegenerate UV triangle")
            check(equipment_zones.size()==3,"three equipment face zones")
        var equipment_image:Image=bridge_finish.albedo_texture.get_image()
        check(equipment_image.get_pixel(64,64).v<equipment_image.get_pixel(49,64).v-0.08,"larger equipment welded sheets")
        var shell:MeshInstance3D=m.get_node("Buque/Superestructura")
        var shell_arrays:Array=shell.mesh.surface_get_arrays(0)
        var positions:PackedVector3Array=shell_arrays[Mesh.ARRAY_VERTEX]
        var uvs:PackedVector2Array=shell_arrays[Mesh.ARRAY_TEX_UV]
        var tangents:PackedFloat32Array=shell_arrays[Mesh.ARRAY_TANGENT]
        check(positions.size()==uvs.size() and tangents.size()==positions.size()*4,"actual shell UV and tangent inventory")
        var zones:Dictionary={}
        for i in range(0,uvs.size(),3):
            var zone:int=int(uvs[i].x*3.0)
            zones[zone]=true
            for j in range(3):
                var uv:Vector2=uvs[i+j]
                check(int(uv.x*3.0)==zone and uv.x>0.0 and uv.x<1.0 and uv.y>0.0 and uv.y<1.0,"padded atlas zone and no face seam crossing")
            check(absf((uvs[i+1]-uvs[i]).cross(uvs[i+2]-uvs[i]))>0.00000001,"nondegenerate shell UV triangle")
        check(zones.size()==3,"three actual shell face zones")
        var cabin_image:Image=cabin.albedo_texture.get_image()
        var cabin_rough:Image=cabin.roughness_texture.get_image()
        check(cabin_image.get_pixel(34,64).v<cabin_image.get_pixel(49,64).v-0.08 and cabin_rough.get_pixel(34,64).v>cabin_rough.get_pixel(49,64).v+0.06,"physical weld UV albedo and roughness contrast")
        var vent:StandardMaterial3D=(m.get_node("Buque/Respiradero_-1_0") as MeshInstance3D).material_override
        var door:StandardMaterial3D=(m.get_node("Buque/AcabadoSuperestructuraV110/PuertaServicioPopa_-1") as MeshInstance3D).material_override
        for material in [vent,door]:
            check(material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and material.normal_enabled and material.normal_texture!=null and material.albedo_texture!=null and not material.uv1_triplanar,"opaque service relief uses actual face UV")
            check(material.albedo_texture.get_width()==192 and material.albedo_texture.get_height()==128 and material.albedo_texture.get_image().has_mipmaps() and material.normal_texture.get_image().has_mipmaps(),"shared mipmapped service atlas")
        var vent_image:Image=vent.albedo_texture.get_image()
        var door_image:Image=door.albedo_texture.get_image()
        check(vent_image.get_pixel(32,13).v<vent_image.get_pixel(32,18).v-0.15,"dark louver recess versus raised lip")
        check(door_image.get_pixel(8,32).v<door_image.get_pixel(20,32).v-0.10,"service door distinct perimeter seam")
        check(vent_image.get_pixel(32,13)==vent_image.get_pixel(96,13) and door_image.get_pixel(8,32)==door_image.get_pixel(72,96),"atlas tiles match exactly")
        var normal:Image=vent.normal_texture.get_image()
        check(normal.get_pixel(32,11)!=normal.get_pixel(32,18) and vent.normal_texture!=door.normal_texture,"distinct authored normal maps")
        for side in [-1,1]:
            for i in range(3):
                check((m.get_node("Buque/Respiradero_%d_%d"%[side,i]) as MeshInstance3D).material_override==vent,"six vents share finish")
            check((m.get_node("Buque/AcabadoSuperestructuraV110/PuertaServicioPopa_%d"%side) as MeshInstance3D).material_override==door,"two service doors share finish")
        var hatch:MeshInstance3D=m.get_node("Buque/TapaTecho")
        var frame:MeshInstance3D=m.get_node("Buque/MarcoTecho")
        closed(hatch,28,0.0001)
        check(hatch.position.y+hatch.get_aabb().position.y<frame.position.y+frame.get_aabb().end.y,"hatch physically seated on frame")
        for side in [-1,1]:
            var hinge:MeshInstance3D=m.get_node("Buque/BisagraTecho_%d"%side)
            closed(hinge,12,0.000001)
            var hb:AABB=hinge.get_aabb()
            var zb:float=hinge.position.z+hb.position.z
            var ze:float=hinge.position.z+hb.end.z
            check(zb<hatch.position.z+hatch.get_aabb().end.z and ze>hatch.position.z+hatch.get_aabb().end.z,"hinge crosses hatch seam")
            check(hinge.position.y+hb.position.y<frame.position.y+frame.get_aabb().end.y,"hinge seated on roof frame")
        check(glazing.albedo_texture.get_width()==192 and glazing.albedo_texture.get_height()==128 and glazing.albedo_texture.get_image().has_mipmaps() and glazing.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque authored glazing")
        var image:Image=glazing.albedo_texture.get_image()
        check(image.get_pixel(32,12).v>image.get_pixel(32,52).v and image.get_pixel(0,12).v<image.get_pixel(32,12).v,"glazing upper reflection and dark frame")
        check(glazing==(m.get_node("Buque/CristalLateral_1") as MeshInstance3D).material_override,"shared glass per vessel")
        # Check actual closed frame boxes, including mating faces and
        # original glazing coverage, not only the configured dimensions.
        var window_corners:int=0
        for group in ["Frente","Lateral"]:
            var windows:Array=[-1,0,1] if group=="Frente" else [-1,1]
            for window in windows:
                var pane_name:String="Ventana_%d"%window if group=="Frente" else "CristalLateral_%d"%window
                var pane:MeshInstance3D=m.get_node("Buque/"+pane_name)
                var pane_bounds:AABB=pane.get_aabb()
                pane_bounds.position+=pane.position
                for edge in [-1,1]:
                    var vertical:MeshInstance3D=m.get_node("Buque/Marco%sV_%d_%d"%[group,window,edge])
                    var vbox:AABB=vertical.get_aabb()
                    vbox.position+=vertical.position
                    closed(vertical,12,0.000001)
                    check(is_equal_approx(vbox.size.y,0.092),"window jamb trimmed only within outer frame")
                    var axis:int=0 if group=="Frente" else 2
                    var depth_axis:int=2 if group=="Frente" else 0
                    check(minf(vbox.end[axis],pane_bounds.end[axis])-maxf(vbox.position[axis],pane_bounds.position[axis])>0.005,"jamb overlaps opaque glazing edge")
                    check(minf(vbox.end[depth_axis],pane_bounds.end[depth_axis])-maxf(vbox.position[depth_axis],pane_bounds.position[depth_axis])>0.0,"jamb remains physically seated on glazing")
                    for horizontal_edge in [-1,1]:
                        var horizontal:MeshInstance3D=m.get_node("Buque/Marco%sH_%d_%d"%[group,window,horizontal_edge])
                        var hbox:AABB=horizontal.get_aabb()
                        hbox.position+=horizontal.position
                        var joint:float=minf(vbox.end.y,hbox.end.y)-maxf(vbox.position.y,hbox.position.y)
                        check(absf(joint)<0.000001,"window frame butt joint without gap or overlapping face")
                        check(vbox.position[axis]>=hbox.position[axis]-0.000001 and vbox.end[axis]<=hbox.end[axis]+0.000001,"window original outer frame width")
                        check(absf(vbox.position[depth_axis]-hbox.position[depth_axis]-0.0002)<0.000001 and absf(hbox.end[depth_axis]-vbox.end[depth_axis]-0.0002)<0.000001,"window jamb recess prevents coincident static-batch edges")
                        check(absf(horizontal.position.y-0.95-0.052*float(horizontal_edge))<0.000001 and absf(hbox.size.y-0.012)<0.000001,"window original horizontal envelope")
                        check(vertical.material_override==horizontal.material_override,"window consistent material across joints")
                        window_corners+=1
        check(window_corners==20,"all twenty inspection frame corners verified")

    else:
        check(glazing.albedo_texture==null and glazing.albedo_color==Art.GLASS,"tactical glass unchanged")
        var tactical_radar:StandardMaterial3D=(m.get_node("Buque/Radar/Panel") as MeshInstance3D).material_override
        check(tactical_radar.albedo_texture==null and tactical_radar.roughness_texture==null and not tactical_radar.normal_enabled,"tactical radar unchanged")
        for side in [-1,1]:
            var tactical_housing:StandardMaterial3D=(m.get_node("Buque/CajonServicio_%d"%side) as MeshInstance3D).material_override
            check(tactical_housing.albedo_texture==null and tactical_housing.roughness_texture==null and not tactical_housing.normal_enabled,"tactical housing unchanged")
        check((bridge.material_override as StandardMaterial3D).albedo_texture==null and (m.get_node("Buque/SoporteMastil") as MeshInstance3D).material_override.albedo_texture==null,"tactical bridge and mast materials unchanged")
        if lod==8:
            var vent:StandardMaterial3D=(m.get_node("Buque/Respiradero_-1_0") as MeshInstance3D).material_override
            check(vent.albedo_texture==null and not vent.normal_enabled,"tactical vents unchanged")
    check(not m.has_node("Buque/BordaContinuaV17") and not m.has_node("Buque/CubiertaContinuaV17"),"no overlapping hull skins")
    if lod>=13:
        check(hull.mesh.get_surface_count()==3 and hull.material_override==null and steel_mat.vertex_color_use_as_albedo,"single closed hull with two real material surfaces")
        check(steel_mat.albedo_color.is_equal_approx(Art.STEEL.lightened(0.25).lerp(color,0.55)),"integrated faction coating")
        var aft_deck:MeshInstance3D=m.get_node("Buque/CubiertaPopa")
        var deck_image:Image=deck_mat.albedo_texture.get_image()
        check(deck_image.get_pixel(64,12).v<deck_image.get_pixel(56,12).v,"authored deck tile seam")
        var housing_left:MeshInstance3D=m.get_node("Buque/CajonServicio_-1")
        var housing_right:MeshInstance3D=m.get_node("Buque/CajonServicio_1")
        var housing_mat:=housing_left.material_override as StandardMaterial3D
        var housing_equipment:StandardMaterial3D=(m.get_node("Buque/Puente") as MeshInstance3D).material_override
        var housing_grille:StandardMaterial3D=(m.get_node("Buque/AcabadoNavalV16/RejillaServicio_-1_0") as MeshInstance3D).material_override
        check(housing_left.mesh==housing_right.mesh and housing_mat==housing_right.material_override and housing_mat!=housing_grille and housing_mat!=housing_equipment,"shared pair UV resource, isolated model-local coating")
        check(housing_mat.albedo_color==housing_grille.albedo_color and housing_mat.albedo_texture==housing_equipment.albedo_texture and housing_mat.roughness_texture==housing_equipment.roughness_texture and housing_mat.normal_texture==housing_equipment.normal_texture,"original tint and existing equipment maps")
        check(not housing_mat.uv1_triplanar and housing_mat.uv1_scale==Vector3.ONE and not housing_mat.texture_repeat and housing_mat.normal_enabled,"housing padded UV finish")
        check(is_equal_approx(housing_mat.roughness,0.94) and is_equal_approx(housing_mat.metallic,0.10) and is_equal_approx(housing_mat.normal_scale,0.30),"exact diagnosed material values")
        var housing_arrays:Array=housing_left.mesh.surface_get_arrays(0)
        var housing_uv:PackedVector2Array=housing_arrays[Mesh.ARRAY_TEX_UV]
        var housing_normals:PackedVector3Array=housing_arrays[Mesh.ARRAY_NORMAL]
        var housing_tangents:PackedFloat32Array=housing_arrays[Mesh.ARRAY_TANGENT]
        check(housing_uv.size()==180 and housing_normals.size()==180 and housing_tangents.size()==720,"complete housing UV basis")
        for j in range(housing_uv.size()):
            var cell:float=fposmod(housing_uv[j].x*384.0,128.0)
            check(housing_uv[j].is_finite() and cell>=3.999 and cell<=124.001 and housing_uv[j].y>=3.999/128.0 and housing_uv[j].y<=124.001/128.0,"padded housing UV coordinates")
            if j<housing_normals.size() and j*4+3<housing_tangents.size():
                var tangent:=Vector3(housing_tangents[j*4],housing_tangents[j*4+1],housing_tangents[j*4+2])
                check(tangent.is_finite() and absf(tangent.length()-1.0)<0.01 and absf(tangent.dot(housing_normals[j]))<0.01 and is_equal_approx(absf(housing_tangents[j*4+3]),1.0),"valid housing tangent basis")
        var shared_drain:Texture2D=null
        for side in [-1,1]:
            closed(m.get_node("Buque/CajonServicio_%d"%side),60,0.001)
            closed(m.get_node("Buque/AcabadoNavalV16/TapaServicio_%d"%side),60,0.0001)
            var drain:MeshInstance3D=m.get_node("Buque/AcabadoCubiertaV113/DrenajePopa_%d"%side)
            closed(drain,12,0.000001)
            var bounds:AABB=drain.get_aabb()
            check(drain.position.y+bounds.position.y<=aft_deck.position.y+aft_deck.get_aabb().end.y and drain.position.y+bounds.end.y>aft_deck.position.y+aft_deck.get_aabb().end.y,"drain cover intersects deck mounting plane")
            var mat:=drain.material_override as StandardMaterial3D
            check(mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_texture.get_width()==192 and mat.albedo_texture.get_image().has_mipmaps(),"opaque textured drain cover")
            if shared_drain!=null:
                check(shared_drain==mat.albedo_texture,"shared drain texture")
            shared_drain=mat.albedo_texture
            var im:Image=shared_drain.get_image()
            check(im.get_pixel(32,32).v<im.get_pixel(32,26).v,"dark slot and metal bar contrast")
        var deck_surface:StandardMaterial3D=hull.get_surface_override_material(1) as StandardMaterial3D
        check(deck_surface==deck_mat and deck_surface!=steel_mat and deck_surface.albedo_color==Art.DECK and deck_surface.roughness>0.85 and deck_surface.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"neutral matte deck not tinted by hull faction")
        check(deck_surface.normal_enabled and deck_surface.normal_texture!=null and deck_surface.normal_texture!=steel_mat.normal_texture and deck_surface.normal_texture.get_image().has_mipmaps(),"independent anti-slip normal map")
        var lower_finish:=hull.get_surface_override_material(2) as StandardMaterial3D
        check(lower_finish!=null and lower_finish!=steel_mat and lower_finish.albedo_color==Color("#47555e") and lower_finish.normal_texture!=steel_mat.normal_texture and lower_finish.normal_texture!=null and lower_finish.albedo_texture!=steel_mat.albedo_texture and lower_finish.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"neutral underwater paint with shared microrelief")
        var has_sheer:bool=false
        var top_bow:float=0.0
        var bottom_bow:float=0.0
        var smooth_normals:Dictionary={}
        var strip_counts:Array[int]=[4,1,5]
        var continuity_checks:int=0
        for surface in range(3):
            var colours:PackedColorArray=hull.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
            var vertices:PackedVector3Array=hull.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=hull.mesh.surface_get_arrays(surface)[Mesh.ARRAY_NORMAL]
            var uv:PackedVector2Array=hull.mesh.surface_get_arrays(surface)[Mesh.ARRAY_TEX_UV]
            var tangents:PackedFloat32Array=hull.mesh.surface_get_arrays(surface)[Mesh.ARRAY_TANGENT]
            check(normals.size()==colours.size() and vertices.size()==colours.size() and uv.size()==vertices.size() and tangents.size()==vertices.size()*4,"authored hull UV and tangent arrays")
            for j in range(uv.size()):
                var q:Vector2=uv[j]
                var tangent:=Vector3(tangents[j*4],tangents[j*4+1],tangents[j*4+2])
                check(q.is_finite() and q.x>=-0.001 and q.x<=1.001 and q.y>=-0.001 and q.y<=1.001,"bounded hull UV")
                check(tangent.is_finite() and absf(tangent.length()-1.0)<0.01 and absf(tangent.dot(normals[j]))<0.01 and is_equal_approx(absf(tangents[j*4+3]),1.0),"valid orthogonal tangent basis")
            check(vertices.size()==[246,54,300][surface],"exact three-surface partition without duplicated faces")
            var bands:int=strip_counts[surface]
            for j in range(9*bands*6):
                # Same longitudinal strip and same station must have the
                # same authored normal across both neighbouring triangles.
                var strip:int=int(j/6)%bands
                var v:Vector3=vertices[j]
                var id:String="%d/%d/%s"%[surface,strip,str(v.snapped(Vector3.ONE*0.00001))]
                if smooth_normals.has(id):
                    continuity_checks+=1
                    check((smooth_normals[id] as Vector3).dot(normals[j])>0.99999,"continuous same-strip hull normals")
                else:
                    smooth_normals[id]=normals[j]
            for j in range(0,vertices.size(),3):
                var face:Vector3=(vertices[j+2]-vertices[j]).cross(vertices[j+1]-vertices[j]).normalized()
                for k in range(3):
                    check(face.dot(normals[j+k])>0.05,"authored hull normal faces outside")
            for i in range(colours.size()):
                if surface==0:
                    has_sheer=has_sheer or colours[i].is_equal_approx(Color.WHITE)
                elif surface==1:
                    check(colours[i].is_equal_approx(Color("#869398")) and vertices[i].y>=0.439 and vertices[i].y<=0.481,"only real top deck strip in deck material")
                else:
                    check(vertices[i].y<0.34,"underwater surface remains below upper sheer")
                if vertices[i].y>0.47:
                    top_bow=minf(top_bow,vertices[i].z)
                if vertices[i].y<0.18:
                    bottom_bow=minf(bottom_bow,vertices[i].z)
                check(normals[i].is_finite() and absf(normals[i].length()-1.0)<0.001,"unit hull normal")
        check(has_sheer,"upper sheer vertex finish")
        check(continuity_checks>=250,"longitudinal normal continuity checked across real shared vertices")
        var plating:Image=steel_mat.albedo_texture.get_image()
        var roughness:Image=steel_mat.roughness_texture.get_image()
        check(plating.get_pixel(48,12).r<plating.get_pixel(56,12).r and roughness.get_pixel(48,12).r>roughness.get_pixel(56,12).r,"visible plate weld and independent roughness seam")
        check(lower_finish.albedo_texture.get_image().get_pixel(60,100).r<plating.get_pixel(60,100).r,"lower coating wear distinct from topsides")
        check(top_bow<-1.83 and bottom_bow>-1.68 and bottom_bow-top_bow>0.15,"actual raked stem, not vertical bow")
        var details:Node3D=m.get_node("Buque/AcabadoCubiertaV113")
        var parts:Array[MeshInstance3D]=[]
        meshes(details,parts)
        # Seven authored fittings per flank, including the two V1.26 drains.
        # Verify names as well as count so duplicates cannot mask missing parts.
        var expected_fittings:Array[String]=[]
        for side in [-1,1]:
            for i in range(2):
                expected_fittings.append("PieProa_%d_%d"%[side,i])
            for prefix in ["PasamanosProa","FranjaAntideslizante","DrenajePopa","MarcoEscotilla","MarcoEscotillaExtremo"]:
                expected_fittings.append("%s_%d"%[prefix,side])
        var actual_fittings:Array[String]=[]
        for part in parts:
            actual_fittings.append(str(details.get_path_to(part)))
            closed(part,12,0.000000001)
        actual_fittings.sort()
        expected_fittings.sort()
        check(actual_fittings==expected_fittings and parts.size()==14,"exact physical deck fitting inventory")
        for side in [-1,1]:
            var rail:MeshInstance3D=details.get_node("PasamanosProa_%d"%side)
            for i in range(2):
                var foot:MeshInstance3D=details.get_node("PieProa_%d_%d"%[side,i])
                check(foot.position.y+foot.get_aabb().position.y<=0.475 and foot.position.y+foot.get_aabb().end.y>=rail.position.y+rail.get_aabb().position.y,"foredeck rail connected")
                var foot_bounds:AABB=foot.get_aabb()
                foot_bounds.position+=foot.position
                var rail_bounds:AABB=rail.get_aabb()
                rail_bounds.position+=rail.position
                check(absf(foot_bounds.position.x-rail_bounds.position.x-0.0002)<0.000001 and absf(rail_bounds.end.x-foot_bounds.end.x-0.0002)<0.000001,"rail post side planes recessed")
                check(foot_bounds.intersects(rail_bounds),"rail post remains physically seated")
                check(absf(foot_bounds.position.y-0.4745)<0.000001 and absf(foot_bounds.end.y-0.5395)<0.000001,"rail post original height and base")
            var end_bar:MeshInstance3D=details.get_node("MarcoEscotillaExtremo_%d"%side)
            var end_bounds:AABB=end_bar.get_aabb()
            end_bounds.position+=end_bar.position
            check(end_bounds.size.is_equal_approx(Vector3(0.235,0.0136,0.018)),"hatch end bar footprint preserved")
            for edge in [-1,1]:
                var side_bar:MeshInstance3D=details.get_node("MarcoEscotilla_%d"%edge)
                var side_bounds:AABB=side_bar.get_aabb()
                side_bounds.position+=side_bar.position
                check(end_bounds.intersects(side_bounds),"hatch corner remains physically seated")
                check(absf(end_bounds.position.y-side_bounds.position.y-0.0002)<0.000001 and absf(side_bounds.end.y-end_bounds.end.y-0.0002)<0.000001,"hatch coplanar faces eliminated")

    else:
        check(hull.mesh.get_surface_count()==1 and not m.has_node("Buque/AcabadoCubiertaV113") and not steel_mat.normal_enabled and not deck_mat.normal_enabled,"tactical hull and material unchanged")
    var band:MeshInstance3D=m.get_node("Buque/PanelFaccion_1") as MeshInstance3D
    check((band.material_override as StandardMaterial3D).albedo_color.is_equal_approx(color),"exact eight faction hull swatch")
    var structure:MeshInstance3D=m.get_node("Buque/Superestructura") as MeshInstance3D
    var source_stack:=CylinderMesh.new()
    source_stack.bottom_radius=0.087
    source_stack.top_radius=0.087*0.85
    source_stack.height=0.24
    source_stack.radial_segments=8
    source_stack.rings=0
    var source_arrays:Array=source_stack.surface_get_arrays(0)
    for side in [-1,1]:
        var exhaust:MeshInstance3D=m.get_node("Buque/Escape_%d"%side) as MeshInstance3D
        check(exhaust.position.y+exhaust.get_aabb().position.y<=structure.position.y+structure.get_aabb().end.y,"exhaust contacts superstructure")
        var stack_mat:StandardMaterial3D=exhaust.material_override
        var stack_arrays:Array=exhaust.mesh.surface_get_arrays(0)
        check(stack_arrays[Mesh.ARRAY_VERTEX]==source_arrays[Mesh.ARRAY_VERTEX],"exact original exhaust vertex positions")
        check(stack_arrays[Mesh.ARRAY_INDEX]==source_arrays[Mesh.ARRAY_INDEX],"exact original exhaust triangle indices")
        # ArrayMesh stores normals in octahedral packed form. Re-encoding
        # the already decoded CylinderMesh normals may shift quantization
        # by a few units. Measure every vector and gate the angular error,
        # never tolerate altered positions, topology or flipped normals.
        var old_normals:PackedVector3Array=source_arrays[Mesh.ARRAY_NORMAL]
        var new_normals:PackedVector3Array=stack_arrays[Mesh.ARRAY_NORMAL]
        check(old_normals.size()==new_normals.size(),"exact exhaust normal inventory")
        var max_normal_delta:float=0.0
        for i in range(mini(old_normals.size(),new_normals.size())):
            max_normal_delta=maxf(max_normal_delta,old_normals[i].distance_to(new_normals[i]))
        check(max_normal_delta<=(0.0002 if lod>=13 else 0.0),"exhaust normal encoding error <= 0.0002")
        if lod>=13 and faction==-1 and side==1:
            print("M03 EXHAUST NORMAL MAX DELTA ",max_normal_delta)
        check(exhaust.mesh.get_faces()==source_stack.get_faces(),"identical exhaust physical triangles")
        if lod>=13:
            check(exhaust.mesh is ArrayMesh and stack_mat.albedo_texture!=null and stack_mat.roughness_texture!=null and not stack_mat.uv1_triplanar and not stack_mat.normal_enabled,"inspection-only exhaust UV material")
            var albedo:Image=stack_mat.albedo_texture.get_image()
            var roughness:Image=stack_mat.roughness_texture.get_image()
            check(albedo.get_width()==192 and albedo.get_height()==128 and albedo.has_mipmaps() and roughness.has_mipmaps(),"shared mipmapped exhaust finish")
            check(albedo.get_pixel(96,83).get_luminance()>albedo.get_pixel(96,10).get_luminance()+0.03,"physical upper soot gradient")
            check(roughness.get_pixel(96,10).r>roughness.get_pixel(96,83).r+0.04,"upper soot is rougher than lower metal")
            check(stack_mat.roughness>=0.90 and stack_mat.metallic<=0.20 and stack_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"matte opaque naval exhaust")
            var positions:PackedVector3Array=stack_arrays[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=stack_arrays[Mesh.ARRAY_NORMAL]
            var uv:PackedVector2Array=stack_arrays[Mesh.ARRAY_TEX_UV]
            var side_count:int=0
            var cap_count:int=0
            var u_min:float=1.0
            var u_max:float=0.0
            check(uv.size()==positions.size(),"one exhaust UV per physical vertex")
            for i in range(uv.size()):
                check(uv[i].x>=4.0/192.0 and uv[i].x<=188.0/192.0,"padded UV horizontal range")
                if absf(normals[i].y)>0.99:
                    cap_count+=1
                    check(uv[i].y>=101.0/128.0 and uv[i].y<=124.0/128.0,"cap isolated from soot atlas")
                else:
                    side_count+=1
                    u_min=minf(u_min,uv[i].x)
                    u_max=maxf(u_max,uv[i].x)
                    check(uv[i].y>=4.0/128.0 and uv[i].y<=92.0/128.0,"cylindrical side UV region")
                    check(is_equal_approx(uv[i].y,(4.5+87.0*clampf(0.5-positions[i].y/0.24,0.0,1.0))/128.0),"top to bottom physical soot mapping")
            check(side_count>0 and cap_count>0 and u_max-u_min>0.9,"cylinder seam and caps use actual UV extent")
        else:
            check(exhaust.mesh is CylinderMesh and stack_mat.albedo_texture==null and stack_mat.roughness_texture==null,"tactical exhaust remains untouched")
    var platform:MeshInstance3D=m.get_node("Buque/PlataformaProa") as MeshInstance3D
    var turret_base:MeshInstance3D=m.get_node("Buque/TorreProa/Base") as MeshInstance3D
    check(turret_base.position.y+turret_base.get_aabb().position.y+(turret_base.get_parent() as Node3D).position.y<=platform.position.y+platform.get_aabb().end.y,"forward turret contacts deck")
    var mast:MeshInstance3D=m.get_node("Buque/SoporteMastil") as MeshInstance3D
    var axle:MeshInstance3D=m.get_node("Buque/Radar/Eje") as MeshInstance3D
    check(mast.position.y+mast.get_aabb().position.y<=structure.position.y+structure.get_aabb().end.y,"mast seated on structure")
    if lod>=13:
        var mast_faces:PackedVector3Array=mast.mesh.get_faces()
        var lower:float=0.0
        var upper:float=0.0
        for point in mast_faces:
            if point.y<-0.20:
                lower=maxf(lower,absf(point.x))
            if point.y>0.30:
                upper=maxf(upper,absf(point.x))
        check(lower>0.13 and upper<0.09 and upper<lower,"real tapered mast, not rectangular box")
    var mast_top:float=mast.position.y+mast.get_aabb().end.y
    var axle_bottom:float=axle.position.y+axle.get_aabb().position.y+(axle.get_parent() as Node3D).position.y
    check(axle_bottom<=mast_top and axle_bottom>=mast_top-0.03,"radar axle physically meets mast")
    if lod>=13:
        var fasteners:int=0
        for item in m.get_node("Buque").get_children():
            if str(item.name).begins_with("Fijacion_"):
                fasteners+=1
        check(fasteners==24,"24 fitted inspection hull fasteners")
        for side in [-1,1]:
            for i in range(3):
                for end in [-1,1]:
                    for edge in [-1,1]:
                        var bolt:MeshInstance3D=m.get_node("Buque/Fijacion_%d_%d_%d_%d"%[side,i,end,edge]) as MeshInstance3D
                        var p:Vector3=bolt.position
                        var hull_x:float=0.62+(p.z+0.77)*(0.67-0.62)/(0.58+0.77)
                        check(is_equal_approx(float(side)*p.x-hull_x,0.011),"fastener centered on hull panel")
        var antenna:MeshInstance3D=m.get_node("Buque/Antena") as MeshInstance3D
        var mount:MeshInstance3D=m.get_node("Buque/BaseAntena") as MeshInstance3D
        check(antenna.position.y+antenna.get_aabb().position.y<=mount.position.y+mount.get_aabb().end.y,"antenna meets support")
        check(absf(antenna.position.x-mount.position.x)<0.001 and absf(antenna.position.z-mount.position.z)<0.001,"antenna centered on support")
    for n in list:
        if n.mesh!=null:
            resources[n.mesh.get_instance_id()]=true
            instances+=1
    if lod>=13:
        for label in ["DanoModeradoV111","DanoCriticoV111"]:
            var damage_parts:Array[MeshInstance3D]=[]
            meshes(m.get_node("Buque/Dano/"+label),damage_parts)
            check(damage_parts.size()==6,"six closed replacement pieces "+label)
            for part in damage_parts:
                closed(part,part.mesh.get_faces().size()/3,0.000000001)
    else:
        check(not m.has_node("Buque/Dano/DanoModeradoV111") and not m.has_node("Buque/Dano/DanoCriticoV111"),"inspection damage absent from tactical LOD")
    var original:=counts(m,list)
    check(original.x>0 and original.y>0 and original.z>0 and original.w>0,"positive allocation")
    for stage in range(5):
        check(Art.set_damage(m,stage,1.0 if stage==4 else 0.0),"damage accepted")
        var c:=counts(m,list)
        check(c.x==original.x and c.y==original.y,"damage allocates no geometry")
        check((m.get_node("Buque/Dano/Marcas") as Node3D).visible==(stage>=1),"scar stage")
        check((m.get_node("Buque/Dano/Fuego") as Node3D).visible==(stage in [2,3]),"fire stage")
        check((m.get_node("Buque/Dano/Humo") as Node3D).visible==(stage in [2,3]),"smoke stage")
        check((m.get_node("Buque/Dano/Restos") as Node3D).visible==(stage>=3),"debris stage")
        if lod>=13:
            check((m.get_node("Buque/Dano/DanoModeradoV111") as Node3D).visible==(stage>=2) and (m.get_node("Buque/Dano/DanoCriticoV111") as Node3D).visible==(stage>=3),"progressive physical replacements")
            for label in ["PanelCasco_-1_1","JuntaCasco_-1_1"]:
                check((m.get_node("Buque/"+label) as Node3D).visible==(stage<2),"pristine panel removed only when damaged")
            for end in [-1,1]:
                for edge in [-1,1]:
                    check((m.get_node("Buque/Fijacion_-1_1_%d_%d"%[end,edge]) as Node3D).visible==(stage<2),"fastener follows damaged panel")
            for label in ["PasamanosPopa_-1","TravesanoPopa_-1","PostePopa_-1_1"]:
                check((m.get_node("Buque/AcabadoNavalV16/"+label) as Node3D).visible==(stage<3),"intact rail replaced only at critical damage")
        check(c.z==0 if stage==4 else c.z>=original.z,"sunk or live mesh visibility")
        workload.append({"faction":faction,"lod":lod,"damage":stage,"allocated_meshes":c.x,"allocated_triangles":c.y,"visible_meshes":c.z,"visible_triangles":c.w})
    check(not Art.pose(m,"move",0.5) and not Art.pose_impact(m,"bullet",0.1),"sunk action rejected")
    check(Art.set_damage(m,0),"repair accepted")
    check(counts(m,list)==original,"repair restores exact budget")
    check(Art.pose(m,"move",0.25) and (m.get_node("Estela") as Node3D).visible,"wake animates")
    check(Art.pose(m,"attack",0.25) and (m.get_node("Buque/TorreProa/DestelloProa") as Node3D).visible,"attack flash visible")
    if lod>=13:
        check(absf((m.get_node("Buque/TorreProa") as Node3D).rotation.y)>0.1,"finished turret retains live pivot")
        check(absf((m.get_node("Buque/Radar") as Node3D).rotation.y)>0.1,"finished radar retains live pivot")
    check(Art.pose(m,"idle",0.0) and not (m.get_node("Estela") as Node3D).visible and not (m.get_node("Buque/TorreProa/DestelloProa") as Node3D).visible,"idle clears effects")
    check(Art.pose_impact(m,"bullet",0.1) and (m.get_node("Buque/Impacto") as Node3D).visible,"bullet visual")
    check(Art.pose_impact(m,"explosive",0.25) and (m.get_node("Buque/Impacto/Onda") as Node3D).visible,"explosive visual")
    if lod>=13:
        var hit:Node3D=m.get_node("Buque/Impacto")
        var flash:MeshInstance3D=hit.get_node("Destello")
        var wave:MeshInstance3D=hit.get_node("Onda")
        var cloud:MeshInstance3D=hit.get_node("NubeImpacto")
        var sparks:Node3D=hit.get_node("FragmentosV115")
        check(wave.visible and cloud.visible and sparks.visible,"explosive distinct wave cloud and fragments")
        var wave_material:=wave.material_override as StandardMaterial3D
        var flash_material:=flash.material_override as StandardMaterial3D
        check(wave_material.albedo_texture!=flash_material.albedo_texture and wave_material.albedo_texture.get_image().has_mipmaps(),"wave independent soft texture")
        check(wave_material.albedo_texture.get_image().get_pixel(48,48).a==0.0 and flash_material.albedo_texture.get_image().get_pixel(48,48).a>0.85,"annular wave and bright flash core")
        var spark:MeshInstance3D=sparks.get_child(0)
        var first_position:Vector3=spark.position
        var lobes:Node3D=hit.get_node("NubesExplosionV117")
        var lobe:MeshInstance3D=lobes.get_child(2)
        var first_lobe:Vector3=lobe.position
        var blast:Texture2D=flash_material.albedo_texture
        check(lobes.visible and lobes.get_child_count()==3 and blast.get_width()==128 and blast.get_image().has_mipmaps(),"layered explosion and independent fireball texture")
        check(Art.pose_impact(m,"explosive",0.50) and spark.position!=first_position and lobe.position!=first_lobe,"transient fragments and smoke expand")
        check(Art.pose_impact(m,"bullet",0.10) and flash_material.albedo_texture!=blast and not lobes.visible,"bullet has distinct texture and no blast lobes")
        check(Art.pose_impact(m,"bullet",0.10) and not wave.visible and not cloud.visible and sparks.visible,"bullet never inherits explosive FX")
        check(Art.pose_impact(m,"explosive",0.25) and spark.position==first_position and lobe.position==first_lobe and flash_material.albedo_texture==blast,"impact deterministic repeat")
        Art.set_damage(m,0)
        check(not hit.visible and not wave.visible and not cloud.visible and not sparks.visible and spark.position==Vector3.ZERO and not lobes.visible and lobe.position==Vector3.ZERO and flash_material.albedo_texture!=blast,"repair resets transient FX")
    check(Art.pose_impact(m,"explosive",1.0) and not (m.get_node("Buque/Impacto") as Node3D).visible,"impact expires")
    check(not Art.set_damage(m,5) and not Art.pose(m,"unknown",0.5) and not Art.pose_impact(m,"unknown",0.5),"invalid action rejected")
    m.free()
    return original.y

func frame(view:SubViewport,folder:String,label:String,allow_empty:bool=false)->Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty() and image.get_size()==Vector2i(900,650),"real framebuffer "+label)
    if image==null or image.is_empty():
        return Image.new()
    var bg:Color=image.get_pixel(0,0)
    var foreground:int=0
    var clipped:bool=false
    for y in range(0,650,5):
        for x in range(0,900,5):
            var p:Color=image.get_pixel(x,y)
            if absf(p.r-bg.r)+absf(p.g-bg.g)+absf(p.b-bg.b)>0.06:
                foreground+=1
                if x<10 or y<10 or x>=890 or y>=640:
                    clipped=true
            check(p.a>0.99,"opaque framebuffer "+label)
    check(foreground==0 if allow_empty else (foreground>300 and not clipped),"nonempty framed or sunk "+label)
    check(image.save_png(folder+"/"+label+".png")==OK,"saved render "+label)
    return image

func different(a:Image,b:Image)->bool:
    if a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
        return false
    var n:int=0
    for y in range(0,650,3):
        for x in range(0,900,3):
            var p:Color=a.get_pixel(x,y)
            var q:Color=b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>0.05:
                n+=1
    return n>8

# Intersect the assembled turret, not just the isolated cup. The first
# hit proves that the dark floor is not hidden by a barrel or collar cap.
func muzzle_ray(turret:Node3D,offset:Vector2)->Dictionary:
    var parts:Array[MeshInstance3D]=[]
    meshes(turret,parts)
    var origin:=Vector3(offset.x,0.15+offset.y,-0.60)
    var direction:=Vector3(0.0,0.0,1.0)
    var closest:float=INF
    var hit_name:String=""
    var to_turret:Transform3D=turret.global_transform.affine_inverse()
    for part in parts:
        if not part.is_visible_in_tree():
            continue
        var transform:Transform3D=to_turret*part.global_transform
        var faces:PackedVector3Array=part.mesh.get_faces()
        for i in range(0,faces.size(),3):
            var hit:Variant=Geometry3D.ray_intersects_triangle(origin,direction,transform*faces[i],transform*faces[i+1],transform*faces[i+2])
            if hit is Vector3:
                var distance:float=(hit as Vector3).z-origin.z
                if distance>=0.0 and distance<closest:
                    closest=distance
                    hit_name=str(part.name)
    return {"part":hit_name,"z":origin.z+closest}

func muzzle_closeup(view:SubViewport,cam:Camera3D,model:Node3D)->void:
    var turret:Node3D=model.get_node("Buque/TorreProa")
    var center:Dictionary=muzzle_ray(turret,Vector2.ZERO)
    check(center["part"]=="Boca" and absf(float(center["z"])+0.326)<0.0001,"assembled muzzle center ray reaches recessed floor")
    # Test four directions inside the aperture and on the exposed rim.
    # All positions are in the existing animated turret's local space.
    for offset in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
        var inner:Dictionary=muzzle_ray(turret,offset*0.009)
        var outer:Dictionary=muzzle_ray(turret,offset*0.021)
        check(inner["part"]=="Boca" and absf(float(inner["z"])+0.326)<0.0001,"clear recessed opening across four quadrants")
        check(outer["part"]=="Boca" and absf(float(outer["z"])+0.336)<0.0001,"exposed continuous rim across four quadrants")
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-muzzle-closeup")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"muzzle closeup folder")
    var focus:Vector3=turret.to_global(Vector3(0.0,0.15,-0.330))
    cam.size=0.18
    cam.near=0.01
    var hashes:Array[String]=[]
    var angles:Array[Vector3]=[Vector3(0.0,0.0,-0.28),Vector3(0.18,0.08,-0.28),Vector3(-0.18,0.08,-0.28)]
    for i in range(angles.size()):
        cam.position=focus+turret.global_transform.basis*angles[i]
        cam.look_at(focus)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty() and image.get_size()==Vector2i(900,650),"real closeup framebuffer")
        if image==null or image.is_empty():
            continue
        var pixels:Dictionary={}
        for y in range(0,650,7):
            for x in range(0,900,7):
                var color:Color=image.get_pixel(x,y)
                check(color.a>0.99,"opaque closeup framebuffer")
                pixels[color.to_rgba32()]=true
        check(pixels.size()>16,"nonuniform closeup lighting and geometry")
        var bytes:PackedByteArray=image.get_data()
        var hash:=HashingContext.new()
        hash.start(HashingContext.HASH_SHA256)
        hash.update(bytes)
        var digest:String=hash.finish().hex_encode()
        check(not digest in hashes,"distinct closeup camera angles")
        hashes.append(digest)
        check(image.save_png(folder+"/muzzle_%d.png"%i)==OK,"save actual muzzle closeup")
    check(hashes.size()==3,"three actual macro rasters")
    if failures==0:
        print("PASS M03 V1.39 muzzle: assembled depth rays, four rim quadrants and three actual macro rasters")

func _run()->void:
    for faction in range(-1,8):
        var low:int=variant(faction,6)
        var mid:int=variant(faction,8)
        var high:int=variant(faction,13)
        check(low==1332 and mid==1532 and high==6496,"exact tactical and optimized deck inspection allocations")
    check(workload.size()==135 and resources.size()*3<instances,"135 states and immutable mesh reuse")
    var first:Node3D=Art.build(0,13)
    var second:Node3D=Art.build(1,13)
    var a:MeshInstance3D=first.get_node("Buque/Casco") as MeshInstance3D
    var b:MeshInstance3D=second.get_node("Buque/Casco") as MeshInstance3D
    check(a.mesh==b.mesh and primary_material(a)!=primary_material(b) and a.get_surface_override_material(1)!=b.get_surface_override_material(1),"geometry shared and both instance materials isolated")
    var deck_a:=((first.get_node("Buque/CubiertaPopa") as MeshInstance3D).material_override as StandardMaterial3D)
    var deck_b:=((second.get_node("Buque/CubiertaPopa") as MeshInstance3D).material_override as StandardMaterial3D)
    check(deck_a!=deck_b and deck_a.albedo_texture==deck_b.albedo_texture,"texture resource reuse without shared material state")
    var roof_a:MeshInstance3D=first.get_node("Buque/Techo")
    var roof_b:MeshInstance3D=second.get_node("Buque/Techo")
    var roof_mat_a:=roof_a.material_override as StandardMaterial3D
    var roof_mat_b:=roof_b.material_override as StandardMaterial3D
    check(roof_a.mesh==roof_b.mesh and roof_mat_a!=roof_mat_b,"roof geometry cached and mutable materials isolated")
    var radar_a:MeshInstance3D=first.get_node("Buque/Radar/Panel")
    var radar_b:MeshInstance3D=second.get_node("Buque/Radar/Panel")
    var radar_mat_a:=radar_a.material_override as StandardMaterial3D
    var radar_mat_b:=radar_b.material_override as StandardMaterial3D
    check(radar_a.mesh==radar_b.mesh and radar_mat_a!=radar_mat_b,"radar UV geometry cached, materials isolated")
    var housing_a:MeshInstance3D=first.get_node("Buque/CajonServicio_-1")
    var housing_b:MeshInstance3D=second.get_node("Buque/CajonServicio_-1")
    var housing_mat_a:=housing_a.material_override as StandardMaterial3D
    var housing_mat_b:=housing_b.material_override as StandardMaterial3D
    check(housing_a.mesh==housing_b.mesh and housing_mat_a!=housing_mat_b,"housing cached geometry and per-model material isolation")
    check(housing_mat_a.albedo_texture==housing_mat_b.albedo_texture and housing_mat_a.roughness_texture==housing_mat_b.roughness_texture and housing_mat_a.normal_texture==housing_mat_b.normal_texture,"housing shared cached maps across factions")
    check(radar_mat_a.albedo_texture==radar_mat_b.albedo_texture and radar_mat_a.roughness_texture==radar_mat_b.roughness_texture and radar_mat_a.normal_texture==radar_mat_b.normal_texture,"radar shares cached maps across factions")
    check(roof_mat_a.albedo_texture==roof_mat_b.albedo_texture and roof_mat_a.roughness_texture==roof_mat_b.roughness_texture and roof_mat_a.normal_texture==roof_mat_b.normal_texture,"three dedicated roof maps cached across factions")

    var cabin_a:StandardMaterial3D=(first.get_node("Buque/Superestructura") as MeshInstance3D).material_override
    var cabin_b:StandardMaterial3D=(second.get_node("Buque/Superestructura") as MeshInstance3D).material_override
    check(cabin_a!=cabin_b and cabin_a.albedo_texture==cabin_b.albedo_texture and cabin_a.normal_texture==cabin_b.normal_texture and cabin_a.roughness_texture==cabin_b.roughness_texture,"dedicated cabin maps reused across factions")
    var equipment_a:StandardMaterial3D=(first.get_node("Buque/Puente") as MeshInstance3D).material_override
    var equipment_b:StandardMaterial3D=(second.get_node("Buque/Puente") as MeshInstance3D).material_override
    check(equipment_a!=equipment_b and equipment_a.albedo_texture==equipment_b.albedo_texture and equipment_a.normal_texture==equipment_b.normal_texture,"equipment textures shared across factions")
    var service_a:StandardMaterial3D=(first.get_node("Buque/Respiradero_-1_0") as MeshInstance3D).material_override
    var service_b:StandardMaterial3D=(second.get_node("Buque/Respiradero_-1_0") as MeshInstance3D).material_override
    check(service_a!=service_b and service_a.albedo_texture==service_b.albedo_texture and service_a.normal_texture==service_b.normal_texture,"service atlas shared across factions, instance materials isolated")
    var stack_a:MeshInstance3D=first.get_node("Buque/Escape_1")
    var stack_b:MeshInstance3D=second.get_node("Buque/Escape_1")
    var stack_mat_a:StandardMaterial3D=stack_a.material_override
    var stack_mat_b:StandardMaterial3D=stack_b.material_override
    check(stack_a.mesh==stack_b.mesh and stack_mat_a!=stack_mat_b and stack_mat_a.albedo_texture==stack_mat_b.albedo_texture and stack_mat_a.roughness_texture==stack_mat_b.roughness_texture,"immutable exhaust UV and textures shared without material aliasing")
    check((first.get_node("Buque/Escape_-1") as MeshInstance3D).material_override==stack_mat_a,"both stacks share one model-local material")
    Art.set_damage(first,3)
    check(int(second.get_meta("m03_damage"))==0 and not (second.get_node("Buque/Dano/Humo") as Node3D).visible,"damage isolation")
    first.free()
    second.free()
    # The default model is unchanged. Optional compaction preserves
    # triangle inventory, materials and the actual damage state machine.
    for faction in range(-1,8):
        var ordinary:Node3D=Art.build(faction,13)
        var compact:Node3D=Art.build(faction,13,true)
        root.add_child(ordinary)
        root.add_child(compact)
        var original_meshes:Array[MeshInstance3D]=[]
        var compact_meshes:Array[MeshInstance3D]=[]
        meshes(ordinary,original_meshes)
        meshes(compact,compact_meshes)
        var replaced:int=int(compact.get_meta("m03_static_batch_replaced",0))
        var created:int=int(compact.get_meta("m03_static_batch_created",0))
        print("M03 COMPACT INVENTORY faction=",faction," replaced=",replaced," created=",created," net=",replaced-created)
        check(replaced-created>=20 and compact_meshes.size()==original_meshes.size()-replaced+created,"meaningful static mesh reduction")
        for part in compact_meshes:
            if part.has_meta("m03_static_batch_sources"):
                check(part.mesh.get_surface_count()==1 and part.material_override!=null and part.get_meta("m03_static_batch_sources").size()>=2,"explicit one-surface batch provenance")
                if part.material_override.get_meta("m03_batch_uv_glazing",false):
                    var arrays:Array=part.mesh.surface_get_arrays(0)
                    check(arrays[Mesh.ARRAY_TEX_UV]!=null and arrays[Mesh.ARRAY_TEX_UV].size()==arrays[Mesh.ARRAY_VERTEX].size(),"batched glass preserves source UVs")
                if part.get_parent().name=="Buque":
                    for label in part.get_meta("m03_static_batch_sources"):
                        check(not str(label).begins_with("PanelCasco_") and not str(label).begins_with("JuntaCasco_") and not str(label).begins_with("Fijacion_") and label!="Casco","damage authority excluded from direct batches")
                closed(part,part.mesh.get_faces().size()/3,0.000000001)
        for stage in range(5):
            check(Art.set_damage(ordinary,stage) and Art.set_damage(compact,stage),"compacted damage stage")
            var before:Vector4i=counts(ordinary,original_meshes)
            var after:Vector4i=counts(compact,compact_meshes)
            check(before.y==after.y and before.w==after.w and after.x<before.x and after.z<=before.z,"identical allocated and visible triangles after batching")
        check(Art.set_damage(compact,0) and Art.pose(compact,"attack",0.25) and Art.pose_impact(compact,"explosive",0.25),"compacted original animation pivots")
        ordinary.free()
        compact.free()
    var low_compact:Node3D=Art.build(0,6,true)
    check(not low_compact.has_meta("m03_static_batch_created"),"no tactical compaction")
    low_compact.free()
    var view:=SubViewport.new()
    view.size=Vector2i(900,650)
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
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
    cam.size=4.7
    view.add_child(cam)
    cam.current=true
    var model:Node3D=Art.build(0,13)
    view.add_child(model)
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-v1")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"render folder")
    var file:=FileAccess.open(folder+"/workload.json",FileAccess.WRITE)
    check(file!=null,"workload file")
    if file!=null:
        file.store_string(JSON.stringify({"revision":"1.39","states":workload,"unique_resources":resources.size(),"instances":instances},"  "))
        file.close()
    var focus:=Vector3(0,0.65,0)
    var views:Array[Image]=[]
    for i in range(4):
        var angle:float=TAU*float(i)/4.0+0.65
        cam.position=focus+Vector3(cos(angle)*4.4,3.3,sin(angle)*4.4)
        cam.look_at(focus)
        views.append(await frame(view,folder,"view_%d"%i))
    for i in range(4):
        for j in range(i+1,4):
            check(different(views[i],views[j]),"distinct orbit renders")
    cam.position=focus+Vector3(4.3,3.1,-4.3)
    cam.look_at(focus)
    var clean:Image=await frame(view,folder,"clean")
    Art.pose(model,"move",0.25)
    var moving:Image=await frame(view,folder,"move")
    check(different(clean,moving),"movement raster changes")
    Art.pose(model,"attack",0.25)
    var firing:Image=await frame(view,folder,"attack")
    check(different(clean,firing),"attack raster changes")
    Art.pose(model,"idle",0.0)
    Art.pose_impact(model,"bullet",0.10)
    var bullet:Image=await frame(view,folder,"bullet")
    check(different(clean,bullet),"bullet raster changes")
    Art.pose_impact(model,"explosive",0.25)
    var explosion:Image=await frame(view,folder,"explosion")
    check(different(bullet,explosion),"explosive raster distinct")
    var previous:Image=clean
    for stage in [1,2,3]:
        Art.set_damage(model,stage)
        Art.animate_damage(model,0.25)
        var damaged:Image=await frame(view,folder,"damage_%d"%stage)
        check(different(previous,damaged),"progressive damage raster")
        previous=damaged
    Art.set_damage(model,4,0.5)
    await frame(view,folder,"sink_half")
    Art.set_damage(model,4,1.0)
    await frame(view,folder,"sunk",true)
    Art.set_damage(model,0)
    var repaired:Image=await frame(view,folder,"repaired")
    check(not different(clean,repaired),"restored healthy raster")
    for faction in range(1,8):
        model.free()
        model=Art.build(faction,13)
        view.add_child(model)
        await frame(view,folder,"faction_%d"%faction)
    model.free()
    model=Art.build(0,13)
    view.add_child(model)
    cam.size=3.6
    cam.position=focus+Vector3(4.5,2.8,-3.0)
    cam.look_at(focus)
    await frame(view,folder,"inspection_front")
    cam.position=focus+Vector3(-4.5,2.8,3.0)
    cam.look_at(focus)
    await frame(view,folder,"inspection_aft")
    await muzzle_closeup(view,cam,model)
    view.free()
    if failures==0:
        print("PASS M03 V1.39: 27 variants, 135 states, 24 actual native renders")
    quit(0 if failures==0 else 1)
