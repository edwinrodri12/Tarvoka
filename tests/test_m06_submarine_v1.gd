extends SceneTree
const Art=preload("res://scripts/ui/M06SubmarineV1.gd")
var failures: int=0
var scene: Node3D
var view: SubViewport
const OUT="res://build/qa/m06-v1/"

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("M06 QA: "+label)

func mesh_key(v: Vector3) -> String:
    return "%d,%d,%d"%[roundi(v.x*100000),roundi(v.y*100000),roundi(v.z*100000)]

func closed(mesh: Mesh) -> void:
    var faces: PackedVector3Array=mesh.get_faces()
    var edges: Dictionary={}
    for i in range(0,faces.size(),3):
        var a:=faces[i]
        var b:=faces[i+1]
        var c:=faces[i+2]
        check(a.is_finite() and b.is_finite() and c.is_finite() and (b-a).cross(c-a).length()>0.0000001,"finite nondegenerate face")
        for pair in [[a,b],[b,c],[c,a]]:
            var keys: Array[String]=[mesh_key(pair[0]),mesh_key(pair[1])]
            keys.sort()
            var key: String=keys[0]+"|"+keys[1]
            edges[key]=int(edges.get(key,0))+1
    for key in edges:
        check(edges[key]==2,"closed edge")

func counts(actor: Node3D) -> Vector2i:
    var result:=Vector2i.ZERO
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.is_visible_in_tree():
            result.x+=1
            result.y+=part.mesh.get_faces().size()/3
    return result

func fitted(actor: Node3D) -> void:
    var previous: Array[MeshInstance3D]=[]
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.has_meta("m06_relief_side"):
            continue
        var side: int=int(part.get_meta("m06_relief_side"))
        var bounds: Rect2=part.get_meta("m06_relief_bounds")
        var hull:=actor.get_node("Body/"+str(part.get_meta("m06_relief_support"))) as MeshInstance3D
        var depths: Vector2=part.get_meta("m06_relief_depths")
        for prior in previous:
            if int(prior.get_meta("m06_relief_side"))==side and prior.get_meta("m06_relief_support")==part.get_meta("m06_relief_support"):
                var other: Rect2=prior.get_meta("m06_relief_bounds")
                check(not bounds.intersects(other),"no coplanar overlapping reliefs")
        previous.append(part)
        var outward:=Vector3.UP if side==2 else Vector3(side,0,0)
        for vertex in part.mesh.get_faces():
            var uv:=Vector2(vertex.x,vertex.z) if side==2 else Vector2(vertex.z,vertex.y)
            var support:=Art._surface(hull.mesh,uv.x,uv.y,side)
            var depth: float=(vertex-support).dot(outward)
            check(support.is_finite() and (absf(depth-depths.x)<0.0002 or absf(depth+depths.y)<0.0002),"relief fitted vertex")
        closed(part.mesh)

func identity_finish(actor: Node3D,lod: int) -> void:
    var body:=actor.get_node("Body") as Node3D
    var drive:=body.get_node("Drive") as Node3D
    if lod!=13:
        check(not body.has_node("Identity_-1") and not drive.has_node("DecorativeBand"),"no inspection decoration in tactical LOD")
        return
    var faction: int=int(actor.get_meta("m06_faction"))
    var expected: Color=Art.Style.faction_color(faction) if faction>=0 else Color("#8da6b8")
    for side in [-1,1]:
        var mark:=body.get_node("Identity_%d"%side) as MeshInstance3D
        var material:=mark.material_override as StandardMaterial3D
        check(material.albedo_color.is_equal_approx(expected.lerp(Color.WHITE,0.06)),"exact faction identity color")
        check(material.albedo_texture==Art._identity_texture() and not material.uv1_triplanar,"shared actual label texture")
        var arrays: Array=mark.mesh.surface_get_arrays(0)
        var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
        var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        check(uv.size()==points.size(),"complete label UV mapping")
        var bounds: Rect2=mark.get_meta("m06_relief_bounds")
        for i in range(uv.size()):
            var expected_uv: Vector2=(Vector2(points[i].z,points[i].y)-bounds.position)/bounds.size
            expected_uv.y=1.0-expected_uv.y
            if side==1:
                expected_uv.x=1.0-expected_uv.x
            check(uv[i].is_equal_approx(expected_uv),"label orientation follows actual mesh")
        var right: Vector3=Vector3(-side,0,0).cross(Vector3.UP).normalized()
        var left_index: int=0
        var right_index: int=0
        for i in range(points.size()):
            if points[i].dot(right)<points[left_index].dot(right):
                left_index=i
            if points[i].dot(right)>points[right_index].dot(right):
                right_index=i
        check(uv[left_index].x<uv[right_index].x,"label reads left to right from actual side camera")
        var image:=material.albedo_texture.get_image()
        check(image.get_size()==Vector2i(128,48) and image.get_format()==Image.FORMAT_RGB8 and image.has_mipmaps(),"bounded opaque unit label")
        check(image.get_pixel(30,10).r<0.20 and image.get_pixel(14,15).r>0.60,"visible glyph contrast")
        check(body.has_node("AftTrim_%d"%side),"fitted aft decoration")
    var fairing:=drive.get_node("Fairing") as MeshInstance3D
    var band:=drive.get_node("DecorativeBand") as MeshInstance3D
    closed(fairing.mesh)
    closed(band.mesh)
    check(fairing.mesh.get_faces().size()==576 and band.mesh.get_faces().size()==384,"bounded closed end cap detail")
    check(fairing.mesh.get_aabb().intersects(band.mesh.get_aabb()),"decorative seam seated")

func hardware(actor: Node3D,lod: int) -> void:
    var count: int=0
    var batches: int=0
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.has_meta("m06_stud_count"):
            continue
        batches+=1
        var n: int=int(part.get_meta("m06_stud_count"))
        count+=n
        check(part.mesh.get_faces().size()==n*72,"stud batch triangle budget")
        closed(part.mesh)
        var support:=actor.get_node("Body/"+str(part.get_meta("m06_stud_support"))) as MeshInstance3D
        var side: int=int(part.get_meta("m06_stud_side"))
        var depths: Vector2=part.get_meta("m06_stud_depths")
        var outward:=Vector3.UP if side==2 else Vector3(side,0,0)
        for vertex in part.mesh.get_faces():
            var uv:=Vector2(vertex.x,vertex.z) if side==2 else Vector2(vertex.z,vertex.y)
            var point:=Art._surface(support.mesh,uv.x,uv.y,side)
            var depth: float=(vertex-point).dot(outward)
            check(point.is_finite() and (absf(depth-depths.x)<0.0002 or absf(depth-depths.y)<0.0002),"actual fitted stud vertex")
    check(batches==(8 if lod==13 else 0) and count==(40 if lod==13 else 0),"inspection-only stud allocations")
    if lod==13:
        var sail:=actor.get_node("Body/Sail") as MeshInstance3D
        var cap:=actor.get_node("Body/SailCap") as MeshInstance3D
        var accent:=actor.get_node("Body/SailAccent") as MeshInstance3D
        check(sail.mesh.get_faces().size()==1008 and cap.mesh.get_faces().size()==1704 and accent.mesh.get_faces().size()==228,"bounded crown and sail topology")
        check(str(cap.get_meta("m06_relief_support"))=="Sail" and str(accent.get_meta("m06_relief_support"))=="SailCap","nested actual crown projections")
        for pair in [[cap,sail],[accent,cap]]:
            var skin:MeshInstance3D=pair[0]
            var support:MeshInstance3D=pair[1]
            var faces:PackedVector3Array=skin.mesh.get_faces()
            var raised:float=skin.get_meta("m06_relief_depths").x
            var surface_faces:int=0
            var normals:PackedVector3Array=skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
            var seen_normals:Dictionary={}
            check(normals.size()==faces.size(),"crown normal array")
            for i in range(0,faces.size(),3):
                var top:bool=true
                for j in range(3):
                    var p:Vector3=faces[i+j]
                    var hit:Vector3=Art._surface(support.mesh,p.x,p.z,2)
                    top=top and hit.is_finite() and absf(p.y-hit.y-raised)<0.0002
                if not top:
                    continue
                surface_faces+=1
                for j in range(3):
                    var n:Vector3=normals[i+j]
                    var key:String=mesh_key(faces[i+j])
                    check(n.is_finite() and absf(n.length()-1.0)<0.002 and n.y>0.0,"finite outward smooth crown normal")
                    if seen_normals.has(key):
                        check((seen_normals[key] as Vector3).is_equal_approx(n),"same smooth normal at shared crown vertex")
                    seen_normals[key]=n
                # A vertex-only fit can miss penetration between adjacent
                # support triangles. Test interior of the actual visible face.
                for point in [(faces[i]+faces[i+1]+faces[i+2])/3.0,(faces[i]+faces[i+1])*0.5,(faces[i+1]+faces[i+2])*0.5,(faces[i+2]+faces[i])*0.5]:
                    var hit:Vector3=Art._surface(support.mesh,point.x,point.z,2)
                    check(hit.is_finite() and point.y-hit.y>0.003,"crown front surface above actual support")
            check(surface_faces>0,"real crown front faces")
        var mast:=actor.get_node("Body/Mast") as Node3D
        var head:=mast.get_node("Head") as MeshInstance3D
        closed(head.mesh)
        check(mast.has_node("Collar") and mast.has_node("HeadAccent"),"sculpted mast detail")
        var crown:Vector3=Art._surface(cap.mesh,mast.position.x,mast.position.z,2)
        var collar:=mast.get_node("Collar") as MeshInstance3D
        var collar_bounds:AABB=collar.mesh.get_aabb()
        check(crown.is_finite() and mast.position.y+collar.position.y+collar_bounds.position.y<crown.y and mast.position.y+collar.position.y+collar_bounds.end.y>crown.y,"mast collar seated in actual crown")

func combat_finish(actor: Node3D,lod: int) -> void:
    var impact:=actor.get_node("Body/Damage/Impact") as MeshInstance3D
    var ring:=actor.get_node("WaterFX/Disturbance/SurfaceRing") as MeshInstance3D
    var hero: bool=lod==13
    var outlines: int=0
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.get_meta("m06_damage_outline",false):
            outlines+=1
            check(part.get_parent().name in ["Scorch","Severe","Damage"],"damage-only irregular skins")
    check(outlines==(5 if hero else 0),"tactical damage geometry preserved")
    check(impact.mesh.get_faces().size()==216,"same impact triangle budget")
    check((impact.material_override as StandardMaterial3D).vertex_color_use_as_albedo==hero,"hero-only burst color")
    check((ring.material_override as StandardMaterial3D).vertex_color_use_as_albedo==hero,"hero-only ripple color")
    if hero:
        closed(impact.mesh)
        for part in [impact,ring]:
            var data: Array=part.mesh.surface_get_arrays(0)
            var colors: PackedColorArray=data[Mesh.ARRAY_COLOR]
            var points: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
            check(colors.size()==points.size(),"every FX vertex colored")
            var low: float=1.0
            var high: float=0.0
            for color in colors:
                low=minf(low,color.b)
                high=maxf(high,color.b)
                check(is_equal_approx(color.a,1.0),"opaque FX")
            check(high-low>0.12,"visible color variation")
        Art.pose(actor,"impact",0.45,2)
        var saved:=impact.transform
        Art.pose(actor,"move",0.15,0)
        Art.pose(actor,"impact",0.45,2)
        check(impact.transform.is_equal_approx(saved),"deterministic burst")
    Art.pose(actor,"idle",0.0,0)
    check(not impact.visible and impact.rotation.is_equal_approx(Vector3.ZERO),"impact restored")

func materials(actor: Node3D,lod: int) -> void:
    var hull:=actor.get_node("Body/Hull") as MeshInstance3D
    var sail:=actor.get_node("Body/Sail") as MeshInstance3D
    var cap:=actor.get_node("Body/SailCap") as MeshInstance3D
    var paint:=hull.material_override as StandardMaterial3D
    var dark:=sail.material_override as StandardMaterial3D
    var steel:=cap.material_override as StandardMaterial3D
    if lod!=13:
        check(paint.albedo_texture==null and dark.albedo_texture==null and steel.albedo_texture==null and not paint.vertex_color_use_as_albedo,"tactical materials unchanged")
        for material in [paint,dark,steel]:
            check(not material.normal_enabled and material.normal_texture==null and material.roughness_texture==null,"no tactical microrelief allocation")
        return
    check(paint.vertex_color_use_as_albedo,"two-tone hull material")
    var data: Array=hull.mesh.surface_get_arrays(0)
    var points: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
    var colors: PackedColorArray=data[Mesh.ARRAY_COLOR]
    check(points.size()==colors.size(),"every hull vertex tinted")
    var low: float=1.0
    var high: float=0.0
    # ArrayMesh stores vertex colors at RGBA8 precision. A full floating
    # point equality check incorrectly rejects the packed representation.
    var maximum_error: float=0.0
    for i in range(points.size()):
        var expected: Color=Art._hull_tint(points[i])
        var actual: Color=colors[i]
        var error: float=maxf(absf(actual.r-expected.r),maxf(absf(actual.g-expected.g),absf(actual.b-expected.b)))
        maximum_error=maxf(maximum_error,error)
        check(error<=1.0/255.0+0.00002 and is_equal_approx(actual.a,1.0),"deterministic RGBA8 tint")
        check(is_equal_approx(actual.r,actual.g) and is_equal_approx(actual.g,actual.b),"neutral vertex tint")
        low=minf(low,actual.r)
        high=maxf(high,actual.r)
    if int(actor.get_meta("m06_faction"))==-1:
        print("M06 RGBA8 max tint error: ",maximum_error)
    check(low<0.4 and high>0.99,"distinct upper and lower hull")
    check(paint.albedo_texture!=dark.albedo_texture and dark.albedo_texture!=steel.albedo_texture and steel.albedo_texture!=paint.albedo_texture,"different material treatments")
    for material in [dark,steel]:
        check(material.albedo_texture!=null and material.uv1_triplanar,"real triplanar texture")
        var image: Image=material.albedo_texture.get_image()
        check(image.get_size()==Vector2i(64,64) and image.has_mipmaps() and image.get_format()==Image.FORMAT_RGB8,"opaque mipmapped texture")
    check(paint.albedo_texture==Art._hull_art_texture() and not paint.uv1_triplanar and dark.albedo_texture==Art._texture("dark") and steel.albedo_texture==Art._texture("steel"),"cached shared texture")
    var image:=paint.albedo_texture.get_image()
    check(image.get_size()==Vector2i(512,256) and image.has_mipmaps() and image.get_format()==Image.FORMAT_RGB8,"bounded opaque high-resolution hull texture")
    for stripe in [0.23,0.42,0.63,0.79]:
        var seam_x:int=roundi(float(stripe)*512.0-0.5)
        for row in [51,77]:
            var seam:float=image.get_pixel(seam_x,row).r
            var field:float=image.get_pixel(seam_x+10,row).r
            check(field-seam>0.10,"defined paint joint contrast without broad shading")
    var uv: PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
    check(uv.size()==points.size(),"full hull UV array")
    for i in range(points.size()):
        var target:=Art._hull_uv(points[i])
        check(uv[i].is_finite() and absf(uv[i].x-target.x)<0.0001,"longitudinal UV")
        if absf(points[i].x)>0.00001 or absf(points[i].y-0.32)>0.00001:
            var delta: float=absf(uv[i].y-target.y)
            check(delta<0.0001 or absf(delta-1.0)<0.0001,"periodic azimuth UV")
    for i in range(0,uv.size(),3):
        var low_v: float=minf(uv[i].y,minf(uv[i+1].y,uv[i+2].y))
        var high_v: float=maxf(uv[i].y,maxf(uv[i+1].y,uv[i+2].y))
        check(high_v-low_v<0.126,"no texture interpolation across wrap")
    check(hull.mesh.get_faces().size()==2448,"inspection-only subdivided closed hull topology")
    for side in [-1,1]:
        var service:=actor.get_node("Body/ServiceInset_%d"%side) as MeshInstance3D
        var plate:=actor.get_node("Body/BowShoulder_%d"%side) as MeshInstance3D
        var burn:=actor.get_node("Body/Damage/Scorch/Scorch_%d"%side) as MeshInstance3D
        for pair in [[service,"service"],[plate,"plate"],[burn,"burn"]]:
            var part:MeshInstance3D=pair[0]
            var mat:=part.material_override as StandardMaterial3D
            check(mat.albedo_texture==Art._panel_texture(pair[1]) and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and not mat.uv1_triplanar,"local opaque panel art "+str(pair[1]))
            var arrays:Array=part.mesh.surface_get_arrays(0)
            var panel_uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
            check(panel_uv.size()==part.mesh.get_faces().size(),"complete decorative UVs")
            var tex_image:Image=mat.albedo_texture.get_image()
            check(tex_image.get_size()==Vector2i(128,64) and tex_image.has_mipmaps(),"bounded shared decorative bitmap")
    var tangents:PackedFloat32Array=data[Mesh.ARRAY_TANGENT]
    check(tangents.size()==points.size()*4,"hull has tangent basis")
    for value in tangents:
        check(is_finite(value),"finite hull tangent")
    for index in range(3):
        var material:StandardMaterial3D=[paint,dark,steel][index]
        var kind:String=["hull","dark","steel"][index]
        check(material.normal_enabled and material.normal_texture==Art._surface_map(kind,true) and material.roughness_texture==Art._surface_map(kind,false),"cached native PBR "+kind)
        check(material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque hull and hardware")
        for normal in [false,true]:
            var tex:ImageTexture=Art._surface_map(kind,normal)
            var map_image:Image=tex.get_image()
            check(map_image.get_size()==(Vector2i(512,256) if kind=="hull" else Vector2i(64,64)) and map_image.has_mipmaps() and map_image.get_format()==Image.FORMAT_RGB8,"bounded opaque PBR texture")
            var lo:float=1.0
            var hi:float=0.0
            for y in range(0,map_image.get_height(),4):
                for x in range(0,map_image.get_width(),4):
                    var value:float=map_image.get_pixel(x,y).r
                    lo=minf(lo,value)
                    hi=maxf(hi,value)
            check(hi-lo>0.035,"actual non-flat PBR texture "+kind+(" normal" if normal else " roughness")+" contrast="+str(hi-lo))
            # Independent scalar checks of the optimized shared map bake.
            var width:int=map_image.get_width()
            var height:int=map_image.get_height()
            for pixel in [Vector2i(0,0),Vector2i(width-1,height-1),Vector2i(width/3,height/4),Vector2i(width/2,height/2)]:
                var u:float=float(pixel.x)/width
                var v:float=float(pixel.y)/height
                var actual:Color=map_image.get_pixel(pixel.x,pixel.y)
                if normal:
                    var gain:float=6.0 if kind=="hull" else 3.4
                    var dx:float=(Art._relief_height(kind,u+1.0/width,v)-Art._relief_height(kind,u-1.0/width,v))*gain
                    var dy:float=(Art._relief_height(kind,u,v+1.0/height)-Art._relief_height(kind,u,v-1.0/height))*gain
                    var expected:Vector3=Vector3(-dx,-dy,1.0).normalized()*0.5+Vector3.ONE*0.5
                    check(Vector3(actual.r,actual.g,actual.b).distance_to(expected)<0.012,"periodic cached normal samples")
                else:
                    var base:float=0.52 if kind=="steel" else (0.77 if kind=="dark" else 0.64)
                    var expected:float=clampf(base+0.033*sin(TAU*(5.0*u+3.0*v))*cos(TAU*(7.0*u-4.0*v))+0.023*cos(TAU*(11.0*u+9.0*v))-0.30*Art._relief_height(kind,u,v),0.38,0.92)
                    check(absf(actual.r-expected)<0.005,"cached roughness scalar sample")

func water_poses(actor: Node3D,lod: int,baseline: Vector2i) -> void:
    var water:=actor.get_node("WaterFX") as Node3D
    var wake:=water.get_node("Wake") as Node3D
    var foam:=water.get_node("Disturbance") as Node3D
    var bubbles:=water.get_node("Bubbles") as Node3D
    check(water.get_parent()==actor,"water stays independent of diving body")
    check(wake.get_child_count()==(6 if lod==13 else 4) and foam.get_child_count()==1 and bubbles.get_child_count()==(8 if lod==13 else 4),"bounded FX allocations")
    var crest_mesh: Mesh=(wake.get_child(0) as MeshInstance3D).mesh
    for node in wake.get_children():
        check((node as MeshInstance3D).mesh==crest_mesh,"shared wake mesh")
    var ripple:=foam.get_node("SurfaceRing") as MeshInstance3D
    check(ripple.mesh==Art._ripple_mesh(64 if lod==13 else 32),"shared continuous ring")
    check(ripple.mesh.get_faces().size()==(1536 if lod==13 else 768),"ring triangle budget unchanged")
    closed(ripple.mesh)
    var bubble_mesh: Mesh=(bubbles.get_child(0) as MeshInstance3D).mesh
    for node in bubbles.get_children():
        check((node as MeshInstance3D).mesh==bubble_mesh,"shared bubble mesh")
    for step in range(33):
        var phase: float=float(step)/32.0
        Art.pose(actor,"move",phase,0)
        check(wake.visible and not foam.visible and not bubbles.visible,"distinct move wake")
        check(counts(actor)==baseline+Vector2i(wake.get_child_count(),wake.get_child_count()*64),"wake visible budget")
        for part in wake.get_children():
            check(is_equal_approx(part.position.y,Art.WATER_Y),"wake fixed surface")
        for action in ["dive","surface","impact","sink","attack"]:
            Art.pose(actor,action,phase,4 if action=="sink" else 0)
            var active: bool=step>0 and step<32
            check(not wake.visible and foam.visible==active and bubbles.visible==active,"bounded transient surface effects")
            if active:
                for part in foam.get_children():
                    check(part.transform.is_finite() and is_equal_approx(part.position.y,Art.WATER_Y),"foam independent of body depth")
                for part in bubbles.get_children():
                    check(part.transform.is_finite() and part.position.y<=Art.WATER_Y+0.011,"bubbles remain below surface")
    Art.pose(actor,"dive",0.62,0)
    var saved: Transform3D=foam.get_child(0).transform
    Art.pose(actor,"impact",0.24,2)
    Art.pose(actor,"dive",0.62,0)
    check(foam.get_child(0).transform.is_equal_approx(saved),"deterministic scrub")
    Art.pose(actor,"sink",1.0,4)
    check(not wake.visible and not foam.visible and not bubbles.visible,"completed wreck clears FX")
    Art.pose(actor,"idle",0.0,0)
    check(counts(actor)==baseline and not wake.visible and not foam.visible and not bubbles.visible,"restored D0 clears water")

func ambient_fx(actor: Node3D,lod: int,baseline: Vector2i) -> void:
    var damage:=actor.get_node("Body/Damage") as Node3D
    var smoke:=damage.get_node("Smoke") as Node3D
    var fire:=damage.get_node("Fire") as Node3D
    var ring:=actor.get_node("WaterFX/Disturbance/SurfaceRing") as MeshInstance3D
    check(smoke.get_child_count()==(4 if lod==13 else 2) and fire.get_child_count()==(3 if lod==13 else 1),"bounded surface damage allocation")
    for group in [smoke,fire]:
        var mesh: Mesh=(group.get_child(0) as MeshInstance3D).mesh
        for node in group.get_children():
            var part:=node as MeshInstance3D
            check(part.mesh==mesh,"shared ambient geometry")
            if lod==13:
                var material:=part.material_override as ShaderMaterial
                check(material!=null and material.shader!=null,"intentional inspection-only soft FX")
                if material!=null and material.shader!=null:
                    var kind:String="smoke" if group==smoke else "flame"
                    check(material.shader==Art._fx_shaders[kind] and material.shader.code.contains("ALPHA=") and not material.shader.code.contains("TIME"),"shared deterministic soft shader")
                    var opacity:float=float(material.get_shader_parameter("opacity"))
                    check(opacity>0.0 and opacity<=1.0,"bounded intentional FX opacity")
                    check(material.shader.code.contains("uniform float phase") and is_equal_approx(float(material.get_shader_parameter("phase")),0.0),"explicit deterministic initial shader phase")
            else:
                var material:=part.material_override as StandardMaterial3D
                check(material!=null and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque tactical ambient material")
        closed(mesh)
    for i in range(17):
        var phase: float=float(i)/16.0
        for stage in range(5):
            Art.pose(actor,"idle",phase,stage)
            check(smoke.visible==(stage in [2,3]) and fire.visible==(stage==3),"surface damage stages")
            for group in [smoke,fire]:
                for part in group.get_children():
                    check(part.transform.is_finite(),"finite ambient transform")
                    if lod==13:
                        var mat:=part.material_override as ShaderMaterial
                        check(is_equal_approx(float(mat.get_shader_parameter("phase")),phase if group.visible else 0.0),"exact visible/hidden shader phase")
        Art.pose(actor,"attack",phase,0)
        check(not smoke.visible and not fire.visible,"attack does not invent damage")
        if i>0 and i<16:
            check(ring.is_visible_in_tree() and ring.position.z < -2.0,"distinct forward visual pulse")
        Art.pose(actor,"attack",phase,4)
        check(not ring.is_visible_in_tree() and not smoke.visible and not fire.visible,"wreck never attacks")
    for action in ["dive","surface","sink"]:
        Art.pose(actor,action,0.55,3 if action!="sink" else 4)
        check(not smoke.visible and not fire.visible,"no smoke/fire during submerged pose")
    Art.pose(actor,"idle",0.37,3)
    var puff:=smoke.get_child(0) as Node3D
    var flame:=fire.get_child(0) as Node3D
    var puff_pose:=puff.transform
    var flame_pose:=flame.transform
    Art.pose(actor,"idle",0.0,0)
    check(counts(actor)==baseline and not smoke.visible and not fire.visible,"D0 no ambient render budget")
    Art.pose(actor,"idle",0.37,3)
    check(puff.transform.is_equal_approx(puff_pose) and flame.transform.is_equal_approx(flame_pose),"deterministic damage FX scrub")
    if lod==13:
        check(is_equal_approx(float(puff.material_override.get_shader_parameter("phase")),0.37) and is_equal_approx(float(flame.material_override.get_shader_parameter("phase")),0.37),"deterministic shader scrub")
    Art.pose(actor,"idle",0.0,0)
    check(counts(actor)==baseline,"ambient restoration exact budget")

func capture(label: String) -> void:
    await process_frame
    await RenderingServer.frame_post_draw
    var image:=view.get_texture().get_image()
    check(not image.is_empty(),"real raster "+label)
    check(image.save_png(OUT+label+".png")==OK,"save "+label)

# Fixed distant camera: identical framing for all tactical LOD/factions.
# These are native fixture images, not an in-game camera calibration.
func tactical_captures(camera: Camera3D) -> void:
    camera.size=18.0
    camera.position=Vector3(6,9,-7)
    camera.look_at(Vector3(0,0.32,0))
    await capture("tactical_empty")
    for lod in [6,8]:
        for faction in range(-1,8):
            var actor:=Art.build(faction,lod)
            scene.add_child(actor)
            Art.pose(actor,"idle",0.0,0)
            await capture("tactical_%d_f%d"%[lod,faction])
            if faction==-1:
                Art.pose(actor,"idle",0.0,2)
                await capture("tactical_%d_d2"%lod)
                Art.pose(actor,"move",0.65,0)
                await capture("tactical_%d_move"%lod)
                Art.pose(actor,"attack",0.65,0)
                await capture("tactical_%d_attack"%lod)
                Art.pose(actor,"idle",0.0,0)
                await capture("tactical_%d_restored"%lod)
            scene.remove_child(actor)
            actor.free()

func _run() -> void:
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
    view=SubViewport.new()
    view.size=Vector2i(960,720)
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    view.own_world_3d=true
    root.add_child(view)
    scene=Node3D.new()
    view.add_child(scene)
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#293541")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color.WHITE
    env.environment.ambient_light_energy=0.65
    scene.add_child(env)
    for angle in [Vector3(-45,-35,0),Vector3(-35,145,0)]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=angle
        light.light_energy=0.85
        scene.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=6.9
    scene.add_child(camera)
    camera.position=Vector3(6,4.5,-7)
    camera.look_at(Vector3(0,0.35,0))
    camera.current=true
    var variants: Array=[]
    var previous:=Vector2i.ZERO
    for lod in [6,8,13]:
        var baseline:=Vector2i.ZERO
        for faction in range(-1,8):
            var actor:=Art.build(faction,lod)
            check(Art.has_model(actor),"identity")
            scene.add_child(actor)
            var budget:=counts(actor)
            materials(actor,lod)
            identity_finish(actor,lod)
            if faction==-1:
                hardware(actor,lod)
            check(budget==(Vector2i(10,572) if lod==6 else (Vector2i(13,924) if lod==8 else Vector2i(44,5784))),"exact consolidated D0 budget")
            if faction==-1:
                baseline=budget
                check(budget.x>0 and budget.y>previous.y,"LOD progression")
                previous=budget
                fitted(actor)
                combat_finish(actor,lod)
                water_poses(actor,lod,baseline)
                ambient_fx(actor,lod,baseline)
                for part in actor.find_children("*","MeshInstance3D",true,false):
                    if (part as MeshInstance3D).mesh is ArrayMesh:
                        closed(part.mesh)
            else:
                check(budget==baseline,"faction topology parity")
            for stage in range(5):
                for action in ["idle","move","dive","surface","impact","sink","attack"]:
                    for t in [0.0,0.25,0.5,0.75,1.0]:
                        check(Art.pose(actor,action,t,stage),"valid pose")
                        check((actor.get_node("Body") as Node3D).transform.is_finite(),"finite body")
            Art.pose(actor,"idle",0.0,0)
            check((actor.get_node("Body") as Node3D).transform.is_equal_approx(Transform3D.IDENTITY),"restored body")
            check(counts(actor)==baseline,"restored budget")
            if lod==13:
                await capture("faction_%d"%faction)
            variants.append({"lod":lod,"faction":faction,"meshes":budget.x,"triangles":budget.y})
            scene.remove_child(actor)
            actor.free()
    var hero:=Art.build(-1,13)
    scene.add_child(hero)
    var angles: Array[Vector3]=[Vector3(6,4.5,-7),Vector3(-6,4.5,7),Vector3(8,0.6,0),Vector3(-8,0.6,0),Vector3(0,8,0.01),Vector3(0,-8,0.01)]
    for i in range(angles.size()):
        camera.position=angles[i]
        camera.look_at(Vector3(0,0.32,0))
        await capture("view_%d"%i)
    camera.size=3.3
    for entry in [["macro_sail",Vector3(3,2.6,-3),Vector3(0,1.05,-0.15)],["macro_bow",Vector3(3,2.1,-4.8),Vector3(0,0.45,-1.70)],["macro_aft",Vector3(-3,2.2,4.6),Vector3(0,0.32,1.70)],["macro_end",Vector3(1.5,1.1,5.2),Vector3(0,0.32,2.30)]]:
        camera.position=entry[1]
        camera.look_at(entry[2])
        await capture(entry[0])
    camera.size=1.35
    for side in [-1,1]:
        camera.position=Vector3(side*3.0,1.2,-0.97)
        camera.look_at(Vector3(0,0.64,-0.97))
        await capture("macro_identity_%d"%side)
    camera.size=6.9
    camera.position=angles[0]
    camera.look_at(Vector3(0,0.0,0))
    for action in ["move","dive","surface","impact","sink","attack"]:
        Art.pose(hero,action,0.65,4 if action=="sink" else 0)
        await capture("action_"+action)
    Art.pose(hero,"sink",1.0,4)
    await capture("settled_sink")
    for stage in range(1,5):
        Art.pose(hero,"idle",0.0,stage)
        await capture("damage_%d"%stage)
    for stage in [2,3]:
        Art.pose(hero,"idle",0.37,stage)
        await capture("damage_%d_phase"%stage)
    camera.position=angles[1]
    camera.look_at(Vector3(0,0.0,0))
    for stage in [1,2,3]:
        Art.pose(hero,"idle",0.0,stage)
        await capture("reverse_damage_%d"%stage)
    camera.position=angles[0]
    camera.look_at(Vector3(0,0.0,0))
    Art.pose(hero,"idle",0.0,0)
    await capture("restored")
    # This translucent plane is a test fixture ONLY, not actor geometry or
    # a substitute viewer. Dry renders above stay identical in framing.
    var water_plane:=MeshInstance3D.new()
    var water_mesh:=PlaneMesh.new()
    water_mesh.size=Vector2(9.0,9.0)
    water_plane.mesh=water_mesh
    var water_material:=StandardMaterial3D.new()
    water_material.albedo_color=Color(0.12,0.33,0.43,0.48)
    water_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    water_material.roughness=0.76
    water_material.albedo_texture=Art._texture("dark")
    water_material.uv1_scale=Vector3(3,3,3)
    water_plane.material_override=water_material
    water_plane.position.y=Art.WATER_Y-0.018
    scene.add_child(water_plane)
    for action in ["move","dive","surface","impact","sink","attack"]:
        Art.pose(hero,action,0.65,4 if action=="sink" else 0)
        await capture("water_"+action)
    Art.pose(hero,"sink",1.0,4)
    await capture("water_settled")
    scene.remove_child(water_plane)
    water_plane.free()
    Art.pose(hero,"idle",0.0,0)
    scene.remove_child(hero)
    hero.free()
    await tactical_captures(camera)
    var receipt:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    receipt.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"revision":Art.REVISION,"variants":variants,"failures":failures}, "  "))
    receipt.close()
    view.queue_free()
    if failures==0:
        print("PASS M06 NATIVE V1: closed geometry, factions, LOD, poses and real PNG")
    quit(0 if failures==0 else 1)
