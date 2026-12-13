extends SceneTree
const Art=preload("res://scripts/ui/M07LandingShipV1.gd")
const Finish=preload("res://scripts/ui/M07InspectionFinishV16.gd")
const Surface=preload("res://scripts/ui/M07InspectionSurfaceV16.gd")
const OUT:="res://build/qa/m07-v16-inspection/"
var failures:int=0
var rows:Array[Dictionary]=[]
var hashes:Dictionary={}
var shared_surface_maps:Dictionary={}
var shared_surface_meshes:Dictionary={}
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M07 V1.6: "+label)

func triangles(model:Node3D)->int:
    var total:int=0
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        check(part.mesh!=null and part.mesh.get_surface_count()>0,"actual mesh "+str(part.name))
        if part.mesh!=null:
            total+=int(part.mesh.get_faces().size()/3)
    return total

func closed(part:MeshInstance3D,expected:int=60)->void:
    var faces:PackedVector3Array=part.mesh.get_faces()
    check(faces.size()==expected*3,"expected triangles on "+str(part.name))
    var edges:Dictionary={}
    var volume:float=0.0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.000001,"nondegenerate "+str(part.name))
        volume+=a.dot(b.cross(c))/6.0
        for pair in [[a,b],[b,c],[c,a]]:
            var p:String=str(pair[0])
            var q:String=str(pair[1])
            var key:String=p+"|"+q if p<q else q+"|"+p
            var entry:Vector2i=edges.get(key,Vector2i.ZERO)
            entry+=Vector2i(1,1 if p<q else -1)
            edges[key]=entry
    check(volume< -0.000001,"positive outward clockwise solid volume")
    for key in edges:
        check(edges[key]==Vector2i(2,0),"closed consistently oriented edge "+str(part.name))

func hull_skin_parity(original:MeshInstance3D,candidate:MeshInstance3D)->void:
    var baseline:PackedVector3Array=original.mesh.get_faces()
    var actual:PackedVector3Array=candidate.mesh.get_faces()
    check(actual.size()==276 and actual==baseline,"exact 92-triangle hull positions and winding")
    var a:Array=original.mesh.surface_get_arrays(0)
    var b:Array=candidate.mesh.surface_get_arrays(0)
    check(a[Mesh.ARRAY_COLOR]==b[Mesh.ARRAY_COLOR],"exact hull color per vertex")
    var normals:PackedVector3Array=b[Mesh.ARRAY_NORMAL]
    check(normals.size()==276,"authored normal per vertex")
    var distinct:bool=false
    for i in range(0,actual.size(),3):
        var face:Vector3=(actual[i+2]-actual[i]).cross(actual[i+1]-actual[i]).normalized()
        for j in range(3):
            var n:Vector3=normals[i+j]
            check(n.is_finite() and is_equal_approx(n.length(),1.0) and n.dot(face)>0.75,"outward unit hull normal")
        if i<240 and (not normals[i].is_equal_approx(normals[i+1]) or not normals[i].is_equal_approx(normals[i+2])):
            distinct=true
    check(distinct,"actual longitudinal shading beyond flat triangle normals")

# Reconstruct the original uncached five-height sampling path once per
# material family. Compare all actual texture bytes and mip levels,
# not only selected relief pixels. Runs only in native QA.
func check_uncached_atlas(kind:String,mat:StandardMaterial3D)->void:
    var albedo:=Image.create(384,128,false,Image.FORMAT_RGB8)
    var roughness:=Image.create(384,128,false,Image.FORMAT_RGB8)
    var normal:=Image.create(384,128,false,Image.FORMAT_RGB8)
    for zone in range(3):
        for y in range(128):
            for x in range(128):
                var sx:int=clampi(x-4,0,119)
                var sy:int=clampi(y-4,0,119)
                var h:float=Surface._height(kind,zone,sx,sy)
                var dx:float=(Surface._height(kind,zone,clampi(sx+1,0,119),sy)-Surface._height(kind,zone,clampi(sx-1,0,119),sy))*0.5
                var dy:float=(Surface._height(kind,zone,sx,clampi(sy+1,0,119))-Surface._height(kind,zone,sx,clampi(sy-1,0,119)))*0.5
                var n:=Vector3(-dx*2.5,dy*2.5,1.0).normalized()
                var grain:float=float(posmod(sx*73+sy*151+sx*sy*17,251))/250.0
                var wear:Vector2=Surface._weather(kind,zone,sx,sy)
                var shade:float=clampf(0.955+(grain-0.5)*0.035+(h-0.5)*0.37+wear.x,0.66,1.0)
                var rough:float=clampf((0.91 if kind=="deck" else 0.82)+(grain-0.5)*0.05-(h-0.5)*0.18+wear.y,0.60,0.98)
                var target:int=zone*128+x
                albedo.set_pixel(target,y,Color(shade,shade,shade))
                roughness.set_pixel(target,y,Color(rough,rough,rough))
                normal.set_pixel(target,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5))
    var expected:Array[Image]=[albedo,roughness,normal]
    var actual:Array[Texture2D]=[mat.albedo_texture,mat.roughness_texture,mat.normal_texture]
    for i in range(3):
        expected[i].generate_mipmaps()
        var received:Image=actual[i].get_image()
        check(received!=null and received.get_format()==expected[i].get_format() and received.get_data()==expected[i].get_data(),"cached and direct actual full atlas bytes "+kind+"/"+str(i))

func check_glazing(original:Node3D,candidate:Node3D)->void:
    check(candidate.get_meta("m07_material_polish","")=="1.6-weather-glass","actual material polish applied")
    var atlas:Texture2D=null
    for label in ["CristalFrontal_0","CristalFrontal_1","CristalFrontal_2",
        "CristalLateral_-1","CristalLateral_1","CristalPopa_-1","CristalPopa_1"]:
        var base:MeshInstance3D=original.get_node("Buque/"+label)
        var pane:MeshInstance3D=candidate.get_node("Buque/"+label)
        check(base.transform==pane.transform and base.mesh.get_faces()==pane.mesh.get_faces(),"exact opaque pane geometry "+label)
        var mat:=pane.material_override as StandardMaterial3D
        check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and not mat.uv1_triplanar and mat.albedo_texture!=null,"opaque UV glazing "+label)
        if mat==null or mat.albedo_texture==null:
            continue
        if atlas==null:
            atlas=mat.albedo_texture
        check(atlas==mat.albedo_texture,"one shared glass atlas")
    if atlas==null:
        return
    var im:Image=atlas.get_image()
    check(im!=null and im.get_size()==Vector2i(384,128) and im.has_mipmaps(),"padded mipmapped glass")
    if im==null:
        return
    for zone in range(3):
        var off:int=zone*128
        check(im.get_pixel(off,60)==im.get_pixel(off+4,60) and im.get_pixel(off+127,60)==im.get_pixel(off+123,60),"glass edge padding")
        var upper:Color=im.get_pixel(off+64,36)
        var lower:Color=im.get_pixel(off+64,100)
        check(upper.get_luminance()>lower.get_luminance()+0.06,"visible vertical glazing reflection gradient")
        check(im.get_pixel(off+4,60).get_luminance()<im.get_pixel(off+64,60).get_luminance(),"darker glass perimeter")
    check(Surface._weather("hull",0,60,119).x<Surface._weather("hull",0,60,60).x,"weathered hull edge darker")
    check(Surface._weather("deck",2,60,60).y<Surface._weather("deck",2,0,60).y,"deck traffic wear roughness contrast")
    # Verify the authored low-frequency detail independently of atlas
    # reconstruction (which deliberately uses the same weather function).
    var hull_join:Vector2=Surface._plate_detail("hull",0,21,40)
    var hull_lip:Vector2=Surface._plate_detail("hull",0,19,40)
    var armor_join:Vector2=Surface._plate_detail("armor",1,39,40)
    var armor_lip:Vector2=Surface._plate_detail("armor",1,37,40)
    var deck_track:Vector2=Surface._plate_detail("deck",2,38,60)
    check(hull_join.x < -0.06 and hull_join.y>0.03 and hull_lip.x>0.02 and hull_lip.y < -0.03,"readable welded hull join and adjacent metal lip")
    check(armor_join.x < -0.06 and armor_join.y>0.03 and armor_lip.x>0.02 and armor_lip.y < -0.03,"readable superstructure join and lip")
    check(Surface._plate_detail("hull",0,30,40)==Vector2.ZERO,"unpainted hull field between joins")
    check(deck_track.x < -0.12 and deck_track.y < -0.05 and Surface._plate_detail("deck",2,60,60)==Vector2.ZERO,"broad top-deck traffic contrast with clean central field")
    var deck_perimeter:Vector2=Surface._plate_detail("deck",2,4,60)
    var deck_joint:Vector2=Surface._plate_detail("deck",2,60,30)
    var side_track:Vector2=Surface._plate_detail("deck",0,38,60)
    check(deck_perimeter.x < -0.05 and deck_perimeter.y > 0.03,"top-deck perimeter grime")
    check(deck_joint.x < -0.08 and deck_joint.y > 0.04,"transverse service plate joint")
    check(side_track.x > -0.0361 and side_track.x < -0.02,"side atlas retains restrained previous wear")
    # Check the actual quantized top-face atlas, not just the float formula.
    var deck_maps:Array[ImageTexture]=Surface._texels("deck")
    var deck_image:Image=deck_maps[0].get_image()
    var clean:float=deck_image.get_pixel(256+4+60,4+60).r
    var lane:float=deck_image.get_pixel(256+4+38,4+60).r
    check(clean-lane>0.055,"actual deck albedo retains service lane contrast")

func check_surface_finish(original:Node3D,candidate:Node3D)->void:
    check(candidate.get_meta("m07_uv_finish_candidate","")=="1.6","actual UV finish applied")
    var config:Dictionary={"CascoBiselado":"hull","BloquePopa":"armor","Puente":"armor","TechoPuente":"armor","CubiertaCarga":"deck","Rampa/Plataforma":"deck"}
    var expected:Dictionary={"CascoBiselado":Finish._hull_skin(),
        "BloquePopa":Finish._beveled(Vector3(1.35,0.47,0.92),0.075,0.025),
        "Puente":Finish._beveled(Vector3(0.88,0.37,0.63),0.045,0.018),
        "TechoPuente":Finish._beveled(Vector3(0.95,0.09,0.70),0.055,0.015)}
    for label in config:
        var part:MeshInstance3D=candidate.get_node("Buque/"+label)
        var raw:Mesh=expected.get(label,(original.get_node("Buque/"+label) as MeshInstance3D).mesh)
        check(part.mesh.get_faces()==raw.get_faces(),"exact geometry before UV "+label)
        var arrays:Array=part.mesh.surface_get_arrays(0)
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
        var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
        var tangents:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
        check(uv.size()==vertices.size() and normals.size()==vertices.size() and tangents.size()==vertices.size()*4,"complete UV normal tangent attributes "+label)
        for i in range(0,uv.size(),3):
            var zone:int=floori(uv[i].x*3.0)
            check(zone in [0,1,2],"valid atlas zone")
            check(absf((uv[i+1]-uv[i]).cross(uv[i+2]-uv[i]))>0.00000001,"nondegenerate UV triangle "+label)
            for j in range(3):
                var value:Vector2=uv[i+j]
                check(floori(value.x*3.0)==zone and value.x*384.0>=float(zone*128)+4.49 and value.x*384.0<=float(zone*128)+123.51 and value.y*128.0>=4.49 and value.y*128.0<=123.51,"UV inside padded tile "+label)
                var k:int=(i+j)*4
                var tangent:=Vector3(tangents[k],tangents[k+1],tangents[k+2])
                check(tangent.is_finite() and absf(tangent.length()-1.0)<0.01 and absf(tangent.dot(normals[i+j]))<0.02,"valid tangent frame "+label)
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        check(mat!=null and mat.albedo_texture!=null and mat.roughness_texture!=null and mat.normal_enabled and mat.normal_texture!=null and not mat.uv1_triplanar and mat.uv1_scale==Vector3.ONE and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"three actual opaque material channels "+label)
        var ids:Array[int]=[]
        for texture in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            var image:Image=texture.get_image()
            check(image!=null and image.get_size()==Vector2i(384,128) and image.has_mipmaps(),"padded mipmapped atlas "+label)
            ids.append(texture.get_instance_id())
            for zone in range(3):
                var offset:int=zone*128
                check(image.get_pixel(offset,60)==image.get_pixel(offset+4,60) and image.get_pixel(offset+127,60)==image.get_pixel(offset+123,60),"actual duplicated atlas gutters "+label)
        var normal_image:Image=mat.normal_texture.get_image()
        var min_x:float=1.0
        var max_x:float=0.0
        for y in range(4,124,3):
            for x in range(4,124,3):
                var color:Color=normal_image.get_pixel(x,y)
                min_x=minf(min_x,color.r)
                max_x=maxf(max_x,color.r)
                check(color.b>0.8,"positive encoded tangent normal")
        check(max_x-min_x>0.04,"actual normal relief variation "+label)
        var kind:String=config[label]
        if not shared_surface_maps.has(kind):
            check_uncached_atlas(kind,mat)
            shared_surface_maps[kind]=ids
        check(shared_surface_maps[kind]==ids,"shared atlas across parts and factions "+label)
        if not shared_surface_meshes.has(label):
            shared_surface_meshes[label]=part.mesh.get_instance_id()
        check(shared_surface_meshes[label]==part.mesh.get_instance_id(),"immutable mapped mesh shared across factions "+label)

# Derive fitted contact from the actual mesh bounds and transformed
# corners, not from a copied expected center. All measurements are
# in the ship or ramp's authored local coordinate system.
func bounds_in(part:MeshInstance3D,ancestor:Node3D)->AABB:
    var xf:Transform3D=ancestor.global_transform.affine_inverse()*part.global_transform
    var local:AABB=part.get_aabb()
    var result:=AABB(xf*local.get_endpoint(0),Vector3.ZERO)
    for i in range(1,8):
        result=result.expand(xf*local.get_endpoint(i))
    return result

# The native macro review showed an oversimplified radar and periodic
# smoke grain. Require mounted, sealed components on the original pivot
# and shared, soft alpha texture instead of relying on a screenshot alone.
# Use actual original lower-hull vertices to reconstruct each full-width
# side plane. This is independent of Finish.lower_width's station table.
func side_at(stations:Array,sections:Dictionary,z:float)->Vector2:
    for i in range(1,stations.size()):
        if z<=float(stations[i])+0.000001:
            var a:float=stations[i-1]
            var b:float=stations[i]
            var p:Vector2=sections[a]
            var q:Vector2=sections[b]
            return p.lerp(q,clampf(inverse_lerp(a,b,z),0.0,1.0))
    return sections[stations[-1]]

func check_lower_hull_details(candidate:Node3D)->void:
    var ship:Node3D=candidate.get_node("Buque")
    var hull:MeshInstance3D=ship.get_node("CascoBiselado")
    var group:Node3D=ship.get_node("AcabadoInspeccionV16")
    var sections:Dictionary={}
    # Godot 4.3 Mesh.get_faces() rounds through TriangleMesh to 0.0001.
    # Keep closed() on faces, but measure fitted tolerances on raw vertices.
    var hull_vertices:PackedVector3Array=hull.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    check(not hull_vertices.is_empty(),"raw hull vertices for exact contact")
    for v in hull_vertices:
        var row:Vector2=sections.get(v.z,Vector2(0.0,INF))
        row.x=maxf(row.x,absf(v.x))
        row.y=minf(row.y,v.y)
        sections[v.z]=row
    var stations:Array=sections.keys()
    stations.sort()
    check(stations.size()==6,"actual lower hull stations")
    for side in [-1,1]:
        var strake:MeshInstance3D=group.get_node("CinturonCascoV16_%d"%side)
        closed(strake,44)
        var parts:Array[MeshInstance3D]=[strake]
        for i in range(5):
            var pad:MeshInstance3D=group.get_node("PlacaCascoV16_%d_%d"%[side,i])
            closed(pad,20 if i==0 else 12)
            parts.append(pad)
            var pad_bounds:AABB=bounds_in(pad,ship)
            for j in [-1,1]:
                var bolt:MeshInstance3D=group.get_node("PernoCascoV16_%d_%d_%d"%[side,i,j])
                var bounds:AABB=bounds_in(bolt,ship)
                check(bounds.intersects(pad_bounds),"actual fastener touches its reinforcement")
                var profile:Vector2=side_at(stations,sections,bolt.position.z)
                check(absf(absf(bolt.position.x)-profile.x-0.017)<0.00001,"bolt follows actual hull station")
        for part in parts:
            var inner:int=0
            var outer:int=0
            var vertices:PackedVector3Array=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
            check(not vertices.is_empty(),"raw fitting vertices for exact contact")
            for v in vertices:
                var section:Vector2=side_at(stations,sections,v.z)
                var delta:float=absf(v.x)-section.x
                check(v.y>=section.y+0.10-0.00001 and v.y<=0.395+0.00001,"reinforcement mounted on full-width hull plane")
                check(delta>=-0.00402 and delta<=0.02702,"bounded lower hull reinforcement")
                if delta< -0.003:
                    inner+=1
                if delta>0.009:
                    outer+=1
            check(inner>0 and outer>0,"actual lower hull fitting intersects solid and projects out")

func check_stern_ladder(candidate:Node3D)->void:
    var ship:Node3D=candidate.get_node("Buque")
    var group:Node3D=ship.get_node("AcabadoInspeccionV16")
    var rear:MeshInstance3D=ship.get_node("BloquePopa")
    var rear_bounds:AABB=bounds_in(rear,ship)
    var rails:Array[AABB]=[]
    for side in [-1,1]:
        var rail:MeshInstance3D=group.get_node("GuiaEscaleraPopaV16_%d"%side)
        closed(rail,12)
        var bounds:AABB=bounds_in(rail,ship)
        rails.append(bounds)
        check(bounds.intersects(rear_bounds) and bounds.end.z>rear_bounds.end.z,"ladder rail seated in stern")
        for panel_side in [-1,1]:
            var panel:MeshInstance3D=group.get_node("PanelEspejo_%d"%panel_side)
            check(not bounds.intersects(bounds_in(panel,ship)),"rail clear of existing rear grille")
    for i in range(4):
        var rung:MeshInstance3D=group.get_node("PeldañoPopaV16_%d"%i)
        closed(rung,12)
        var bounds:AABB=bounds_in(rung,ship)
        check(bounds.intersects(rails[0]) and bounds.intersects(rails[1]),"rung contacts both rails")
        check(bounds.position.z>rear_bounds.end.z,"rung projects beyond stern face")
        check(bounds.position.x> -0.215 and bounds.end.x<0.215,"rung clear of rear panels")

func check_polished_scars(candidate:Node3D)->void:
    var ship:Node3D=candidate.get_node("Buque")
    for side in [-1,1]:
        var mark:MeshInstance3D=ship.get_node("Dano/Marca_%d"%side)
        closed(mark,32)
        var mat:=mark.material_override as StandardMaterial3D
        check(mat!=null and mat.vertex_color_use_as_albedo and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque shaded paint loss")
        var bounds:AABB=mark.get_aabb()
        var low:float=minf(absf(mark.position.x+bounds.position.x),absf(mark.position.x+bounds.end.x))
        var high:float=maxf(absf(mark.position.x+bounds.position.x),absf(mark.position.x+bounds.end.x))
        check(low<0.85 and high>0.86 and high<0.87,"scar seated through sidewall and faction band")
        check(mark.position.z+bounds.position.z>-0.65 and mark.position.z+bounds.end.z<0.66,"scar on flat sidewall section")
        check(mark.position.y+bounds.position.y>0.445 and mark.position.y+bounds.end.y<0.775,"scar within sidewall height")
        var colors:PackedColorArray=mark.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
        check(colors.size()==96,"scar vertex colors")
        var distinct:Dictionary={}
        for color in colors:
            distinct[color]=true
        check(distinct.size()==2,"dark scar core and exposed edge")

func check_review_corrections(candidate:Node3D)->void:
    var ship:Node3D=candidate.get_node("Buque")
    var radar:Node3D=ship.get_node("Radar")
    var antenna:MeshInstance3D=radar.get_node("Antena")
    var face:MeshInstance3D=radar.get_node("Panel")
    closed(antenna)
    closed(face)
    var housing:AABB=bounds_in(antenna,radar)
    var panel:AABB=bounds_in(face,radar)
    var back:AABB=bounds_in(radar.get_node("DorsoRadarV16") as MeshInstance3D,radar)
    var motor:AABB=bounds_in(radar.get_node("MotorRadarV16") as MeshInstance3D,radar)
    check(housing.position.z<panel.end.z and panel.position.z<housing.position.z,"radar front sealed and exposed")
    check(housing.end.z>back.position.z and back.end.z>housing.end.z,"radar backplate fitted")
    check(motor.end.y>housing.position.y and motor.position.y<housing.position.y,"rotating motor joins housing")
    var mast:AABB=bounds_in(ship.get_node("Mastil") as MeshInstance3D,ship)
    var collar:AABB=bounds_in(ship.get_node("CollarRadarV16") as MeshInstance3D,ship)
    var roof:AABB=bounds_in(ship.get_node("TechoPuente") as MeshInstance3D,ship)
    check(collar.position.y<roof.end.y and collar.end.y>mast.position.y,"mast collar seated")
    for side in [-1,1]:
        for i in range(2):
            var bolt:AABB=bounds_in(radar.get_node("FijacionRadarV16_%d_%d"%[side,i]) as MeshInstance3D,radar)
            check(back.intersects(bolt) and bolt.end.z>back.end.z,"radar bolt seated on rear plate")
        var radio:AABB=bounds_in(ship.get_node("AntenaRadio_%d"%side) as MeshInstance3D,ship)
        var socket:AABB=bounds_in(ship.get_node("CollarRadioV16_%d"%side) as MeshInstance3D,ship)
        var cap:AABB=bounds_in(ship.get_node("PuntaRadioV16_%d"%side) as MeshInstance3D,ship)
        check(radio.intersects(socket) and radio.intersects(cap),"radio fittings attached")
    var original:Transform3D=antenna.global_transform
    check(Art.pose(candidate,"idle",0.25) and antenna.global_transform!=original,"radar still rotates with original pivot")
    Art.pose(candidate,"idle",0.0)
    check(antenna.global_transform.is_equal_approx(original),"radar exact rest pose")
    var puff:Sprite3D=candidate.get_node("Buque/Dano/Humo/VolutaV16_0")
    var im:Image=puff.texture.get_image()
    check(im.get_pixel(64,64).a>0.65,"soft smoke has a dense center")
    for i in range(128):
        check(im.get_pixel(0,i).a==0.0 and im.get_pixel(127,i).a==0.0 and im.get_pixel(i,0).a==0.0 and im.get_pixel(i,127).a==0.0,"transparent smoke border")

func check_fitted_parts(candidate:Node3D)->void:
    var ship:Node3D=candidate.get_node("Buque")
    var group:Node3D=ship.get_node("AcabadoInspeccionV16")
    var deck:AABB=bounds_in(ship.get_node("CubiertaCarga") as MeshInstance3D,ship)
    var step:AABB=bounds_in(group.get_node("EscalonServicio") as MeshInstance3D,ship)
    var block:AABB=bounds_in(ship.get_node("BloquePopa") as MeshInstance3D,ship)
    check(deck.end.y-step.position.y>0.001 and deck.end.y-step.position.y<0.004,"service step is mounted, not floating")
    check(step.end.z-block.position.z>0.005,"service step enters aft bulkhead")
    var hatch:MeshInstance3D=ship.get_node("EscotillaServicio")
    var hatch_bounds:AABB=bounds_in(hatch,ship)
    var lid:AABB=bounds_in(group.get_node("TapaEscotillaV16") as MeshInstance3D,ship)
    var handle:AABB=bounds_in(group.get_node("AsaEscotillaV16") as MeshInstance3D,ship)
    closed(hatch)
    check(block.end.y-hatch_bounds.position.y>0.005,"service hatch mounted")
    check(hatch_bounds.end.y-lid.position.y>0.003 and lid.end.y-handle.position.y>0.0005,"service hatch lid and handle fitted")
    var bridge:AABB=bounds_in(ship.get_node("Puente") as MeshInstance3D,ship)
    check(hatch_bounds.end.x<bridge.position.x-0.05,"service hatch clear of bridge")
    var service_bounds:Array[AABB]=[hatch_bounds]
    for n in range(2):
        var vent:MeshInstance3D=ship.get_node("Ventilacion_%d"%n)
        var housing:AABB=bounds_in(vent,ship)
        closed(vent)
        check(block.end.y-housing.position.y>0.003,"vent mounted on service deck")
        check(housing.end.x<bridge.position.x-0.05,"vent clear of bridge")
        for previous in service_bounds:
            check(not previous.intersects(housing),"separate hatch and vent footprints")
        service_bounds.append(housing)
        var frame:AABB=bounds_in(group.get_node("MarcoVentilacionV16_%d"%n) as MeshInstance3D,ship)
        check(housing.end.y-frame.position.y>0.002,"vent frame mounted")
        var fins:Array[AABB]=[]
        for i in range(4):
            var fin:AABB=bounds_in(group.get_node("AletaSuperiorV16_%d_%d"%[n,i]) as MeshInstance3D,ship)
            check(frame.end.y-fin.position.y>0.002,"vent fin mounted")
            for previous in fins:
                check(not fin.intersects(previous),"separate vent fins")
            fins.append(fin)
    # Top face is bevelled at the perimeter. Check each housing footprint
    # against the actual top ring's octagonal boundary, not its full AABB.
    for housing in service_bounds:
        for x in [housing.position.x,housing.end.x]:
            for z in [housing.position.z,housing.end.z]:
                check(absf(x)<=0.65 and absf(z-1.01)<=0.435 and maxf(0.0,absf(x)-0.575)+maxf(0.0,absf(z-1.01)-0.36)<=0.075,"service housing over bevelled deck")
    for side in [-1,1]:
        var guide:AABB=bounds_in(ship.get_node("GuiaCarga_%d"%side) as MeshInstance3D,ship)
        check(minf(absf(guide.position.x),absf(guide.end.x))>=0.45,"clear loading lane")
        for i in range(5):
            var socket:AABB=bounds_in(group.get_node("AnclajeBase_%d_%d"%[side,i]) as MeshInstance3D,ship)
            check(not guide.intersects(socket),"anchor socket separated from guide")
            check(socket.position.x>=deck.position.x-0.00001 and socket.end.x<=deck.end.x+0.00001,"anchor socket fully within deck")
    var ramp:Node3D=ship.get_node("Rampa")
    var plate:AABB=bounds_in(ramp.get_node("Plataforma") as MeshInstance3D,ramp)
    var badge:AABB=bounds_in(ramp.get_node("IdentidadProa") as MeshInstance3D,ramp)
    for side in [-1,1]:
        var rail:AABB=bounds_in(ramp.get_node("RefuerzoExteriorV16_%d"%side) as MeshInstance3D,ramp)
        check(rail.end.y-plate.position.y>0.001 and rail.end.y-plate.position.y<0.004,"longitudinal reinforcement bonded to ramp")
        check(badge.position.y-rail.position.y>0.01,"longitudinal reinforcement visible beyond faction panel")
        for i in range(3):
            var cross:AABB=bounds_in(ramp.get_node("NervioExteriorV16_%d"%i) as MeshInstance3D,ramp)
            check(cross.end.y-plate.position.y>0.001 and cross.end.y-plate.position.y<0.004,"transverse rib bonded to ramp")
            check(badge.position.y-cross.position.y>0.01,"transverse rib visible beyond faction panel")
            check(not cross.intersects(rail),"no coplanar overlapping reinforcement")
        var cap:AABB=bounds_in(ship.get_node("RemateBorda_%d"%side) as MeshInstance3D,ship)
        for i in range(1,6):
            var post:AABB=bounds_in(group.get_node("Poste_%d_%d"%[side,i]) as MeshInstance3D,ship)
            check(absf(post.position.y-cap.end.y)<0.001,"rail post on actual cap")
            for z in [post.position.z,post.end.z]:
                var outer:float=Art.side_outer(z)-0.010
                var near:float=minf(absf(post.position.x),absf(post.end.x))
                var far:float=maxf(absf(post.position.x),absf(post.end.x))
                check(near>=outer-0.16 and far<=outer,"rail post fully over tapered cap")
    var wreck:Node3D=ship.get_node("Dano/Restos")
    for label in ["PanelCaido","FragmentoV16_0","FragmentoV16_1","FragmentoV16_2"]:
        var fragment:AABB=bounds_in(wreck.get_node(label) as MeshInstance3D,ship)
        check(deck.end.y-fragment.position.y>0.0004 and deck.end.y-fragment.position.y<0.002,"rotated debris rests on actual cargo deck "+label)
        check(fragment.position.x>0.0 and fragment.end.x<0.45 and fragment.position.z>=deck.position.z and fragment.end.z<=deck.end.z,"debris clear of guide and side fittings "+label)
    var soot:AABB=bounds_in(wreck.get_node("ResiduosMotorV16") as MeshInstance3D,ship)
    check(block.end.y-soot.position.y>0.0004,"soot mounted on service deck")
    for housing in service_bounds:
        check(not soot.intersects(housing),"soot visible between separate housings")
    var scorch:AABB=bounds_in(wreck.get_node("QuemaduraMotorV16") as MeshInstance3D,ship)
    var panel:AABB=bounds_in(group.get_node("PanelMotor_-1_1") as MeshInstance3D,ship)
    check(scorch.position.y-panel.end.y>0.001,"scorch remains visible above vent")
    check(scorch.position.x<block.position.x and scorch.end.x>block.position.x,"scorch attached to steel face")
    var bent:AABB=bounds_in(wreck.get_node("ChapaMotorV16") as MeshInstance3D,ship)
    check(bent.position.x<panel.position.x and bent.end.x>panel.position.x,"buckled plate anchored and exposed")
    # Smoke is the only new deliberately translucent surface.
    for item in candidate.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        for surface in range(part.mesh.get_surface_count()):
            var mat:=part.get_active_material(surface) as StandardMaterial3D
            check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque physical mesh "+str(candidate.get_path_to(part)))

# Same-instance snapshot: include all parent transforms, visibility,
# sprites and materials, not just the child mesh transforms.
func complete_pose(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for item in model.find_children("*","Node3D",true,false):
        var part:=item as Node3D
        var row:Array=[part.get_instance_id(),part.transform,part.visible,part.is_visible_in_tree()]
        if part is MeshInstance3D:
            var mesh_part:=part as MeshInstance3D
            row.append(mesh_part.mesh.get_instance_id())
            row.append(mesh_part.material_override.get_instance_id() if mesh_part.material_override!=null else 0)
        elif part is Sprite3D:
            var sprite:=part as Sprite3D
            row.append(sprite.texture.get_instance_id() if sprite.texture!=null else 0)
            row.append(sprite.modulate)
            row.append(sprite.pixel_size)
            row.append(sprite.billboard)
        result[str(model.get_path_to(part))]=row
    return result

func check_mechanisms(candidate:Node3D)->void:
    check(candidate.get_meta("m07_mechanism_finish_candidate","")=="1.6","actual detailed mechanisms")
    var ship:Node3D=candidate.get_node("Buque")
    var finish:Node3D=ship.get_node("AcabadoInspeccionV16")
    var ramp:Node3D=ship.get_node("Rampa")
    var shared_duct:Mesh=null
    var shared_blade:Mesh=null
    var shared_eye:Mesh=null
    for side in [-1,1]:
        var s:float=float(side)
        var prop:Node3D=ship.get_node("Propulsor_%d"%side)
        var rotor:Node3D=prop.get_node("Rotor")
        var duct:MeshInstance3D=prop.get_node("ToberaV16")
        closed(duct,256)
        if shared_duct==null:
            shared_duct=duct.mesh
        check(duct.mesh==shared_duct and duct.get_parent()==prop,"fixed shared duct")
        var inner:float=0.212*cos(PI/16.0)
        var max_radius:float=0.0
        for i in range(3):
            var blade:MeshInstance3D=rotor.get_node("Pala_%d"%i)
            closed(blade,20)
            if shared_blade==null:
                shared_blade=blade.mesh
            check(blade.mesh==shared_blade and blade.position==Vector3.ZERO,"shared blade on original rotor pivot")
            for vertex in blade.mesh.get_faces():
                var point:Vector3=blade.transform*vertex
                max_radius=maxf(max_radius,Vector2(point.x,point.y).length())
        check(inner-max_radius>0.015,"positive duct clearance at every rotation")
        for i in range(5):
            var eye:MeshInstance3D=finish.get_node("AnclajePuente_%d_%d"%[side,i])
            var base:MeshInstance3D=finish.get_node("AnclajeBase_%d_%d"%[side,i])
            closed(eye,80)
            if shared_eye==null:
                shared_eye=eye.mesh
            check(eye.mesh==shared_eye,"shared solid annular tie-down geometry")
            var bottom:float=eye.position.y+eye.get_aabb().position.y
            var top:float=base.position.y+base.get_aabb().end.y
            # The decagonal ring has a flat bottom; mount by actual AABB,
            # not by ideal circular radius.
            check(absf(bottom-top)<0.003,"annular eye contacts socket")
            check(absf(eye.position.x)-0.026>0.45,"unobstructed central loading lane")
        var pin:Node3D=ship.get_node("PasadorBisagraV16_%d"%side)
        var leaf:Node3D=ramp.get_node("HojaBisagraV16_%d"%side)
        var fixed_pose:Transform3D=pin.global_transform
        var leaf_pose:Transform3D=leaf.global_transform
        var fixed_duct:Transform3D=duct.transform
        check(Art.pose(candidate,"deploy",0.5),"actual ramp intermediate")
        check(pin.global_transform==fixed_pose and leaf.global_transform!=leaf_pose,"fixed hinge and moving leaf")
        check(Art.pose(candidate,"move",0.25),"actual rotating propulsion")
        check(duct.transform==fixed_duct and is_equal_approx(rotor.rotation.z,s*TAU*0.25),"fixed duct and original animated rotor")
        Art.pose(candidate,"idle",0.0)

func inventory(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        result[str(model.get_path_to(part))]=[part.mesh.get_instance_id(),part.transform,part.visible,part.is_visible_in_tree()]
    return result

func capture(view:SubViewport,camera:Camera3D,model:Node3D,label:String,angle:int)->Image:
    var positions:Array[Vector3]=[Vector3(5,4,6),Vector3(-5,4,-6),Vector3(5,4,-6),Vector3(-5,4,6),Vector3(0,8,0.02)]
    camera.position=positions[angle]
    camera.look_at(Vector3(0,0.65,0))
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and image.get_size()==Vector2i(1200,900),"actual frame "+label)
    if image!=null:
        check(image.save_png(OUT+label+".png")==OK,"save "+label)
        hashes[label+".png"]=FileAccess.get_sha256(OUT+label+".png")
    return image

func macro_capture(view:SubViewport,camera:Camera3D,label:String,focus:Vector3,offset:Vector3,size:float)->void:
    camera.size=size
    camera.position=focus+offset
    camera.look_at(focus)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and image.get_size()==Vector2i(1200,900),"actual close-up "+label)
    if image!=null:
        check(image.save_png(OUT+label+".png")==OK,"save actual close-up "+label)
        hashes[label+".png"]=FileAccess.get_sha256(OUT+label+".png")

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(OUT)
    check(DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var original:Node3D=Art.build(faction,lod)
            var candidate:Node3D=Finish.build(faction,lod)
            root.add_child(original)
            root.add_child(candidate)
            var before:int=triangles(original)
            var after:int=triangles(candidate)
            if lod<13:
                check(not candidate.has_meta("m07_finish_candidate") and inventory(original)==inventory(candidate),"exact tactical geometry unchanged")
                check(before==after,"tactical budget unchanged")
            else:
                check(candidate.get_meta("m07_finish_candidate","")=="1.6-inspection","actual candidate identity")
                check(after>before and after<6500,"bounded inspection budget")
                hull_skin_parity(original.get_node("Buque/CascoBiselado") as MeshInstance3D,candidate.get_node("Buque/CascoBiselado") as MeshInstance3D)
                for label in ["BloquePopa","Puente","TechoPuente"]:
                    closed(candidate.get_node("Buque/"+label) as MeshInstance3D)
                check_surface_finish(original,candidate)
                check_glazing(original,candidate)
                check_polished_scars(candidate)
                check_stern_ladder(candidate)
                var group:Node3D=candidate.get_node("Buque/AcabadoInspeccionV16")
                check(group.get_child_count()>60,"substantial fitted geometry")
                for side in [-1,1]:
                    var p:MeshInstance3D=group.get_node("Poste_%d_1"%side)
                    check(is_equal_approx(p.position.y-p.get_aabb().size.y*0.5,0.7945),"railing contact")
                check(candidate.get_meta("m07_damage_finish_candidate","")=="1.6","actual damage finish candidate")
                var smoke:Node3D=candidate.get_node("Buque/Dano/Humo")
                var fire:Node3D=candidate.get_node("Buque/Dano/Fuego")
                var wreck:Node3D=candidate.get_node("Buque/Dano/Restos")
                check(smoke.get_child_count()==4 and not smoke.has_node("NubeContinua"),"four soft smoke lobes replace rigid plume")
                var texture:Texture2D=null
                for child in smoke.get_children():
                    var puff:=child as Sprite3D
                    check(puff!=null and puff.texture!=null and puff.billboard==BaseMaterial3D.BILLBOARD_ENABLED and not puff.no_depth_test,"actual depth-tested smoke sprite")
                    if puff!=null and puff.texture!=null:
                        if texture==null:
                            texture=puff.texture
                            var im:Image=texture.get_image()
                            check(im!=null and im.get_size()==Vector2i(128,128) and im.get_pixel(0,0).a==0.0 and im.get_pixel(64,64).a>0.3,"actual soft transparent smoke texture")
                        check(puff.texture==texture,"shared smoke texture")
                for child in fire.get_children():
                    var flame:=child as MeshInstance3D
                    var arrays:Array=flame.mesh.surface_get_arrays(0)
                    check(flame.mesh.get_faces().size()==240 and arrays[Mesh.ARRAY_COLOR]!=null,"actual irregular colored flame")
                check(wreck.has_node("ChapaMotorV16") and wreck.has_node("FragmentoV16_0"),"preallocated structural damage")
                check_mechanisms(candidate)
                check_fitted_parts(candidate)
                check_review_corrections(candidate)
                check_lower_hull_details(candidate)
                var original_pose:Dictionary=complete_pose(candidate)
                for stage in [1,2,3,4]:
                    check(Art.set_damage(candidate,stage,0.5 if stage==4 else 0.0),"damage state")
                    check(smoke.visible==(stage in [2,3]) and fire.visible==(stage in [2,3]) and wreck.visible==(stage>=3),"exact existing FX stage visibility")
                    if stage in [2,3]:
                        check(Art.animate_damage(candidate,0.25),"damage motion")
                check(Art.set_damage(candidate,4,1.0) and not (candidate.get_node("Buque") as Node3D).visible,"full sinking")
                check(Art.set_damage(candidate,0) and complete_pose(candidate)==original_pose,"exact repaired geometry and transforms")
                check(not smoke.visible and not fire.visible and not wreck.visible,"no residual damage after repair")
                for phase in [0.0,0.5,1.0]:
                    check(Art.pose(candidate,"deploy",phase),"ramp movement")
                    var ramp:Node3D=candidate.get_node("Buque/Rampa")
                    check(ramp.has_node("NervioExteriorV16_0") and is_equal_approx(ramp.rotation.x,lerpf(PI*0.5,0.0,smoothstep(0.0,1.0,phase))),"stiffeners follow original pivot")
                check(Art.pose(candidate,"move",0.25) and Art.pose(candidate,"recover",0.5),"move and recover actions")
                for kind in ["bullet","explosive"]:
                    check(Art.pose_impact(candidate,kind,0.15,1),"existing preallocated impact "+kind)
                    check((candidate.get_node("Buque/Impactos") as Node3D).visible,"impact visibility "+kind)
                    check(Art.pose_impact(candidate,kind,1.0,1) and not (candidate.get_node("Buque/Impactos") as Node3D).visible,"impact expiration "+kind)
                check(Art.set_damage(candidate,0) and complete_pose(candidate)==original_pose,"exact whole hierarchy restore after movement and impacts")
            rows.append({"faction":faction,"lod":lod,"original_triangles":before,"candidate_triangles":after})
            original.free()
            candidate.free()
    check(shared_surface_maps.size()==3 and shared_surface_meshes.size()==6,"three shared atlas sets and six mapped meshes")
    var view:=SubViewport.new()
    view.size=Vector2i(1200,900)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#263a48")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#e4edf3")
    environment.ambient_light_energy=0.72
    world.environment=environment
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-48,-35,0)
    light.light_energy=1.25
    view.add_child(light)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.size=4.5
    view.add_child(cam)
    cam.current=true
    var images:Dictionary={}
    for mode in ["baseline","candidate"]:
        var model:Node3D=Art.build(2,13) if mode=="baseline" else Finish.build(2,13)
        view.add_child(model)
        cam.size=4.5
        for angle in range(5):
            images[mode+"-"+str(angle)]=await capture(view,cam,model,mode+"-"+str(angle),angle)
        Art.pose(model,"deploy",1.0)
        await capture(view,cam,model,mode+"-ramp",2)
        Art.set_damage(model,3)
        Art.animate_damage(model,0.25)
        await capture(view,cam,model,mode+"-damage",2)
        Art.set_damage(model,0)
        var repaired:Image=await capture(view,cam,model,mode+"-repair",2)
        check(repaired.get_data()==(images[mode+"-2"] as Image).get_data(),"exact repaired raster "+mode)
        await macro_capture(view,cam,mode+"-bridge-macro",Vector3(0.13,1.12,1.01),Vector3(4,2,-5),1.45)
        await macro_capture(view,cam,mode+"-stern-macro",Vector3(0,0.22,1.57),Vector3(2,0.8,5),1.35)
        await macro_capture(view,cam,mode+"-deck-macro",Vector3(0,0.62,-0.42),Vector3(0,5,0.02),2.75)
        Art.pose(model,"deploy",1.0)
        await macro_capture(view,cam,mode+"-ramp-macro",Vector3(0,0.51,-1.72),Vector3(3,2,-5),1.50)
        model.free()
    for angle in range(5):
        check((images["baseline-"+str(angle)] as Image).get_data()!=(images["candidate-"+str(angle)] as Image).get_data(),"visible improvement candidate differs "+str(angle))
    var report:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    if report!=null:
        report.store_string(JSON.stringify({"candidate":"1.6-inspection","states":rows,"frames":hashes,"failures":failures},"  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M07 V1.6 inspection: 27 variants, 24 native frames, closed mechanisms, unchanged tactical geometry and exact repair")
    quit(0 if failures==0 else 1)
