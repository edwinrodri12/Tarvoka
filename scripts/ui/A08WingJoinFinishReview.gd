extends RefCounted
## Optional successor to the certified six seated wing fittings. Keep the
## exact closed geometry; add a shared, neutral service-plate microfinish.
const Join=preload("res://scripts/ui/A08SeatedWingJoinReview.gd")
const FLAG:String="a08_wing_join_detail_review"
const SIZE:int=64
const MAX_MESH_CACHE:int=12
static var _albedo:ImageTexture
static var _roughness:ImageTexture
static var _meshes:Dictionary={}

static func _plate_atlas(rough:bool)->ImageTexture:
    var cached:ImageTexture=_roughness if rough else _albedo
    if cached!=null:return cached
    var image:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
    for y in range(SIZE):
        for x in range(SIZE):
            var uv:=Vector2((float(x)+0.5)/float(SIZE),(float(y)+0.5)/float(SIZE))
            # Octagonal rim echoes the real closed bevel, rather than a
            # painted rectangle extending beyond the fitting's outline.
            var a:Vector2=(uv-Vector2(0.5,0.5)).abs()
            var edge:float=minf(0.5-maxf(a.x,a.y),(0.86-a.x-a.y)*0.70710678)
            var brush:float=0.5+0.5*sin(TAU*(float(x)*0.19+float(y)*0.037))
            var value:float=lerpf(0.86,0.94,brush) if rough else lerpf(0.91,0.98,brush)
            if edge<0.095:value=0.98 if rough else 0.58
            elif edge<0.13:value=0.83 if rough else 0.94
            elif edge<0.16:value=0.97 if rough else 0.76
            # Two flush captive screw heads and slots, centered on the long
            # axis. No detached fasteners, extra draw calls or open recesses.
            for cy in [0.27,0.73]:
                var delta:Vector2=uv-Vector2(0.5,float(cy))
                var radius:float=delta.length()
                if radius<0.115:
                    value=0.98 if rough else 0.50
                if radius<0.089:
                    value=0.72 if rough else 0.91
                if radius<0.071 and absf(delta.y)<0.018:
                    value=0.98 if rough else 0.36
            image.set_pixel(x,y,Color(value,value,value,1.0))
    image.generate_mipmaps()
    cached=ImageTexture.create_from_image(image)
    if rough:_roughness=cached
    else:_albedo=cached
    return cached

static func _mapped(source:Mesh,mirror:bool)->ArrayMesh:
    if source==null or not source is ArrayMesh or source.get_surface_count()!=1:return null
    var key:Array=[source,mirror]
    var cached:=_meshes.get(key) as ArrayMesh
    if cached!=null:return cached
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var bounds:AABB=source.get_aabb()
    if vertices.size()<3 or bounds.size.x<=0.0001 or bounds.size.z<=0.0001:return null
    var uv:=PackedVector2Array()
    uv.resize(vertices.size())
    for i in range(vertices.size()):
        var p:Vector3=vertices[i]
        var u:float=clampf((p.x-bounds.position.x)/bounds.size.x,0.0,1.0)
        var v:float=clampf((p.z-bounds.position.z)/bounds.size.z,0.0,1.0)
        # The same orientation on both wings, independent of faction paint.
        uv[i]=Vector2(1.0-u if mirror else u,v)
    # Godot 4.3 serializes vertex/normal/tangent and UV data in separate
    # buffers. Preserve the original packed vertex bytes (including indices
    # and quantized normals); populate only the previously absent UV buffer.
    # Fail closed on an unfamiliar format rather than repacking geometry.
    var stored:Variant=source.get("_surfaces")
    if not stored is Array or stored.size()!=1 or not stored[0] is Dictionary:return null
    var surface:Dictionary=stored[0].duplicate(true)
    var format:int=int(surface.get("format",0))
    var count:int=int(surface.get("vertex_count",0))
    if count!=vertices.size() or count<3 or (format & Mesh.ARRAY_FORMAT_TEX_UV)!=0:return null
    if (format & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)!=0:return null
    var old_attributes:PackedByteArray=surface.get("attribute_data",PackedByteArray())
    if not old_attributes.is_empty():return null
    var updated:int=format | Mesh.ARRAY_FORMAT_TEX_UV
    if RenderingServer.mesh_surface_get_format_attribute_stride(updated,count)!=8:return null
    if RenderingServer.mesh_surface_get_format_offset(updated,count,Mesh.ARRAY_TEX_UV)!=0:return null
    var uv_bytes:PackedByteArray=uv.to_byte_array()
    if uv_bytes.size()!=count*8:return null
    surface["format"]=updated
    surface["attribute_data"]=uv_bytes
    var mesh:=ArrayMesh.new()
    mesh.set("_surfaces",[surface])
    if mesh.get_surface_count()!=1 or mesh.get_faces()!=source.get_faces() or mesh.get_aabb()!=bounds:return null
    var revised:Array=mesh.surface_get_arrays(0)
    for slot in range(Mesh.ARRAY_MAX):
        if slot!=Mesh.ARRAY_TEX_UV and revised[slot]!=arrays[slot]:return null
    if revised[Mesh.ARRAY_TEX_UV]!=uv:return null
    if _meshes.size()<MAX_MESH_CACHE:_meshes[key]=mesh
    return mesh

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(Join.FLAG) or root.has_meta(FLAG):
        return false
    var plan:Array[Dictionary]=[]
    var originals:Dictionary={}
    for side in [-1,1]:
        for names in [["LeadingEdgeArmor","ReviewLeadingJoint"],["DorsalShoulder","ReviewShoulderService"],["OuterWing","ReviewOuterService"]]:
            var part:=root.get_node_or_null("Airframe/Wing_%d/%s/%s"%[side,names[0],names[1]]) as MeshInstance3D
            if part==null or part.mesh==null or part.mesh.get_faces().size()!=84 or not part.has_meta("a08_wing_join_support"):
                return false
            var material:=part.material_override as StandardMaterial3D
            if material==null or material.albedo_texture!=null or material.roughness_texture!=null or material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return false
            var metal:bool=names[0]=="LeadingEdgeArmor"
            if originals.has(metal) and originals[metal]!=material:return false
            originals[metal]=material
            var mapped:=_mapped(part.mesh,side<0)
            if mapped==null:return false
            plan.append({"part":part,"mesh":mapped,"metal":metal})
    if plan.size()!=6 or originals.size()!=2:return false
    var atlas:=_plate_atlas(false)
    var rough:=_plate_atlas(true)
    var materials:Dictionary={}
    for metal in [false,true]:
        var mat:StandardMaterial3D=originals[metal].duplicate() as StandardMaterial3D
        mat.albedo_texture=atlas
        mat.roughness_texture=rough
        mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
        mat.texture_repeat=false
        # The service cover is satin gunmetal, not a near-black sticker.
        if not metal:mat.albedo_color=Color("#657781")
        materials[metal]=mat
    for item in plan:
        var part:MeshInstance3D=item["part"]
        part.mesh=item["mesh"]
        part.material_override=materials[item["metal"]]
    root.set_meta(FLAG,true)
    return true
