extends RefCounted
## Inspection-only flush service-panel engraving on the real axial atlas.
## Changes one material on Fuselage; no new geometry, no new faction paint.
const Neutral=preload("res://scripts/ui/A08NeutralPanelFinishReview.gd")
const Aft=preload("res://scripts/ui/A08AftVentralRailsReview.gd")
const FLAG:String="a08_ventral_skin_review"
const ORIGINAL:String="a08_ventral_skin_original"
const ACTIVE:String="a08_ventral_skin_material"
const SIZE:int=256
static var _albedo:ImageTexture
static var _roughness:ImageTexture

# Sidewall U=0/1 is the underside seam, V=0..0.74 is axial length.
# Leave a seam guard, the cap islands, the dorsum and the central bay intact.
static func regions()->Array[Rect2i]:
    return [Rect2i(9,17,26,12),Rect2i(221,17,26,12),
        Rect2i(12,67,16,29),Rect2i(228,67,16,29),
        Rect2i(9,167,25,15),Rect2i(222,167,25,15)]

static func _value(base:float,x:int,y:int,w:int,h:int,rough:bool)->float:
    var border:int=mini(mini(x,w-1-x),mini(y,h-1-y))
    var bevel:bool=(x+y<3 or w-1-x+y<3 or x+h-1-y<3 or w-1-x+h-1-y<3)
    if bevel:return base
    if border==0:return maxf(base,0.98) if rough else base*0.73
    if border==1:return base*0.90 if rough else minf(1.0,base*1.045)
    # Four flush recessed screw heads; align on the long panel axis.
    for sx in [4,w-5]:
        for sy in [4,h-5]:
            var d:=Vector2i(x-int(sx),y-int(sy))
            if d.length_squared()<=2:
                return 0.97 if rough else (base*0.69 if d.y==0 else minf(1.0,base*1.04))
    var grain:float=0.5+0.5*cos(float(y)*2.1+float(x)*0.3)
    return clampf(base*(0.88+0.05*grain),0.0,1.0) if rough else clampf(base*(0.90+0.05*grain),0.0,1.0)

static func texture(rough:bool)->ImageTexture:
    var cached:ImageTexture=_roughness if rough else _albedo
    if cached!=null:return cached
    var original:Texture2D=Neutral._texture(true,rough)
    if original==null:return null
    var source:Image=original.get_image()
    if source==null or source.get_size()!=Vector2i(SIZE,SIZE):return null
    source.clear_mipmaps()
    var image:Image=source.duplicate() as Image
    for area in regions():
        for y in range(area.size.y):
            for x in range(area.size.x):
                var p:Vector2i=area.position+Vector2i(x,y)
                var c:Color=source.get_pixelv(p)
                var local_x:int=x if area.position.x<SIZE/2 else area.size.x-1-x
                var value:float=_value(c.r,local_x,y,area.size.x,area.size.y,rough)
                image.set_pixelv(p,Color(value,value,value,1.0))
    image.generate_mipmaps()
    cached=ImageTexture.create_from_image(image)
    if rough:_roughness=cached
    else:_albedo=cached
    return cached

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(Aft.FLAG) or root.has_meta(FLAG) or Aft.parts(root).size()!=2:return false
    var hull:=root.get_node_or_null("Airframe/Fuselage") as MeshInstance3D
    if hull==null or hull.mesh==null:return false
    var original:=hull.material_override as StandardMaterial3D
    if original==null or original.albedo_texture!=Neutral._texture(true,false) or original.roughness_texture!=Neutral._texture(true,true) or original.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or original.uv1_triplanar:return false
    var albedo:=texture(false)
    var roughness:=texture(true)
    if albedo==null or roughness==null:return false
    var material:=original.duplicate() as StandardMaterial3D
    material.albedo_texture=albedo
    material.roughness_texture=roughness
    hull.material_override=material
    root.set_meta(ORIGINAL,original)
    root.set_meta(ACTIVE,material)
    root.set_meta(FLAG,true)
    return true

static func remove(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta(FLAG) or not root.has_meta(ORIGINAL) or not root.has_meta(ACTIVE):return false
    if root.has_meta("a08_dorsal_control_fairings_review"):return false
    var hull:=root.get_node_or_null("Airframe/Fuselage") as MeshInstance3D
    var original:=root.get_meta(ORIGINAL) as StandardMaterial3D
    var active:=root.get_meta(ACTIVE) as StandardMaterial3D
    if hull==null or original==null or active==null or hull.material_override!=active:return false
    hull.material_override=original
    root.remove_meta(ORIGINAL)
    root.remove_meta(ACTIVE)
    root.remove_meta(FLAG)
    return true
