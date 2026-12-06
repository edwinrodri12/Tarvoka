extends RefCounted
## Inspection-only finish inspired by Bastion's physical joins and PBR grain.
## No changes to the silhouette, tactical mesh, actions or faction palette.
const FLAG:String="a08_inspection_finish_v110"
const REAR_FLAG:String="a08_inspection_finish_v1101"
const SATIN_FLAG:String="a08_inspection_finish_v1102"
const PANEL_FLAG:String="a08_inspection_finish_v1103"
# Optional review, not a new published revision. The approved default stays intact.
const SURFACE_FLAG:String="a08_surface_atlas_review"
static var _wing_surface_albedo:ImageTexture
static var _wing_surface_roughness:ImageTexture
static var _wing_surface_meshes:Dictionary={}
const MAX_SURFACE_MESHES:int=8
static var _satin_albedo:ImageTexture
static var _satin_roughness:ImageTexture
static var _rim: ArrayMesh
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

# Dedicated immutable texture pair for the inspection satin coat. Mipmaps
# suppress procedural grain shimmer as the Studio camera zooms out.
static func _satin_grain(rough:bool) -> ImageTexture:
    var cached:ImageTexture=_satin_roughness if rough else _satin_albedo
    if cached!=null:
        return cached
    var img:=Image.create(48,48,false,Image.FORMAT_RGBA8)
    for y in range(48):
        for x in range(48):
            var grain:float=float((x*73+y*151+x*y*29)%251)/250.0
            var brush:float=float((x*3+y)%13)/12.0
            var value:float=lerpf(0.89,1.0,0.76*grain+0.24*brush)
            if rough:
                value=lerpf(0.90,1.0,grain)
            img.set_pixel(x,y,Color(value,value,value,1.0))
    img.generate_mipmaps()
    cached=ImageTexture.create_from_image(img)
    if rough:
        _satin_roughness=cached
    else:
        _satin_albedo=cached
    return cached

static func _satin_coat(mat:StandardMaterial3D,roughness:float) -> void:
    mat.albedo_texture=_satin_grain(false)
    mat.roughness_texture=_satin_grain(true)
    mat.roughness=roughness
    mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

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

# Sample the actual triangulated supporting skin in parent coordinates,
# never an estimated AABB top. These calls run only during Studio build.
static func surface_y(support:MeshInstance3D,x:float,z:float) -> float:
    if not is_instance_valid(support) or support.mesh==null or not is_finite(x) or not is_finite(z):
        return -INF
    var faces:PackedVector3Array=support.mesh.get_faces()
    var top:float=-INF
    for i in range(0,faces.size(),3):
        var hit:Variant=Geometry3D.ray_intersects_triangle(Vector3(x,2.0,z),Vector3.DOWN,support.transform*faces[i],support.transform*faces[i+1],support.transform*faces[i+2])
        if hit is Vector3 and hit.is_finite():
            top=maxf(top,hit.y)
    return top

static func _fitted_plate(parent:Node3D,label:String,support:MeshInstance3D,center:Vector2,size:Vector2,mat:Material) -> bool:
    var lower:=PackedVector3Array()
    var upper:=PackedVector3Array()
    for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
        var at:Vector2=center+corner*size*0.5
        var height:float=surface_y(support,at.x,at.y)
        if not is_finite(height):
            return false
        lower.append(Vector3(at.x,height-0.003,at.y))
        upper.append(Vector3(at.x,height+0.011,at.y))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    for i in range(1,3):
        _face(st,upper[0],upper[i],upper[i+1],Vector3.UP)
        _face(st,lower[0],lower[i],lower[i+1],Vector3.DOWN)
    for i in range(4):
        var j:int=(i+1)%4
        var normal:Vector3=(upper[i]+upper[j])*0.5-Vector3(center.x,0,center.y)
        normal.y=0.0
        _face(st,lower[i],lower[j],upper[j],normal)
        _face(st,lower[i],upper[j],upper[i],normal)
    st.generate_normals()
    var part:=_part(parent,label,st.commit(),mat,Vector3.ZERO)
    part.set_meta("a08_v110_support",support.name)
    return true

# Closed four-sided service-hatch perimeter. Four rings share the
# actual airfoil. Halve the initial chamfered topology to preserve the
# full aircraft's original <4500 triangle ceiling, including hidden FX.
static func _hatch_loop(half_size:Vector2) -> PackedVector2Array:
    var x:float=half_size.x
    var z:float=half_size.y
    return PackedVector2Array([Vector2(-x,-z),Vector2(x,-z),Vector2(x,z),Vector2(-x,z)])

static func _fitted_hatch(parent:Node3D,label:String,support:MeshInstance3D,center:Vector2,mat:Material) -> bool:
    var loops:Array[PackedVector2Array]=[
        _hatch_loop(Vector2(0.085,0.115)),
        _hatch_loop(Vector2(0.072,0.102))]
    var outer_bottom:=PackedVector3Array()
    var outer_top:=PackedVector3Array()
    var inner_bottom:=PackedVector3Array()
    var inner_top:=PackedVector3Array()
    for ring in range(2):
        for local in loops[ring]:
            var at:Vector2=center+local
            var y:float=surface_y(support,at.x,at.y)
            if not is_finite(y):
                return false
            if ring==0:
                outer_bottom.append(Vector3(at.x,y-0.003,at.y))
                outer_top.append(Vector3(at.x,y+0.011,at.y))
            else:
                inner_bottom.append(Vector3(at.x,y-0.003,at.y))
                inner_top.append(Vector3(at.x,y+0.011,at.y))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    for i in range(4):
        var j:int=(i+1)%4
        var outside:Vector3=(outer_top[i]+outer_top[j])*0.5-Vector3(center.x,0,center.y)
        outside.y=0.0
        _face(st,outer_top[i],outer_top[j],inner_top[j],Vector3.UP)
        _face(st,outer_top[i],inner_top[j],inner_top[i],Vector3.UP)
        _face(st,outer_bottom[i],outer_bottom[j],inner_bottom[j],Vector3.DOWN)
        _face(st,outer_bottom[i],inner_bottom[j],inner_bottom[i],Vector3.DOWN)
        _face(st,outer_bottom[i],outer_bottom[j],outer_top[j],outside)
        _face(st,outer_bottom[i],outer_top[j],outer_top[i],outside)
        _face(st,inner_bottom[i],inner_bottom[j],inner_top[j],-outside)
        _face(st,inner_bottom[i],inner_top[j],inner_top[i],-outside)
    st.generate_normals()
    var part:=_part(parent,label,st.commit(),mat,Vector3.ZERO)
    part.set_meta("a08_v110_support",support.name)
    return true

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

# A shallow closed annular trim seated in the existing opaque exhaust
# face. No exposed interior, no changes to the underlying engine model.
static func _rear_rim() -> ArrayMesh:
    if _rim!=null:
        return _rim
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    var rings:Array[PackedVector3Array]=[]
    for section in [Vector3(0.114,0.085,0.882),Vector3(0.112,0.083,0.902),Vector3(0.081,0.060,0.902),Vector3(0.083,0.062,0.882)]:
        var ring:=PackedVector3Array()
        for i in range(12):
            var angle:float=TAU*float(i)/12.0
            ring.append(Vector3(section.x*cos(angle),section.y*sin(angle),section.z))
        rings.append(ring)
    for i in range(12):
        var j:int=(i+1)%12
        var normal:Vector3=Vector3(cos(TAU*(float(i)+0.5)/12.0),sin(TAU*(float(i)+0.5)/12.0),0)
        for k in range(4):
            var next:int=(k+1)%4
            var outside:Vector3=normal if k==0 else (Vector3.BACK if k==1 else (-normal if k==2 else Vector3.FORWARD))
            _face(st,rings[k][i],rings[k][j],rings[next][j],outside)
            _face(st,rings[k][i],rings[next][j],rings[next][i],outside)
    st.generate_normals()
    _rim=st.commit()
    return _rim

static func apply(root:Node3D,skin:StandardMaterial3D,armor:StandardMaterial3D,enamel:StandardMaterial3D,trim:StandardMaterial3D,rear_finish:bool=true,satin_finish:bool=true,panel_finish:bool=true) -> bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or root.has_meta(FLAG):
        return false
    # Materials belong to this model; only grayscale textures are shared.
    # Repaint retains the official faction color and texture.
    for mat in [skin,armor,enamel]:
        _coat(mat)
    if satin_finish:
        _satin_coat(skin,0.72)
        _satin_coat(armor,0.79)
        _satin_coat(enamel,0.76)
        root.set_meta(SATIN_FLAG,true)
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
        var cover:=wing.get_node("AccessCover") as MeshInstance3D
        _fitted_plate(wing,"V110_AccessCatchFront",cover,Vector2(s*0.53,-0.13),Vector2(0.045,0.027),trim)
        _fitted_plate(wing,"V110_AccessCatchRear",cover,Vector2(s*0.53,0.19),Vector2(0.045,0.027),trim)
    # Closed longitudinal plates follow the actual dorsal surface.
    var spine:=body.get_node("DorsalSpine") as MeshInstance3D
    for side in [-1,1]:
        _fitted_plate(body,"V110_SpineJoint_%d"%side,spine,Vector2(float(side)*0.105,0.20),Vector2(0.012,0.38),trim)
    if rear_finish:
        var seam_material:=armor.duplicate() as StandardMaterial3D
        seam_material.albedo_color=Color("#46545e")
        seam_material.roughness=0.78
        var rim_material:=trim.duplicate() as StandardMaterial3D
        rim_material.albedo_color=Color("#7d8990")
        rim_material.metallic=0.62
        rim_material.roughness=0.58
        for side in [-1,1]:
            var s:float=float(side)
            var wing:=body.get_node("Wing_%d"%side) as Node3D
            var shell:=wing.get_node("WingShell") as MeshInstance3D
            _fitted_plate(wing,"V1101_PanelJoinForward",shell,Vector2(s*0.97,0.18),Vector2(0.016,0.24),seam_material)
            _fitted_plate(wing,"V1101_PanelJoinAft",shell,Vector2(s*0.95,0.62),Vector2(0.23,0.016),seam_material)
            var engine:=body.get_node("Nacelle_%d"%side) as Node3D
            _part(engine,"V1101_ExhaustLiner",_rear_rim(),rim_material,Vector3.ZERO)
        root.set_meta(REAR_FLAG,true)
        if satin_finish and panel_finish:
            var hull:=body.get_node("Fuselage") as MeshInstance3D
            # Keep all new details on surviving inner wing/hull geometry.
            # The outer wing can disappear in D4; no independent detail can float.
            for side in [-1,1]:
                var s:float=float(side)
                var wing:=body.get_node("Wing_%d"%side) as Node3D
                var shell:=wing.get_node("WingShell") as MeshInstance3D
                _fitted_hatch(wing,"V1103_ServiceHatch",shell,Vector2(s*0.87,0.44),seam_material)
                _fitted_plate(wing,"V1103_HatchCatchFront",shell,Vector2(s*0.87,0.39),Vector2(0.024,0.018),rim_material)
                _fitted_plate(wing,"V1103_HatchCatchRear",shell,Vector2(s*0.87,0.49),Vector2(0.024,0.018),rim_material)
                _fitted_plate(body,"V1103_FuselageJoin_%d"%side,hull,Vector2(s*0.32,0.22),Vector2(0.018,0.36),seam_material)
            root.set_meta(PANEL_FLAG,true)
    root.set_meta(FLAG,true)
    return true

# Span/chord atlas: shared neutral material detail, not faction-specific paint.
# It follows the real WingShell and OuterWing coordinates. No overlay meshes,
# transparency, additional triangles or shader requirement on mobile.
static func _surface_atlas(rough:bool) -> ImageTexture:
    var cached:ImageTexture=_wing_surface_roughness if rough else _wing_surface_albedo
    if cached!=null:
        return cached
    var image:=Image.create(256,256,false,Image.FORMAT_RGBA8)
    var base_value:float=0.95 if rough else 0.96
    image.fill(Color(base_value,base_value,base_value,1.0))
    # Broad replaceable panel faces with restrained satin variation.
    var face_value:float=0.86 if rough else 0.90
    for region in [Rect2i(106,92,48,125),Rect2i(157,120,47,93),Rect2i(205,153,50,48)]:
        image.fill_rect(region,Color(face_value,face_value,face_value,1.0))
    var joint:float=0.99 if rough else 0.68
    var edge:float=0.90 if rough else 0.85
    for seam in [Rect2i(105,82,2,140),Rect2i(154,107,2,126),Rect2i(203,137,2,82),
                 Rect2i(107,213,47,2),Rect2i(156,207,48,2),Rect2i(205,195,51,2)]:
        image.fill_rect(seam,Color(joint,joint,joint,1.0))
    for lip in [Rect2i(108,82,1,130),Rect2i(157,108,1,98),Rect2i(206,139,1,55)]:
        image.fill_rect(lip,Color(edge,edge,edge,1.0))
    # Flush fastener rows are part of the surface, not protruding hardware.
    var fastener:float=0.98 if rough else 0.75
    var center:float=0.84 if rough else 0.91
    for row in [Vector3i(112,91,204),Vector3i(161,124,200),Vector3i(210,153,191)]:
        for y in range(row.y,row.z,13):
            image.fill_rect(Rect2i(row.x,y,3,3),Color(fastener,fastener,fastener,1.0))
            image.set_pixel(row.x+1,y+1,Color(center,center,center,1.0))
    image.generate_mipmaps()
    cached=ImageTexture.create_from_image(image)
    if rough:
        _wing_surface_roughness=cached
    else:
        _wing_surface_albedo=cached
    return cached

static func _surface_wing_mesh(source:Mesh) -> ArrayMesh:
    if not source is ArrayMesh or source.get_surface_count()!=1:
        return null
    var cached:=_wing_surface_meshes.get(source) as ArrayMesh
    if cached!=null:
        return cached
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var uv:=PackedVector2Array()
    uv.resize(vertices.size())
    for i in range(vertices.size()):
        var p:Vector3=vertices[i]
        # Same neutral layout on left/right surfaces, continuous across the tip.
        uv[i]=Vector2(clampf(absf(p.x)/1.84,0.0,1.0),clampf((p.z+0.96)/2.14,0.0,1.0))
    arrays[Mesh.ARRAY_TEX_UV]=uv
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    if result.get_faces()!=source.get_faces():
        return null
    if _wing_surface_meshes.size()<MAX_SURFACE_MESHES:
        _wing_surface_meshes[source]=result
    return result

static func apply_surface_review(root:Node3D,enamel:StandardMaterial3D) -> bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(PANEL_FLAG) or root.has_meta(SURFACE_FLAG):
        return false
    var parts:Array[MeshInstance3D]=[]
    var meshes:Array[ArrayMesh]=[]
    # Prepare every replacement before mutating the model.
    for side in [-1,1]:
        for label in ["WingShell","OuterWing"]:
            var part:=root.get_node_or_null("Airframe/Wing_%d/%s"%[side,label]) as MeshInstance3D
            if part==null or part.material_override!=enamel:
                return false
            var replacement:=_surface_wing_mesh(part.mesh)
            if replacement==null:
                return false
            parts.append(part)
            meshes.append(replacement)
    var surface:=enamel.duplicate() as StandardMaterial3D
    surface.albedo_texture=_surface_atlas(false)
    surface.roughness_texture=_surface_atlas(true)
    surface.uv1_triplanar=false
    surface.uv1_scale=Vector3.ONE
    surface.uv1_offset=Vector3.ZERO
    surface.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    for i in range(parts.size()):
        parts[i].mesh=meshes[i]
        parts[i].material_override=surface
    root.set_meta("a08_surface_enamel",surface)
    root.set_meta(SURFACE_FLAG,true)
    return true
