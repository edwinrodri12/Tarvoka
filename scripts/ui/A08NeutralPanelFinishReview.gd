extends RefCounted
## Optional inspection-only surface finish. Retain the existing UVs, tangent
## space, texture sizes and faction albedo; make panel joints and satin
## surface variation easier to read at the actual Studio viewing distance.
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const Exhaust=preload("res://scripts/ui/A08ExhaustInspectionReview.gd")
const FLAG:String="a08_neutral_panel_finish_review"
const SIZE:int=256
# Only four immutable, shared texture objects. No retained model/material refs.
static var _wing_albedo:ImageTexture
static var _wing_roughness:ImageTexture
static var _axial_albedo:ImageTexture
static var _axial_roughness:ImageTexture

static func _source(axial:bool,rough:bool)->Texture2D:
    return Finish._end_atlas(1 if rough else 0) if axial else Finish._surface_atlas(rough)

static func _texture(axial:bool,rough:bool)->ImageTexture:
    var cached:ImageTexture=(_axial_roughness if rough else _axial_albedo) if axial else (_wing_roughness if rough else _wing_albedo)
    if cached!=null:
        return cached
    var original:Texture2D=_source(axial,rough)
    if original==null:
        return null
    var source:Image=original.get_image()
    if source==null or source.get_width()!=SIZE or source.get_height()!=SIZE:
        return null
    source.clear_mipmaps()
    var image:Image=source.duplicate() as Image
    for y in range(SIZE):
        # Keep both end-cap islands and the fin island byte-identical.
        if axial and y>=192:
            continue
        for x in range(SIZE):
            var base:float=source.get_pixel(x,y).r
            # Low-frequency neutral brush variation; periodic in U to avoid
            # introducing a discontinuity at the axial unwrap seam.
            var u:float=TAU*float(x)/float(SIZE)
            var v:float=TAU*float(y)/float(SIZE)
            var sweep:float=0.5+0.5*sin(3.0*u+2.0*v)
            var brush:float=0.5+0.5*cos(8.0*u+5.0*v)
            var variation:float=0.65*sweep+0.35*brush
            var value:float=base
            if rough:
                # Preserve the existing rough joint and fastener pixels.
                if base<0.93:
                    value=clampf(base-0.08+0.06*variation,0.70,1.0)
                else:
                    value=clampf(base-0.025+0.025*variation,0.70,1.0)
            else:
                # Respect the authored seams and raised lips, but increase
                # the distinction between service panels and surrounding paint.
                if base<0.83:
                    value=clampf(base*0.91,0.55,1.0)
                elif base<0.925:
                    value=clampf(base*(0.85+0.08*variation),0.66,1.0)
                else:
                    value=clampf(base*(0.94+0.06*variation),0.82,1.0)
            image.set_pixel(x,y,Color(value,value,value,1.0))
    image.generate_mipmaps()
    cached=ImageTexture.create_from_image(image)
    if axial:
        if rough: _axial_roughness=cached
        else: _axial_albedo=cached
    elif rough:
        _wing_roughness=cached
    else:
        _wing_albedo=cached
    return cached

static func _ready_material(original:StandardMaterial3D,axial:bool)->bool:
    return original!=null and original.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and original.albedo_texture==_source(axial,false) and original.roughness_texture==_source(axial,true) and original.normal_enabled and original.normal_texture!=null and not original.uv1_triplanar

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(Exhaust.FLAG) or root.has_meta(FLAG):
        return false
    var labels:Array[String]=["Wing_-1/WingShell","Wing_-1/OuterWing","Wing_1/WingShell","Wing_1/OuterWing","Fuselage","Nacelle_-1/EngineShell","Nacelle_1/EngineShell","Fin_-1/FinShell","Fin_1/FinShell"]
    var parts:Array[MeshInstance3D]=[]
    var originals:Array[StandardMaterial3D]=[]
    # Atomic preflight: exact predecessor material families and all supports.
    for i in range(labels.size()):
        var part:=root.get_node_or_null("Airframe/"+labels[i]) as MeshInstance3D
        if part==null or part.mesh==null:
            return false
        var original:=part.material_override as StandardMaterial3D
        if not _ready_material(original,i>=4):
            return false
        if (i>0 and i<4 and original!=originals[0]) or (i>4 and i<7 and original!=originals[4]) or (i==8 and original!=originals[7]):
            return false
        parts.append(part)
        originals.append(original)
    if root.get_meta("a08_surface_enamel",null)!=originals[0] or root.get_meta("a08_end_fin_enamel",null)!=originals[7]:
        return false
    var wing_albedo:=_texture(false,false)
    var wing_roughness:=_texture(false,true)
    var axial_albedo:=_texture(true,false)
    var axial_roughness:=_texture(true,true)
    if wing_albedo==null or wing_roughness==null or axial_albedo==null or axial_roughness==null:
        return false
    var wing:=originals[0].duplicate() as StandardMaterial3D
    var axial:=originals[4].duplicate() as StandardMaterial3D
    var fin:=originals[7].duplicate() as StandardMaterial3D
    wing.albedo_texture=wing_albedo
    wing.roughness_texture=wing_roughness
    # Existing physical normal detail remains aligned with the same UVs.
    wing.normal_scale=0.78
    for material in [axial,fin]:
        material.albedo_texture=axial_albedo
        material.roughness_texture=axial_roughness
    axial.normal_scale=0.68
    # Fin island keeps the original normal scale and pixel data.
    for i in range(parts.size()):
        parts[i].material_override=wing if i<4 else (axial if i<7 else fin)
    root.set_meta("a08_surface_enamel",wing)
    root.set_meta("a08_end_fin_enamel",fin)
    root.set_meta(FLAG,true)
    return true
