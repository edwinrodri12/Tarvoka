extends SceneTree
const Art = preload("res://scripts/ui/M02MissileBoatV1.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const OUT: String = "res://build/qa/m02-v1"
var failures: int = 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    if not ok:
        failures += 1
        push_error("M02: "+label)

func counts(actor: Node3D) -> Vector2i:
    var result := Vector2i.ZERO
    for part in actor.find_children("*","MeshInstance3D",true,false):
        var mesh := part as MeshInstance3D
        check(mesh.mesh!=null and mesh.mesh.get_surface_count()>0,"valid mesh")
        var mat := mesh.material_override as StandardMaterial3D
        check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque material")
        if mesh.is_visible_in_tree():
            result.x += 1
            result.y += int(mesh.mesh.get_faces().size()/3.0)
    return result

func verify_closed_panel(part: MeshInstance3D) -> void:
    var faces := part.mesh.get_faces()
    var edges: Dictionary = {}
    for i in range(0,faces.size(),3):
        var a := faces[i]
        var b := faces[i+1]
        var c := faces[i+2]
        check((b-a).cross(c-a).length_squared()>0.000000000001,"nondegenerate fitted panel")
        for pair in [[a,b],[b,c],[c,a]]:
            var p: String = str(pair[0].snapped(Vector3.ONE*0.000001))
            var q: String = str(pair[1].snapped(Vector3.ONE*0.000001))
            var key := p+"|"+q if p<q else q+"|"+p
            edges[key] = int(edges.get(key,0))+1
    for count in edges.values():
        check(count==2,"watertight fitted panel")

# Project actual transformed mesh vertices onto the water plane. The
# tapered crest is convex in this projection; never infer contact from AABBs.
func foam_footprint(part: MeshInstance3D) -> PackedVector2Array:
    var points:=PackedVector2Array()
    for vertex in part.mesh.get_faces():
        var p: Vector3=part.transform*vertex
        points.append(Vector2(p.x,p.z))
    var hull: PackedVector2Array=Geometry2D.convex_hull(points)
    if hull.size()>1 and hull[0].is_equal_approx(hull[-1]):
        hull.remove_at(hull.size()-1)
    return hull

func foam_intersection(a: MeshInstance3D,b: MeshInstance3D) -> float:
    var area: float=0.0
    for polygon in Geometry2D.intersect_polygons(foam_footprint(a),foam_footprint(b)):
        var twice: float=0.0
        for i in range(polygon.size()):
            twice+=polygon[i].cross(polygon[(i+1)%polygon.size()])
        area+=absf(twice)*0.5
    return area

func verify_smoke_surface(actor: Node3D,puff: MeshInstance3D) -> void:
    var arrays: Array=puff.mesh.surface_get_arrays(0)
    var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    check(points.size()==normals.size() and points.size()==240,"smoke normals match vertices")
    var duplicates: int=0
    for i in range(points.size()):
        check(normals[i].is_finite() and is_equal_approx(normals[i].length(),1.0),"unit smoke normal")
        for j in range(i+1,points.size()):
            if points[i].is_equal_approx(points[j]):
                duplicates+=1
                check(normals[i].is_equal_approx(normals[j]),"continuous smoke shading")
    check(duplicates>0,"shared smooth smoke corners")
    var smoke:=puff.get_parent() as Node3D
    var pod:=actor.get_node("Body/Equipment/Pod_-1") as Node3D
    var housing:=pod.get_node("Housing") as MeshInstance3D
    for step in range(33):
        Art.pose(actor,"idle",float(step)/32.0,2)
        var point: Vector3=smoke.position+puff.transform*Vector3(0,-0.5,0)-pod.position-(pod.get_parent() as Node3D).position
        var top: Vector3=Art._surface_point(housing.mesh,point.x,point.z,2)
        check(top.is_finite() and point.y<top.y and point.y>housing.mesh.get_aabb().position.y,"smoke pole inside actual housing")
        for pair in [["PuffA","PuffB"],["PuffA","PuffC"],["PuffB","PuffD"]]:
            var first:=smoke.get_node(pair[0]) as MeshInstance3D
            var second:=smoke.get_node(pair[1]) as MeshInstance3D
            var box_a: AABB=first.transform*first.mesh.get_aabb()
            var box_b: AABB=second.transform*second.mesh.get_aabb()
            check(box_a.intersects(box_b),"neighboring smoke volume bounds overlap")
    Art.pose(actor,"idle",0.0,0)

func verify_inspection_fx(actor: Node3D) -> void:
    var smoke:=actor.get_node("Body/Damage/Smoke") as Node3D
    var flash:=actor.get_node("Body/Damage/ActionFlash") as MeshInstance3D
    var impact:=actor.get_node("Body/Damage/ImpactFlash") as MeshInstance3D
    var puff:=smoke.get_node("PuffA") as MeshInstance3D
    if int(actor.get_meta("m02_lod"))!=13:
        check(puff.mesh is SphereMesh and flash.mesh is SphereMesh and impact.mesh is SphereMesh,"tactical FX untouched")
        return
    check(flash.mesh==impact.mesh and flash.mesh.get_faces().size()==216,"shared 72 triangle burst")
    check(puff.mesh.get_faces().size()==240,"80 triangle smoke contour")
    for node in smoke.get_children():
        check((node as MeshInstance3D).mesh==puff.mesh,"shared smoke contour")
    if int(actor.get_meta("m02_faction"))==-1:
        verify_closed_panel(flash)
        verify_closed_panel(puff)
        verify_smoke_surface(actor,puff)
    Art.pose(actor,"attack",0.30,0)
    var flash_mid:=flash.transform
    Art.pose(actor,"impact",0.20,2)
    var impact_mid:=impact.transform
    Art.pose(actor,"attack",0.35,0)
    check(not flash.transform.is_equal_approx(flash_mid),"burst evolves")
    Art.pose(actor,"attack",0.30,0)
    check(flash.transform.is_equal_approx(flash_mid),"burst deterministic")
    Art.pose(actor,"impact",0.20,2)
    check(impact.transform.is_equal_approx(impact_mid),"impact deterministic")
    Art.pose(actor,"idle",0.25,2)
    var smoke_mid:=puff.transform
    Art.animate_ambient(actor,0.75)
    check(not puff.transform.is_equal_approx(smoke_mid),"smoke contour tumbles")
    Art.pose(actor,"idle",0.25,2)
    check(puff.transform.is_equal_approx(smoke_mid),"smoke contour deterministic")
    Art.pose(actor,"idle",0.0,0)
    check(not flash.visible and not impact.visible and not smoke.visible and flash.rotation.is_equal_approx(Vector3.ZERO) and impact.rotation.is_equal_approx(Vector3.ZERO),"FX restored without stale rotation")

func verify_naval_fx(actor: Node3D, baseline: Vector2i) -> void:
    var wake := actor.get_node("WaterFX/Wake") as Node3D
    var disturbance := actor.get_node("WaterFX/Disturbance") as Node3D
    var attack := actor.get_node("Body/Damage/ActionFlash") as Node3D
    var impact := actor.get_node("Body/Damage/ImpactFlash") as Node3D
    var body := actor.get_node("Body") as Node3D
    var trail := wake.get_child(0) as Node3D
    check(wake.get_parent().get_parent()==actor,"water FX independent of hull")
    var inspection: bool=int(actor.get_meta("m02_lod"))==13
    check(wake.get_child_count()==(8 if inspection else 4),"wake detail isolation")
    check(disturbance.get_child_count()==(8 if inspection else 4),"disturbance detail isolation")
    if inspection:
        var shared_mesh: Mesh=(trail as MeshInstance3D).mesh
        check(shared_mesh.get_faces().size()==144,"closed foam crest triangle budget")
        verify_closed_panel(trail as MeshInstance3D)
        for group in [wake,disturbance]:
            for node in group.get_children():
                check((node as MeshInstance3D).mesh==shared_mesh,"shared foam geometry")
    Art.pose(actor,"move",0.0,0)
    var start := trail.transform
    Art.pose(actor,"move",0.25,0)
    check(wake.visible and not disturbance.visible and not trail.transform.is_equal_approx(start),"animated wake")
    var mid := trail.transform
    Art.pose(actor,"move",0.75,0)
    Art.pose(actor,"move",0.25,0)
    check(trail.transform.is_equal_approx(mid),"wake deterministic on scrub")
    Art.pose(actor,"move",1.0,0)
    check(trail.transform.is_equal_approx(start),"wake phase wraps")
    if inspection:
        # Scrub every phase and both sides; bound center distances and
        # longitudinal overlap without assuming a fixed camera.
        for step in range(33):
            Art.pose(actor,"move",float(step)/32.0,0)
            for side in [-1,1]:
                for i in range(3):
                    var a:=wake.get_node("Trail_%d_%d"%[side,i]) as Node3D
                    var b:=wake.get_node("Trail_%d_%d"%[side,i+1]) as Node3D
                    check(a.transform.is_finite() and b.transform.is_finite(),"finite foam pose")
                    check(a.position.distance_to(b.position)<0.52,"nearby foam crests")
                    check((a.scale.z+b.scale.z)*0.5>b.position.distance_to(a.position),"overlapping foam length")
                    if int(actor.get_meta("m02_faction"))==-1:
                        check(foam_intersection(a as MeshInstance3D,b as MeshInstance3D)>0.005,"positive actual mesh footprint overlap")
            check(counts(actor)==baseline+Vector2i(8,384),"bounded animated hero wake")
    Art.pose(actor,"move",0.25,4)
    check(not wake.visible,"no wake on disabled hull")
    Art.pose(actor,"attack",0.30,0)
    check(attack.visible and not impact.visible and not wake.visible,"distinct attack flash")
    Art.pose(actor,"impact",0.20,2)
    check(impact.visible and not attack.visible and disturbance.visible,"distinct impact and foam")
    Art.pose(actor,"sink",0.50,4)
    check(disturbance.visible and not wake.visible and body.position.y < -1.0,"sinking and surface foam")
    if inspection:
        for i in range(8):
            var part:=disturbance.get_child(i) as Node3D
            var angle: float=TAU*float(i)/8.0
            var tangent:=Vector3(-sin(angle),0.0,1.65*cos(angle)).normalized()
            check(part.transform.basis.z.normalized().dot(tangent)>0.999,"foam follows ellipse tangent")
            check(is_equal_approx(part.position.y,0.025),"foam remains on water surface")
    Art.pose(actor,"sink",1.0,4)
    check(not disturbance.visible and body.position.y < -2.0,"sink completion")
    Art.pose(actor,"idle",0.0,0)
    check(not wake.visible and not disturbance.visible and not attack.visible and not impact.visible,"all action FX reset")
    check(body.transform.is_equal_approx(Transform3D.IDENTITY) and counts(actor)==baseline,"FX restore visible budget")
    
func verify_deck_contact(actor: Node3D) -> void:
    var hull: Mesh=actor.get_node("Body/Hull").mesh
    var deck: Mesh=actor.get_node("Body/Deck").mesh
    for side in [-1,1]:
        for i in range(3):
            var post:=actor.get_node_or_null("Body/RailPost_%d_%d"%[side,i]) as MeshInstance3D
            check(post!=null,"rail post present")
            if post==null:
                continue
            var cylinder:=post.mesh as CylinderMesh
            check(cylinder!=null,"rail cylinder")
            if cylinder==null:
                continue
            var bottom: float=post.position.y-cylinder.height*0.5
            var top: float=post.position.y+cylinder.height*0.5
            var rail:=actor.get_node("Body/Rail_%d"%side) as MeshInstance3D
            var rail_mesh:=rail.mesh as BoxMesh
            check(top>=rail.position.y-rail_mesh.size.y*0.5 and top<=rail.position.y+rail_mesh.size.y*0.5,"rail/post joined")
            for step in range(12):
                var angle: float=TAU*float(step)/12.0
                var x: float=post.position.x+0.023*cos(angle)
                var z: float=post.position.z+0.023*sin(angle)
                var a: Vector3=Art._surface_point(hull,x,z,2)
                var b: Vector3=Art._surface_point(deck,x,z,2)
                var height: float=-INF
                if a.is_finite():
                    height=a.y
                if b.is_finite():
                    height=maxf(height,b.y)
                check(is_finite(height) and bottom<height and height-bottom<0.075,"rail footprint anchored")
        for i in range(4):
            var seam:=actor.get_node_or_null("Body/DeckSeam_%d_%d"%[side,i]) as MeshInstance3D
            check(seam!=null and seam.has_meta("m02_fitted_panel"),"projected deck seam")
            if seam==null:
                continue
            for vertex in seam.mesh.get_faces():
                var contact: Vector3=Art._surface_point(deck,vertex.x,vertex.z,2)
                check(contact.is_finite() and absf(vertex.y-contact.y)<=0.0161,"seam follows actual deck")

func finish_depth(support: Mesh,point: Vector3,side: int) -> float:
    var u: float=point.x if side in [0,2] else point.z
    var v: float=point.z if side==2 else point.y
    var contact: Vector3=Art._surface_point(support,u,v,side)
    if not contact.is_finite():
        return NAN
    if side==2:
        return point.y-contact.y
    if side==0:
        return contact.z-point.z
    return float(side)*(point.x-contact.x)

func verify_surface_finish(actor: Node3D) -> void:
    var panels: int=0
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.has_meta("m02_finish_surface"):
            continue
        panels+=1
        verify_closed_panel(part)
        var support:=actor.find_child(str(part.get_meta("m02_finish_support")),true,false) as MeshInstance3D
        check(support!=null,"finish support "+str(part.name))
        if support==null:
            continue
        var side: int=int(part.get_meta("m02_finish_side"))
        var offset: float=float(part.get_meta("m02_finish_offset"))
        var faces: PackedVector3Array=part.mesh.get_faces()
        for i in range(0,faces.size(),3):
            var points: Array[Vector3]=[faces[i]+part.position,faces[i+1]+part.position,faces[i+2]+part.position]
            var front: bool=true
            var back: bool=true
            for point in points:
                var depth: float=finish_depth(support.mesh,point,side)
                check(is_finite(depth),"finite finish contact")
                var is_front: bool=absf(depth-(0.012+offset))<0.0002
                var is_back: bool=absf(depth-(-0.016+offset))<0.0002
                check(is_front or is_back,"exact panel vertex relief")
                front=front and is_front
                back=back and is_back
            if front or back:
                var depth: float=finish_depth(support.mesh,(points[0]+points[1]+points[2])/3.0,side)
                check(is_finite(depth) and (depth>0.0005 if front else depth< -0.0005),"continuous visible or embedded finish skin")
    check(panels==36,"all thirty-six inspection finish surfaces")

func verify_inspection_hardware(actor: Node3D) -> void:
    var batches: int=0
    var fasteners: int=0
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.has_meta("m02_hardware"):
            continue
        batches+=1
        var amount: int=int(part.get_meta("m02_hardware_count"))
        fasteners+=amount
        check(part.mesh.get_faces().size()==amount*72,"batched fastener triangles")
        verify_closed_panel(part)
        var support:=actor.find_child(str(part.get_meta("m02_hardware_support")),true,false) as MeshInstance3D
        check(support!=null,"fastener support")
        if support==null:
            continue
        var side: int=int(part.get_meta("m02_hardware_side"))
        var depths: Vector2=part.get_meta("m02_hardware_depths")
        for vertex in part.mesh.get_faces():
            var depth: float=finish_depth(support.mesh,vertex,side)
            check(is_finite(depth) and (absf(depth-depths.x)<0.0002 or absf(depth-depths.y)<0.0002),"hardware exact fitted vertex")
    var hero: bool=int(actor.get_meta("m02_lod"))==13
    check(batches==(8 if hero else 0) and fasteners==(24 if hero else 0),"all inspection hardware, no tactical allocation")
    if not hero:
        check(not actor.has_node("Body/Sensor/MastCollar"),"no tactical collar")
        return
    var sensor:=actor.get_node("Body/Sensor") as Node3D
    var collar:=sensor.get_node("MastCollar") as MeshInstance3D
    var scanner:=sensor.get_node("Scanner") as MeshInstance3D
    var roof: Mesh=actor.get_node("Body/Bridge/Roof").mesh
    var cylinder:=collar.mesh as CylinderMesh
    check(cylinder!=null,"mast collar")
    if cylinder!=null:
        for step in range(12):
            var angle: float=TAU*float(step)/12.0
            var foot: Vector3=sensor.position+collar.position+Vector3(cylinder.bottom_radius*cos(angle),-cylinder.height*0.5,cylinder.bottom_radius*sin(angle))
            var top: Vector3=Art._surface_point(roof,foot.x,foot.z,2)
            check(top.is_finite() and foot.y<top.y and foot.y+cylinder.height>top.y,"collar embedded in roof")
    verify_closed_panel(scanner)
    for side in [-1,1]:
        var lens:=actor.get_node("Body/NavLamp_%d"%side) as MeshInstance3D
        var seat:=actor.get_node("Body/NavLampSeat_%d"%side) as MeshInstance3D
        verify_closed_panel(lens)
        var bridge: Mesh=actor.get_node("Body/Bridge/Superstructure").mesh
        var contact:=Art._surface_point(bridge,seat.position.z,seat.position.y,side)
        var seat_box:=seat.mesh as BoxMesh
        check(contact.is_finite() and absf(seat.position.x-contact.x)<seat_box.size.x*0.5,"lamp seat intersects cabin")
        check((lens.transform*lens.mesh.get_aabb()).intersects(seat.transform*seat.mesh.get_aabb()),"lamp seated")

func verify_hull_normals(actor: Node3D) -> void:
    var hull: Mesh=actor.get_node("Body/Hull").mesh
    var arrays: Array=hull.surface_get_arrays(0)
    var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    check(points.size()==normals.size() and points.size()==288,"exact hero hull vertex budget")
    # At the same interior section, longitudinal normals match within
    # a strip while adjacent transverse strips retain different normals.
    var shared: int=0
    var creases: int=0
    for i in range(points.size()):
        check(normals[i].is_finite() and is_equal_approx(normals[i].length(),1.0),"finite unit hull normal")
        if not is_equal_approx(points[i].z,-0.75):
            continue
        for j in range(i+1,points.size()):
            if not points[i].is_equal_approx(points[j]):
                continue
            if normals[i].dot(normals[j])>0.99999:
                shared+=1
            elif normals[i].dot(normals[j])<0.95:
                creases+=1
    check(shared>0 and creases>0,"smooth longitudinal joins and preserved transverse chines")

func verify_inspection_equipment(actor: Node3D) -> void:
    var deck: Mesh=actor.get_node("Body/Deck").mesh
    for side in [-1,1]:
        var pod:=actor.get_node("Body/Equipment/Pod_%d"%side) as Node3D
        var housing:=pod.get_node("Housing") as MeshInstance3D
        for i in range(2):
            var foot:=pod.get_node("MountFoot_%d"%i) as MeshInstance3D
            var box:=foot.mesh as BoxMesh
            verify_closed_panel(foot)
            var origin: Vector3=pod.position+(pod.get_parent() as Node3D).position+foot.position
            for x in [-1,1]:
                for z in [-1,1]:
                    var point:=origin+Vector3(x*box.size.x*0.5,-box.size.y*0.5,z*box.size.z*0.5)
                    var support:=Art._surface_point(deck,point.x,point.z,2)
                    check(support.is_finite() and point.y<support.y and support.y-point.y<0.09,"equipment foot anchored to deck")
            check(foot.position.y+box.size.y*0.5>0.0 and housing.mesh.get_aabb().position.y==0.0,"foot intersects housing")
    var paint:=actor.get_meta("m02_paint") as StandardMaterial3D
    var deck_mat:=actor.get_node("Body/Deck").material_override as StandardMaterial3D
    var steel:=actor.get_node("Body/Bridge/Roof").material_override as StandardMaterial3D
    check(paint.albedo_texture!=null and deck_mat.albedo_texture!=null and steel.albedo_texture!=null,"all inspection textures present")
    check(paint.albedo_texture!=deck_mat.albedo_texture and paint.albedo_texture!=steel.albedo_texture and deck_mat.albedo_texture!=steel.albedo_texture,"distinct material treatment textures")
    check(paint.uv1_triplanar and deck_mat.uv1_triplanar and steel.uv1_triplanar,"triplanar material without UV seams")
    for material in [paint,deck_mat,steel]:
        var image: Image=material.albedo_texture.get_image()
        check(image.get_size()==Vector2i(64,64) and image.has_mipmaps() and image.get_format()==Image.FORMAT_RGB8,"bounded opaque inspection texture")
        check(not image.get_pixel(0,0).is_equal_approx(image.get_pixel(8,8)),"real surface variation")
    check(paint.albedo_texture==Art._inspection_texture("paint") and deck_mat.albedo_texture==Art._inspection_texture("deck") and steel.albedo_texture==Art._inspection_texture("steel"),"textures shared across inspection actors")

func capture(label: String) -> void:
    await process_frame
    await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    check(image!=null and not image.is_empty(),"native frame "+label)
    if image!=null and not image.is_empty():
        check(image.save_png(OUT+"/"+label+".png")==OK,"save "+label)

func _run() -> void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    var p: Dictionary = Arsenal.profile("missile_boat")
    check(p.get("code")=="M02" and p.get("domain")=="naval" and p.get("target_domains")==["naval"],"existing catalog identity")
    root.size = Vector2i(960,720)
    var scene := Node3D.new()
    root.add_child(scene)
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color("#25323c")
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color("#dce6ec")
    env.environment.ambient_light_energy = 0.65
    scene.add_child(env)
    for angle in [Vector3(-45,-35,0),Vector3(-35,145,0)]:
        var light := DirectionalLight3D.new()
        light.rotation_degrees = angle
        light.light_energy = 0.85
        scene.add_child(light)
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 6.7
    scene.add_child(camera)
    camera.position = Vector3(6,4.5,-7)
    camera.look_at(Vector3(0,0.3,0))
    camera.current = true
    check(Models.ROLES[-1]=="missile_boat" and Models.supports("missile_boat"),"factory role appended")
    var rows: Array = []
    var budgets: Array[Vector2i] = []
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var actor := Models.build("missile_boat",faction,true,lod)
            check(Art.has_model(actor),"actor identity")
            if actor==null:
                continue
            scene.add_child(actor)
            var baseline := counts(actor)
            var fitted := 0
            for part in actor.find_children("*","MeshInstance3D",true,false):
                if part.has_meta("m02_fitted_panel"):
                    fitted+=1
                    if faction==-1:
                        verify_closed_panel(part as MeshInstance3D)
            check(fitted==(3 if lod==6 else (7 if lod==8 else 16)),"complete fitted glazing and trim")
            if lod==13 and faction==-1:
                verify_deck_contact(actor)
                verify_surface_finish(actor)
                verify_inspection_equipment(actor)
                verify_hull_normals(actor)
                verify_inspection_hardware(actor)
            check(actor.has_meta("m02_finish_version")==(lod==13),"no inspection allocation in tactical LODs")
            if lod<13:
                if faction==-1:
                    verify_inspection_hardware(actor)
                check((actor.get_meta("m02_paint") as StandardMaterial3D).albedo_texture==null and (actor.get_node("Body/Deck").material_override as StandardMaterial3D).albedo_texture==null,"tactical materials unchanged")
            if lod==6:
                check(baseline==Vector2i(14,424),"unchanged LOD6 budget")
            elif lod==8:
                check(baseline==Vector2i(24,1200),"unchanged LOD8 budget")
            else:
                check(baseline==Vector2i(105,5416),"bounded exact hero finish budget")
            check(baseline.x>8 and baseline.y>100,"nonempty visible model")
            if faction==-1:
                budgets.append(baseline)
            else:
                check(baseline==budgets[-1],"faction topology parity")
            verify_naval_fx(actor,baseline)
            verify_inspection_fx(actor)
            var body := actor.get_node("Body") as Node3D
            var baseline_transform := body.transform
            for stage in range(5):
                for action in ["idle","move","attack","impact","sink"]:
                    for t in [0.0,0.25,0.5,0.75,1.0]:
                        check(Art.pose(actor,action,t,stage),"pose")
                        check(body.transform.is_finite(),"finite pose")
                Art.pose(actor,"idle",0.0,stage)
                check(actor.get_node("Body/Damage/Scorch").visible==(stage>=1),"scorch state")
                check(actor.get_node("Body/Damage/Smoke").visible==(stage>=2),"smoke state")
                check(actor.get_node("Body/Damage/Fire").visible==(stage>=3),"fire state")
            Art.pose(actor,"idle",0.0,3)
            var smoke_group := actor.get_node("Body/Damage/Smoke") as Node3D
            var fire_group := actor.get_node("Body/Damage/Fire") as Node3D
            check(smoke_group.get_child_count()==(4 if lod==13 else 2),"inspection smoke only")
            check(fire_group.get_child_count()==(6 if lod==13 else 2),"inspection flame layers only")
            if lod==13:
                for side in [-1,1]:
                    verify_closed_panel(fire_group.get_node("Flame_%d"%side) as MeshInstance3D)
                var extra := smoke_group.get_node("PuffD") as Node3D
                var tongue := fire_group.get_node("Flame_-1") as Node3D
                Art.animate_ambient(actor,0.25)
                var extra_mid := extra.transform
                var tongue_mid := tongue.transform
                Art.animate_ambient(actor,0.75)
                check(not extra.transform.is_equal_approx(extra_mid) and not tongue.transform.is_equal_approx(tongue_mid),"inspection FX animate")
                Art.pose(actor,"idle",0.25,3)
                check(extra.transform.is_equal_approx(extra_mid) and tongue.transform.is_equal_approx(tongue_mid),"inspection FX deterministic scrubbing")
                Art.pose(actor,"idle",0.0,3)
            var smoke_puff:=actor.get_node("Body/Damage/Smoke/PuffA") as Node3D
            var fire_mesh:=actor.get_node("Body/Damage/Fire") as Node3D
            var idle_body:=body.transform
            var idle_puff:=smoke_puff.transform
            var idle_fire:=fire_mesh.transform
            var damaged_budget:=counts(actor)
            check(Art.animate_ambient(actor,0.25),"ambient D3")
            check(not smoke_puff.transform.is_equal_approx(idle_puff) and not fire_mesh.transform.is_equal_approx(idle_fire),"ambient visibly changes smoke and fire")
            check(body.transform.is_equal_approx(idle_body) and counts(actor)==damaged_budget,"ambient does not move hull or allocate meshes")
            var mid_puff:=smoke_puff.transform
            Art.animate_ambient(actor,0.75)
            Art.animate_ambient(actor,0.25)
            check(smoke_puff.transform.is_equal_approx(mid_puff),"ambient deterministic phase")
            Art.pose(actor,"idle",0.0,0)
            check(not Art.animate_ambient(actor,0.25),"no ambient D0")
            check(body.transform.is_equal_approx(baseline_transform) and counts(actor)==baseline,"exact D0 restoration")
            check(Models.apply_faction_palette(actor,7)==1 and Models.apply_faction_palette(actor,faction)==1,"factory repaint restores faction")
            check(Models.pose_model("missile_boat",actor,"move",0.5),"factory movement pose")
            Models.restore_model_pose("missile_boat",actor)
            check(body.transform.is_equal_approx(baseline_transform),"factory restore")
            check(not Art.repaint(actor,99),"reject invalid faction")
            check(not Art.pose(actor,"move",NAN,0) and not Art.pose(actor,"move",INF,0),"reject nonfinite progress")
            rows.append({"lod":lod,"faction":faction,"meshes":baseline.x,"triangles":baseline.y})
            if lod==13:
                await capture("faction_%d"%faction)
                if faction==0:
                    for view in [Vector3(0,2,-8),Vector3(0,2,8),Vector3(8,2,0),Vector3(-8,2,0),Vector3(0,8,0.1),Vector3(0,-8,0.1)]:
                        camera.position=view
                        camera.look_at(Vector3(0,0.3,0))
                        await capture("view_%d"%[ [Vector3(0,2,-8),Vector3(0,2,8),Vector3(8,2,0),Vector3(-8,2,0),Vector3(0,8,0.1),Vector3(0,-8,0.1)].find(view)])
                    # Macro captures use the real actor, never a substituted
                    # inspection asset or enlarged detached detail.
                    camera.size=2.4
                    camera.position=Vector3(3.5,3.1,-5.0)
                    camera.look_at(Vector3(0,0.65,-1.55))
                    await capture("macro_bow")
                    camera.position=Vector3(-3.4,2.7,-4.0)
                    camera.look_at(Vector3(0,1.05,-0.55))
                    await capture("macro_bridge")
                    camera.position=Vector3(-5.5,1.6,1.8)
                    camera.look_at(Vector3(-0.55,0.45,1.15))
                    await capture("macro_port")
                    camera.position=Vector3(5.5,1.6,1.8)
                    camera.look_at(Vector3(0.55,0.45,1.15))
                    await capture("macro_starboard")
                    camera.size=6.7
                    camera.position=Vector3(6,4.5,-7)
                    camera.look_at(Vector3(0,0.3,0))
                    Art.pose(actor,"move",0.25,0)
                    await capture("action_move")
                    Art.pose(actor,"attack",0.30,0)
                    await capture("action_attack")
                    Art.pose(actor,"impact",0.20,2)
                    await capture("action_impact")
                    for stage in range(1,5):
                        Art.pose(actor,"idle",0.0,stage)
                        await capture("damage_%d"%stage)
                    # Opposite viewing angle must also distinguish smoke and fire.
                    camera.position=Vector3(-6,4.5,7)
                    camera.look_at(Vector3(0,0.3,0))
                    for stage in [2,3]:
                        Art.pose(actor,"idle",0.0,stage)
                        await capture("reverse_damage_%d"%stage)
                    camera.position=Vector3(6,4.5,-7)
                    camera.look_at(Vector3(0,0.3,0))
                    Art.pose(actor,"sink",0.7,4)
                    await capture("sinking")
            actor.free()
    check(budgets.size()==3 and budgets[0].y<budgets[1].y and budgets[1].y<budgets[2].y,"strict LOD budget")
    check(rows.size()==27,"all 27 variants")
    var receipt := FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    if receipt!=null:
        receipt.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"revision":Art.REVISION,"variants":rows,"failures":failures},"  "))
        receipt.close()
    else:
        check(false,"receipt write")
    scene.free()
    if failures==0:
        print("PASS M02 NATIVE V1: 27 variants, five damage stages, reversible poses and real frames")
    quit(0 if failures==0 else 1)
