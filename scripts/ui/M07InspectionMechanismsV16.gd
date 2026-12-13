extends RefCounted
class_name TarvokaM07InspectionMechanismsV16

# Native sculpted mechanism detail, exclusively for the LOD13 art candidate.
# No new game action, hydraulic simulation, transport rule or frame callback.
const Art=preload("res://scripts/ui/M07LandingShipV1.gd")
static var _meshes:Dictionary={}

static func _annular(key:String,profile:Array[Vector2],segments:int)->ArrayMesh:
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    # Each profile entry is (radius, axial Z), ordered around the closed
    # cross-section. Revolve without filling the actual opening.
    var rings:Array[PackedVector3Array]=[]
    for p in profile:
        var ring:=PackedVector3Array()
        for j in range(segments):
            var theta:float=TAU*float(j)/float(segments)
            ring.append(Vector3(p.x*cos(theta),p.x*sin(theta),p.y))
        rings.append(ring)
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(profile.size()):
        tool.set_smooth_group(i)
        var k:int=(i+1)%profile.size()
        var step:Vector2=profile[k]-profile[i]
        # Profile is outer front -> outer back -> inner back -> inner
        # front; outward direction is (delta Z, negative delta radius).
        var local_normal:=Vector2(step.y,-step.x).normalized()
        for j in range(segments):
            var l:int=(j+1)%segments
            var theta:float=TAU*(float(j)+0.5)/float(segments)
            var outward:=Vector3(local_normal.x*cos(theta),local_normal.x*sin(theta),local_normal.y)
            Art._face(tool,rings[i][j],rings[k][j],rings[k][l],outward)
            Art._face(tool,rings[i][j],rings[k][l],rings[i][l],outward)
    tool.generate_normals()
    var mesh:ArrayMesh=tool.commit()
    _meshes[key]=mesh
    return mesh

static func _duct()->ArrayMesh:
    var profile:Array[Vector2]=[Vector2(0.235,-0.055),Vector2(0.245,-0.045),
        Vector2(0.245,0.075),Vector2(0.235,0.085),
        Vector2(0.218,0.085),Vector2(0.212,0.075),
        Vector2(0.212,-0.045),Vector2(0.218,-0.055)]
    return _annular("duct_v16",profile,16)

static func _eye()->ArrayMesh:
    var profile:Array[Vector2]=[Vector2(0.026,-0.009),Vector2(0.026,0.009),
        Vector2(0.013,0.009),Vector2(0.013,-0.009)]
    return _annular("eye_v16",profile,10)

static func _blade()->ArrayMesh:
    if _meshes.has("swept_blade_v16"):
        return _meshes["swept_blade_v16"] as ArrayMesh
    # Three radial stations, each with a twisted rectangular section.
    # Root enters the original hub, tip remains within the annular duct.
    var stations:Array[Vector4]=[Vector4(0.043,0.0,0.027,0.012),
        Vector4(0.110,-0.009,0.041,0.016),Vector4(0.185,-0.030,0.021,0.008)]
    var rings:Array[PackedVector3Array]=[]
    for i in range(stations.size()):
        var s:Vector4=stations[i]
        var ring:=PackedVector3Array()
        var angle:float=0.20+float(i)*0.20
        for q in [Vector2(-s.z,-s.w),Vector2(s.z,-s.w),Vector2(s.z,s.w),Vector2(-s.z,s.w)]:
            var v:Vector2=q.rotated(angle)
            ring.append(Vector3(s.y+v.x,s.x,v.y))
        rings.append(ring)
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_smooth_group(-1)
    for i in range(2):
        for j in range(4):
            var k:int=(j+1)%4
            var a:Vector3=rings[i][j]
            var b:Vector3=rings[i][k]
            var c:Vector3=rings[i+1][k]
            var d:Vector3=rings[i+1][j]
            var center:=Vector3((stations[i].y+stations[i+1].y)*0.5,(stations[i].x+stations[i+1].x)*0.5,0)
            var out:Vector3=(a+b+c+d)*0.25-center
            Art._face(tool,a,b,c,out)
            Art._face(tool,a,c,d,out)
    for i in [0,2]:
        var n:Vector3=Vector3.DOWN if i==0 else Vector3.UP
        Art._face(tool,rings[i][0],rings[i][1],rings[i][2],n)
        Art._face(tool,rings[i][0],rings[i][2],rings[i][3],n)
    tool.generate_normals()
    var result:ArrayMesh=tool.commit()
    _meshes["swept_blade_v16"]=result
    return result

static func apply(root:Node3D)->void:
    if root.get_meta("m07_finish_candidate","")!="1.6-inspection" or root.has_meta("m07_mechanism_finish_candidate"):
        return
    var ship:Node3D=root.get_node("Buque")
    var finish:Node3D=ship.get_node("AcabadoInspeccionV16")
    var steel:=Art._mat(Color("#75858a"),0.67,0.42)
    var dark:=Art._mat(Color("#39484d"),0.79,0.32)
    var bronze:=Art._mat(Color("#8c795e"),0.56,0.54)
    var ramp:Node3D=ship.get_node("Rampa")
    for side in [-1,1]:
        var s:float=float(side)
        # Existing hinge pivot and load-bearing barrel stay in place.
        var hinge:MeshInstance3D=ship.get_node("Bisagra_%d"%side)
        var barrel:=CylinderMesh.new()
        barrel.top_radius=0.055
        barrel.bottom_radius=0.055
        barrel.height=0.13
        barrel.radial_segments=16
        barrel.rings=0
        if not _meshes.has("hinge_barrel_v16"):
            _meshes["hinge_barrel_v16"]=barrel
        hinge.mesh=_meshes["hinge_barrel_v16"] as Mesh
        hinge.material_override=dark
        var cap:=Art._cylinder(ship,"TapaBisagraV16_%d"%side,Vector3(s*0.614,0.465,-1.56),0.043,0.028,12,steel)
        cap.rotation.z=PI*0.5
        var pin:=Art._cylinder(ship,"PasadorBisagraV16_%d"%side,Vector3(s*0.632,0.465,-1.56),0.024,0.018,10,bronze)
        pin.rotation.z=PI*0.5
        # Moving hinge leaf lies on the existing edge reinforcement and
        # follows its original pivot; central cargo lane is untouched.
        Art._box(ramp,"HojaBisagraV16_%d"%side,Vector3(s*0.485,0.078,-0.064),Vector3(0.060,0.025,0.10),steel)
        for i in range(2):
            Art._cylinder(ramp,"PernoHojaV16_%d_%d"%[side,i],Vector3(s*0.485,0.095,-0.036-0.052*i),0.012,0.013,8,bronze)
        # Replace flat tie-down blocks with actual closed annular eyes.
        for i in range(5):
            var eye:MeshInstance3D=finish.get_node("AnclajePuente_%d_%d"%[side,i])
            eye.mesh=_eye()
            eye.position.y=0.545
            eye.material_override=steel
        # Twin fixed annular ducts surround, but do not touch, the original
        # rotor pivot or any blade at any phase. Real inner wall, no alpha.
        var prop:Node3D=ship.get_node("Propulsor_%d"%side)
        var rotor:Node3D=prop.get_node("Rotor")
        Art._mesh(prop,"ToberaV16",_duct(),dark,Vector3.ZERO)
        Art._box(prop,"SoporteToberaV16",Vector3(0,0.237,-0.058),Vector3(0.062,0.035,0.10),steel)
        var cover:=Art._cylinder(rotor,"TapaRotorV16",Vector3(0,0,0.091),0.049,0.027,12,bronze)
        cover.rotation.x=PI*0.5
        for i in range(3):
            var blade:MeshInstance3D=rotor.get_node("Pala_%d"%i)
            blade.mesh=_blade()
            blade.position=Vector3.ZERO
            blade.material_override=bronze
    root.set_meta("m07_mechanism_finish_candidate","1.6")
