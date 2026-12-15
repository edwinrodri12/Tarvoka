extends SceneTree
const Art=preload("res://scripts/ui/A06TransportHelicopterV1.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const OUT:String="res://build/qa/a06-transport"
const ANGLES:Array[String]=["front","rear","left","right","top","bottom","three_quarter"]
const DIRS:Array[Vector3]=[Vector3.FORWARD,Vector3.BACK,Vector3.LEFT,Vector3.RIGHT,Vector3.UP,Vector3.DOWN,Vector3(5.3,4.2,-6.3)]
var failures:int=0

func _initialize()->void:
    _run.call_deferred()

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A06 "+label)

func snapshot(actor:Node3D)->Dictionary:
    var r:Dictionary={}
    for node in actor.find_children("*","Node3D",true,false):
        var part:=node as Node3D
        r[str(actor.get_path_to(part))]=[part.transform,part.visible]
    return r

func vkey(v:Vector3)->String:
    return str(Vector3i(roundi(v.x*100000.0),roundi(v.y*100000.0),roundi(v.z*100000.0)))

func closed(mesh:ArrayMesh)->bool:
    var faces:PackedVector3Array=mesh.get_faces()
    if faces.is_empty() or faces.size()%3!=0:return false
    var edges:Dictionary={}
    var orientation:Dictionary={}
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        if not a.is_finite() or not b.is_finite() or not c.is_finite() or (b-a).cross(c-a).length_squared()<0.000000000001:return false
        for j in range(3):
            var x:String=vkey(faces[i+j])
            var y:String=vkey(faces[i+(j+1)%3])
            var key:String=x+"|"+y if x<y else y+"|"+x
            edges[key]=int(edges.get(key,0))+1
            orientation[key]=int(orientation.get(key,0))+(1 if x<y else -1)
    for key in edges:
        if edges[key]!=2 or orientation[key]!=0:return false
    return true

func inventory(actor:Node3D,mesh_cache:Dictionary)->Dictionary:
    var triangles:int=0
    var meshes:int=0
    var materials:Dictionary={}
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var p:=node as MeshInstance3D
        check(p.mesh!=null and p.material_override is StandardMaterial3D,"actual mesh and PBR")
        if p.mesh==null or not p.material_override is StandardMaterial3D:continue
        var m:=p.material_override as StandardMaterial3D
        check(m.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque material")
        check(p.mesh.get_aabb().size.length_squared()>0.0,"nonempty extent")
        if p.mesh is ArrayMesh and not mesh_cache.has(p.mesh):
            check(closed(p.mesh as ArrayMesh),"watertight mesh "+str(actor.get_path_to(p)))
            mesh_cache[p.mesh]=true
        triangles+=floori(float(p.mesh.get_faces().size())/3.0)
        meshes+=1
        materials[m]=true
    return {"triangles":triangles,"meshes":meshes,"materials":materials.size()}

func panel_contract(actor:Node3D,lod:int)->void:
    var sides:int=8 if lod==6 else (16 if lod==13 else 12)
    for side in [-1,1]:
        for name in ["FactionPanel_%d"%side,"CabinWindow_%d_0"%side,"CabinWindow_%d_1"%side]:
            var part:=actor.get_node("Airframe/"+name) as MeshInstance3D
            var faces:PackedVector3Array=part.mesh.get_faces()
            var inside:int=0
            var outside:int=0
            for i in range(0,faces.size(),3):
                var offsets:=PackedFloat32Array()
                for j in range(3):
                    var p:Vector3=faces[i+j]
                    var d:float=absf(p.x)-Art.hull_x(p.y,p.z,sides)
                    offsets.append(d)
                    if d>0.0:
                        outside+=1
                        check(absf(d-0.022)<0.0002,"outer panel is seated")
                    else:
                        inside+=1
                        check(absf(d+0.050)<0.0002,"embedded panel anchor")
                var center:Vector3=(faces[i]+faces[i+1]+faces[i+2])/3.0
                var clearance:float=absf(center.x)-Art.hull_x(center.y,center.z,sides)
                if offsets[0]>0.0 and offsets[1]>0.0 and offsets[2]>0.0:
                    check(clearance>0.0,"outer panel triangle clears hull")
                elif offsets[0]<0.0 and offsets[1]<0.0 and offsets[2]<0.0:
                    check(clearance<0.0,"inner panel triangle intersects hull")
            check(inside>0 and outside>0,"closed embedded panel")

func livery_contract(actor:Node3D,faction:int,lod:int)->void:
    var paint:=actor.get_meta(Art.PAINT) as StandardMaterial3D
    var livery:=actor.get_meta(Art.LIVERY) as StandardMaterial3D
    check(paint!=null and livery!=null,"actual faction materials")
    if paint==null or livery==null:return
    check(paint.albedo_color.is_equal_approx(Art._enamel(faction)) and paint.albedo_texture==null,"consistent military enamel")
    check((paint==livery)==(lod==6),"lightweight tactical material")
    if faction>=0 and lod>=8:
        check(livery.albedo_texture!=null,"approved emblem atlas available")
        if livery.albedo_texture!=null:
            var image:Image=livery.albedo_texture.get_image()
            check(image!=null and image.get_size()==Vector2i(128,48),"actual livery dimensions")
            if image!=null:
                check(image.detect_alpha()==Image.ALPHA_NONE,"opaque composite")
    else:check(livery.albedo_texture==null,"neutral or lightweight livery")
    for side in [-1,1]:
        var p:=actor.get_node("Airframe/FactionPanel_%d"%side) as MeshInstance3D
        check(p.material_override==livery,"shared side panel livery")
        var arrays:Array=p.mesh.surface_get_arrays(0)
        var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
        check(verts.size()==uv.size(),"actual side panel UVs")
        for i in range(verts.size()):
            var expected:=Vector2(0.5-float(side)*(verts[i].z+0.08)/0.69,0.5-(verts[i].y-1.0)/0.26)
            check(uv[i].distance_to(expected)<0.0001,"readable nonmirrored livery")

func y_intersections(mesh:Mesh,x:float,z:float)->PackedFloat32Array:
    var ys:=PackedFloat32Array()
    var faces:PackedVector3Array=mesh.get_faces()
    for i in range(0,faces.size(),3):
        var hit:Variant=Geometry3D.ray_intersects_triangle(Vector3(x,4.0,z),Vector3.DOWN,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:ys.append(hit.y)
    ys.sort()
    return ys

# Conservative swept-volume test from actual mesh AABB corners, including
# all hub/airfoil/grip geometry. Actor-local so flight and wreck pose do not
# affect the relative clearance between the two rotor assemblies.
func rotor_envelope(rotor:Node3D,axis:int)->Vector3:
    var radius:float=0.0
    var low:float=INF
    var high:float=-INF
    for node in rotor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        var local:Transform3D=part.transform
        var parent:=part.get_parent() as Node3D
        while parent!=rotor:
            local=parent.transform*local
            parent=parent.get_parent() as Node3D
        for i in range(8):
            var p:Vector3=local*part.get_aabb().get_endpoint(i)
            var axial:float=p.y if axis==1 else p.x
            var radial:float=Vector2(p.x,p.z).length() if axis==1 else Vector2(p.y,p.z).length()
            radius=maxf(radius,radial)
            low=minf(low,axial)
            high=maxf(high,axial)
    return Vector3(radius,low,high)

func rotor_clearance(actor:Node3D)->float:
    var main:=actor.get_node("Airframe/MainRotor") as Node3D
    var tail:=actor.get_node("Airframe/TailRotor") as Node3D
    var m:Vector3=rotor_envelope(main,1)
    var t:Vector3=rotor_envelope(tail,0)
    var offset:Vector3=tail.position-main.position
    var dy:float=maxf(0.0,maxf(m.y-offset.y,offset.y-m.z))
    if dy>t.x:return dy-t.x
    var dx:float=maxf(0.0,maxf(offset.x+t.y,-offset.x-t.z))
    var dz:float=maxf(0.0,absf(offset.z)-sqrt(maxf(0.0,t.x*t.x-dy*dy)))
    return Vector2(dx,dz).length()-m.x

func mechanical_contract(actor:Node3D,lod:int)->void:
    check(rotor_clearance(actor)>0.04,"main and tail rotor swept volumes remain separate")
    var visor:=actor.get_node("Airframe/CockpitVisor") as MeshInstance3D
    var divider:=actor.get_node("Airframe/CockpitDivider") as MeshInstance3D
    for i in range(1,41):
        var z:float=lerpf(-1.55,-0.72,float(i)/41.0)
        for x in [-0.012,0.005,0.012]:
            var glass:=y_intersections(visor.mesh,x,z)
            var trim:=y_intersections(divider.mesh,x,z)
            check(glass.size()>=2 and trim.size()>=2,"closed windshield and mullion sections")
            if glass.size()>=2 and trim.size()>=2:
                check(trim[0]<glass[-1] and trim[-1]>glass[-1],"mullion embedded in glass surface")
    for side in [-1,1]:
        for name in ["Intake_%d"%side,"Exhaust_%d"%side]:
            var path:String="Airframe/"+name
            if lod==6:
                check(actor.get_node(path) is MeshInstance3D and not actor.has_node(path+"/Lip"),"lightweight engine mouth")
                continue
            var lip:=actor.get_node(path+"/Lip") as MeshInstance3D
            var recess:=actor.get_node(path+"/Recess") as MeshInstance3D
            var faces:PackedVector3Array=lip.mesh.get_faces()
            var nearest:float=-INF
            for i in range(0,faces.size(),3):
                var hit:Variant=Geometry3D.ray_intersects_triangle(Vector3(0,0,0.2),Vector3(0,0,-1),faces[i],faces[i+1],faces[i+2])
                if hit is Vector3:nearest=maxf(nearest,hit.z)
            check(absf(nearest-0.010)<0.0002 and absf(lip.get_aabb().end.z-0.065)<0.0002,"actual hollow engine mouth")
            check(recess.position.z>nearest and recess.position.z+0.003<lip.get_aabb().end.z,"recess behind retaining rim")
        for name in ["MainWheel_%d"%side,"NoseWheel_%d"%side]:
            var wheel:=actor.get_node("Airframe/"+name) as MeshInstance3D
            check((wheel.mesh is ArrayMesh)==(lod>=8),"bounded bevelled wheel profile")
    if lod==13:
        for side in [-1,1]:
            for bolt in range(5):
                check(actor.has_node("Airframe/HubBolt_%d_%d"%[side,bolt]),"hero physical wheel hub fastener")

func ramp_contract(actor:Node3D)->void:
    var saved:=snapshot(actor)
    var ramp:=actor.get_node("Airframe/CargoRamp") as Node3D
    var first:=ramp.get_node("ExtensionFirst") as MeshInstance3D
    var second:=ramp.get_node("ExtensionSecond") as MeshInstance3D
    for i in range(101):
        var t:float=float(i)/100.0
        check(Art.pose(actor,"load",t,0),"actual staged ramp")
        var low:float=INF
        for label in ["RampShell","ExtensionFirst","ExtensionSecond","Guide_-1","Guide_1"]:
            var part:=ramp.get_node(label) as MeshInstance3D
            for corner in range(8):
                var p:Vector3=ramp.transform*(part.transform*part.get_aabb().get_endpoint(corner))
                low=minf(low,p.y)
        check(low>=-0.001,"ramp never penetrates ground")
        var a:float=first.position.y
        var b:float=second.position.y
        check(a-0.26<=0.62 and b-0.26<=a+0.26,"overlapping telescopic stages")
        if i==50:
            check(low>=0.0 and low<=0.015 and a>0.65 and b>0.98,"deployed ramp reaches ground")
    check(Art.pose(actor,"idle",0.0,0) and snapshot(actor)==saved,"ramp exact stow")
    var floor:=actor.get_node("Airframe/CargoInterior/CargoFloor") as MeshInstance3D
    check(floor.get_aabb().size.z>=1.5 and floor.position.z-floor.get_aabb().size.z*0.5< -0.45,"extended physical cargo floor")
    for side in [-1,1]:
        check(actor.has_node("Airframe/CargoInterior/Bench_%d/Seat"%side) and actor.has_node("Airframe/CargoInterior/Bench_%d/Backrest"%side),"physical interior bench")

# Supplemental hero mechanics: use actual mesh bounds and material instances.
func mechanical_bounds(part:MeshInstance3D)->AABB:
    var points:AABB=part.get_aabb()
    var result:=AABB(part.transform*points.get_endpoint(0),Vector3.ZERO)
    for corner in range(1,8):
        result=result.expand(part.transform*points.get_endpoint(corner))
    return result

func attached(a:MeshInstance3D,b:MeshInstance3D)->bool:
    var overlap:AABB=mechanical_bounds(a).intersection(mechanical_bounds(b))
    return overlap.size.x>0.0001 and overlap.size.y>0.0001 and overlap.size.z>0.0001

func premium_mechanics_contract(actor:Node3D,lod:int)->void:
    var body:=actor.get_node("Airframe") as Node3D
    var rotor:=body.get_node("MainRotor") as Node3D
    if lod!=13:
        for path in ["MainGearSleeve_-1","MainGearSleeve_1","NoseGearSleeve","NoseAxle","NoseHub_-1","NoseHub_1","MainRotor/HubRetainer","MainRotor/Blade_0/GripRetainer"]:
            check(not body.has_node(path),"no premium mechanics in tactical tier "+path)
        return
    var hub:=rotor.get_node("Hub") as MeshInstance3D
    var cap:=rotor.get_node("HubRetainer") as MeshInstance3D
    check(hub.mesh is ArrayMesh and attached(hub,cap),"closed bevelled hub and seated cap")
    check(hub.material_override!=cap.material_override,"hub material contrast")
    for blade in range(4):
        var arm:=rotor.get_node("Blade_%d"%blade) as Node3D
        var grip:=arm.get_node("Grip") as MeshInstance3D
        var retainer:=arm.get_node("GripRetainer") as MeshInstance3D
        check(attached(grip,retainer) and grip.material_override!=retainer.material_override,"seated blade root retainer")
    var nose:=body.get_node("NoseStrut") as MeshInstance3D
    var sleeve:=body.get_node("NoseGearSleeve") as MeshInstance3D
    var axle:=body.get_node("NoseAxle") as MeshInstance3D
    check(attached(nose,sleeve) and attached(nose,axle) and nose.material_override!=sleeve.material_override,"connected nose gear piston and axle")
    for side in [-1,1]:
        var piston:=body.get_node("MainGearStrut_%d"%side) as MeshInstance3D
        var main_sleeve:=body.get_node("MainGearSleeve_%d"%side) as MeshInstance3D
        var wheel:=body.get_node("MainWheel_%d"%side) as MeshInstance3D
        var sponson:=body.get_node("WheelSponson_%d"%side) as MeshInstance3D
        var nose_wheel:=body.get_node("NoseWheel_%d"%side) as MeshInstance3D
        var nose_hub:=body.get_node("NoseHub_%d"%side) as MeshInstance3D
        check(attached(piston,main_sleeve) and attached(piston,wheel) and attached(main_sleeve,sponson),"connected main shock assembly")
        check(piston.material_override!=main_sleeve.material_override,"shock material contrast")
        check(attached(axle,nose_wheel) and attached(nose_wheel,nose_hub) and attached(axle,nose_hub),"seated nose wheel hardware")
    var original:=snapshot(actor)
    var parts:Array[MeshInstance3D]=[]
    for label in ["MainGearStrut_-1","MainGearStrut_1","MainGearSleeve_-1","MainGearSleeve_1","NoseStrut","NoseGearSleeve","NoseAxle","NoseHub_-1","NoseHub_1","MainWheel_-1","MainWheel_1","NoseWheel_-1","NoseWheel_1"]:
        parts.append(body.get_node(label) as MeshInstance3D)
    for i in range(101):
        check(Art.pose(actor,"destroy",float(i)/100.0,4),"premium mechanical wreck phase")
        for part in parts:
            for vertex in part.mesh.get_faces():
                check((body.transform*(part.transform*vertex)).y>=-0.0002,"wreck gear above ground "+str(part.name))
    check(not (rotor.get_node("Blade_2") as Node3D).visible,"retainer follows detached blade")
    check(Art.pose(actor,"idle",0.0,0) and snapshot(actor)==original,"exact premium mechanical repair")

func tire_finish_contract(actor:Node3D,lod:int)->void:
    var body:=actor.get_node("Airframe") as Node3D
    var names:Array[String]=["MainWheel_-1","MainWheel_1","NoseWheel_-1","NoseWheel_1"]
    var first:=body.get_node(names[0]) as MeshInstance3D
    var tire:=first.material_override as StandardMaterial3D
    if lod!=13:
        check(tire.albedo_texture==null and tire.roughness_texture==null,"unchanged tactical tire finish")
        return
    check(tire.albedo_texture!=null and tire.roughness_texture!=null,"hero tire separate maps")
    if tire.albedo_texture==null or tire.roughness_texture==null:return
    var albedo:Image=tire.albedo_texture.get_image()
    var rough:Image=tire.roughness_texture.get_image()
    for image in [albedo,rough]:
        check(image.get_size()==Vector2i(128,64) and image.has_mipmaps() and image.detect_alpha()==Image.ALPHA_NONE,"bounded opaque tire atlas")
    check(albedo.get_pixel(0,31).g<albedo.get_pixel(8,31).g and rough.get_pixel(0,31).r>rough.get_pixel(8,31).r,"tread groove contrast and roughness")
    check(albedo.get_pixel(8,31).g>albedo.get_pixel(8,0).g,"distinct tire tread and wall")
    check(tire!=(body.get_node("CargoInterior/Bench_1/Seat") as MeshInstance3D).material_override,"tread never on interior rubber")
    for label in names:
        var wheel:=body.get_node(label) as MeshInstance3D
        var radius:float=0.19 if label.begins_with("Main") else 0.15
        var width:float=0.16 if label.begins_with("Main") else 0.105
        var half:float=width*0.5
        var plain:=Art._loft([
            Vector4(-half,0.0,radius*0.83,radius*0.83),
            Vector4(-half*0.70,0.0,radius,radius),
            Vector4(half*0.70,0.0,radius,radius),
            Vector4(half,0.0,radius*0.83,radius*0.83)
        ],12,1.0)
        check(wheel.material_override==tire and wheel.mesh!=plain,"shared hero tire material and remapped mesh")
        check(wheel.mesh.get_faces()==plain.get_faces(),"exact unchanged tire triangle stream")
        var source:Array=plain.surface_get_arrays(0)
        var actual:Array=wheel.mesh.surface_get_arrays(0)
        check(source[Mesh.ARRAY_VERTEX]==actual[Mesh.ARRAY_VERTEX],"exact tire positions "+label)
        var expected_normals:PackedVector3Array=source[Mesh.ARRAY_NORMAL]
        var actual_normals:PackedVector3Array=actual[Mesh.ARRAY_NORMAL]
        check(expected_normals==actual_normals,"exact tire normals "+label)
        if expected_normals!=actual_normals and expected_normals.size()==actual_normals.size():
            var mismatches:int=0
            var max_error:float=0.0
            for i in range(expected_normals.size()):
                if expected_normals[i]!=actual_normals[i]:
                    mismatches+=1
                    max_error=maxf(max_error,expected_normals[i].distance_to(actual_normals[i]))
            print("A06_TIRE_NORMAL_DIAGNOSTIC ",label," mismatches=",mismatches," max_error=",max_error)
        var coords:PackedVector2Array=actual[Mesh.ARRAY_TEX_UV]
        var vertices:PackedVector3Array=actual[Mesh.ARRAY_VERTEX]
        check(coords.size()==vertices.size(),"complete tire UV stream")
        if coords.size()!=vertices.size():continue
        var saw_seam:bool=false
        var saw_wall:bool=false
        for i in range(0,coords.size(),3):
            var low:float=INF
            var high:float=-INF
            for j in range(3):
                var uv:Vector2=coords[i+j]
                var p:Vector3=vertices[i+j]
                check(uv.is_finite() and uv.y>=0.019 and uv.y<=0.981,"finite bounded tire UV")
                low=minf(low,uv.x)
                high=maxf(high,uv.x)
                if uv.x>=1.0:saw_seam=true
                if Vector2(p.x,p.y).length()<0.000001:
                    saw_wall=true
                    check(absf(uv.y-(0.02 if p.z<0.0 else 0.98))<0.00001,"sidewall center mapping")
            check(high-low<=0.084,"no angular seam smear")
        check(saw_seam and saw_wall,"actual wrapped seam and cap UVs")
    var neighbor:=Art.build(1,13)
    var other:MeshInstance3D=neighbor.get_node("Airframe/MainWheel_-1") as MeshInstance3D
    var material:=other.material_override as StandardMaterial3D
    check(other.mesh==first.mesh and material!=tire and material.albedo_texture==tire.albedo_texture and material.roughness_texture==tire.roughness_texture,"immutable shared tire mesh and maps, isolated material")
    neighbor.free()

func hero_finish_contract(actor:Node3D,lod:int)->void:
    var body:=actor.get_node("Airframe") as Node3D
    var skin:= (body.get_node("CargoMonocoque") as MeshInstance3D).material_override as StandardMaterial3D
    if lod!=13:
        check(skin.albedo_texture==null and skin.roughness_texture==null and is_equal_approx(skin.roughness,0.59),"unchanged tactical skin")
        check(not body.has_node("NoseRadome") and not body.has_node("AftServiceHatch_1"),"hero details excluded from tactical LODs")
        return
    var radome:=body.get_node("NoseRadome") as MeshInstance3D
    check(radome.get_aabb().position.z< -1.65 and radome.get_aabb().end.z> -1.40,"rounded nose overlaps original hull")
    for side in [-1,1]:
        for label in ["AftServiceHatch_%d"%side,"ForwardServiceHatch_%d"%side]:
            var hatch:=body.get_node(label) as MeshInstance3D
            var material:=hatch.material_override as StandardMaterial3D
            var image:Image=material.albedo_texture.get_image()
            check(image.get_size()==Vector2i(128,64) and image.has_mipmaps() and image.detect_alpha()==Image.ALPHA_NONE,"opaque shared service finish")
            for point in hatch.mesh.get_faces():
                var offset:float=absf(point.x)-Art.hull_x(point.y,point.z,16)
                check(absf(offset-0.022)<0.0002 or absf(offset+0.050)<0.0002,"seated physical hatch vertex")
    var ramp:=body.get_node("CargoRamp") as Node3D
    check((ramp.get_node("RampShell") as MeshInstance3D).material_override==skin,"hero ramp neutral metal")
    for i in range(101):
        check(Art.pose(actor,"load",float(i)/100.0,0),"hero ramp travel")
        for node in ramp.find_children("*","MeshInstance3D",true,false):
            var part:=node as MeshInstance3D
            for corner in range(8):
                var p:Vector3=ramp.transform*(part.transform*part.get_aabb().get_endpoint(corner))
                check(p.y>=-0.001,"all hero ramp hardware above ground")
    Art.pose(actor,"idle",0.0,0)
    check(body.has_node("Effects/Smoke/PlumeLobeA") and body.has_node("Effects/Smoke/PlumeLobeB"),"physical plume lobes")
    check(skin.albedo_texture!=null and skin.roughness_texture!=null,"hero independent PBR textures")
    if skin.albedo_texture==null or skin.roughness_texture==null:return
    var albedo:Image=skin.albedo_texture.get_image()
    var roughness:Image=skin.roughness_texture.get_image()
    for image in [albedo,roughness]:
        check(image.get_size()==Vector2i(256,256) and image.has_mipmaps() and image.detect_alpha()==Image.ALPHA_NONE,"opaque bounded mipmapped hero texture")
    check(albedo.get_pixel(0,0).r<albedo.get_pixel(12,12).r and albedo.get_pixel(4,8).r<albedo.get_pixel(12,12).r,"panel seams and fasteners")
    check(roughness.get_pixel(0,0).r>roughness.get_pixel(12,12).r and roughness.get_pixel(4,8).r<roughness.get_pixel(12,12).r,"independent surface roughness")
    var neighbor:=Models.build("transport_heli",0,true,13)
    var other:= (neighbor.get_node("Airframe/CargoMonocoque") as MeshInstance3D).material_override as StandardMaterial3D
    check(skin!=other and skin.albedo_texture==other.albedo_texture and skin.roughness_texture==other.roughness_texture,"shared immutable maps, isolated skin material")
    var original:Color=skin.albedo_color
    var other_color:Color=other.albedo_color
    var state:=snapshot(actor)
    check(Art.pose(actor,"idle",0.0,4),"hero wreck")
    check(skin.albedo_color.r<original.r*0.7 and other.albedo_color==other_color,"visible damage without neighbor contamination")
    var lowest:float=INF
    for label in ["MainWheel_-1","MainWheel_1","NoseWheel_-1","NoseWheel_1"]:
        var wheel:=body.get_node(label) as MeshInstance3D
        for vertex in wheel.mesh.get_faces():
            lowest=minf(lowest,(body.transform*(wheel.transform*vertex)).y)
    check(lowest>=-0.0001 and lowest<0.001,"wreck rests on actual wheel geometry")
    check((body.get_node("MainRotor/Blade_1") as Node3D).rotation.x>0.1,"bent remaining rotor")
    check((body.get_node("Effects/Smoke") as Node3D).scale.x>1.5 and (body.get_node("Effects/Fire") as Node3D).scale.x>1.3,"larger wreck smoke and fire")
    check(Art.pose(actor,"idle",0.0,0) and snapshot(actor)==state and skin.albedo_color==original,"exact hero material and pose restoration")
    neighbor.free()

func matrix()->Array[Dictionary]:
    var records:Array[Dictionary]=[]
    var mesh_cache:Dictionary={}
    var previous:int=0
    for lod in [6,8,13]:
        var baseline:Dictionary={}
        for faction in range(-1,8):
            var actor:=Models.build("transport_heli",faction,true,lod)
            check(actor!=null,"factory variant")
            if actor==null:continue
            check(actor.has_meta(Art.FLAG) and actor.get_meta("a06_lod")==lod and actor.get_meta("a06_faction")==faction,"identity")
            livery_contract(actor,faction,lod)
            var stats:=inventory(actor,mesh_cache)
            if baseline.is_empty():
                baseline=stats
                panel_contract(actor,lod)
                ramp_contract(actor)
                mechanical_contract(actor,lod)
                premium_mechanics_contract(actor,lod)
                tire_finish_contract(actor,lod)
                hero_finish_contract(actor,lod)
            check(stats==baseline,"same geometry budget across factions")
            var saved:=snapshot(actor)
            var ramp:=actor.get_node("Airframe/CargoRamp") as Node3D
            var main:=actor.get_node("Airframe/MainRotor") as Node3D
            var tail:=actor.get_node("Airframe/TailRotor") as Node3D
            check(not Art.pose(actor,"attack",0.5,0) and not Art.pose(actor,"move",NAN,0) and snapshot(actor)==saved,"invalid visual action is atomic")
            for action in ["move","hover","land","load","unload","impact"]:
                check(Models.pose_model("transport_heli",actor,action,0.37),"factory action "+action)
                check(snapshot(actor)!=saved,"actual visual movement "+action)
                if action in ["load","unload"]:check(ramp.rotation.x>1.0,"real ramp hinge")
                if action in ["move","hover","land"]:check(absf(main.rotation.y)>0.1 and absf(tail.rotation.x)>0.1,"both rotors")
                Models.restore_model_pose("transport_heli",actor)
                check(snapshot(actor)==saved,"exact idle restore "+action)
            for stage in range(1,5):
                check(Art.pose(actor,"idle",0.0,stage),"damage")
                check(snapshot(actor)!=saved,"visible damage state")
                check((actor.get_node("Airframe/Effects/Smoke") as Node3D).visible==(stage>=2),"smoke stage")
                check((actor.get_node("Airframe/Effects/Fire") as Node3D).visible==(stage>=3),"fire stage")
                check((main.get_node("Blade_2") as Node3D).visible==(stage<4),"wreck rotor")
            check(Art.pose(actor,"destroy",0.5,4) and Art.pose(actor,"idle",0.0,0) and snapshot(actor)==saved,"exact repair")
            var neighbor:=Models.build("transport_heli",faction,true,lod)
            var paint:=actor.get_meta(Art.PAINT) as StandardMaterial3D
            var other:=neighbor.get_meta(Art.PAINT) as StandardMaterial3D
            var before:Color=other.albedo_color
            var other_livery:=neighbor.get_meta(Art.LIVERY) as StandardMaterial3D
            var previous_texture:Texture2D=other_livery.albedo_texture
            check(paint!=other and (actor.get_node("Airframe/CargoMonocoque") as MeshInstance3D).mesh==(neighbor.get_node("Airframe/CargoMonocoque") as MeshInstance3D).mesh,"actor material isolation and shared mesh")
            check(Models.apply_faction_palette(actor,(faction+2)%8)==1 and other.albedo_color==before,"isolated repaint")
            check(other_livery.albedo_texture==previous_texture,"neighbor emblem unchanged")
            livery_contract(actor,(faction+2)%8,lod)
            check(not Art.repaint(actor,8),"invalid faction")
            records.append({"lod":lod,"faction":faction,"budget":stats})
            neighbor.free()
            actor.free()
        var count:int=int(baseline.get("triangles",0))
        check(count>previous and count<={6:2700,8:3800,13:5800}[lod],"ascending bounded triangle budgets")
        previous=count
    check(records.size()==27,"complete matrix")
    return records

func view_corners(actor:Node3D)->PackedVector3Array:
    var points:=PackedVector3Array()
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var p:=node as MeshInstance3D
        if not p.is_visible_in_tree():continue
        for i in range(8):points.append(p.to_global(p.get_aabb().get_endpoint(i)))
    return points

func camera_contract(studio:Control,actor:Node3D)->void:
    var viewport:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    var aspect:float=float(viewport.size.x)/float(viewport.size.y)
    check(camera.near==0.5 and camera.far==24.0 and camera.size>0.0,"real A06 clipping planes")
    for yaw in range(0,360,45):
        actor.rotation_degrees.y=float(yaw)
        for entry in [["idle",0.0,0],["load",0.5,0],["move",0.37,0],["destroy",1.0,4]]:
            check(Art.pose(actor,entry[0],entry[1],entry[2]),"camera pose")
            for p in view_corners(actor):
                var local:Vector3=camera.to_local(p)
                check(absf(local.x)<camera.size*aspect*0.5 and absf(local.y)<camera.size*0.5 and -local.z>camera.near and -local.z<camera.far,"actual default camera contains every pose")
    actor.rotation_degrees.y=0.0
    Art.pose(actor,"idle",0.0,0)

func capture(studio:Control,actor:Node3D,tag:String,folder:String,direction:Vector3)->Dictionary:
    var viewport:=studio.get("preview") as SubViewport
    var camera:=studio.get("camera") as Camera3D
    var points:=view_corners(actor)
    check(not points.is_empty(),"visible bounds")
    if points.is_empty():return {}
    var bounds:=AABB(points[0],Vector3.ZERO)
    for p in points:bounds=bounds.expand(p)
    var center:Vector3=bounds.get_center()
    var dir:Vector3=direction.normalized()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    camera.near=0.5
    camera.far=24.0
    camera.global_position=center+dir*10.0
    camera.look_at(center,Vector3.FORWARD if absf(dir.y)>0.99 else Vector3.UP)
    var aspect:float=float(viewport.size.x)/float(viewport.size.y)
    var half_x:float=0.0
    var half_y:float=0.0
    for p in points:
        var local:Vector3=camera.to_local(p)
        half_x=maxf(half_x,absf(local.x))
        half_y=maxf(half_y,absf(local.y))
        check(-local.z>camera.near and -local.z<camera.far,"unclipped depth")
    camera.size=2.0*maxf(half_y,half_x/aspect)*1.18
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=viewport.get_texture().get_image()
    check(image!=null and not image.is_empty(),"actual framebuffer")
    if image==null or image.is_empty():return {}
    check(image.save_png(folder+"/"+tag+".png")==OK,"capture "+tag)
    return {"width":image.get_width(),"height":image.get_height(),"camera":str(camera.global_transform),"size":camera.size}

func choose(studio:Control,role:String)->void:
    var picker:=studio.get("role_picker") as OptionButton
    var idx:int=Models.ROLES.find(role)
    check(idx>=0 and idx<picker.item_count,"shared selector "+role)
    if idx<0 or idx>=picker.item_count:return
    picker.select(idx)
    picker.item_selected.emit(idx)
    await process_frame

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    var records:=matrix()
    root.size=Vector2i(1280,720)
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    check(studio.call("_studio_role_from_link_key","a06")=="transport_heli" and studio.call("_studio_role_from_link_key","helicoptero_transporte")=="transport_heli","fixed entry aliases")
    var shared_camera:=studio.get("camera") as Camera3D
    var original_camera:Transform3D=shared_camera.transform
    var original_clip:=Vector2(shared_camera.near,shared_camera.far)
    await choose(studio,"transport_heli")
    var actor:=studio.get("model_root") as Node3D
    check(actor!=null and actor.has_meta(Art.FLAG) and actor.get_meta("a06_lod")==13,"shared hero")
    if actor==null:
        quit(1)
        return
    var picker:=studio.get("faction_picker") as OptionButton
    var damage:=studio.get("damage_picker") as OptionButton
    check(picker.visible and picker.item_count==8 and damage.visible and damage.item_count==5,"shared faction and damage controls")
    for faction in range(8):
        picker.select(faction)
        picker.item_selected.emit(faction)
        check(studio.get("model_root")==actor and actor.get_meta("a06_faction")==faction,"actual repaint")
    picker.select(0)
    picker.item_selected.emit(0)
    var pristine:=snapshot(actor)
    studio.call("_studio_run_animation","a06_load")
    await create_timer(0.65).timeout
    check((actor.get_node("Airframe/CargoRamp") as Node3D).rotation.x>0.5,"native tween opens actual ramp")
    studio.call("_studio_run_animation","stop")
    check(snapshot(actor)==pristine,"native stop restores")
    for lod in [6,8,13]:
        studio.call("_studio_run_animation","a06_lod%d"%lod)
        actor=studio.get("model_root") as Node3D
        check(actor.has_meta(Art.FLAG) and actor.get_meta("a06_lod")==lod and actor.get_meta("a06_faction")==0,"native LOD")
    # Real desktop and compact layout, default camera before manual matrix.
    studio.set_process(false)
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await process_frame
        studio.call("_update_camera")
        camera_contract(studio,actor)
    root.size=Vector2i(1280,720)
    await process_frame
    await process_frame
    var frames:Dictionary={}
    actor.rotation_degrees.y=0.0
    for i in range(ANGLES.size()):
        frames[ANGLES[i]]=await capture(studio,actor,ANGLES[i],folder,DIRS[i])
    var poses:Dictionary={}
    for entry in [["load",0.5,0],["move",0.37,0],["impact",0.37,1],["idle",0.0,2],["idle",0.0,3],["destroy",1.0,4]]:
        check(Art.pose(actor,entry[0],entry[1],entry[2]),"render pose")
        var key:String="%s_d%d"%[entry[0],entry[2]]
        poses[key]=await capture(studio,actor,key,folder,Vector3(5.3,3.4,6.3))
    check(Art.pose(actor,"idle",0.0,0),"repair rendered actor")
    frames["repaired"]=await capture(studio,actor,"repaired",folder,DIRS[6])
    studio.set_process(true)
    await choose(studio,"apc")
    var apc:=studio.get("model_root") as Node3D
    check(apc!=null and not apc.has_meta(Art.FLAG),"neighbor role unaffected")
    check(shared_camera.transform.is_equal_approx(original_camera) and Vector2(shared_camera.near,shared_camera.far).is_equal_approx(original_clip),"shared camera restoration")
    await choose(studio,"transport_heli")
    check((studio.get("model_root") as Node3D).get_meta("a06_lod")==13,"clean reentry")
    studio.queue_free()
    await process_frame
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"variants":records,"frames":frames,"poses":poses,"failures":failures},"  "))
        file.close()
    else:check(false,"receipt")
    if failures==0:print("PASS A06 TRANSPORT: 27 variants, closed meshes, actual shared Studio and 14 renders")
    quit(0 if failures==0 else 1)
