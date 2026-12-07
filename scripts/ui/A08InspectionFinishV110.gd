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
const RELIEF_FLAG:String="a08_surface_relief_review"
static var _relief_wing_normal:ImageTexture
static var _relief_axial_albedo:ImageTexture
static var _relief_axial_roughness:ImageTexture
static var _relief_axial_normal:ImageTexture
static var _relief_meshes:Dictionary={}
const MAX_RELIEF_MESHES:int=12
const END_FINISH_FLAG:String="a08_end_finish_review"
static var _end_meshes:Dictionary={}
static var _end_albedo:ImageTexture
static var _end_roughness:ImageTexture
static var _end_normal:ImageTexture
const MAX_END_MESHES:int=8
const HARDWARE_FLAG:String="a08_hardware_finish_review"
const STRUCTURE_FLAG:String="a08_structural_panel_review"
const STRUCTURE_TRIANGLE_BUDGET:int=476
const COCKPIT_FLAG:String="a08_cockpit_intake_review"
const COCKPIT_TRIANGLE_BUDGET:int=440
# Cache only immutable optional inspection geometry. Never retain Node3D or
# material references. Exact serialized faces/transform/parameters guard
# against instance-ID reuse, changed supports and hash collisions.
const MAX_REVIEW_GEOMETRY:int=32
static var _review_geometry:Dictionary={}
static var _review_hits:int=0
static var _review_misses:int=0

static func review_geometry_cache_stats() -> Dictionary:
    return {"entries":_review_geometry.size(),"hits":_review_hits,"misses":_review_misses}

static func clear_review_geometry_cache() -> void:
    _review_geometry.clear()
    _review_hits=0
    _review_misses=0

static func _review_geometry_payload(support:MeshInstance3D,kind:String,parameters:Array) -> PackedByteArray:
    if not is_instance_valid(support) or support.mesh==null:
        return PackedByteArray()
    return var_to_bytes([kind,parameters,support.transform,support.mesh.get_faces()])

static func _review_geometry_lookup(payload:PackedByteArray) -> ArrayMesh:
    if payload.is_empty(): return null
    var key:String=payload.hex_encode().sha256_text()
    var entry:Variant=_review_geometry.get(key)
    if entry is Array and entry.size()==2 and entry[0]==payload:
        _review_hits+=1
        return entry[1] as ArrayMesh
    _review_misses+=1
    return null

static func _review_geometry_store(payload:PackedByteArray,mesh:ArrayMesh) -> ArrayMesh:
    if mesh!=null and not payload.is_empty() and _review_geometry.size()<MAX_REVIEW_GEOMETRY:
        var key:String=payload.hex_encode().sha256_text()
        if not _review_geometry.has(key):
            _review_geometry[key]=[payload,mesh]
    return mesh
static var _hardware_albedo:ImageTexture
static var _hardware_roughness:ImageTexture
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

# A separate opt-in finish experiment. Atlas depth is represented by a
# tangent-space normal map, never by detached decals or extra geometry.
static func _normal_from_height(height:Image,strength:float) -> ImageTexture:
    var size:int=height.get_width()
    var image:=Image.create(size,size,false,Image.FORMAT_RGBA8)
    for y in range(size):
        for x in range(size):
            var dx:float=(height.get_pixel((x+1)%size,y).r-height.get_pixel((x+size-1)%size,y).r)*strength
            var dy:float=(height.get_pixel(x,(y+1)%size).r-height.get_pixel(x,(y+size-1)%size).r)*strength
            var n:Vector3=Vector3(-dx,-dy,1.0).normalized()
            image.set_pixel(x,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5,1.0))
    image.generate_mipmaps()
    return ImageTexture.create_from_image(image)

static func _wing_relief() -> ImageTexture:
    if _relief_wing_normal==null:
        # Use the existing neutral atlas as a bounded height field.
        _relief_wing_normal=_normal_from_height(_surface_atlas(false).get_image(),2.0)
    return _relief_wing_normal

static func _axial_atlas(channel:int) -> ImageTexture:
    var cached:ImageTexture=_relief_axial_albedo if channel==0 else (_relief_axial_roughness if channel==1 else _relief_axial_normal)
    if cached!=null:
        return cached
    var image:=Image.create(256,256,false,Image.FORMAT_RGBA8)
    var base_value:float=0.96 if channel==0 else (0.94 if channel==1 else 0.5)
    image.fill(Color(base_value,base_value,base_value,1.0))
    var face:float=0.90 if channel==0 else (0.83 if channel==1 else 0.54)
    var joint:float=0.72 if channel==0 else (0.99 if channel==1 else 0.29)
    var rim:float=0.89 if channel==0 else (0.90 if channel==1 else 0.65)
    # Circumferential joints align around the shell; avoid the tips.
    for z in [78,151,205]:
        image.fill_rect(Rect2i(0,z,256,2),Color(joint,joint,joint,1.0))
        image.fill_rect(Rect2i(0,z+2,256,1),Color(rim,rim,rim,1.0))
    # Two mirrored long service panels on the shoulders; not the glazing.
    for x in [48,168]:
        image.fill_rect(Rect2i(x,96,40,44),Color(face,face,face,1.0))
        for rect in [Rect2i(x,96,40,2),Rect2i(x,138,40,2),Rect2i(x,98,2,40),Rect2i(x+38,98,2,40)]:
            image.fill_rect(rect,Color(joint,joint,joint,1.0))
        for y in [102,132]:
            for u in [x+5,x+32]:
                image.fill_rect(Rect2i(u,y,3,3),Color(joint,joint,joint,1.0))
                image.set_pixel(u+1,y+1,Color(rim,rim,rim,1.0))
    if channel==2:
        cached=_normal_from_height(image,2.0)
        _relief_axial_normal=cached
    else:
        image.generate_mipmaps()
        cached=ImageTexture.create_from_image(image)
        if channel==0:
            _relief_axial_albedo=cached
        else:
            _relief_axial_roughness=cached
    return cached

static func _relief_mesh(source:Mesh,axial:bool) -> ArrayMesh:
    if not source is ArrayMesh or source.get_surface_count()!=1:
        return null
    var key:Array=[source,axial]
    var cached:=_relief_meshes.get(key) as ArrayMesh
    if cached!=null:
        return cached
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    if vertices.size()!=normals.size() or vertices.is_empty():
        return null
    var uv:=PackedVector2Array()
    if not axial:
        if not arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
            return null
        uv=arrays[Mesh.ARRAY_TEX_UV]
        if uv.size()!=vertices.size():
            return null
    else:
        # Native lofts are unindexed triangles. Unwrap across the hidden
        # underside seam per triangle, without splitting any geometry.
        if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
            return null
        if vertices.size()%3!=0:
            return null
        var bounds:AABB=source.get_aabb()
        if bounds.size.z<=0.0:
            return null
        uv.resize(vertices.size())
        for i in range(vertices.size()):
            var p:Vector3=vertices[i]
            uv[i]=Vector2(atan2(p.x,p.y)/TAU+0.5,(p.z-bounds.position.z)/bounds.size.z)
        for i in range(0,vertices.size(),3):
            var low:float=minf(uv[i].x,minf(uv[i+1].x,uv[i+2].x))
            var high:float=maxf(uv[i].x,maxf(uv[i+1].x,uv[i+2].x))
            if high-low>0.5:
                for j in range(i,i+3):
                    if uv[j].x<0.5:
                        uv[j].x+=1.0
    var tangents:=PackedFloat32Array()
    tangents.resize(vertices.size()*4)
    for i in range(vertices.size()):
        var p:Vector3=vertices[i]
        var n:Vector3=normals[i].normalized()
        var direction:Vector3=Vector3(p.y,-p.x,0).normalized() if axial else Vector3(-1.0 if p.x<0 else 1.0,0,0)
        var tangent:Vector3=direction-n*n.dot(direction)
        if tangent.length_squared()<0.000001:
            tangent=Vector3.FORWARD-n*n.dot(Vector3.FORWARD)
        if tangent.length_squared()<0.000001:
            tangent=Vector3.RIGHT-n*n.dot(Vector3.RIGHT)
        tangent=tangent.normalized()
        if not tangent.is_finite() or tangent.length_squared()<0.9:
            return null
        tangents[i*4]=tangent.x
        tangents[i*4+1]=tangent.y
        tangents[i*4+2]=tangent.z
        tangents[i*4+3]=1.0 if n.cross(tangent).dot(Vector3.BACK)>=0.0 else -1.0
    arrays[Mesh.ARRAY_TEX_UV]=uv
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    if result.get_faces()!=source.get_faces() or result.get_aabb()!=source.get_aabb():
        return null
    if _relief_meshes.size()<MAX_RELIEF_MESHES:
        _relief_meshes[key]=result
    return result

static func apply_relief_review(root:Node3D) -> bool:
    if not is_instance_valid(root) or not root.has_meta(SURFACE_FLAG) or root.has_meta(RELIEF_FLAG):
        return false
    var parts:Array[MeshInstance3D]=[]
    var meshes:Array[ArrayMesh]=[]
    var labels:Array[String]=["Wing_-1/WingShell","Wing_-1/OuterWing","Wing_1/WingShell","Wing_1/OuterWing",
        "Fuselage","Nacelle_-1/EngineShell","Nacelle_1/EngineShell"]
    for i in range(labels.size()):
        var part:=root.get_node_or_null("Airframe/"+labels[i]) as MeshInstance3D
        if part==null or not part.material_override is StandardMaterial3D:
            return false
        var replacement:=_relief_mesh(part.mesh,i>=4)
        if replacement==null:
            return false
        parts.append(part)
        meshes.append(replacement)
    var wing:=parts[0].material_override.duplicate() as StandardMaterial3D
    wing.normal_enabled=true
    wing.normal_texture=_wing_relief()
    wing.normal_scale=0.65
    var axial:=parts[4].material_override.duplicate() as StandardMaterial3D
    axial.albedo_texture=_axial_atlas(0)
    axial.roughness_texture=_axial_atlas(1)
    axial.normal_enabled=true
    axial.normal_texture=_axial_atlas(2)
    axial.normal_scale=0.65
    axial.uv1_triplanar=false
    axial.uv1_scale=Vector3.ONE
    axial.uv1_offset=Vector3.ZERO
    axial.texture_repeat=true
    axial.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    for i in range(parts.size()):
        parts[i].mesh=meshes[i]
        parts[i].material_override=wing if i<4 else axial
    root.set_meta("a08_surface_enamel",wing)
    root.set_meta(RELIEF_FLAG,true)
    return true

# Separate UV islands for the flat end faces, with a circumferential
# service-cover detail. The sidewall retains the certified axial atlas.
# Fin panels share this atlas but use the larger rectangular upper island.
static func _end_atlas(channel:int) -> ImageTexture:
    var cached:ImageTexture=_end_albedo if channel==0 else (_end_roughness if channel==1 else _end_normal)
    if cached!=null:
        return cached
    var image:=Image.create(256,256,false,Image.FORMAT_RGBA8)
    var base_value:float=0.96 if channel==0 else (0.94 if channel==1 else 0.5)
    var joint:float=0.71 if channel==0 else (0.99 if channel==1 else 0.30)
    var face:float=0.88 if channel==0 else (0.84 if channel==1 else 0.55)
    var lip:float=0.94 if channel==0 else (0.90 if channel==1 else 0.66)
    image.fill(Color(base_value,base_value,base_value,1.0))
    # Sidewall region: 0..191. Copy the previous atlas for the axial shell.
    var side:Image=_axial_atlas(channel if channel!=2 else 0).get_image()
    if channel==2:
        # Neutral height values derived from the same authored side panel layout.
        # Albedo intensity is only a height input, not a normal texture.
        pass
    side.clear_mipmaps()
    side.resize(256,192,Image.INTERPOLATE_BILINEAR)
    image.blit_rect(side,Rect2i(0,0,256,192),Vector2i.ZERO)
    # Two end-face islands: rear and nose. The rims are closed rings
    # in UV space and all texels stay inside the reserved lower strip.
    for center_x in [48,144]:
        for y in range(194,254):
            for x in range(center_x-30,center_x+30):
                var radius:float=Vector2(float(x-center_x)/28.0,float(y-224)/28.0).length()
                var value:float=base_value
                if radius<0.84: value=face
                if absf(radius-0.84)<0.045: value=joint
                if absf(radius-0.73)<0.035: value=lip
                if radius<0.30: value=base_value
                if absf(radius-0.30)<0.04: value=joint
                image.set_pixel(x,y,Color(value,value,value,1.0))
        for offset in [Vector2i(0,-17),Vector2i(17,0),Vector2i(0,17),Vector2i(-17,0)]:
            image.fill_rect(Rect2i(Vector2i(center_x,224)+offset-Vector2i.ONE,Vector2i(3,3)),Color(joint,joint,joint,1.0))
    if channel==2:
        cached=_normal_from_height(image,1.5)
        _end_normal=cached
    else:
        image.generate_mipmaps()
        cached=ImageTexture.create_from_image(image)
        if channel==0: _end_albedo=cached
        else: _end_roughness=cached
    return cached

static func _end_mesh(source:Mesh,fin:bool) -> ArrayMesh:
    if not source is ArrayMesh or source.get_surface_count()!=1:
        return null
    var key:Array=[source,fin]
    var cached:=_end_meshes.get(key) as ArrayMesh
    if cached!=null:
        return cached
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    if vertices.size()!=normals.size() or vertices.size()%3!=0:
        return null
    if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
        return null
    var bounds:AABB=source.get_aabb()
    if bounds.size.x<=0 or bounds.size.y<=0 or bounds.size.z<=0:
        return null
    var uv:=PackedVector2Array()
    var tangents:=PackedFloat32Array()
    uv.resize(vertices.size())
    tangents.resize(vertices.size()*4)
    var old_uv:PackedVector2Array
    if not fin:
        old_uv=arrays[Mesh.ARRAY_TEX_UV]
        if old_uv.size()!=vertices.size(): return null
    for i in range(0,vertices.size(),3):
        var first:Vector3=vertices[i]
        var cap:bool=not fin and absf(vertices[i+1].z-first.z)<0.000001 and absf(vertices[i+2].z-first.z)<0.000001 and (absf(first.z-bounds.position.z)<0.000001 or absf(first.z-bounds.end.z)<0.000001)
        for j in range(i,i+3):
            var p:Vector3=vertices[j]
            var n:Vector3=normals[j].normalized()
            var tangent:Vector3
            var handed:float
            if cap:
                var front:bool=absf(first.z-bounds.position.z)<0.000001
                var center_x:float=48.0 if front else 144.0
                # Use each cap's actual radius, not the larger fuselage AABB.
                # Scaling the narrow caps into the island keeps their rings readable.
                var extent:=Vector2.ZERO
                for k in range(vertices.size()):
                    if absf(vertices[k].z-first.z)<0.000001:
                        extent.x=maxf(extent.x,absf(vertices[k].x))
                        extent.y=maxf(extent.y,absf(vertices[k].y))
                if minf(extent.x,extent.y)<=0.0: return null
                uv[j]=Vector2((center_x+clampf(p.x/extent.x,-1,1)*26.0)/256.0,(224.0+clampf(p.y/extent.y,-1,1)*26.0)/256.0)
                tangent=Vector3.RIGHT-n*n.dot(Vector3.RIGHT)
                handed=1.0 if n.cross(tangent).dot(Vector3.UP)>=0.0 else -1.0
            elif fin:
                uv[j]=Vector2(0.19+0.59*(p.y-bounds.position.y)/bounds.size.y,0.12+0.59*(p.z-bounds.position.z)/bounds.size.z)
                tangent=Vector3.UP-n*n.dot(Vector3.UP)
                handed=1.0 if n.cross(tangent).dot(Vector3.BACK)>=0.0 else -1.0
            else:
                uv[j]=Vector2(old_uv[j].x,old_uv[j].y*0.74)
                tangent=Vector3(p.y,-p.x,0).normalized()
                tangent-=n*n.dot(tangent)
                handed=1.0 if n.cross(tangent).dot(Vector3.BACK)>=0.0 else -1.0
            if tangent.length_squared()<0.000001:
                tangent=Vector3.FORWARD-n*n.dot(Vector3.FORWARD)
            if tangent.length_squared()<0.000001:
                tangent=Vector3.RIGHT-n*n.dot(Vector3.RIGHT)
            tangent=tangent.normalized()
            if not tangent.is_finite() or tangent.length_squared()<0.9: return null
            tangents[j*4]=tangent.x
            tangents[j*4+1]=tangent.y
            tangents[j*4+2]=tangent.z
            tangents[j*4+3]=handed
    arrays[Mesh.ARRAY_TEX_UV]=uv
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    if result.get_faces()!=source.get_faces() or result.get_aabb()!=source.get_aabb(): return null
    if _end_meshes.size()<MAX_END_MESHES: _end_meshes[key]=result
    return result

static func apply_end_finish_review(root:Node3D) -> bool:
    if not is_instance_valid(root) or not root.has_meta(RELIEF_FLAG) or root.has_meta(END_FINISH_FLAG):
        return false
    var labels:Array[String]=["Fuselage","Nacelle_-1/EngineShell","Nacelle_1/EngineShell","Fin_-1/FinShell","Fin_1/FinShell"]
    var parts:Array[MeshInstance3D]=[]
    var replacements:Array[ArrayMesh]=[]
    for i in range(labels.size()):
        var part:=root.get_node_or_null("Airframe/"+labels[i]) as MeshInstance3D
        if part==null or not part.material_override is StandardMaterial3D: return false
        var replacement:=_end_mesh(part.mesh,i>=3)
        if replacement==null: return false
        parts.append(part)
        replacements.append(replacement)
    var axial:=parts[0].material_override.duplicate() as StandardMaterial3D
    var fin:=parts[3].material_override.duplicate() as StandardMaterial3D
    for mat in [axial,fin]:
        mat.albedo_texture=_end_atlas(0)
        mat.roughness_texture=_end_atlas(1)
        mat.normal_enabled=true
        mat.normal_texture=_end_atlas(2)
        mat.normal_scale=0.55
        mat.uv1_triplanar=false
        mat.uv1_scale=Vector3.ONE
        mat.uv1_offset=Vector3.ZERO
        mat.texture_repeat=true
        mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    for i in range(parts.size()):
        parts[i].mesh=replacements[i]
        parts[i].material_override=axial if i<3 else fin
    root.set_meta("a08_end_fin_enamel",fin)
    root.set_meta(END_FINISH_FLAG,true)
    return true

# Restrained brushed-metal grain. Shared neutral texture pair, no changes
# to faction hues, mesh vertices, animation transforms or damage nodes.
static func _hardware_grain(rough:bool) -> ImageTexture:
    var cached:ImageTexture=_hardware_roughness if rough else _hardware_albedo
    if cached!=null: return cached
    var image:=Image.create(128,128,false,Image.FORMAT_RGBA8)
    for y in range(128):
        for x in range(128):
            var grain:float=float((x*67+y*113+x*y*17)%251)/250.0
            var brush:float=0.5+0.5*cos(TAU*float(y)/16.0)
            var value:float=lerpf(0.88,1.0,0.35*grain+0.65*brush) if rough else lerpf(0.92,1.0,0.25*grain+0.75*brush)
            image.set_pixel(x,y,Color(value,value,value,1))
    image.generate_mipmaps()
    cached=ImageTexture.create_from_image(image)
    if rough: _hardware_roughness=cached
    else: _hardware_albedo=cached
    return cached

static func apply_hardware_review(root:Node3D) -> bool:
    if not is_instance_valid(root) or not root.has_meta(END_FINISH_FLAG) or root.has_meta(HARDWARE_FLAG):
        return false
    # Each role keeps the original albedo_color. Roughness and metallic are
    # deliberately differentiated: armor, machined lip, steel control and painted door.
    var specs:Array[Dictionary]=[
        {"path":"DorsalSpine","role":"armor","rough":0.58,"metal":0.46},
        {"path":"NoseCap","role":"nose","rough":0.48,"metal":0.37}]
    for side in [-1,1]:
        var wing:String="Wing_%d/"%side
        var engine:String="Nacelle_%d/"%side
        specs.append_array([
            {"path":wing+"LeadingEdgeArmor","role":"armor","rough":0.58,"metal":0.46},
            {"path":wing+"DorsalShoulder","role":"shoulder","rough":0.66,"metal":0.38},
            {"path":"Fin_%d/FinRootFairing"%side,"role":"armor","rough":0.58,"metal":0.46},
            {"path":engine+"IntakeLip","role":"lip","rough":0.44,"metal":0.57},
            {"path":engine+"AftCowl","role":"cowl","rough":0.52,"metal":0.50},
            {"path":wing+"Control/ControlShell","role":"control","rough":0.43,"metal":0.55},
            {"path":"Bay/Door_%d/DoorShell"%side,"role":"door","rough":0.64,"metal":0.24}])
    var parts:Array[MeshInstance3D]=[]
    var replacements:Array[StandardMaterial3D]=[]
    var materials:Dictionary={}
    for spec in specs:
        var part:=root.get_node_or_null("Airframe/"+str(spec["path"])) as MeshInstance3D
        if part==null or not part.material_override is StandardMaterial3D: return false
        var original:=part.material_override as StandardMaterial3D
        var role:String=str(spec["role"])
        var mat:=materials.get(role) as StandardMaterial3D
        if mat==null:
            mat=original.duplicate() as StandardMaterial3D
            mat.roughness=float(spec["rough"])
            mat.metallic=float(spec["metal"])
            mat.albedo_texture=_hardware_grain(false)
            mat.roughness_texture=_hardware_grain(true)
            mat.uv1_triplanar=true
            mat.uv1_scale=Vector3(5,5,5)
            mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
            materials[role]=mat
        elif mat.albedo_color!=original.albedo_color:
            return false
        parts.append(part)
        replacements.append(mat)
    for i in range(parts.size()):
        parts[i].material_override=replacements[i]
    root.set_meta("a08_hardware_door_enamel",materials["door"])
    root.set_meta(HARDWARE_FLAG,true)
    return true

# Inspection-only closed panel geometry. Fit every vertex to the real
# supporting triangle surface, on the top or underside. No decals,
# unparented pieces, or changes to the tactical model.
static func structural_surface_y(support:MeshInstance3D,x:float,z:float,side:float) -> float:
    if not is_instance_valid(support) or support.mesh==null or absf(side)!=1.0:
        return -INF
    var faces:PackedVector3Array=support.mesh.get_faces()
    var farthest:float=-INF
    for i in range(0,faces.size(),3):
        var hit:Variant=Geometry3D.ray_intersects_triangle(Vector3(x,side*2.0,z),Vector3(0,-side,0),
            support.transform*faces[i],support.transform*faces[i+1],support.transform*faces[i+2])
        if hit is Vector3 and hit.is_finite():
            farthest=maxf(farthest,hit.y*side)
    return farthest*side if is_finite(farthest) else -INF

static func _structural_panel_mesh(support:MeshInstance3D,center:Vector2,size:Vector2,side:float) -> ArrayMesh:
    var payload:PackedByteArray=_review_geometry_payload(support,"panel",[center,size,side])
    if payload.is_empty(): return null
    var cached:=_review_geometry_lookup(payload)
    if cached!=null: return cached
    return _review_geometry_store(payload,_build_structural_panel_mesh(support,center,size,side))

static func _build_structural_panel_mesh(support:MeshInstance3D,center:Vector2,size:Vector2,side:float) -> ArrayMesh:
    var low:=PackedVector3Array()
    var high:=PackedVector3Array()
    var outline:=PackedVector2Array([Vector2(-0.72,-1),Vector2(0.72,-1),Vector2(1,-0.72),Vector2(1,0.72),
        Vector2(0.72,1),Vector2(-0.72,1),Vector2(-1,0.72),Vector2(-1,-0.72)])
    for point in outline:
        var p:Vector2=center+point*size*0.5
        var q:Vector2=center+point*size*0.41
        var a:float=structural_surface_y(support,p.x,p.y,side)
        var b:float=structural_surface_y(support,q.x,q.y,side)
        if not is_finite(a) or not is_finite(b): return null
        low.append(Vector3(p.x,a-side*0.004,p.y))
        high.append(Vector3(q.x,b+side*0.016,q.y))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    var normal:=Vector3(0,side,0)
    for i in range(1,7):
        _face(st,high[0],high[i],high[i+1],normal)
        _face(st,low[0],low[i],low[i+1],-normal)
    for i in range(8):
        var j:int=(i+1)%8
        var outside:Vector3=(low[i]+low[j])*0.5-Vector3(center.x,0,center.y)
        outside.y=0
        _face(st,low[i],low[j],high[j],outside)
        _face(st,low[i],high[j],high[i],outside)
    st.generate_normals()
    return st.commit()

static func apply_structural_panel_review(root:Node3D) -> bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(HARDWARE_FLAG) or root.has_meta(STRUCTURE_FLAG):
        return false
    var body:=root.get_node("Airframe") as Node3D
    var specs:Array[Dictionary]=[]
    for i in range(3):
        specs.append({"path":"DorsalSpine","label":"StructuralSpine_%d"%i,"center":Vector2(0,-0.10+float(i)*0.36),
            "size":Vector2(0.13,0.18),"side":1.0,"light":true})
    for side in [-1,1]:
        var s:float=float(side)
        specs.append({"path":"Fuselage","label":"StructuralRear_%d"%side,"center":Vector2(s*0.19,1.04),
            "size":Vector2(0.075,0.15),"side":1.0,"light":false})
        for i in range(2):
            specs.append({"path":"Nacelle_%d/EngineShell"%side,"label":"StructuralService_%d"%i,"center":Vector2(0,-0.06+float(i)*0.36),
                "size":Vector2(0.13,0.20),"side":-1.0,"light":false})
            for face in [-1,1]:
                specs.append({"path":"Bay/Door_%d/DoorShell"%side,"label":"StructuralDoor_%d_%d"%[face,i],
                    "center":Vector2(-s*0.15,-0.20+float(i)*0.40),"size":Vector2(0.075 if face<0 else 0.12,0.24),
                    "side":float(face),"light":face>0})
    var parents:Array[Node3D]=[]
    var meshes:Array[ArrayMesh]=[]
    var supports:Array[MeshInstance3D]=[]
    var total:int=0
    # Prepare all pieces atomically. If any surface no longer fits,
    # leave the prior candidate completely untouched.
    for spec in specs:
        var support:=body.get_node_or_null(NodePath(str(spec["path"]))) as MeshInstance3D
        if support==null: return false
        var parent:=support.get_parent() as Node3D
        if parent==null or parent.has_node(NodePath(str(spec["label"]))): return false
        var mesh:=_structural_panel_mesh(support,spec["center"],spec["size"],float(spec["side"]))
        if mesh==null: return false
        total+=int(mesh.get_faces().size()/3.0)
        parents.append(parent)
        meshes.append(mesh)
        supports.append(support)
    if total!=STRUCTURE_TRIANGLE_BUDGET: return false
    var light:StandardMaterial3D=(body.get_node("DorsalSpine") as MeshInstance3D).material_override.duplicate() as StandardMaterial3D
    light.albedo_color=Color("#6c7c87")
    light.roughness=0.53
    light.metallic=0.46
    var dark:StandardMaterial3D=light.duplicate() as StandardMaterial3D
    dark.albedo_color=Color("#414e57")
    dark.roughness=0.62
    for i in range(specs.size()):
        var part:=_part(parents[i],str(specs[i]["label"]),meshes[i],light if bool(specs[i]["light"]) else dark,Vector3.ZERO)
        part.set_meta("a08_structure_support",supports[i].name)
        part.set_meta("a08_structure_side",float(specs[i]["side"]))
    root.set_meta(STRUCTURE_FLAG,true)
    root.set_meta("a08_structure_triangles",total)
    return true

# Optional LOD13 only: segmented opaque canopy framing and seated
# closed intake detail. The original intake remains closed behind it.
static func _front_surface(support:MeshInstance3D,x:float,y:float) -> float:
    var nearest:float=INF
    var faces:PackedVector3Array=support.mesh.get_faces()
    for i in range(0,faces.size(),3):
        var hit:Variant=Geometry3D.ray_intersects_triangle(Vector3(x,y,-2),Vector3.BACK,
            support.transform*faces[i],support.transform*faces[i+1],support.transform*faces[i+2])
        if hit is Vector3 and hit.is_finite(): nearest=minf(nearest,hit.z)
    return nearest

static func _intake_prism(st:SurfaceTool,support:MeshInstance3D,outline:PackedVector2Array) -> bool:
    var front:=PackedVector3Array()
    var rear:=PackedVector3Array()
    var center:=Vector2.ZERO
    for p in outline:
        var z:float=_front_surface(support,p.x,p.y)
        if not is_finite(z): return false
        center+=p
        front.append(Vector3(p.x,p.y,z-0.009))
        rear.append(Vector3(p.x,p.y,z+0.002))
    center/=float(outline.size())
    for i in range(1,outline.size()-1):
        _face(st,front[0],front[i],front[i+1],Vector3.FORWARD)
        _face(st,rear[0],rear[i],rear[i+1],Vector3.BACK)
    for i in range(outline.size()):
        var j:int=(i+1)%outline.size()
        var n:Vector2=(outline[i]+outline[j])*0.5-center
        var outward:=Vector3(n.x,n.y,0)
        _face(st,front[i],rear[i],rear[j],outward)
        _face(st,front[i],rear[j],front[j],outward)
    return true

static func _intake_detail(support:MeshInstance3D) -> ArrayMesh:
    var payload:PackedByteArray=_review_geometry_payload(support,"intake",[])
    if payload.is_empty(): return null
    var cached:=_review_geometry_lookup(payload)
    if cached!=null: return cached
    return _review_geometry_store(payload,_build_intake_detail(support))

static func _build_intake_detail(support:MeshInstance3D) -> ArrayMesh:
    # Stylized fixed inlet vanes, not a new moving mechanical subsystem.
    # All eight closed vanes fit inside the existing opaque intake face.
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    var hub:=PackedVector2Array()
    for i in range(8):
        var q:float=TAU*float(i)/8
        hub.append(Vector2(0.016*cos(q),0.013*sin(q)))
    if not _intake_prism(st,support,hub): return null
    for i in range(8):
        var q:float=TAU*float(i)/8
        var blade:=PackedVector2Array()
        for param in [Vector2(0.32,-0.11),Vector2(0.86,0.05),Vector2(0.86,0.18),Vector2(0.32,0.04)]:
            var radius:float=param.x
            var angle:float=q+param.y
            blade.append(Vector2(0.081*radius*cos(angle),0.061*radius*sin(angle)))
        if not _intake_prism(st,support,blade): return null
    st.generate_normals()
    return st.commit()

# The canopy loft's native ring-center path. A radial ray measures the
# actual triangle surface, rather than placing a straight strip above it.
static func canopy_center(z:float) -> Vector3:
    var sections:Array[Vector2]=[Vector2(-1.43,0.15),Vector2(-1.28,0.17),
        Vector2(-1.10,0.20),Vector2(-0.92,0.23),Vector2(-0.72,0.255),
        Vector2(-0.59,0.255),Vector2(-0.47,0.25)]
    for i in range(sections.size()-1):
        if z>=sections[i].x and z<=sections[i+1].x:
            return Vector3(0,lerpf(sections[i].y,sections[i+1].y,inverse_lerp(sections[i].x,sections[i+1].x,z)),z)
    return Vector3(0,INF,z)

static func canopy_radius(support:MeshInstance3D,z:float,direction:Vector3) -> float:
    var center:Vector3=canopy_center(z)
    if not center.is_finite() or not is_instance_valid(support) or support.mesh==null:
        return -INF
    var faces:PackedVector3Array=support.mesh.get_faces()
    var radius:float=-INF
    for i in range(0,faces.size(),3):
        var hit:Variant=Geometry3D.ray_intersects_triangle(center+direction, -direction,
            support.transform*faces[i],support.transform*faces[i+1],support.transform*faces[i+2])
        if hit is Vector3 and hit.is_finite():
            radius=maxf(radius,(hit-center).dot(direction))
    return radius

static func _conformal_canopy_frame(support:MeshInstance3D,z:float) -> ArrayMesh:
    var payload:PackedByteArray=_review_geometry_payload(support,"canopy",[z])
    if payload.is_empty(): return null
    var cached:=_review_geometry_lookup(payload)
    if cached!=null: return cached
    return _review_geometry_store(payload,_build_conformal_canopy_frame(support,z))

static func _build_conformal_canopy_frame(support:MeshInstance3D,z:float) -> ArrayMesh:
    var sections:Array[PackedVector3Array]=[]
    # Nine cross-sections, continuous down to both visible shoulders.
    # All 36 vertices are independently seated on the original canopy.
    for i in range(9):
        var q:float=lerpf(0.035,PI-0.035,float(i)/8)
        var radial:=Vector3(cos(q),sin(q),0)
        var corners:=PackedVector3Array()
        for point in [Vector2(-0.014,-0.003),Vector2(-0.014,0.009),
                      Vector2(0.014,0.009),Vector2(0.014,-0.003)]:
            var at:float=z+point.x
            var radius:float=canopy_radius(support,at,radial)
            if not is_finite(radius) or radius<=0.004: return null
            corners.append(canopy_center(at)+radial*(radius+point.y))
        sections.append(corners)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(-1)
    for i in range(8):
        var radial:=Vector3(cos(PI*(float(i)+0.5)/8),sin(PI*(float(i)+0.5)/8),0)
        var outward:Array[Vector3]=[Vector3.FORWARD,radial,Vector3.BACK,-radial]
        for k in range(4):
            var j:int=(k+1)%4
            _face(st,sections[i][k],sections[i+1][k],sections[i+1][j],outward[k])
            _face(st,sections[i][k],sections[i+1][j],sections[i][j],outward[k])
    for end in [0,8]:
        var p:PackedVector3Array=sections[end]
        _face(st,p[0],p[1],p[2],Vector3.DOWN)
        _face(st,p[0],p[2],p[3],Vector3.DOWN)
    st.generate_normals()
    return st.commit()

static func apply_cockpit_intake_review(root:Node3D) -> bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(STRUCTURE_FLAG) or root.has_meta(COCKPIT_FLAG):
        return false
    var body:=root.get_node("Airframe") as Node3D
    var canopy:=body.get_node_or_null("OpaqueCanopy") as MeshInstance3D
    var nose:=body.get_node_or_null("NoseCap") as MeshInstance3D
    if canopy==null or nose==null: return false
    var pieces:Array[Dictionary]=[]
    for i in range(2):
        var mesh:=_conformal_canopy_frame(canopy,-1.13+float(i)*0.36)
        if mesh==null: return false
        pieces.append({"name":"ReviewCanopyFrame_%d"%i,"support":canopy,"mesh":mesh,"axis":"radial"})
    for side in [-1,1]:
        var s:float=float(side)
        var mesh:=_structural_panel_mesh(nose,Vector2(s*0.079,-1.51),Vector2(0.052,0.11),1.0)
        if mesh==null: return false
        pieces.append({"name":"ReviewNoseService_%d"%side,"support":nose,"mesh":mesh,"axis":"top"})
        var inlet:=body.get_node_or_null("Nacelle_%d/OpaqueIntakeDepth"%side) as MeshInstance3D
        if inlet==null: return false
        var face:=_intake_detail(inlet)
        if face==null: return false
        pieces.append({"name":"ReviewIntakeVanes","support":inlet,"mesh":face,"axis":"front"})
    var total:int=0
    for item in pieces:
        var mesh:ArrayMesh=item["mesh"]
        total+=int(mesh.get_faces().size()/3.0)
    if total!=COCKPIT_TRIANGLE_BUDGET: return false
    var metal:=StandardMaterial3D.new()
    metal.albedo_color=Color("#536571")
    metal.roughness=0.48
    metal.metallic=0.48
    metal.albedo_texture=_hardware_grain(false)
    metal.roughness_texture=_hardware_grain(true)
    metal.uv1_triplanar=true
    metal.uv1_scale=Vector3(5,5,5)
    metal.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    for item in pieces:
        var support:MeshInstance3D=item["support"]
        var part:=_part(support.get_parent() as Node3D,str(item["name"]),item["mesh"],metal,Vector3.ZERO)
        part.set_meta("a08_cockpit_support",support.name)
        part.set_meta("a08_cockpit_axis",item["axis"])
    root.set_meta(COCKPIT_FLAG,true)
    root.set_meta("a08_cockpit_triangles",total)
    return true
