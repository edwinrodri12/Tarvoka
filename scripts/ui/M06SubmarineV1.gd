extends RefCounted
## Original fictional M06 art candidate, not a tactical unit implementation.
## All dimensions are art-space units, with no real vessel specifications.
const REVISION: String = "1.0.0"
const FLAG: String = "m06_art_revision"
const Style = preload("res://scripts/ui/VisualStyle.gd")
static var _meshes: Dictionary = {}

static func lod_for(detail: int) -> int:
    return 13 if detail>=13 else (8 if detail>=8 else 6)

static func _mat(color: Color, metal: float, rough: float) -> StandardMaterial3D:
    var material:=StandardMaterial3D.new()
    material.albedo_color=color
    material.metallic=metal
    material.roughness=rough
    return material

static func _paint(faction: int) -> Color:
    return Color("#455767").lerp(Style.faction_color(faction),0.72) if faction>=0 else Color("#455767")

static func _node(parent: Node3D,label: String,position: Vector3=Vector3.ZERO) -> Node3D:
    var node:=Node3D.new()
    node.name=label
    node.position=position
    parent.add_child(node)
    return node

static func _part(parent: Node3D,label: String,mesh: Mesh,material: Material,position: Vector3=Vector3.ZERO) -> MeshInstance3D:
    var node:=MeshInstance3D.new()
    node.name=label
    node.mesh=mesh
    node.material_override=material
    node.position=position
    parent.add_child(node)
    return node

# Closed elliptical sections, with analytic smooth normals on the shell.
# End caps are independently shaded; no zero-width rings or open ends.
static func _triangle(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,na: Vector3,nb: Vector3,nc: Vector3,outward: Vector3) -> void:
    if (c-a).cross(b-a).dot(outward)<0.0:
        var swap:=b
        b=c
        c=swap
        swap=nb
        nb=nc
        nc=swap
    surface.set_normal(na)
    surface.add_vertex(a)
    surface.set_normal(nb)
    surface.add_vertex(b)
    surface.set_normal(nc)
    surface.add_vertex(c)

# Each row: z, half width, half height, center y.
static func _loft(key: String,rows: Array,sides: int) -> ArrayMesh:
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var rings: Array=[]
    var normals: Array=[]
    for i in range(rows.size()):
        var row: Array=rows[i]
        var previous: Array=rows[maxi(0,i-1)]
        var next: Array=rows[mini(rows.size()-1,i+1)]
        var dz: float=float(next[0])-float(previous[0])
        var dw: float=(float(next[1])-float(previous[1]))/dz
        var dh: float=(float(next[2])-float(previous[2]))/dz
        var dy: float=(float(next[3])-float(previous[3]))/dz
        var ring: Array[Vector3]=[]
        var bank: Array[Vector3]=[]
        for j in range(sides):
            var angle: float=TAU*float(j)/sides
            var x: float=cos(angle)
            var y: float=sin(angle)
            var nx: float=x/float(row[1])
            var ny: float=y/float(row[2])
            ring.append(Vector3(float(row[1])*x,float(row[3])+float(row[2])*y,float(row[0])))
            bank.append(Vector3(nx,ny,-nx*dw*x-ny*(dh*y+dy)).normalized())
        rings.append(ring)
        normals.append(bank)
    var surface:=SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(rings.size()-1):
        for j in range(sides):
            var k: int=(j+1)%sides
            var a: Vector3=rings[i][j]
            var b: Vector3=rings[i][k]
            var c: Vector3=rings[i+1][k]
            var d: Vector3=rings[i+1][j]
            var na: Vector3=normals[i][j]
            var nb: Vector3=normals[i][k]
            var nc: Vector3=normals[i+1][k]
            var nd: Vector3=normals[i+1][j]
            var out: Vector3=(na+nb+nc+nd).normalized()
            _triangle(surface,a,b,c,na,nb,nc,out)
            _triangle(surface,a,c,d,na,nc,nd,out)
    for i in [0,rings.size()-1]:
        var pole:=Vector3(0,float(rows[i][3]),float(rows[i][0]))
        var out:=Vector3.FORWARD if i==0 else Vector3.BACK
        for j in range(sides):
            _triangle(surface,pole,rings[i][j],rings[i][(j+1)%sides],out,out,out,out)
    var result:=surface.commit()
    _meshes[key]=result
    return result

static func _box(parent: Node3D,label: String,position: Vector3,size: Vector3,material: Material) -> MeshInstance3D:
    var key: String="box:"+str(size)
    if not _meshes.has(key):
        var mesh:=BoxMesh.new()
        mesh.size=size
        _meshes[key]=mesh
    return _part(parent,label,_meshes[key],material,position)

static func _rod(parent: Node3D,label: String,position: Vector3,radius: float,height: float,sides: int,material: Material) -> MeshInstance3D:
    var key: String="rod:%s:%s:%d"%[radius,height,sides]
    if not _meshes.has(key):
        var mesh:=CylinderMesh.new()
        mesh.top_radius=radius
        mesh.bottom_radius=radius
        mesh.height=height
        mesh.radial_segments=sides
        mesh.rings=0
        _meshes[key]=mesh
    return _part(parent,label,_meshes[key],material,position)

static func build(faction: int=-1,detail: int=13) -> Node3D:
    if faction< -1 or faction>=Style.FACTIONS.size():
        return null
    var lod:=lod_for(detail)
    var sides: int=16 if lod==13 else (12 if lod==8 else 8)
    var root:=Node3D.new()
    root.name="M06Submarino"
    root.set_meta(FLAG,REVISION)
    root.set_meta("m06_lod",lod)
    root.set_meta("m06_faction",faction)
    var paint:=_mat(_paint(faction),0.34,0.63)
    var dark:=_mat(Color("#222e39"),0.28,0.78)
    var steel:=_mat(Color("#677681"),0.50,0.52)
    var accent:=_mat(Color("#c0b293"),0.15,0.68)
    var body:=_node(root,"Body")
    var rows: Array=[[-2.72,0.07,0.07,0.32],[-2.30,0.48,0.43,0.32],[-1.48,0.72,0.59,0.32],[0.95,0.72,0.59,0.32],[2.08,0.37,0.32,0.32],[2.55,0.10,0.10,0.32]]
    if lod==13:
        rows.insert(1,[-2.54,0.25,0.23,0.32])
        rows.insert(3,[-1.93,0.62,0.53,0.32])
        rows.insert(rows.size()-1,[2.34,0.21,0.19,0.32])
    _part(body,"Hull",_loft("hull:%d"%lod,rows,sides),paint)
    # The raised sail intersects the upper hull, with a sculpted taper.
    _part(body,"Sail",_loft("sail:%d"%lod,[[-0.96,0.12,0.13,0.91],[-0.62,0.28,0.42,1.14],[0.19,0.29,0.43,1.14],[0.67,0.13,0.18,0.94]],sides),dark)
    _part(body,"SailCap",_loft("cap:%d"%lod,[[-0.65,0.12,0.028,1.51],[-0.45,0.23,0.065,1.55],[0.10,0.23,0.065,1.55],[0.26,0.12,0.028,1.51]],sides),steel)
    var mast:=_node(body,"Mast",Vector3(0,1.59,-0.22))
    _rod(mast,"Stem",Vector3(0,0.15,0),0.045,0.34,sides,steel)
    _box(mast,"Head",Vector3(0,0.32,-0.045),Vector3(0.13,0.09,0.19),dark)
    # Fictional fins, integrated into hull for a readable silhouette.
    for side in [-1,1]:
        var plane:=_part(body,"SideFin_%d"%side,_loft("sidefin:%d"%lod,[[-0.48,0.10,0.035,0.34],[-0.23,0.49,0.075,0.34],[0.34,0.37,0.055,0.34],[0.55,0.07,0.022,0.34]],sides),dark,Vector3(side*0.65,0,1.28))
        plane.rotation.y=side*0.13
    _part(body,"TailFin",_loft("tailfin:%d"%lod,[[1.28,0.07,0.15,0.55],[1.68,0.09,0.36,0.65],[2.15,0.07,0.29,0.58],[2.35,0.045,0.13,0.42]],sides),dark)
    _part(body,"LowerFin",_loft("lowerfin:%d"%lod,[[1.45,0.07,0.12,0.17],[1.76,0.085,0.28,0.03],[2.16,0.07,0.20,0.08],[2.34,0.04,0.09,0.23]],sides),dark)
    var drive:=_node(body,"Drive",Vector3(0,0.32,2.43))
    _part(drive,"Fairing",_loft("drive:%d"%lod,[[-0.08,0.14,0.14,0.0],[0.09,0.19,0.19,0.0],[0.23,0.12,0.12,0.0]],sides),steel)
    if lod>=8:
        for side in [-1,1]:
            _box(body,"SailMark_%d"%side,Vector3(side*0.272,1.20,-0.12),Vector3(0.035,0.13,0.27),paint)
        _rod(mast,"Secondary",Vector3(0.11,0.10,0.12),0.028,0.24,sides,steel)
    if lod==13:
        for i in range(3):
            var z: float=-1.75+i*0.47
            var top: float=0.83 if i==0 else 0.895
            _part(body,"DeckPlate_%d"%i,_loft("plate:%d"%i,[[-0.13,0.12,0.018,0.0],[-0.09,0.19,0.026,0.0],[0.09,0.19,0.026,0.0],[0.13,0.12,0.018,0.0]],12),steel,Vector3(0,top,z))
        _box(body,"SailAccent",Vector3(0,1.60,-0.40),Vector3(0.24,0.045,0.10),accent)
        for side in [-1,1]:
            _box(body,"SailTrim_%d"%side,Vector3(side*0.274,1.05,-0.06),Vector3(0.034,0.055,0.40),steel)
    var fx:=_node(body,"Damage",Vector3(0,0.65,0.65))
    _part(fx,"Scorch",_loft("scorch",[[-0.25,0.17,0.065,0.0],[0,0.27,0.10,0.0],[0.25,0.16,0.06,0.0]],12),_mat(Color("#171e24"),0.03,0.95),Vector3(0,0.20,0))
    _part(fx,"Impact",_loft("impact",[[-0.15,0.10,0.10,0.0],[0,0.24,0.24,0.0],[0.15,0.10,0.10,0.0]],12),_mat(Color("#e9b775"),0.0,0.8),Vector3(0.52,0.05,0))
    _part(fx,"Critical",_loft("critical",[[-0.12,0.10,0.07,0.0],[0,0.19,0.14,0.0],[0.12,0.09,0.06,0.0]],12),_mat(Color("#b76c35"),0.0,0.86),Vector3(0.0,0.30,0))
    pose(root,"idle",0.0,0)
    return root

static func has_model(root: Node3D) -> bool:
    return is_instance_valid(root) and root.get_meta(FLAG,"")==REVISION

# Presentation only. Submerged travel/damage does not change detection rules,
# HP or map occupancy. A dry inspection rig can still display the animation.
static func pose(root: Node3D,action: String,progress: float,stage: int) -> bool:
    if not has_model(root) or not is_finite(progress) or action not in ["idle","move","dive","surface","impact","sink"]:
        return false
    var t:=clampf(progress,0.0,1.0)
    var d:=clampi(stage,0,4)
    var body:=root.get_node("Body") as Node3D
    var mast:=body.get_node("Mast") as Node3D
    var fx:=body.get_node("Damage") as Node3D
    body.transform=Transform3D.IDENTITY
    mast.position=Vector3(0,1.59,-0.22)
    fx.get_node("Scorch").visible=d>=1
    fx.get_node("Critical").visible=d==3
    var impact:=fx.get_node("Impact") as MeshInstance3D
    impact.visible=false
    impact.scale=Vector3.ONE
    var phase: float=sin(t*TAU)
    if d==4:
        body.position.y=-2.8*(t if action=="sink" else 1.0)
        body.rotation.z=0.24*(t if action=="sink" else 1.0)
    elif action=="move":
        body.position.y=0.035*phase
        body.rotation.z=0.028*phase
    elif action in ["dive","surface"]:
        var blend: float=smoothstep(0.0,1.0,t)
        if action=="surface":
            blend=1.0-blend
        body.position.y=-1.4*blend
        body.rotation.x=0.10*sin(blend*PI)
        mast.position.y=1.59-0.22*blend
    elif action=="impact":
        var pulse: float=sin(t*PI)
        impact.visible=pulse>0.04
        impact.scale=Vector3.ONE*(0.5+pulse)
        body.rotation.z=0.08*pulse
    root.set_meta("m06_damage",d)
    return true
