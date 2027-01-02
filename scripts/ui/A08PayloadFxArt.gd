extends RefCounted
## Original low-poly tactical VFX. Two single-surface shared meshes,
## independent of faction, combat state and the Studio aircraft asset.
static var _flash: ArrayMesh
static var _smoke: ArrayMesh
static var _flash_material: StandardMaterial3D
static var _smoke_material: StandardMaterial3D

static func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outside:Vector3,tint:Color) -> void:
    var cross:Vector3=(b-a).cross(c-a)
    if cross.dot(outside)<0.0:
        st.set_normal(-cross.normalized())
        st.set_color(tint)
        st.add_vertex(a)
        st.set_color(tint)
        st.add_vertex(b)
        st.set_color(tint)
        st.add_vertex(c)
    else:
        st.set_normal(cross.normalized())
        st.set_color(tint)
        st.add_vertex(a)
        st.set_color(tint)
        st.add_vertex(c)
        st.set_color(tint)
        st.add_vertex(b)

static func _ring(center:Vector3,extent:Vector3,count:int,phase:float,scalloped:bool=false) -> PackedVector3Array:
    var points:=PackedVector3Array()
    for i in range(count):
        var a:float=TAU*float(i)/float(count)+phase
        var radial:float=1.0 if not scalloped or i%2==0 else 0.62
        points.append(center+Vector3(extent.x*cos(a)*radial,0,extent.z*sin(a)*radial))
    return points

static func _shell(st:SurfaceTool,rings:Array[PackedVector3Array],bottom:Vector3,top:Vector3,center:Vector3,palette:Array[Color]) -> void:
    var count:int=rings[0].size()
    for i in range(count):
        var j:int=(i+1)%count
        _triangle(st,bottom,rings[0][i],rings[0][j],Vector3.DOWN,palette[0])
        for band in range(rings.size()-1):
            var a:Vector3=rings[band][i]
            var b:Vector3=rings[band][j]
            var c:Vector3=rings[band+1][j]
            var d:Vector3=rings[band+1][i]
            var normal:Vector3=(a+b+c+d)*0.25-center
            normal.y=0.0
            _triangle(st,a,b,c,normal,palette[band+1])
            _triangle(st,a,c,d,normal,palette[band+1])
        _triangle(st,rings[-1][i],top,rings[-1][j],Vector3.UP,palette[-1])

static func flash_mesh() -> ArrayMesh:
    if _flash==null:
        var st:=SurfaceTool.new()
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
        var rings:Array[PackedVector3Array]=[
            _ring(Vector3(0,-0.16,0),Vector3(0.34,0,0.34),12,0.0),
            _ring(Vector3(0,0.02,0),Vector3(0.62,0,0.62),12,0.0,true),
            _ring(Vector3(0,0.26,0),Vector3(0.29,0,0.29),12,0.0)]
        _shell(st,rings,Vector3(0,-0.32,0),Vector3(0,0.52,0),Vector3.ZERO,
            [Color("#ef7837"),Color("#ffad50"),Color("#ffdc8a"),Color("#fff4ce")])
        _flash=st.commit()
    return _flash

static func _puff(st:SurfaceTool,center:Vector3,extent:Vector3,phase:float) -> void:
    var rings:Array[PackedVector3Array]=[
        _ring(center+Vector3.DOWN*extent.y*0.46,Vector3(extent.x*0.87,0,extent.z*0.87),8,phase),
        _ring(center+Vector3.UP*extent.y*0.42,Vector3(extent.x*0.89,0,extent.z*0.89),8,phase+0.13)]
    _shell(st,rings,center+Vector3.DOWN*extent.y,center+Vector3.UP*extent.y,center,
        [Color("#343436"),Color("#4e5052"),Color("#737577")])

static func smoke_mesh() -> ArrayMesh:
    if _smoke==null:
        var st:=SurfaceTool.new()
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
        _puff(st,Vector3(-0.20,0.0,0.05),Vector3(0.29,0.30,0.29),0.0)
        _puff(st,Vector3(0.18,0.14,-0.05),Vector3(0.28,0.31,0.28),0.39)
        _puff(st,Vector3(0.02,0.39,0.0),Vector3(0.23,0.26,0.23),0.18)
        _smoke=st.commit()
    return _smoke

static func material(flash:bool) -> StandardMaterial3D:
    var existing:StandardMaterial3D=_flash_material if flash else _smoke_material
    if existing!=null:
        return existing
    var result:=StandardMaterial3D.new()
    result.vertex_color_use_as_albedo=true
    result.albedo_color=Color.WHITE
    result.roughness=1.0
    if flash:
        result.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        _flash_material=result
    else:
        # Black: the switches of the loose pieces of the units (BattleWarmup3D).
        result.emission_enabled=true
        _smoke_material=result
    return result
