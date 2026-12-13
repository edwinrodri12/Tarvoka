extends RefCounted
## Inspection-only painted wing panel refinement. Existing UVs, normal map,
## faction tint and all mechanical geometry stay exactly as authored.
const Assembly=preload("res://scripts/ui/A08IntegralLatchesReview.gd")
const Neutral=preload("res://scripts/ui/A08NeutralPanelFinishReview.gd")
const BANK:String="a08_wing_panel_coating_bank"
const SIZE:int=256
const PATHS:Array[String]=["Airframe/Wing_-1/WingShell","Airframe/Wing_-1/OuterWing","Airframe/Wing_1/WingShell","Airframe/Wing_1/OuterWing"]
static var _albedo:ImageTexture
static var _rough:ImageTexture

static func _protected(authored:Image,x:int,y:int)->bool:
    # Preserve every original seam, lip, fastener and its one-pixel halo.
    for yy in range(maxi(y-1,0),mini(y+2,SIZE)):
        for xx in range(maxi(x-1,0),mini(x+2,SIZE)):
            var value:float=authored.get_pixel(xx,yy).r
            if value<0.89 or (value>0.905 and value<0.94):return true
    return false

static func _panel(x:int,y:int)->Vector3:
    # Three regions follow the real span/chord atlas. The micro finish is
    # restricted to the existing painted faces, not the access hardware.
    for panel in [Rect2i(116,102,34,105),Rect2i(166,133,34,68),Rect2i(216,160,34,31)]:
        if panel.has_point(Vector2i(x,y)):
            var u:float=float(x-panel.position.x)/float(panel.size.x-1)
            var v:float=float(y-panel.position.y)/float(panel.size.y-1)
            return Vector3(u,v,1.0)
    return Vector3.ZERO

static func texture(rough:bool)->ImageTexture:
    var cached:ImageTexture=_rough if rough else _albedo
    if cached!=null:return cached
    var source:Image=Neutral._texture(false,rough).get_image()
    var authored:Image=Neutral._source(false,false).get_image()
    if source==null or authored==null or source.get_size()!=Vector2i(SIZE,SIZE) or authored.get_size()!=Vector2i(SIZE,SIZE):return null
    var result:Image=source.duplicate() as Image
    result.clear_mipmaps()
    for y in range(SIZE):
        for x in range(SIZE):
            var p:=_panel(x,y)
            if p.z==0.0 or _protected(authored,x,y):continue
            var edge:float=minf(minf(p.x,1.0-p.x),minf(p.y,1.0-p.y))
            var blend:float=smoothstep(0.0,0.10,edge)
            var base:float=source.get_pixel(x,y).r
            var grain:float=0.5+0.5*sin(float(x)*0.71+float(y)*0.16)
            var sweep:float=0.5+0.5*cos(TAU*(p.y*1.2+p.x*0.28))
            var value:float=base
            if rough:
                value=clampf(base+(0.025+0.035*grain-0.06*sweep)*blend,0.70,1.0)
            else:
                # Restrained satin bands, with a narrow inset chord seam;
                # preserve the official tint as the material multiplier.
                value=base*(1.0-blend*(0.08+0.075*sweep+0.025*grain))
                var seam:float=absf(p.y-(0.56+0.12*p.x))
                if seam<0.018 and p.x>0.16 and p.x<0.84:value*=0.88
                elif seam<0.034 and p.x>0.16 and p.x<0.84:value=minf(base,value+0.035)
            result.set_pixel(x,y,Color(value,value,value,1.0))
    result.generate_mipmaps()
    cached=ImageTexture.create_from_image(result)
    if rough:_rough=cached
    else:_albedo=cached
    return cached

static func _material(root:Node3D)->StandardMaterial3D:
    if not is_instance_valid(root):return null
    var material:=root.get_meta("a08_surface_enamel",null) as StandardMaterial3D
    if material==null or material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or material.uv1_triplanar or not material.normal_enabled or material.normal_texture==null:return null
    var count:int=0
    for node in root.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.material_override==material:
            if not PATHS.has(str(root.get_path_to(part))) or part.mesh==null:return null
            var arrays:Array=part.mesh.surface_get_arrays(0)
            if arrays[Mesh.ARRAY_TEX_UV]==null or arrays[Mesh.ARRAY_TEX_UV].size()!=arrays[Mesh.ARRAY_VERTEX].size():return null
            count+=1
    return material if count==4 else null

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.has_meta(BANK) or root.get_meta("a08_lod",0)!=13 or root.get_meta("a08_damage",-1)!=0 or Assembly.evidence(root).is_empty():return false
    var material:=_material(root)
    if material==null or material.albedo_texture!=Neutral._texture(false,false) or material.roughness_texture!=Neutral._texture(false,true):return false
    var a:=texture(false)
    var r:=texture(true)
    if a==null or r==null:return false
    # The existing material belongs to this actor. Keep its identity and
    # repaint path; replace only two shared immutable texture references.
    root.set_meta(BANK,{"material":material,"albedo":material.albedo_texture,"roughness":material.roughness_texture,"normal":material.normal_texture,"normal_scale":material.normal_scale})
    material.albedo_texture=a
    material.roughness_texture=r
    return true

static func _valid(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(BANK) or Assembly.evidence(root).is_empty():return false
    var saved:Dictionary=root.get_meta(BANK)
    var material:=_material(root)
    return material!=null and material==saved.get("material") and material.albedo_texture==texture(false) and material.roughness_texture==texture(true) and material.normal_texture==saved.get("normal") and material.normal_scale==saved.get("normal_scale") and saved.get("albedo")==Neutral._texture(false,false) and saved.get("roughness")==Neutral._texture(false,true)

static func restore(root:Node3D,owned:bool=false)->bool:
    if not _valid(root) or root.has_meta("a08_coated_airframe_bank")!=owned:return false
    var saved:Dictionary=root.get_meta(BANK)
    var material:=saved["material"] as StandardMaterial3D
    material.albedo_texture=saved["albedo"]
    material.roughness_texture=saved["roughness"]
    root.remove_meta(BANK)
    return true

static func evidence(root:Node3D)->Dictionary:
    if not _valid(root):return {}
    var added:int=texture(false).get_image().get_data().size()+texture(true).get_image().get_data().size()
    var saved:Dictionary=root.get_meta(BANK)
    var old:int=saved["albedo"].get_image().get_data().size()+saved["roughness"].get_image().get_data().size()
    return {"paths":PATHS.duplicate(),"triangles_added":0,"mesh_delta":0,"material_delta":0,"active_texture_delta":0,"active_decoded_bytes_delta":added-old,"additional_shared_cache_bytes":added,"size":[SIZE,SIZE],"normal_unchanged":true,"faction_repaint_preserved":true}
