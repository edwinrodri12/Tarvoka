extends RefCounted
## Original fictional A03 game-art candidate. Coordinates are stylized art
## units; no real engineering, combat authority, catalog or stat changes.
const REVISION:String="1.6.0"
const FLAG:String="a03_art_revision"
const SHELL_COLOR:Color=Color("#56616a")
const TRIM_COLOR:Color=Color("#202a33")
const HERO_TRIM_COLOR:Color=Color("#45515d")
const HERO_PAINT_NEUTRAL:Color=Color("#687681")
const ORNAMENT_COLOR:Color=Color("#697781")
const DAMAGE_TONE:Color=Color("#171719")
const DAMAGE_BLEND:Array[float]=[0.0,0.12,0.30,0.52,0.72]
const CONSUME_AT:float=0.28
const Style=preload("res://scripts/ui/VisualStyle.gd")

# Closed sculpted silhouette: longitudinal shell, swept wing surfaces, and
# inset visual trim. All widths remain positive, including rounded tips.
const SHELL:Array[Vector4]=[
    Vector4(-1.15,0.40,0.035,0.035),
    Vector4(-1.02,0.40,0.15,0.095),
    Vector4(-0.72,0.42,0.25,0.16),
    Vector4(-0.20,0.43,0.29,0.19),
    Vector4(0.36,0.43,0.25,0.17),
    Vector4(0.82,0.42,0.14,0.105),
    Vector4(1.03,0.42,0.045,0.045)
]
const WING:Array[Vector4]=[
    Vector4(0.12,0.10,0.49,0.075),
    Vector4(0.38,0.09,0.54,0.085),
    Vector4(0.88,0.29,0.41,0.064),
    Vector4(1.26,0.49,0.24,0.047),
    Vector4(1.43,0.56,0.09,0.030),
    Vector4(1.48,0.58,0.025,0.018)
]
const TRIM:Array[Vector4]=[
    Vector4(-0.83,0.55,0.065,0.045),
    Vector4(-0.62,0.58,0.145,0.065),
    Vector4(-0.27,0.60,0.168,0.070),
    Vector4(0.05,0.60,0.125,0.045),
    Vector4(0.23,0.59,0.025,0.025)
]
const TAIL:Array[Vector4]=[
    Vector4(0.06,0.65,0.19,0.045),
    Vector4(0.24,0.71,0.23,0.047),
    Vector4(0.47,0.84,0.13,0.034),
    Vector4(0.54,0.90,0.025,0.018)
]
const TIP:Array[Vector4]=[
    Vector4(1.15,0.46,0.19,0.035),
    Vector4(1.27,0.50,0.17,0.035),
    Vector4(1.40,0.55,0.075,0.025),
    Vector4(1.455,0.57,0.018,0.014)
]
static var _cache:Dictionary={}
static var _finish_maps:Dictionary={}
static var _emblem_maps:Dictionary={}
static var _effect_meshes:Dictionary={}
static var _effect_materials:Dictionary={}
static var _hero_smoke_cache:ArrayMesh

static func lod_for(detail:int)->int:
    return 13 if detail>=13 else (8 if detail>=8 else 6)

static func _segments(lod:int)->int:
    return 24 if lod==13 else (10 if lod==8 else 8)

# Body/trim use axis Z, wings use signed axis X. Every triangle is
# clockwise from outside, with explicit outward normal (Godot convention).
static func _ring(q:Vector4,segments:int,axis:int,side:int,base_y:float)->PackedVector3Array:
    var out:=PackedVector3Array()
    for j in range(segments):
        var a:float=TAU*float(j)/float(segments)
        if axis==2:
            out.append(Vector3(cos(a)*q.z,q.y+sin(a)*q.w,q.x))
        else:
            out.append(Vector3(float(side)*q.x,base_y+sin(a)*q.w,q.y+cos(a)*q.z))
    return out

static func _center(q:Vector4,axis:int,side:int,base_y:float)->Vector3:
    return Vector3(0,q.y,q.x) if axis==2 else Vector3(float(side)*q.x,base_y,q.y)

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3,na:Vector3=Vector3.ZERO,nb:Vector3=Vector3.ZERO,nc:Vector3=Vector3.ZERO,detail_tangent:bool=false)->void:
    var n:Vector3=(b-a).cross(c-a)
    var points:Array[Vector3]=[a,b,c]
    var shading:Array[Vector3]=[na,nb,nc]
    if n.dot(outward)>0.0:
        points[1]=c
        points[2]=b
        shading[1]=nc
        shading[2]=nb
        n=-n
    var normal:Vector3=-n.normalized()
    for i in range(3):
        var p:Vector3=points[i]
        var chosen:Vector3=shading[i] if shading[i].length_squared()>0.5 else normal
        st.set_normal(chosen)
        if detail_tangent:
            # Stable tangent even where the decorative planar UV is edge-on.
            var tangent:Vector3=Vector3.RIGHT-chosen*chosen.x
            if tangent.length_squared()<0.000001:
                tangent=Vector3.FORWARD-chosen*chosen.dot(Vector3.FORWARD)
            tangent=tangent.normalized()
            var handedness:float=1.0 if chosen.cross(tangent).dot(Vector3.BACK)>=0.0 else -1.0
            st.set_tangent(Plane(tangent,handedness))
        st.set_uv(Vector2(0.5+p.x*0.29,0.5+p.z*0.35))
        st.add_vertex(p)

# Continuous vertex shading on all rounded inspection surfaces.
# The tactical LODs retain the original flat shading and topology.
static func _smooth_normal(rings:Array[PackedVector3Array],centers:Array[Vector3],i:int,j:int)->Vector3:
    var ring:PackedVector3Array=rings[i]
    var n:int=ring.size()
    var tangent:Vector3=ring[(j+1)%n]-ring[(j+n-1)%n]
    var ahead:PackedVector3Array=rings[mini(i+1,rings.size()-1)]
    var behind:PackedVector3Array=rings[maxi(0,i-1)]
    var longitudinal:Vector3=ahead[j]-behind[j]
    var normal:Vector3=tangent.cross(longitudinal).normalized()
    if normal.dot(ring[j]-centers[i])<0:
        normal=-normal
    return normal

static func _loft(stations:Array[Vector4],segments:int,axis:int,side:int,base_y:float,smooth:bool=false)->ArrayMesh:
    var rings:Array[PackedVector3Array]=[]
    var centers:Array[Vector3]=[]
    for q in stations:
        rings.append(_ring(q,segments,axis,side,base_y))
        centers.append(_center(q,axis,side,base_y))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(rings.size()-1):
        var left:PackedVector3Array=rings[i]
        var right:PackedVector3Array=rings[i+1]
        for j in range(segments):
            var k:int=(j+1)%segments
            var a:Vector3=left[j]
            var b:Vector3=left[k]
            var c:Vector3=right[k]
            var d:Vector3=right[j]
            var outward:Vector3=(a+b+c+d)*0.25-(centers[i]+centers[i+1])*0.5
            if smooth:
                var na:Vector3=_smooth_normal(rings,centers,i,j)
                var nb:Vector3=_smooth_normal(rings,centers,i,k)
                var nc:Vector3=_smooth_normal(rings,centers,i+1,k)
                var nd:Vector3=_smooth_normal(rings,centers,i+1,j)
                _tri(st,a,b,c,outward,na,nb,nc,true)
                _tri(st,a,c,d,outward,na,nc,nd,true)
            else:
                _tri(st,a,b,c,outward)
                _tri(st,a,c,d,outward)
    for end in [0,rings.size()-1]:
        var ring:PackedVector3Array=rings[end]
        var center:Vector3=centers[end]
        var neighbor:int=1 if end==0 else end-1
        var outward:Vector3=center-centers[neighbor]
        for j in range(segments):
            _tri(st,center,ring[j],ring[(j+1)%segments],outward,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,smooth)
    return st.commit()

# Generic decorative medallion, seated on the existing art surface.
# The outline and relief are ornamental only, and do not affect simulation.
static func _surface_top(faces:PackedVector3Array,p:Vector2)->float:
    var highest:float=-INF
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        var e:=Vector2(b.x-a.x,b.z-a.z)
        var f:=Vector2(c.x-a.x,c.z-a.z)
        var q:=p-Vector2(a.x,a.z)
        var determinant:float=e.cross(f)
        if absf(determinant)<0.0000001:
            continue
        var u:float=q.cross(f)/determinant
        var v:float=e.cross(q)/determinant
        if u>=-0.000001 and v>=-0.000001 and u+v<=1.000001:
            highest=maxf(highest,a.y+(b.y-a.y)*u+(c.y-a.y)*v)
    return highest

static func _ornament(side:int,wing:ArrayMesh)->ArrayMesh:
    var faces:PackedVector3Array=wing.get_faces()
    var center:=Vector2(float(side)*1.015,0.42)
    var outline:Array[Vector2]=[Vector2(-0.10,-0.055),Vector2(-0.065,-0.09),Vector2(0.065,-0.09),Vector2(0.10,-0.055),Vector2(0.10,0.055),Vector2(0.065,0.09),Vector2(-0.065,0.09),Vector2(-0.10,0.055)]
    var rings:Array[PackedVector3Array]=[]
    for layer in range(3):
        var ring:=PackedVector3Array()
        var scale:float=[1.0,1.0,0.72][layer]
        var relief:float=[-0.025,0.012,0.026][layer]
        for offset in outline:
            var p:Vector2=center+Vector2(offset.x*float(side),offset.y)*scale
            var top:float=_surface_top(faces,p)
            if not is_finite(top):
                return null
            ring.append(Vector3(p.x,top+relief,p.y))
        rings.append(ring)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for layer in range(2):
        for j in range(8):
            var k:int=(j+1)%8
            var a:Vector3=rings[layer][j]
            var b:Vector3=rings[layer][k]
            var c:Vector3=rings[layer+1][k]
            var d:Vector3=rings[layer+1][j]
            var outward:=Vector3((a.x+b.x+c.x+d.x)*0.25-center.x,0.0,(a.z+b.z+c.z+d.z)*0.25-center.y)
            _tri(st,a,b,c,outward)
            _tri(st,a,c,d,outward)
    var height:float=_surface_top(faces,center)
    for end in [0,2]:
        var cap:=Vector3(center.x,height+(-0.025 if end==0 else 0.026),center.y)
        var outward:Vector3=Vector3.DOWN if end==0 else Vector3.UP
        for j in range(8):
            _tri(st,cap,rings[end][j],rings[end][(j+1)%8],outward)
    # Give the cosmetic plaque a local decal UV, independent of the
    # common airframe atlas. The same shared mesh serves every faction.
    var raw:ArrayMesh=st.commit()
    var arrays:Array=raw.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var uv:=PackedVector2Array()
    for vertex in vertices:
        uv.append(Vector2(clampf(0.5+(vertex.x-center.x)/0.20,0.0,1.0),clampf(0.5+(vertex.z-center.y)/0.18,0.0,1.0)))
    arrays[Mesh.ARRAY_TEX_UV]=uv
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result

static func _mesh(kind:String,lod:int,side:int=1)->ArrayMesh:
    var key:String="%s:%d:%d"%[kind,lod,side]
    if not _cache.has(key):
        var n:int=_segments(lod)
        match kind:
            "shell": _cache[key]=_loft(SHELL,n,2,1,0.0,lod==13)
            "wing": _cache[key]=_loft(WING,n,0,side,0.43,lod==13)
            "trim": _cache[key]=_loft(TRIM,n,2,1,0.0,lod==13)
            "tail": _cache[key]=_loft(TAIL,n,0,side,0.51,lod==13)
            "tip": _cache[key]=_loft(TIP,n,0,side,0.455,lod==13)
            "ornament": _cache[key]=_ornament(side,_mesh("wing",13,side))
    return _cache.get(key) as ArrayMesh

# Decorative PBR finish, only for the inspection LOD. A common UV-space
# paint layout uses chamfered outlines, inlays and localized edge wear.
# No external insignia, functional parts or changes to game geometry.
static func _panel_distance(p:Vector2,center:Vector2,half_size:Vector2,chamfer:float)->float:
    var q:Vector2=(p-center).abs()-half_size
    return maxf(maxf(q.x,q.y),(q.x+q.y+chamfer)*0.70710678)

static func _panel_mask(p:Vector2,kind:String)->float:
    var u:=Vector2(absf(p.x-64.0),p.y)
    if kind=="wing":
        return minf(_panel_distance(u,Vector2(16.5,62),Vector2(7.5,10),3),_panel_distance(u,Vector2(38,83),Vector2(5.5,5.5),2.5))
    if kind=="trim":
        return _panel_distance(p,Vector2(64,53),Vector2(4.8,17),2)
    return minf(_panel_distance(u,Vector2(4.4,24),Vector2(3.2,8),2),minf(_panel_distance(u,Vector2(6.5,59),Vector2(3.2,17),2),_panel_distance(u,Vector2(4.4,94),Vector2(3.0,10),2)))

static func _finish_pixel(p:Vector2,kind:String,grain:float)->Color:
    var band:float=absf(p.x-64.0)
    var panel:float=_panel_mask(p,kind)
    if kind=="roughness":
        panel=minf(_panel_mask(p,"shell"),minf(_panel_mask(p,"wing"),_panel_mask(p,"trim")))
    var inset:float=1.0-smoothstep(-0.65,0.15,panel)
    var groove:float=1.0-smoothstep(0.18,0.72,absf(panel))
    var rim:float=1.0-smoothstep(0.10,0.80,absf(panel+1.30))
    var weather:float=grain*rim*3.0
    if kind=="roughness":
        # R = roughness, G = metallic mask; B reserved.
        return Color(clampf(0.84-0.30*inset+0.15*groove+grain,0.0,1.0),clampf(0.42+0.44*rim+0.19*inset-weather,0.0,1.0),1.0,1.0)
    var v:float=0.92-grain
    if kind=="wing":
        # Broad muted color field, contrasted with inset graphite panels
        # and restrained paired decorative stripes.
        v=0.80-grain
        if band>=28.0 and band<=31.5:
            v=0.31-grain
        elif band>31.5 and band<=33.5:
            v=0.99-grain
        elif band>33.5:
            v=0.62-grain
    elif kind=="trim":
        v=0.92-grain
        if band>5.0:
            v=0.62-grain
    else:
        v=0.93-grain
    v+=0.09*inset-0.29*groove+0.19*rim-0.24*weather
    # Recessed border and narrow warm edge accents read at normal zoom.
    var value:float=clampf(v,0.0,1.0)
    return Color(value,clampf(value-0.025*rim,0.0,1.0),clampf(value-0.06*rim,0.0,1.0),1.0)

# Shared normal detail is derived from the decorative paint masks. It
# changes illumination only, never the silhouette or collision geometry.
static func _finish_height(p:Vector2)->float:
    var panel:float=minf(_panel_mask(p,"shell"),minf(_panel_mask(p,"wing"),_panel_mask(p,"trim")))
    var inset:float=1.0-smoothstep(-0.65,0.15,panel)
    var groove:float=1.0-smoothstep(0.18,0.72,absf(panel))
    var rim:float=1.0-smoothstep(0.10,0.80,absf(panel+1.30))
    return 0.13*inset-0.16*groove+0.09*rim+0.008*sin(p.x*1.7)*sin(p.y*1.3)

static func _normal_pixel(dx:float,dy:float)->Color:
    var normal:=Vector3(-dx,-dy,1.0).normalized()
    return Color(normal.x*0.5+0.5,normal.y*0.5+0.5,normal.z*0.5+0.5,1.0)

# The old central difference evaluated four procedural heights per texel.
# A one-texel halo preserves the exact edge samples; use 64-bit storage
# to retain the original float arithmetic before Vector3 normalization.
# Temporary grid only: no extra persistent GPU texture or actor allocation.
static func _fill_normal_atlas(image:Image)->void:
    const SIZE:int=256
    const STRIDE:int=258
    var heights:=PackedFloat64Array()
    heights.resize(STRIDE*STRIDE)
    for y in range(STRIDE):
        for x in range(STRIDE):
            heights[y*STRIDE+x]=_finish_height(Vector2((float(x)-0.5)*0.5,(float(y)-0.5)*0.5))
    for y in range(SIZE):
        for x in range(SIZE):
            var center:int=(y+1)*STRIDE+x+1
            var dx:float=heights[center+1]-heights[center-1]
            var dy:float=heights[center+STRIDE]-heights[center-STRIDE]
            image.set_pixel(x,y,_normal_pixel(dx,dy))

static func _finish_atlas(kind:String)->ImageTexture:
    if not _finish_maps.has(kind):
        var image:=Image.create(256,256,false,Image.FORMAT_RGB8)
        if kind=="normal":
            _fill_normal_atlas(image)
        else:
            for y in range(256):
                for x in range(256):
                    var p:=Vector2((float(x)+0.5)*0.5,(float(y)+0.5)*0.5)
                    var grain:float=float((x*11+y*17+x*y*3)%13)/255.0
                    image.set_pixel(x,y,_finish_pixel(p,kind,grain))
        image.generate_mipmaps(kind=="normal")
        _finish_maps[kind]=ImageTexture.create_from_image(image)
    return _finish_maps.get(kind) as ImageTexture

# Reuse approved faction artwork. Opaque, tiny cached inspection decals;
# no invented faction crest, no duplicate full-size source atlas.
static func _emblem_map(faction:int)->ImageTexture:
    if _emblem_maps.has(faction):
        return _emblem_maps[faction] as ImageTexture
    var crest:Image
    if faction>=0:
        var texture:Texture2D=Style.emblem_texture(faction)
        if texture is AtlasTexture:
            var atlas:=texture as AtlasTexture
            if atlas.atlas!=null:
                var sheet:Image=atlas.atlas.get_image()
                if sheet!=null and not sheet.is_empty():
                    if sheet.is_compressed() and sheet.decompress()!=OK:
                        return _emblem_map(-1)
                    crest=sheet.get_region(Rect2i(atlas.region))
        elif texture!=null:
            crest=texture.get_image()
        if crest==null or crest.is_empty():
            # Missing approved asset remains neutral, never fabricated.
            return _emblem_map(-1)
        if crest.is_compressed() and crest.decompress()!=OK:
            return _emblem_map(-1)
        crest.convert(Image.FORMAT_RGBA8)
        crest.resize(36,36,Image.INTERPOLATE_LANCZOS)
    var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
    for y in range(64):
        for x in range(64):
            var grain:float=float((x*7+y*11+x*y)%9)/255.0
            var base:Color=ORNAMENT_COLOR.lightened(0.08-grain)
            if crest!=null and x>=14 and x<50 and y>=10 and y<46:
                var ink:Color=crest.get_pixel(x-14,y-10)
                var grey:float=(ink.r+ink.g+ink.b)/3.0
                var muted:Color=ink.lerp(Color(grey,grey,grey,ink.a),0.30)
                base=base.lerp(muted,0.88*ink.a)
            image.set_pixel(x,y,Color(base.r,base.g,base.b,1.0))
    # Identity belongs to the upper decorative plaque, not a projected
    # wing atlas: the underside can no longer show mirrored lettering.
    var glyphs:Array=[
        ["01110","10001","10001","11111","10001","10001","10001"],
        ["01110","10001","10011","10101","11001","10001","01110"],
        ["11110","00001","00001","01110","00001","00001","11110"]
    ]
    for letter in range(3):
        for row in range(7):
            for column in range(5):
                if str(glyphs[letter][row]).substr(column,1)=="1":
                    image.set_pixel(23+letter*6+column,47+row,Color("#d0d7dc"))
    image.generate_mipmaps()
    var result:=ImageTexture.create_from_image(image)
    _emblem_maps[faction]=result
    return result

static func _material(color:Color,metal:float,rough:float)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.albedo_color=color
    m.metallic=metal
    m.roughness=rough
    return m

static func _faction_color(faction:int)->Color:
    return Style.faction_color(faction) if faction>=0 else Color("#8199a8")

static func _part(parent:Node3D,label:String,mesh:Mesh,material:StandardMaterial3D)->MeshInstance3D:
    var part:=MeshInstance3D.new()
    part.name=label
    part.mesh=mesh
    part.material_override=material
    parent.add_child(part)
    return part

# Fixed, shared decorative resources. The hero smoke silhouette uses a
# bounded radial modulation of a sphere, not particles or per-frame meshes.
# Tactical actors retain exactly their previous primitive geometry.
static func _hero_smoke()->ArrayMesh:
    var source:=SphereMesh.new()
    source.radius=0.5
    source.height=1.0
    source.radial_segments=12
    source.rings=6
    var arrays:Array=source.get_mesh_arrays()
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var colors:=PackedColorArray()
    for i in range(vertices.size()):
        var p:Vector3=vertices[i]
        var unit:Vector3=p.normalized()
        # Continuous polynomial on the unit sphere: identical seam positions
        # and pole values, with broad irregular lobes instead of sharp spikes.
        var wave:float=unit.x*unit.x-unit.z*unit.z
        var lobe:float=unit.x*unit.y*unit.z
        var radial:float=1.0+0.09*wave+0.18*lobe
        vertices[i]=p*radial
        # Normal of the radial surface, with the tangential derivative removed.
        var gradient:=Vector3(0.18*unit.x+0.18*unit.y*unit.z,0.18*unit.x*unit.z,-0.18*unit.z+0.18*unit.x*unit.y)
        var tangent:Vector3=gradient-unit*gradient.dot(unit)
        normals[i]=(unit-tangent/radial).normalized()
        var tone:float=clampf(0.78+0.14*unit.y+0.08*wave+0.07*lobe,0.55,1.0)
        colors.append(Color(tone,tone,tone,1.0))
    arrays[Mesh.ARRAY_VERTEX]=vertices
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_COLOR]=colors
    # No normal map on smoke; stale primitive tangents are unnecessary.
    arrays[Mesh.ARRAY_TANGENT]=null
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result

static func _effect_material(kind:String)->StandardMaterial3D:
    if not _effect_materials.has(kind):
        var mat:StandardMaterial3D
        match kind:
            "smoke_hero":
                mat=_material(Color("#68656a"),0.0,1.0)
                mat.vertex_color_use_as_albedo=true
                mat.vertex_color_is_srgb=false
            "glow_hero":
                mat=_material(Color("#ffcf80"),0.0,0.68)
                mat.emission_enabled=true
                mat.emission=Color("#d87e42")
                mat.emission_energy_multiplier=0.85
            "glow":
                mat=_material(Color("#ffc16b"),0.0,0.8)
                mat.emission_enabled=true
                mat.emission=Color("#e08337")
            _:
                mat=_material(Color("#53535b"),0.0,1.0)
        _effect_materials[kind]=mat
    return _effect_materials[kind] as StandardMaterial3D

static func _effects(root:Node3D,lod:int)->void:
    var effects:=Node3D.new()
    effects.name="Effects"
    root.add_child(effects)
    if not _effect_meshes.has(lod):
        var created:=SphereMesh.new()
        created.radius=0.5
        created.height=1.0
        created.radial_segments=8 if lod==13 else 6
        created.rings=4 if lod==13 else 3
        _effect_meshes[lod]=created
    var sphere:=_effect_meshes[lod] as SphereMesh
    var smoke_mesh:Mesh=sphere
    if lod==13:
        if _hero_smoke_cache==null:
            _hero_smoke_cache=_hero_smoke()
        smoke_mesh=_hero_smoke_cache
    var smoke:=_effect_material("smoke_hero" if lod==13 else "smoke")
    var glow:=_effect_material("glow_hero" if lod==13 else "glow")
    for i in range(3):
        var puff:=_part(effects,"Puff_%d"%i,smoke_mesh,smoke)
        puff.visible=false
        puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var flash:=_part(effects,"Flash",sphere,glow)
    flash.visible=false
    flash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func has_model(root:Node3D)->bool:
    return is_instance_valid(root) and root.get_meta(FLAG,"")==REVISION

static func build(faction:int,detail:int)->Node3D:
    if faction < -1 or faction > 7:
        return null
    var lod:int=lod_for(detail)
    var root:=Node3D.new()
    root.name="A03Native"
    root.set_meta(FLAG,REVISION)
    root.set_meta("a03_lod",lod)
    root.set_meta("a03_faction",faction)
    var body:=Node3D.new()
    body.name="Airframe"
    root.add_child(body)
    var shell:=_material(SHELL_COLOR,0.20,0.76)
    var faction_paint:=_material(_faction_color(faction),0.12,0.69)
    var trim:=_material(HERO_TRIM_COLOR if lod==13 else TRIM_COLOR,0.14,0.58)
    var ornament:StandardMaterial3D
    if lod==13:
        ornament=_material(Color.WHITE,0.28,0.62)
        ornament.albedo_texture=_emblem_map(faction)
    if lod==13:
        shell.albedo_texture=_finish_atlas("shell")
        faction_paint.albedo_texture=_finish_atlas("wing")
        shell.roughness_texture=_finish_atlas("roughness")
        faction_paint.roughness_texture=shell.roughness_texture
        trim.albedo_texture=_finish_atlas("trim")
        trim.roughness_texture=shell.roughness_texture
        for finish in [shell,faction_paint,trim]:
            finish.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
            finish.metallic_texture=shell.roughness_texture
            finish.metallic_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
            finish.normal_enabled=true
            finish.normal_texture=_finish_atlas("normal")
            finish.normal_scale=0.55
    _part(body,"Shell",_mesh("shell",lod),shell)
    _part(body,"DorsalTrim",_mesh("trim",lod),trim)
    for side in [-1,1]:
        var suffix:String="L" if side<0 else "R"
        _part(body,"Wing"+suffix,_mesh("wing",lod,side),faction_paint)
        _part(body,"Tail"+suffix,_mesh("tail",lod,side),shell)
        if lod==13:
            _part(body,"Tip"+suffix,_mesh("tip",lod,side),trim)
            var relief:=_mesh("ornament",lod,side)
            if relief==null:
                root.free()
                return null
            _part(body,"Ornament"+suffix,relief,ornament)
    _effects(root,lod)
    pose(root,"idle",0.0,0)
    return root

static func repaint(root:Node3D,faction:int)->bool:
    if not has_model(root) or faction < -1 or faction > 7:
        return false
    root.set_meta("a03_faction",faction)
    _damage_finish(root,int(root.get_meta("a03_stage",0)))
    return true

static func _damage_finish(root:Node3D,stage:int)->void:
    var blend:float=DAMAGE_BLEND[stage]
    var body:=root.get_node("Airframe") as Node3D
    var shell:StandardMaterial3D=(body.get_node("Shell") as MeshInstance3D).material_override as StandardMaterial3D
    var wing:StandardMaterial3D=(body.get_node("WingL") as MeshInstance3D).material_override as StandardMaterial3D
    var trim:StandardMaterial3D=(body.get_node("DorsalTrim") as MeshInstance3D).material_override as StandardMaterial3D
    shell.albedo_color=SHELL_COLOR.lerp(DAMAGE_TONE,blend)
    var paint_base:Color=_faction_color(int(root.get_meta("a03_faction")))
    if int(root.get_meta("a03_lod"))==13:
        paint_base=paint_base.lerp(HERO_PAINT_NEUTRAL,0.28)
    wing.albedo_color=paint_base.lerp(DAMAGE_TONE,blend)
    var trim_base:Color=HERO_TRIM_COLOR if int(root.get_meta("a03_lod"))==13 else TRIM_COLOR
    trim.albedo_color=trim_base.lerp(DAMAGE_TONE,blend)
    shell.roughness=lerpf(0.76,0.98,blend)
    wing.roughness=lerpf(0.69,0.98,blend)
    trim.roughness=lerpf(0.58,0.98,blend)
    if int(root.get_meta("a03_lod"))==13:
        shell.metallic=lerpf(0.52,0.08,blend)
        wing.metallic=lerpf(0.32,0.06,blend)
        trim.metallic=lerpf(0.66,0.10,blend)
        var ornament:StandardMaterial3D=(body.get_node("OrnamentL") as MeshInstance3D).material_override as StandardMaterial3D
        ornament.albedo_texture=_emblem_map(int(root.get_meta("a03_faction")))
        ornament.albedo_color=Color.WHITE.lerp(DAMAGE_TONE,blend)
        ornament.metallic=lerpf(0.28,0.08,blend)
        ornament.roughness=lerpf(0.62,0.98,blend)

# Pure presentation; caller owns movement, damage, consumption and combat.
# No gameplay events are emitted. Identical pose inputs produce same state.
static func pose(root:Node3D,kind:String,phase:float,stage:int=0)->bool:
    if not has_model(root) or kind not in ["idle","move","impact","destroy"] or not is_finite(phase) or phase<0.0 or phase>1.0 or stage<0 or stage>4:
        return false
    if (kind=="destroy" and stage!=4) or (stage==4 and kind in ["move","impact"]):
        return false
    var body:=root.get_node("Airframe") as Node3D
    var effects:=root.get_node("Effects") as Node3D
    body.transform=Transform3D.IDENTITY
    # Materials are actor-local and only change on damage or explicit repaint.
    # Ambient/playback frames at the same stage never churn material setters.
    if int(root.get_meta("a03_stage",-1))!=stage:
        _damage_finish(root,stage)
    var consuming:bool=kind=="destroy"
    var before_consume:bool=consuming and phase<CONSUME_AT
    body.visible=before_consume or (stage<4 and not consuming)
    if before_consume:
        # Bounded presentation-only settling before the actor disappears.
        var settle:float=smoothstep(0.0,CONSUME_AT,phase)
        body.position.y=-0.16*settle
        body.rotation.z=0.18*settle
    if body.visible and kind=="move":
        body.position.y=0.12*sin(PI*phase)
        body.rotation.z=0.13*sin(TAU*phase)
    if body.visible and kind=="impact":
        body.rotation.x=0.16*sin(PI*phase)
    var active:bool=not consuming and ((stage>=2 and stage<4) or (kind=="impact" and stage<4))
    var fx_phase:float=clampf((phase-CONSUME_AT)/(1.0-CONSUME_AT),0.0,1.0) if consuming else phase
    var envelope:float=sin(PI*fx_phase)
    if consuming:
        active=not before_consume and envelope>0.001
    for i in range(3):
        var puff:=effects.get_node("Puff_%d"%i) as MeshInstance3D
        puff.transform=Transform3D.IDENTITY
        puff.visible=active and (stage>=3 or i<2)
        puff.position=Vector3(float(i-1)*0.17,0.50+float(i)*0.21+fx_phase*0.18,0.40+float(i)*0.09)
        var size:float=0.16+0.085*float(i)+0.17*envelope
        puff.scale=Vector3(size*(0.86+0.08*float(i)),size*(1.18+0.10*fx_phase),size)
        puff.rotation.z=0.25*sin(TAU*fx_phase+float(i))
    var flash:=effects.get_node("Flash") as MeshInstance3D
    flash.transform=Transform3D.IDENTITY
    flash.visible=((consuming and not before_consume) or (kind=="impact" and stage<4)) and envelope>0.001
    flash.position=Vector3(0,0.48,0.0)
    flash.scale=Vector3.ONE*(0.10+0.50*envelope)
    root.set_meta("a03_pose",kind)
    root.set_meta("a03_stage",stage)
    return true
