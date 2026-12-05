extends RefCounted
## Inspection-only finish inspired by Bastion's physical joins and PBR grain.
## No changes to the silhouette, tactical mesh, actions or faction palette.
const FLAG:String="a08_inspection_finish_v110"
static var _grain_texture:ImageTexture
static var _rough_texture:ImageTexture
static var _fastener: CylinderMesh

static func _grain(rough:bool) -> ImageTexture:
    var cached:ImageTexture=_rough_texture if rough else _grain_texture
    if cached!=null:
        return cached
    var img:=Image.create(48,48,false,Image.FORMAT_RGBA8)
    for y in range(48):
        for x in range(48):
            var fine:float=float((x*73+y*151+x*y*29)%251)/250.0
            var grain:float=lerpf(0.85,1.0,fine) if rough else lerpf(0.93,1.0,fine)
            img.set_pixel(x,y,Color(grain,grain,grain,1.0))
    cached=ImageTexture.create_from_image(img)
    if rough:
        _rough_texture=cached
    else:
        _grain_texture=cached
    return cached

static func _coat(material:StandardMaterial3D) -> void:
    material.albedo_texture=_grain(false)
    material.roughness_texture=_grain(true)
    material.uv1_triplanar=true
    material.uv1_scale=Vector3(5,5,5)

static func _part(parent:Node3D,label:String,mesh:Mesh,mat:Material,at:Vector3) -> MeshInstance3D:
    var part:=MeshInstance3D.new()
    part.name=label
    part.mesh=mesh
    part.material_override=mat
    parent.add_child(part)
    part.position=at
    return part

static func _bolt(parent:Node3D,label:String,at:Vector3,mat:Material) -> void:
    if _fastener==null:
        _fastener=CylinderMesh.new()
        _fastener.radial_segments=6
        _fastener.rings=0
        _fastener.top_radius=0.016
        _fastener.bottom_radius=0.019
        _fastener.height=0.009
    _part(parent,label,_fastener,mat,at)

static func _box(parent:Node3D,label:String,at:Vector3,size:Vector3,mat:Material) -> void:
    var mesh:=BoxMesh.new()
    mesh.size=size
    _part(parent,label,mesh,mat,at)

static func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outside:Vector3) -> void:
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(outside)>0.0:
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(b)
        st.add_vertex(c)

static func _canopy_band() -> ArrayMesh:
    # Two closely spaced closed cross sections, on the existing canopy.
    # Narrow raised frame, not transparent glass or a floating decal.
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    var front:=PackedVector3Array()
    var rear:=PackedVector3Array()
    for i in range(16):
        var q:float=TAU*float(i)/16.0
        front.append(Vector3(0.233*cos(q),0.229+0.112*sin(q),-0.933))
        rear.append(Vector3(0.234*cos(q),0.232+0.112*sin(q),-0.907))
    for i in range(16):
        var j:int=(i+1)%16
        var outside:Vector3=(front[i]+front[j]+rear[i]+rear[j])*0.25-Vector3(0,0.23,-0.92)
        _face(st,front[i],front[j],rear[j],outside)
        _face(st,front[i],rear[j],rear[i],outside)
        _face(st,Vector3(0,0.229,-0.933),front[j],front[i],Vector3.FORWARD)
        _face(st,Vector3(0,0.232,-0.907),rear[i],rear[j],Vector3.BACK)
    st.generate_normals()
    return st.commit()

static func apply(root:Node3D,skin:StandardMaterial3D,armor:StandardMaterial3D,enamel:StandardMaterial3D,trim:StandardMaterial3D) -> bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or root.has_meta(FLAG):
        return false
    # Materials belong to this model; only grayscale textures are shared.
    # Repaint retains the official faction color and texture.
    for mat in [skin,armor,enamel]:
        _coat(mat)
    var body:=root.get_node("Airframe") as Node3D
    _part(body,"V110_CanopyCrossFrame",_canopy_band(),armor,Vector3.ZERO)
    for side in [-1,1]:
        var engine:=body.get_node("Nacelle_%d"%side) as Node3D
        # Fasteners seated on the existing ServiceRail's upper surface.
        for i in range(3):
            _bolt(engine,"V110_ServiceFastener_%d"%i,Vector3(0,0.181,0.16+float(i-1)*0.16),trim)
        var wing:=body.get_node("Wing_%d"%side) as Node3D
        var s:float=float(side)
        # Two small panel catches sit within the existing raised cover.
        _box(wing,"V110_AccessCatchFront",Vector3(s*0.53,0.129,-0.13),Vector3(0.045,0.014,0.027),trim)
        _box(wing,"V110_AccessCatchRear",Vector3(s*0.53,0.129,0.19),Vector3(0.045,0.014,0.027),trim)
    # Physical longitudinal joints on the dorsal spine, within its envelope.
    for side in [-1,1]:
        _box(body,"V110_SpineJoint_%d"%side,Vector3(float(side)*0.105,0.306,0.20),Vector3(0.012,0.014,0.38),trim)
    root.set_meta(FLAG,true)
    return true
