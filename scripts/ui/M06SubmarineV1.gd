extends RefCounted
## Original fictional M06 art candidate, not a tactical unit implementation.
## All dimensions are art-space units, with no real vessel specifications.
const REVISION: String = "1.5.8"
const FLAG: String = "m06_art_revision"
const Style = preload("res://scripts/ui/VisualStyle.gd")
static var _meshes: Dictionary = {}
static var _textures: Dictionary = {}
static var _fx_shaders: Dictionary = {}

static func lod_for(detail: int) -> int:
    return 13 if detail>=13 else (8 if detail>=8 else 6)

static func _mat(color: Color, metal: float, rough: float) -> StandardMaterial3D:
    var material:=StandardMaterial3D.new()
    material.albedo_color=color
    material.metallic=metal
    material.roughness=rough
    return material

# The only deliberately translucent surfaces are the inspection smoke and
# flame volumes. Meshes remain closed, and tactical LODs stay opaque.
# No TIME uniform: replay and repair are deterministic across renderers.
static func _soft_fx(kind: String,seed: float,opacity: float) -> ShaderMaterial:
    if not _fx_shaders.has(kind):
        var shader:=Shader.new()
        if kind=="smoke":
            shader.code="""shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;
uniform float seed=0.0;
uniform float opacity=0.75;
uniform float phase=0.0;
varying vec3 art_point;
void vertex(){
    art_point=VERTEX;
    float rise=smoothstep(-0.48,0.42,VERTEX.z);
    VERTEX.x+=0.048*rise*sin(6.2831853*phase+seed+7.0*VERTEX.z);
    VERTEX.y+=0.038*rise*cos(6.2831853*phase+seed-6.0*VERTEX.z);
}
void fragment(){
    float edge=smoothstep(0.02,0.88,abs(dot(normalize(NORMAL),normalize(VIEW))));
    float cap=smoothstep(-0.52,-0.28,art_point.z)*(1.0-smoothstep(0.20,0.53,art_point.z));
    float tick=6.2831853*phase;
    float n=0.5+0.5*sin(14.0*art_point.x+seed+2.3*cos(11.0*art_point.z-tick))*cos(13.0*art_point.y-9.0*art_point.z+seed+tick);
    float broad=0.5+0.5*cos(7.0*art_point.x-6.0*art_point.y+5.0*art_point.z+seed-tick);
    float fine=0.5+0.5*cos(29.0*art_point.x+18.0*art_point.y-23.0*art_point.z+seed+tick);
    float density=clamp(0.38*n+0.52*broad+0.10*fine,0.0,1.0);
    ALBEDO=mix(vec3(0.12,0.145,0.17),vec3(0.45,0.47,0.49),density);
    ALPHA=opacity*edge*cap*(0.43+0.57*density);
}"""
        else:
            shader.code="""shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;
uniform float seed=0.0;
uniform float opacity=0.95;
uniform float phase=0.0;
varying vec3 art_point;
void vertex(){
    art_point=VERTEX;
    float tip=smoothstep(-0.32,0.50,VERTEX.z);
    VERTEX.x+=0.075*tip*sin(6.2831853*phase+seed*3.0+8.0*VERTEX.z);
    VERTEX.y+=0.055*tip*cos(6.2831853*phase-seed*2.0+6.0*VERTEX.z);
}
void fragment(){
    float height=clamp(art_point.z+0.5,0.0,1.0);
    float edge=smoothstep(0.025,0.67,abs(dot(normalize(NORMAL),normalize(VIEW))));
    float tick=6.2831853*phase;
    float bands=0.5+0.5*sin(13.0*art_point.x+9.0*art_point.y-20.0*height+seed*3.0+tick);
    float swirl=0.5+0.5*cos(17.0*art_point.x-11.0*art_point.y+15.0*height+seed*2.0-tick);
    float heat=clamp(0.72*(1.0-height)+0.24*bands+0.12*swirl,0.0,1.0);
    vec3 red=vec3(0.88,0.16,0.025);
    vec3 amber=vec3(1.0,0.49,0.065);
    vec3 yellow=vec3(1.0,0.94,0.54);
    ALBEDO=mix(mix(red,amber,smoothstep(0.12,0.60,heat)),yellow,smoothstep(0.56,0.98,heat));
    float flicker=0.67+0.33*smoothstep(0.12,0.76,0.60*bands+0.40*swirl);
    ALPHA=opacity*edge*(1.0-smoothstep(0.70,1.0,height))*flicker;
}"""
        _fx_shaders[kind]=shader
    var material:=ShaderMaterial.new()
    material.shader=_fx_shaders[kind] as Shader
    material.set_shader_parameter("seed",seed)
    material.set_shader_parameter("opacity",opacity)
    material.set_shader_parameter("phase",0.0)
    return material

# Low-contrast periodic opaque textures. The three treatments are shared
# across all inspection actors, never allocated for the tactical LODs.
static func _texture(kind: String) -> ImageTexture:
    if not _textures.has(kind):
        var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
        for y in range(64):
            for x in range(64):
                var u: float=float(x)/64.0
                var v: float=float(y)/64.0
                var fine: float=0.5+0.5*sin(TAU*(11.0*u+5.0*v))*cos(TAU*(7.0*u-9.0*v))
                var broad: float=0.5+0.5*cos(TAU*2.0*u)*cos(TAU*2.0*v)
                var speck:float=0.5+0.5*sin(TAU*(23.0*u+17.0*v))*cos(TAU*(19.0*u-13.0*v))
                var value: float=0.91+0.035*fine+0.025*broad+0.015*speck
                if kind=="steel":
                    var brush: float=0.5+0.5*cos(TAU*(23.0*v+0.035*sin(TAU*2.0*u)))
                    value=0.89+0.065*brush+0.022*broad+0.018*speck
                elif kind=="dark":
                    value=0.91+0.032*fine+0.024*broad+0.024*speck
                image.set_pixel(x,y,Color(value,value,value))
        image.generate_mipmaps()
        _textures[kind]=ImageTexture.create_from_image(image)
    return _textures[kind] as ImageTexture

# Original decorative tonal pattern in normalized artwork coordinates.
# This is a cosmetic paint map, not functional hull construction.
static func _hull_art_texture() -> ImageTexture:
    const KEY:String="hull-art-v157"
    if not _textures.has(KEY):
        var image:=Image.create(512,256,false,Image.FORMAT_RGB8)
        for y in range(256):
            for x in range(512):
                var u:float=(float(x)+0.5)/512.0
                var v:float=(float(y)+0.5)/256.0
                var upper:float=smoothstep(0.015,0.10,v)*(1.0-smoothstep(0.41,0.495,v))
                var fine:float=sin(TAU*(23.0*u+17.0*v))*cos(TAU*(19.0*u-13.0*v))
                var grain:float=sin(TAU*(47.0*u+29.0*v))*cos(TAU*(37.0*u-23.0*v))
                var tone:float=0.912+0.013*fine+0.008*grain
                # Cosmetic paint panels: crisp restrained edges, broad smooth
                # surfaces and no repeating wavy distortion of the hull.
                var section:int=0
                for line in [0.23,0.42,0.63,0.79]:
                    if u>float(line):
                        section+=1
                    var d:float=u-float(line)
                    var seam:float=1.0-smoothstep(0.0018,0.0055,absf(d))
                    var lip:float=1.0-smoothstep(0.0015,0.005,absf(d-0.009))
                    tone-=0.20*seam*upper
                    tone+=0.055*lip*upper
                var section_values:Array[float]=[0.012,-0.010,0.006,-0.009,0.014]
                tone+=section_values[section]*upper
                var dash:float=smoothstep(0.14,0.25,fposmod(u*9.0,1.0))*(1.0-smoothstep(0.82,0.94,fposmod(u*9.0,1.0)))
                for band in [0.16,0.35]:
                    var d:float=v-float(band)
                    tone-=0.105*(1.0-smoothstep(0.0018,0.0055,absf(d)))*dash*upper
                    tone+=0.035*(1.0-smoothstep(0.0015,0.006,absf(d-0.009)))*dash*upper
                tone=clampf(tone,0.58,1.0)
                image.set_pixel(x,y,Color(tone,tone,tone))
        image.generate_mipmaps()
        _textures[KEY]=ImageTexture.create_from_image(image)
    return _textures[KEY] as ImageTexture

static func _hull_uv(point: Vector3) -> Vector2:
    var angle: float=fposmod(atan2(point.y-0.32,point.x),TAU)
    return Vector2((point.z+2.72)/5.27,angle/TAU)

# Periodic art-space microrelief; never generated for tactical actors.
static func _relief_height(kind:String,u:float,v:float)->float:
    u=fposmod(u,1.0)
    v=fposmod(v,1.0)
    var grain:float=0.019*sin(TAU*(13.0*u+7.0*v))*cos(TAU*(11.0*u-9.0*v))
    if kind=="hull":
        var seam:float=0.0
        for stripe in [0.23,0.42,0.63,0.79]:
            seam=maxf(seam,1.0-smoothstep(0.0018,0.008,absf(u-float(stripe))))
        var band:float=0.0
        for stripe in [0.16,0.35]:
            band=maxf(band,1.0-smoothstep(0.0018,0.008,absf(v-float(stripe))))
        var dash:float=smoothstep(0.14,0.25,fposmod(u*9.0,1.0))*(1.0-smoothstep(0.82,0.94,fposmod(u*9.0,1.0)))
        var upper:float=smoothstep(0.015,0.10,v)*(1.0-smoothstep(0.41,0.495,v))
        var micro:float=0.006*sin(TAU*(39.0*u+21.0*v))*cos(TAU*(31.0*u-17.0*v))
        return micro-0.075*seam*upper-0.036*band*dash*upper
    if kind=="steel":
        return grain*0.35+0.020*sin(TAU*(19.0*v+0.035*sin(TAU*u)))
    if kind=="dark":
        return grain*0.8+0.010*sin(TAU*(19.0*u+13.0*v))*cos(TAU*(17.0*u-11.0*v))
    return grain*0.65

# Bake both maps together, sampling the procedural height only once per
# texel. Wrapped central differences retain the same periodic relief.
# The temporary height array is discarded; only shared mipmapped textures
# persist. Tactical actors never enter this function.
static func _surface_map(kind:String,normal:bool)->ImageTexture:
    var prefix:String="finish-v158:"+kind
    var key:String=prefix+(":normal" if normal else ":roughness")
    if not _textures.has(key):
        var width:int=512 if kind=="hull" else 64
        var height:int=256 if kind=="hull" else 64
        var field:=PackedFloat32Array()
        field.resize(width*height)
        var du:float=1.0/float(width)
        var dv:float=1.0/float(height)
        for y in range(height):
            for x in range(width):
                field[y*width+x]=_relief_height(kind,float(x)*du,float(y)*dv)
        var normals:=Image.create(width,height,false,Image.FORMAT_RGB8)
        var roughness:=Image.create(width,height,false,Image.FORMAT_RGB8)
        var gain:float=6.0 if kind=="hull" else 3.4
        var base:float=0.52 if kind=="steel" else (0.77 if kind=="dark" else 0.64)
        for y in range(height):
            for x in range(width):
                var dx:float=(field[y*width+(x+1)%width]-field[y*width+(x+width-1)%width])*gain
                var dy:float=(field[((y+1)%height)*width+x]-field[((y+height-1)%height)*width+x])*gain
                var n:Vector3=Vector3(-dx,-dy,1.0).normalized()*0.5+Vector3.ONE*0.5
                normals.set_pixel(x,y,Color(n.x,n.y,n.z))
                var u:float=float(x)*du
                var v:float=float(y)*dv
                var pattern:float=0.033*sin(TAU*(5.0*u+3.0*v))*cos(TAU*(7.0*u-4.0*v))
                var wear:float=0.023*cos(TAU*(11.0*u+9.0*v))
                var rough:float=clampf(base+pattern+wear-0.30*field[y*width+x],0.38,0.92)
                roughness.set_pixel(x,y,Color(rough,rough,rough))
        normals.generate_mipmaps()
        roughness.generate_mipmaps()
        _textures[prefix+":normal"]=ImageTexture.create_from_image(normals)
        _textures[prefix+":roughness"]=ImageTexture.create_from_image(roughness)
    return _textures[key] as ImageTexture

static func _pbr_finish(material:StandardMaterial3D,kind:String)->void:
    material.roughness=1.0
    material.roughness_texture=_surface_map(kind,false)
    material.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    material.normal_enabled=true
    material.normal_texture=_surface_map(kind,true)
    material.normal_scale=0.34 if kind=="hull" else 0.22

static func _finish(material: StandardMaterial3D,kind: String,scale: float) -> void:
    material.albedo_texture=_texture(kind)
    material.uv1_triplanar=true
    material.uv1_scale=Vector3.ONE*scale
    _pbr_finish(material,kind)

# Broad two-tone sculptural treatment, not physical vessel specifications.
# Continuous across the hull rings and independent of faction paint.
static func _hull_tint(point: Vector3) -> Color:
    var upper: float=smoothstep(0.08,0.50,point.y)
    var value: float=lerpf(0.36,1.0,upper)
    return Color(value,value,value,1.0)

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
static func _triangle(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,na: Vector3,nb: Vector3,nc: Vector3,outward: Vector3,tinted: bool=false) -> void:
    if (c-a).cross(b-a).dot(outward)<0.0:
        var swap:=b
        b=c
        c=swap
        swap=nb
        nb=nc
        nc=swap
    if tinted:
        var uv: Array[Vector2]=[_hull_uv(a),_hull_uv(b),_hull_uv(c)]
        var vertices: Array[Vector3]=[a,b,c]
        var pole: int=-1
        for i in range(3):
            if absf(vertices[i].x)<0.00001 and absf(vertices[i].y-0.32)<0.00001:
                pole=i
        # Unwrap only defined rim azimuths. A cap center must never
        # participate in detecting a seam, even at Float32 roundoff.
        if pole>=0:
            var j: int=(pole+1)%3
            var k: int=(pole+2)%3
            if absf(uv[j].y-uv[k].y)>0.5:
                if uv[j].y<uv[k].y:
                    uv[j].y+=1.0
                else:
                    uv[k].y+=1.0
            uv[pole].y=(uv[j].y+uv[k].y)*0.5
        else:
            var low: float=minf(uv[0].y,minf(uv[1].y,uv[2].y))
            var high: float=maxf(uv[0].y,maxf(uv[1].y,uv[2].y))
            if high-low>0.5:
                for i in range(uv.size()):
                    if uv[i].y<0.5:
                        uv[i].y+=1.0
        for i in range(3):
            surface.set_uv(uv[i])
            surface.set_color(_hull_tint(vertices[i]))
            surface.set_normal([na,nb,nc][i])
            surface.add_vertex(vertices[i])
        return
    surface.set_normal(na)
    surface.add_vertex(a)
    surface.set_normal(nb)
    surface.add_vertex(b)
    surface.set_normal(nc)
    surface.add_vertex(c)

# Inspection-only interpolated sculpture. Monotone Hermite slopes preserve
# the artist's silhouette extrema and the exact longitudinal endpoints.
static func _profile_slope(a: Array,b: Array,c: Array,column: int)->float:
    var p:float=(float(b[column])-float(a[column]))/(float(b[0])-float(a[0]))
    var q:float=(float(c[column])-float(b[column]))/(float(c[0])-float(b[0]))
    return 0.0 if p*q<=0.0 else 2.0*p*q/(p+q)

static func _inspection_profile(rows: Array)->Array:
    var result:Array=[]
    for i in range(rows.size()-1):
        var a:Array=rows[i]
        var b:Array=rows[i+1]
        var span:float=float(b[0])-float(a[0])
        result.append(a)
        var midpoint:Array=[lerpf(float(a[0]),float(b[0]),0.5)]
        for col in range(1,4):
            var secant:float=(float(b[col])-float(a[col]))/span
            var left:float=secant if i==0 else _profile_slope(rows[i-1],a,b,col)
            var right:float=secant if i==rows.size()-2 else _profile_slope(a,b,rows[i+2],col)
            var v:float=(float(a[col])+float(b[col]))*0.5+span*(left-right)*0.125
            midpoint.append(clampf(v,minf(float(a[col]),float(b[col])),maxf(float(a[col]),float(b[col]))))
        result.append(midpoint)
    result.append(rows[-1])
    return result

# Each row: z, half width, half height, center y.
static func _loft(key: String,rows: Array,sides: int,tinted: bool=false) -> ArrayMesh:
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
            _triangle(surface,a,b,c,na,nb,nc,out,tinted)
            _triangle(surface,a,c,d,na,nc,nd,out,tinted)
    for i in [0,rings.size()-1]:
        var pole:=Vector3(0,float(rows[i][3]),float(rows[i][0]))
        var out:=Vector3.FORWARD if i==0 else Vector3.BACK
        for j in range(sides):
            _triangle(surface,pole,rings[i][j],rings[i][(j+1)%sides],out,out,out,out,tinted)
    if tinted:
        surface.generate_tangents()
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

# Art relief skins are projected onto actual triangles of the closed hull.
# Each skin is opaque, with a buried back and closed perimeter.
static func _surface(mesh: Mesh,u: float,v: float,side: int) -> Vector3:
    var origin:=Vector3(u,3.0,v) if side==2 else Vector3(side*2.0,v,u)
    var direction:=Vector3.DOWN if side==2 else Vector3(-side,0,0)
    var best: float=INF
    var result:=Vector3(INF,INF,INF)
    var faces: PackedVector3Array=mesh.get_faces()
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.ray_intersects_triangle(origin,direction,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            var point: Vector3=hit
            var distance: float=origin.distance_squared_to(point)
            if distance<best:
                best=distance
                result=point
    return result

static func _flat(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,out: Vector3) -> void:
    var n: Vector3=(c-a).cross(b-a).normalized()
    if n.dot(out)<0.0:
        n=-n
    _triangle(surface,a,b,c,n,n,n,out)

# A small chamfered and staggered outline, still inside the validated
# bounding rectangle. The fitted front/back skin remains fully opaque.
static func _damage_uv(uv: Vector2) -> Vector2:
    var q:=uv
    var taper: float=0.13*pow(absf(2.0*uv.y-1.0),3.0)
    q.x=lerpf(taper,1.0-taper,uv.x)
    var notch: float=0.07*pow(absf(2.0*uv.x-1.0),3.0)
    q.y=lerpf(notch,1.0-notch,uv.y)
    q.y+=0.025*sin(TAU*uv.x)*sin(PI*uv.y)
    return q

# Original fictional unit label. One small opaque shared bitmap, no font
# dependency and no real-world insignia. UVs follow the fitted art surface.
# High-resolution local artwork UVs for surface panels and burn marks.
# All surfaces are opaque and bounded; no transparent overlaid geometry.
static func _panel_texture(kind:String)->ImageTexture:
    var key:String="panel-v154:"+kind
    if not _textures.has(key):
        var image:=Image.create(128,64,false,Image.FORMAT_RGB8)
        for y in range(64):
            for x in range(128):
                var u:float=(float(x)+0.5)/128.0
                var v:float=(float(y)+0.5)/64.0
                var border:float=minf(minf(u,1.0-u),minf(v,1.0-v))
                var grain:float=0.5+0.5*sin(TAU*(17.0*u+9.0*v))*cos(TAU*(13.0*u-11.0*v))
                var brush:float=0.5+0.5*cos(TAU*(24.0*v+0.08*sin(TAU*2.0*u)))
                var color:Color=Color("#aab5be")
                if kind=="burn":
                    var ragged:float=0.08*sin(TAU*(3.0*u+0.15*cos(TAU*2.0*v)))+0.035*cos(TAU*(7.0*u-5.0*v))
                    var heat:float=1.0-smoothstep(0.03,0.25,border+ragged)
                    color=Color("#1e2428").lerp(Color("#81503c"),heat*0.75)
                    color=color.lerp(Color("#495057"),0.23*grain)
                elif kind=="heat":
                    color=Color("#39312b").lerp(Color("#bd7042"),(1.0-smoothstep(0.04,0.28,border))*0.7)
                    color=color.lerp(Color("#7c604b"),grain*0.25)
                else:
                    var value:float=0.70+0.12*brush+0.06*grain
                    if border<0.045:
                        value*=0.52
                    elif border<0.095:
                        value=minf(1.0,value+0.19)
                    if kind=="service":
                        var groove:float=absf(v-0.50)
                        if u>0.16 and u<0.84 and groove<0.11:
                            value*=0.38
                        if u>0.19 and u<0.81 and groove<0.035:
                            value*=0.65
                    color=Color(value,value,value)
                image.set_pixel(x,y,color)
        image.generate_mipmaps()
        _textures[key]=ImageTexture.create_from_image(image)
    return _textures[key] as ImageTexture

static func _panel_material(kind:String,color:Color,metal:float,rough:float)->StandardMaterial3D:
    var material:=_mat(color,metal,rough)
    material.albedo_texture=_panel_texture(kind)
    return material

static func _identity_texture() -> ImageTexture:
    if not _textures.has("identity-v145"):
        var image:=Image.create(128,48,false,Image.FORMAT_RGB8)
        image.fill(Color("#b9b9b9"))
        for y in range(48):
            for x in range(128):
                var value: float=0.73+0.07*cos(TAU*float(y)/48.0)
                if x<5 or x>=123 or y<4 or y>=44:
                    value=0.23
                elif x<8 or x>=120 or y<7 or y>=41:
                    value=0.90
                image.set_pixel(x,y,Color(value,value,value))
        var glyphs: Array=[
            ["10001","11011","10101","10101","10001","10001","10001"],
            ["01110","10001","10011","10101","11001","10001","01110"],
            ["01110","10000","10000","11110","10001","10001","01110"]]
        for letter in range(3):
            for row in range(7):
                for col in range(5):
                    if str(glyphs[letter][row]).substr(col,1)=="1":
                        for dy in range(4):
                            for dx in range(4):
                                image.set_pixel(30+letter*24+col*4+dx,10+row*4+dy,Color("#222222"))
        image.generate_mipmaps()
        _textures["identity-v145"]=ImageTexture.create_from_image(image)
    return _textures["identity-v145"] as ImageTexture

static func _relief_face(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,outward: Vector3,side: int,bounds: Rect2,graphic: bool) -> void:
    if not graphic:
        _flat(surface,a,b,c,outward)
        return
    var normal: Vector3=(c-a).cross(b-a).normalized()
    if normal.dot(outward)<0.0:
        var swap:=b
        b=c
        c=swap
        normal=-normal
    for p in [a,b,c]:
        var uv: Vector2=(Vector2(p.x,p.z) if side==2 else Vector2(p.z,p.y))
        uv=(uv-bounds.position)/bounds.size
        uv.y=1.0-uv.y
        if side==1:
            uv.x=1.0-uv.x
        surface.set_uv(uv)
        surface.set_normal(normal)
        surface.add_vertex(p)

static func _relief(parent: Node3D,label: String,hull: MeshInstance3D,side: int,bounds: Rect2,columns: int,rows: int,lod: int,material: Material,raised: float=0.023,buried: float=0.032,irregular: bool=false,graphic: bool=false,smooth_front: bool=false) -> void:
    var key: String="relief:%d:%s"%[lod,label]
    if not _meshes.has(key):
        var outward:=Vector3.UP if side==2 else Vector3(side,0,0)
        var front: Array[Vector3]=[]
        var back: Array[Vector3]=[]
        for y in range(rows+1):
            for x in range(columns+1):
                var coord:=Vector2(float(x)/columns,float(y)/rows)
                if irregular:
                    coord=_damage_uv(coord)
                var uv:=bounds.position+bounds.size*coord
                var p:=_surface(hull.mesh,uv.x,uv.y,side)
                if not p.is_finite():
                    push_error("M06 relief projection failed: "+label)
                    return
                front.append(p+outward*raised)
                back.append(p-outward*buried)
        var smooth_normals:Array[Vector3]=[]
        if smooth_front:
            # Same geometric grid and opaque rim, but continuous front
            # normals at shared vertices instead of planar shading bands.
            for y in range(rows+1):
                for x in range(columns+1):
                    var dx:Vector3=front[y*(columns+1)+mini(columns,x+1)]-front[y*(columns+1)+maxi(0,x-1)]
                    var dy:Vector3=front[mini(rows,y+1)*(columns+1)+x]-front[maxi(0,y-1)*(columns+1)+x]
                    var n:Vector3=dx.cross(dy).normalized()
                    if n.dot(outward)<0.0:
                        n=-n
                    smooth_normals.append(n if n.length_squared()>0.99 else outward)
        var s:=SurfaceTool.new()
        s.begin(Mesh.PRIMITIVE_TRIANGLES)
        for y in range(rows):
            for x in range(columns):
                var a: int=y*(columns+1)+x
                var b: int=a+1
                var d: int=a+columns+1
                var c: int=d+1
                if smooth_front:
                    _triangle(s,front[a],front[b],front[c],smooth_normals[a],smooth_normals[b],smooth_normals[c],outward)
                    _triangle(s,front[a],front[c],front[d],smooth_normals[a],smooth_normals[c],smooth_normals[d],outward)
                else:
                    _relief_face(s,front[a],front[b],front[c],outward,side,bounds,graphic)
                    _relief_face(s,front[a],front[c],front[d],outward,side,bounds,graphic)
                _relief_face(s,back[a],back[c],back[b],-outward,side,bounds,graphic)
                _relief_face(s,back[a],back[d],back[c],-outward,side,bounds,graphic)
        var border: Array[int]=[]
        for x in range(columns+1):
            border.append(x)
        for y in range(1,rows+1):
            border.append(y*(columns+1)+columns)
        for x in range(columns-1,-1,-1):
            border.append(rows*(columns+1)+x)
        for y in range(rows-1,0,-1):
            border.append(y*(columns+1))
        var center:=Vector3.ZERO
        for p in front:
            center+=p
        center/=float(front.size())
        for i in range(border.size()):
            var a: int=border[i]
            var b: int=border[(i+1)%border.size()]
            var direction: Vector3=(front[a]+front[b])*0.5-center
            direction-=outward*direction.dot(outward)
            _relief_face(s,front[a],back[a],back[b],direction,side,bounds,graphic)
            _relief_face(s,front[a],back[b],front[b],direction,side,bounds,graphic)
        _meshes[key]=s.commit()
    var part:=_part(parent,label,_meshes[key],material)
    part.set_meta("m06_relief_side",side)
    part.set_meta("m06_relief_bounds",bounds)
    part.set_meta("m06_relief_support",str(hull.name))
    part.set_meta("m06_relief_depths",Vector2(raised,buried))
    part.set_meta("m06_damage_outline",irregular and parent.name in ["Scorch","Severe","Damage"])

# Closed stylized foam shapes with a fixed art-space water level.
# This is presentation only: no water simulation, detection or movement rules.
const WATER_Y: float=0.44

# Continuous closed surface ripple; eight triangles per angular segment.
# Variable band width and height break the regular mechanical ring silhouette.
# Local cosmetic color varies continuously around the inspection ripple.
static func _ripple_tint(p: Vector3) -> Color:
    var angle: float=atan2(p.z,p.x)
    var crest: float=0.5+0.5*sin(7.0*angle+0.8)*cos(3.0*angle)
    var value: float=0.52+0.48*crest
    return Color(value*0.91,value*0.98,value,1.0)

static func _colored_face(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,out: Vector3,kind: String) -> void:
    var normal: Vector3=(c-a).cross(b-a).normalized()
    if normal.dot(out)<0.0:
        var swap:=b
        b=c
        c=swap
        normal=-normal
    for p in [a,b,c]:
        surface.set_normal(normal)
        if kind=="ripple":
            surface.set_color(_ripple_tint(p))
        else:
            var radial: float=sqrt(p.x*p.x+p.z*p.z)
            var warmth: float=smoothstep(0.13,0.48,radial)
            surface.set_color(Color("#fff2c1").lerp(Color("#d78043"),warmth))
        surface.add_vertex(p)

# A closed decorative impact flash, with alternating radial points and
# warm vertex colors. Uses the same triangle count as the old hero orb.
static func _impact_mesh() -> ArrayMesh:
    if _meshes.has("impact-v142"):
        return _meshes["impact-v142"] as ArrayMesh
    var rings: Array=[]
    for i in range(3):
        var ring: Array[Vector3]=[]
        for j in range(12):
            var a: float=TAU*float(j)/12.0
            var radius: float=(0.46 if j%2==0 else 0.25) if i==1 else (0.22 if j%2==0 else 0.18)
            ring.append(Vector3(radius*cos(a),-0.25+0.25*i,radius*sin(a)))
        rings.append(ring)
    var surface:=SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(2):
        for j in range(12):
            var k: int=(j+1)%12
            var a: Vector3=rings[i][j]
            var b: Vector3=rings[i][k]
            var c: Vector3=rings[i+1][k]
            var d: Vector3=rings[i+1][j]
            var outward: Vector3=(a+b+c+d)*0.25
            outward.y=0.0
            _colored_face(surface,a,b,c,outward,"impact")
            _colored_face(surface,a,c,d,outward,"impact")
    for i in [0,2]:
        var pole:=Vector3(0,-0.42 if i==0 else 0.42,0)
        for j in range(12):
            _colored_face(surface,pole,rings[i][j],rings[i][(j+1)%12],Vector3.DOWN if i==0 else Vector3.UP,"impact")
    var mesh:=surface.commit()
    _meshes["impact-v142"]=mesh
    return mesh

static func _ripple_mesh(segments: int) -> ArrayMesh:
    var key: String="ripple:%d"%segments
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var rings: Array=[]
    for i in range(segments):
        var angle: float=TAU*float(i)/segments
        var wave: float=0.5+0.5*sin(5.0*angle+0.6)*cos(3.0*angle)
        var middle: float=1.0+0.018*sin(3.0*angle)
        var half: float=0.018+0.024*wave
        var inner: float=middle-half
        var outer: float=middle+half
        var top: float=0.014+0.009*wave
        var x: float=cos(angle)
        var z: float=sin(angle)
        rings.append([Vector3(inner*x,-0.014,inner*z),Vector3(outer*x,-0.014,outer*z),Vector3(outer*x,top,outer*z),Vector3(inner*x,top,inner*z)])
    var surface:=SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(segments):
        var next: int=(i+1)%segments
        var angle: float=TAU*(float(i)+0.5)/segments
        var radial:=Vector3(cos(angle),0,sin(angle))
        for side in range(4):
            var k: int=(side+1)%4
            var a: Vector3=rings[i][side]
            var b: Vector3=rings[i][k]
            var c: Vector3=rings[next][k]
            var d: Vector3=rings[next][side]
            var outward: Vector3=Vector3.DOWN if side==0 else (radial if side==1 else (Vector3.UP if side==2 else -radial))
            if segments==64:
                _colored_face(surface,a,b,c,outward,"ripple")
                _colored_face(surface,a,c,d,outward,"ripple")
            else:
                _flat(surface,a,b,c,outward)
                _flat(surface,a,c,d,outward)
    var mesh:=surface.commit()
    _meshes[key]=mesh
    return mesh

static func _build_water(root: Node3D,lod: int) -> void:
    var water:=_node(root,"WaterFX")
    var wake:=_node(water,"Wake")
    var disturbance:=_node(water,"Disturbance")
    var bubbles:=_node(water,"Bubbles")
    var pale:=_mat(Color("#bfd4dc"),0.0,0.88)
    var blue:=_mat(Color("#799caa"),0.0,0.85)
    var foam_mesh:=_loft("foam",[[ -0.5,0.045,0.035,0.0],[-0.25,0.40,0.28,0.0],[0.16,0.31,0.23,0.0],[0.5,0.04,0.025,0.0]],8)
    var bubble_mesh:=_loft("bubble",[[-0.5,0.055,0.055,0.0],[-0.26,0.31,0.31,0.0],[0.0,0.46,0.46,0.0],[0.27,0.31,0.31,0.0],[0.5,0.055,0.055,0.0]],8)
    var trails: int=3 if lod==13 else 2
    for side in [-1,1]:
        for i in range(trails):
            _part(wake,"Trail_%d_%d"%[side,i],foam_mesh,pale if i==0 else blue)
    var ring_material: StandardMaterial3D=pale
    if lod==13:
        ring_material=_mat(Color("#b7c8cb"),0.0,0.92)
        ring_material.vertex_color_use_as_albedo=true
    _part(disturbance,"SurfaceRing",_ripple_mesh(64 if lod==13 else 32),ring_material)
    for i in range(8 if lod==13 else 4):
        _part(bubbles,"Bubble_%d"%i,bubble_mesh,pale if i%2==0 else blue)

static func _pose_water(root: Node3D,action: String,t: float,d: int) -> void:
    var water:=root.get_node("WaterFX") as Node3D
    var wake:=water.get_node("Wake") as Node3D
    var disturbance:=water.get_node("Disturbance") as Node3D
    var bubbles:=water.get_node("Bubbles") as Node3D
    wake.visible=false
    disturbance.visible=false
    bubbles.visible=false
    for group in [wake,disturbance,bubbles]:
        for part in group.get_children():
            part.transform=Transform3D.IDENTITY
    if d==4 and (action!="sink" or t>=1.0):
        return
    if action=="move" and d<4:
        wake.visible=true
        for part in wake.get_children():
            var side: int=int(str(part.name).get_slice("_",1))
            var i: int=int(str(part.name).get_slice("_",2))
            var wave: float=sin(TAU*t+float(i)*0.45)
            part.position=Vector3(side*(0.31+0.20*i+0.025*wave),WATER_Y,2.43+0.37*i+0.04*wave)
            part.rotation.y=side*0.48
            part.scale=Vector3(0.25-0.022*i,0.04,0.74-0.04*i)
        return
    if action not in ["dive","surface","impact","sink","attack"]:
        return
    var envelope: float=sin(PI*t)
    if envelope<=0.005:
        return
    disturbance.visible=true
    bubbles.visible=true
    var center_z: float=0.65 if action=="impact" else (-2.05-0.65*t if action=="attack" else 0.1)
    var radius: float=(0.38+0.25*t if action=="attack" else 0.76+0.30*t)
    var long_radius: float=(0.60+0.30*t if action=="attack" else 1.25+0.48*t)
    var ring:=disturbance.get_node("SurfaceRing") as Node3D
    ring.position=Vector3(0,WATER_Y,center_z)
    ring.rotation.y=0.035*sin(TAU*t)
    ring.scale=Vector3(radius,envelope,long_radius)
    for i in range(bubbles.get_child_count()):
        var part:=bubbles.get_child(i) as Node3D
        var angle: float=TAU*float(i)/bubbles.get_child_count()+0.35*t
        var phase: float=fposmod(t+float(i)*0.13,1.0)
        var size: float=(0.10+0.07*phase)*envelope
        var spread: float=0.50 if action=="attack" else 1.0
        part.position=Vector3(spread*(0.58+0.20*phase)*cos(angle),WATER_Y-0.68+0.69*phase,center_z+spread*0.85*sin(angle))
        part.scale=Vector3(size,size*1.25,size)

# Closed, batched decorative studs projected directly onto the art surface.
# Only the inspection LOD uses these. No functional mechanical component.
static func _studs(parent: Node3D,label: String,support: MeshInstance3D,side: int,centers: Array,radius: float,base: float,top: float,material: Material) -> void:
    var key: String="studs:"+label
    if not _meshes.has(key):
        var surface:=SurfaceTool.new()
        surface.begin(Mesh.PRIMITIVE_TRIANGLES)
        var outward:=Vector3.UP if side==2 else Vector3(side,0,0)
        for center in centers:
            var uv: Vector2=center
            var lo: Array[Vector3]=[]
            var hi: Array[Vector3]=[]
            for j in range(6):
                var a: float=TAU*float(j)/6.0
                var direction:=Vector2(cos(a),sin(a))
                var p:=uv+direction*radius
                var q:=uv+direction*radius*0.78
                var lower:=_surface(support.mesh,p.x,p.y,side)
                var upper:=_surface(support.mesh,q.x,q.y,side)
                if not lower.is_finite() or not upper.is_finite():
                    push_error("M06 stud projection: "+label)
                    return
                lo.append(lower+outward*base)
                hi.append(upper+outward*top)
            var middle:=_surface(support.mesh,uv.x,uv.y,side)
            for j in range(6):
                var k: int=(j+1)%6
                var radial: Vector3=(lo[j]+lo[k])*0.5-middle
                radial-=outward*radial.dot(outward)
                _flat(surface,lo[j],lo[k],hi[k],radial)
                _flat(surface,lo[j],hi[k],hi[j],radial)
                _flat(surface,middle+outward*base,lo[j],lo[k],-outward)
                _flat(surface,middle+outward*top,hi[j],hi[k],outward)
        _meshes[key]=surface.commit()
    var part:=_part(parent,label,_meshes[key],material)
    part.set_meta("m06_stud_support",str(support.name))
    part.set_meta("m06_stud_side",side)
    part.set_meta("m06_stud_depths",Vector2(base,top))
    part.set_meta("m06_stud_count",centers.size())

# Purely decorative surface damage, allocated once per actor. No particles,
# timers, gameplay state, detection changes or weapon simulation.
static func _build_damage_ambient(fx: Node3D,lod: int) -> void:
    var smoke:=_node(fx,"Smoke")
    var fire:=_node(fx,"Fire")
    var smoke_mesh:=_loft("ambient-smoke-v150",[[-0.46,0.08,0.08,0.0],[-0.24,0.37,0.32,0.0],[0.10,0.46,0.40,0.0],[0.36,0.27,0.28,0.0],[0.48,0.06,0.06,0.0]],8)
    var flame_mesh:=_loft("ambient-flame-v150",[[-0.5,0.08,0.08,0.0],[-0.25,0.29,0.22,0.0],[0.08,0.20,0.16,0.0],[0.34,0.10,0.08,0.0],[0.50,0.025,0.025,0.0]],8)
    if lod==13:
        # Closed shared volumes, with art-directed translucency in inspection only.
        smoke_mesh=_loft("ambient-smoke-v152",[[-0.52,0.04,0.04,0.0],[-0.40,0.26,0.24,-0.025],[-0.22,0.40,0.36,0.035],[0.03,0.48,0.40,0.08],[0.22,0.41,0.42,0.02],[0.40,0.24,0.26,-0.04],[0.53,0.035,0.035,-0.07]],18)
        flame_mesh=_loft("ambient-flame-v152",[[-0.50,0.10,0.09,0.0],[-0.36,0.23,0.19,0.015],[-0.15,0.30,0.24,0.065],[0.04,0.22,0.18,0.02],[0.19,0.16,0.14,-0.075],[0.33,0.09,0.075,-0.16],[0.50,0.018,0.018,-0.22]],16)
    var soot:=_mat(Color("#3b4045"),0.0,0.98)
    var ash:=_mat(Color("#5b6267"),0.0,0.98)
    var ember:=_mat(Color("#de682a"),0.0,0.88)
    ember.emission_enabled=true
    ember.emission=Color("#ed671f")
    ember.emission_energy_multiplier=0.45
    var core:=_mat(Color("#ffe0a0"),0.0,0.9)
    core.emission_enabled=true
    core.emission=Color("#ffd077")
    core.emission_energy_multiplier=0.55
    for i in range(4 if lod==13 else 2):
        var surface: Material=_soft_fx("smoke",float(i)*1.81,0.93-0.14*i) if lod==13 else (soot if i==0 else ash)
        _part(smoke,"Puff_%d"%i,smoke_mesh,surface)
    _part(fire,"Outer",flame_mesh,_soft_fx("flame",0.0,0.98) if lod==13 else ember)
    if lod==13:
        _part(fire,"Inner",flame_mesh,_soft_fx("flame",1.0,0.96))
        _part(fire,"SideLick",flame_mesh,_soft_fx("flame",0.57,0.88))

static func _pose_damage_ambient(fx: Node3D,action: String,t: float,d: int) -> void:
    var smoke:=fx.get_node("Smoke") as Node3D
    var fire:=fx.get_node("Fire") as Node3D
    # Do not put surface smoke/fire on a submerged or destroyed actor.
    var surfaced: bool=action not in ["dive","surface","sink"] or (action=="dive" and t<0.10) or (action=="surface" and t>0.90)
    smoke.visible=surfaced and d in [2,3]
    fire.visible=surfaced and d==3
    for group in [smoke,fire]:
        for part in group.get_children():
            part.transform=Transform3D.IDENTITY
            if part.material_override is ShaderMaterial:
                part.material_override.set_shader_parameter("phase",t if group.visible else 0.0)
    if not smoke.visible:
        return
    var hero: bool=int(fx.get_parent().get_parent().get_meta("m06_lod",0))==13
    var base_height: float=(1.14 if d==2 else 1.58) if hero else (1.20 if d==2 else 1.40)
    for i in range(smoke.get_child_count()):
        var part:=smoke.get_child(i) as Node3D
        var phase: float=TAU*t+0.92*i
        var size: float=(0.32+0.14*i)*(1.0+0.08*sin(phase))
        part.position=Vector3(0.05+0.08*i+0.05*sin(phase),base_height+0.24*i+0.04*cos(phase),0.22+0.10*i)
        part.rotation=Vector3(-PI*0.5,0.11*i,0.10*sin(phase))
        part.scale=Vector3(size,size,size*1.18)
        if hero:
            # Slight overlap and a continuous rising plume, rather than
            # detached spheres. Source is on the aft deck, away from the sail.
            size=(0.41+0.17*i)*(1.0+0.085*sin(phase))
            part.position=Vector3(0.07+0.085*i+0.045*sin(phase),base_height+0.21*i+0.035*cos(phase),0.94+0.11*i)
            part.rotation=Vector3(-PI*0.5+0.12*cos(phase),0.28*i,0.12*sin(phase))
            part.scale=Vector3(size,size*0.95,size*1.23)
    if fire.visible:
        for i in range(fire.get_child_count()):
            var part:=fire.get_child(i) as Node3D
            var pulse: float=0.90+0.10*sin(TAU*t+0.5*i)
            part.position=Vector3(0.06,0.94+0.05*i,0.27)
            part.rotation=Vector3(-PI*0.5,0.0,0.08*sin(TAU*t))
            part.scale=Vector3(0.35-0.14*i,0.28-0.10*i,(0.68-0.24*i)*pulse)
            if hero:
                # Overlapping curved licks share a base; fade near the
                # tips and vary gradient without independent time clocks.
                part.position=Vector3(-0.13+0.14*i,1.08-0.07*i,0.96+0.08*i)
                part.rotation=Vector3(-PI*0.5,0.40+2.1*i,0.16*sin(TAU*t+float(i)))
                part.scale=Vector3(0.82-0.16*i,0.75-0.14*i,(1.15-0.20*i)*pulse)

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
    var hull_paint: StandardMaterial3D=paint
    if lod==13:
        hull_paint=paint.duplicate() as StandardMaterial3D
        hull_paint.vertex_color_use_as_albedo=true
        hull_paint.albedo_texture=_hull_art_texture()
        hull_paint.uv1_triplanar=false
        _pbr_finish(hull_paint,"hull")
        _finish(paint,"paint",1.9)
        _finish(dark,"dark",3.1)
        _finish(steel,"steel",3.5)
    var body:=_node(root,"Body")
    var rows: Array=[[-2.72,0.07,0.07,0.32],[-2.30,0.48,0.43,0.32],[-1.48,0.72,0.59,0.32],[0.95,0.72,0.59,0.32],[2.08,0.37,0.32,0.32],[2.55,0.10,0.10,0.32]]
    if lod==13:
        rows.insert(1,[-2.54,0.25,0.23,0.32])
        rows.insert(3,[-1.93,0.62,0.53,0.32])
        rows.insert(rows.size()-1,[2.34,0.21,0.19,0.32])
        rows=_inspection_profile(rows)
    var hull:=_part(body,"Hull",_loft("hull:%d"%lod,rows,24 if lod==13 else sides,lod==13),hull_paint)
    # The raised sail intersects the upper hull, with a sculpted taper.
    var sail_rows:Array=[[-0.96,0.12,0.13,0.91],[-0.62,0.28,0.42,1.14],[0.19,0.29,0.43,1.14],[0.67,0.13,0.18,0.94]]
    if lod==13:
        sail_rows=_inspection_profile(sail_rows)
    var sail:=_part(body,"Sail",_loft("sail:%d"%lod,sail_rows,24 if lod==13 else sides),dark)
    var cap:MeshInstance3D
    if lod==13:
        # Follow the true crown of the sculpted sail instead of crossing it
        # with a second independent loft. Both the top and perimeter are closed.
        _relief(body,"SailCap",sail,2,Rect2(-0.21,-0.55,0.42,0.73),12,10,lod,steel,0.034,0.026,true,false,true)
        cap=body.get_node("SailCap") as MeshInstance3D
    else:
        cap=_part(body,"SailCap",_loft("cap:%d"%lod,[[-0.65,0.12,0.028,1.51],[-0.45,0.23,0.065,1.55],[0.10,0.23,0.065,1.55],[0.26,0.12,0.028,1.51]],sides),steel)
    var mast:=_node(body,"Mast",Vector3(0,1.59,-0.22))
    _rod(mast,"Stem",Vector3(0,0.15,0),0.045,0.34,sides,steel)
    if lod==13:
        _rod(mast,"Collar",Vector3(0,0.025,0),0.071,0.10,12,steel)
        _part(mast,"Head",_loft("mast-head",[[ -0.10,0.047,0.030,0.32],[-0.075,0.080,0.048,0.32],[0.075,0.080,0.048,0.32],[0.10,0.047,0.030,0.32]],8),dark,Vector3(0,0,-0.045))
        _box(mast,"HeadAccent",Vector3(0,0.366,-0.050),Vector3(0.086,0.018,0.11),steel)
    else:
        _box(mast,"Head",Vector3(0,0.32,-0.045),Vector3(0.13,0.09,0.19),dark)
    # Fictional fins, integrated into hull for a readable silhouette.
    for side in [-1,1]:
        var plane:=_part(body,"SideFin_%d"%side,_loft("sidefin:%d"%lod,[[-0.48,0.10,0.035,0.34],[-0.23,0.49,0.075,0.34],[0.34,0.37,0.055,0.34],[0.55,0.07,0.022,0.34]],sides),dark,Vector3(side*0.65,0,1.28))
        plane.rotation.y=side*0.13
    _part(body,"TailFin",_loft("tailfin:%d"%lod,[[1.28,0.07,0.15,0.55],[1.68,0.09,0.36,0.65],[2.15,0.07,0.29,0.58],[2.35,0.045,0.13,0.42]],sides),dark)
    _part(body,"LowerFin",_loft("lowerfin:%d"%lod,[[1.45,0.07,0.12,0.17],[1.76,0.085,0.28,0.03],[2.16,0.07,0.20,0.08],[2.34,0.04,0.09,0.23]],sides),dark)
    var drive:=_node(body,"Drive",Vector3(0,0.32,2.43))
    if lod==13:
        # Purely visual sculpted end cap, with a darker decorative seam.
        # The fictional art piece has no functional drive geometry.
        _part(drive,"Fairing",_loft("drive:inspection-v144",[[-0.08,0.14,0.14,0.0],[-0.035,0.172,0.172,0.0],[0.045,0.19,0.19,0.0],[0.095,0.19,0.19,0.0],[0.18,0.15,0.15,0.0],[0.23,0.10,0.10,0.0]],sides),steel)
        _part(drive,"DecorativeBand",_loft("decorative-end-band-v144",[[0.025,0.188,0.188,0.0],[0.035,0.203,0.203,0.0],[0.065,0.203,0.203,0.0],[0.075,0.188,0.188,0.0]],sides),dark)
    else:
        _part(drive,"Fairing",_loft("drive:%d"%lod,[[-0.08,0.14,0.14,0.0],[0.09,0.19,0.19,0.0],[0.23,0.12,0.12,0.0]],sides),steel)
    if lod>=8:
        for side in [-1,1]:
            if lod==13:
                _relief(body,"SailMark_%d"%side,sail,side,Rect2(-0.36,1.15,0.42,0.15),5,3,lod,paint,0.014,0.021)
            else:
                _box(body,"SailMark_%d"%side,Vector3(side*0.272,1.20,-0.12),Vector3(0.035,0.13,0.27),paint)
        _rod(mast,"Secondary",Vector3(0.11,0.10,0.12),0.028,0.24,sides,steel)
    if lod==13:
        var hardware:=_mat(Color("#bbc6cc"),0.56,0.43)
        var panel:=_panel_material("plate",Color("#8999a7"),0.48,0.51)
        var service:=_panel_material("service",Color("#758592"),0.42,0.56)
        var identity_color: Color=Style.faction_color(faction) if faction>=0 else Color("#8da6b8")
        var identity:=_mat(identity_color.lerp(Color.WHITE,0.06),0.08,0.82)
        identity.albedo_texture=_identity_texture()
        var trim:=_mat(Color("#485864"),0.35,0.66)
        _finish(trim,"steel",3.8)
        var fasteners: Array=[]
        for i in range(3):
            var z: float=-1.87+i*0.32
            for x in [-0.095,0.095]:
                for dz in [0.055,0.165]:
                    fasteners.append(Vector2(x,z+dz))
        _studs(body,"DeckStuds",hull,2,fasteners,0.015,0.014,0.040,hardware)
        for i in range(3):
            var z: float=-1.87+i*0.32
            _relief(body,"DeckPlate_%d"%i,hull,2,Rect2(-0.14,z,0.28,0.22),4,4,lod,panel,0.023,0.032,false,true)
        for side in [-1,1]:
            _relief(body,"FlankBand_%d"%side,hull,side,Rect2(-1.32,0.16,2.02,0.10),10,2,lod,dark)
            _relief(body,"AftPlate_%d"%side,hull,side,Rect2(0.78,0.45,0.43,0.13),4,4,lod,panel,0.023,0.032,false,true)
            _relief(body,"ServiceInset_%d"%side,hull,side,Rect2(0.01,0.65,0.20,0.105),5,3,lod,service,0.012,0.026,true,true)
            _relief(body,"Identity_%d"%side,hull,side,Rect2(-1.30,0.65,0.66,0.10),6,3,lod,identity,0.013,0.024,true,true)
            _relief(body,"AftTrim_%d"%side,hull,side,Rect2(0.98,0.64,0.42,0.085),5,3,lod,trim,0.014,0.024,true)
        _relief(body,"SailAccent",cap,2,Rect2(-0.085,-0.49,0.17,0.12),4,3,lod,accent,0.015,0.018,true,false,true)
        for side in [-1,1]:
            _relief(body,"SailTrim_%d"%side,sail,side,Rect2(-0.40,1.025,0.52,0.065),5,2,lod,steel,0.012,0.022)
            _relief(body,"SailAft_%d"%side,sail,side,Rect2(0.19,1.11,0.12,0.12),3,3,lod,steel,0.012,0.022)
            _relief(body,"BowShoulder_%d"%side,hull,side,Rect2(-2.10,0.37,0.47,0.17),5,3,lod,panel,0.014,0.025,true,true)
            _studs(body,"BowStuds_%d"%side,hull,side,[Vector2(-2.02,0.41),Vector2(-1.71,0.41),Vector2(-2.02,0.50),Vector2(-1.71,0.50)],0.011,0.008,0.030,hardware)
            _studs(body,"SailStuds_%d"%side,sail,side,[Vector2(-0.31,1.19),Vector2(0.01,1.19),Vector2(-0.31,1.26),Vector2(0.01,1.26)],0.012,0.007,0.030,hardware)
            _studs(body,"AftStuds_%d"%side,hull,side,[Vector2(0.85,0.49),Vector2(1.14,0.49),Vector2(0.85,0.54),Vector2(1.14,0.54)],0.013,0.014,0.039,hardware)
        _studs(body,"CapStuds",cap,2,[Vector2(-0.10,-0.35),Vector2(0.10,-0.35),Vector2(-0.10,0.02),Vector2(0.10,0.02)],0.012,-0.012,0.018,hardware)
    var fx:=_node(body,"Damage")
    var scorch:=_node(fx,"Scorch")
    var severe:=_node(fx,"Severe")
    var mark:=_mat(Color("#242a31"),0.03,0.95)
    var heat:=_mat(Color("#b76c35"),0.0,0.86)
    if lod==13:
        mark=_panel_material("burn",Color.WHITE,0.04,0.94)
        heat=_panel_material("heat",Color.WHITE,0.03,0.89)
    for side in [-1,1]:
        _relief(scorch,"Scorch_%d"%side,hull,side,Rect2(-0.38,0.52,0.22,0.12),3,3,lod,mark,0.023,0.032,lod==13,lod==13)
        _relief(severe,"Severe_%d"%side,hull,side,Rect2(0.25,0.42,0.44,0.21),5,4,lod,mark,0.023,0.032,lod==13,lod==13)
    if lod==13:
        var burst_material:=_mat(Color.WHITE,0.0,0.92)
        burst_material.vertex_color_use_as_albedo=true
        _part(fx,"Impact",_impact_mesh(),burst_material,Vector3(0.66,0.70,0.65))
    else:
        _part(fx,"Impact",_loft("impact",[[-0.15,0.10,0.10,0.0],[0,0.24,0.24,0.0],[0.15,0.10,0.10,0.0]],12),_mat(Color("#e9b775"),0.0,0.8),Vector3(0.66,0.70,0.65))
    _relief(fx,"Critical",hull,2,Rect2(-0.18,0.74,0.36,0.27),4,4,lod,heat,0.023,0.032,lod==13,lod==13)
    _build_damage_ambient(fx,lod)
    _build_water(root,lod)
    pose(root,"idle",0.0,0)
    return root

static func has_model(root: Node3D) -> bool:
    return is_instance_valid(root) and root.get_meta(FLAG,"")==REVISION

# Change only instance-local paint, preserving material textures and damage state.
static func repaint(root: Node3D,faction: int) -> bool:
    if not has_model(root) or faction < -1 or faction >= Style.FACTIONS.size():
        return false
    var body:=root.get_node("Body")
    var identity_color: Color=Style.faction_color(faction) if faction>=0 else Color("#8da6b8")
    for part_name in ["Hull","SailMark_-1","SailMark_1","Identity_-1","Identity_1"]:
        var part:=body.get_node_or_null(part_name) as MeshInstance3D
        if part==null:
            continue
        var mat:=part.material_override as StandardMaterial3D
        if mat!=null:
            mat.albedo_color=identity_color.lerp(Color.WHITE,0.06) if part_name.begins_with("Identity_") else _paint(faction)
    root.set_meta("m06_faction",faction)
    return true

# Presentation only. Submerged travel/damage does not change detection rules,
# HP or map occupancy. A dry inspection rig can still display the animation.
static func pose(root: Node3D,action: String,progress: float,stage: int) -> bool:
    if not has_model(root) or not is_finite(progress) or action not in ["idle","move","dive","surface","impact","sink","attack"]:
        return false
    var t:=clampf(progress,0.0,1.0)
    var d:=clampi(stage,0,4)
    var body:=root.get_node("Body") as Node3D
    var mast:=body.get_node("Mast") as Node3D
    var fx:=body.get_node("Damage") as Node3D
    body.transform=Transform3D.IDENTITY
    mast.position=Vector3(0,1.59,-0.22)
    fx.get_node("Scorch").visible=d>=1
    fx.get_node("Severe").visible=d>=2
    fx.get_node("Critical").visible=d>=3
    var impact:=fx.get_node("Impact") as MeshInstance3D
    impact.visible=false
    impact.scale=Vector3.ONE
    impact.rotation=Vector3.ZERO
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
    elif action=="attack":
        body.rotation.x=-0.035*sin(t*PI)
    elif action=="impact":
        var pulse: float=sin(t*PI)
        impact.visible=pulse>0.04
        impact.scale=Vector3.ONE*(0.5+pulse)
        if int(root.get_meta("m06_lod"))==13:
            impact.scale*=0.70
            impact.rotation=Vector3(0.12,t*TAU,0.18)
        body.rotation.z=0.08*pulse
    _pose_damage_ambient(fx,action,t,d)
    _pose_water(root,action,t,d)
    root.set_meta("m06_damage",d)
    return true
