extends RefCounted
class_name TarvokaA08BomberV1

# Original fictional tactical bomber, native Godot geometry. -Z nose.
# Artistic game-space proportions only. No combat or inventory logic.
const Style = preload("res://scripts/ui/VisualStyle.gd")
const STEEL := Color("#74828e")
const DARK := Color("#26343f")
const GLASS := Color("#315f75")
const TRIM := Color("#a0adb4")
const REVISION := "1.10.3"
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const ExhaustReview=preload("res://scripts/ui/A08ExhaustInspectionReview.gd")
const NeutralPanelReview=preload("res://scripts/ui/A08NeutralPanelFinishReview.gd")
const SeatedWingJoinReview=preload("res://scripts/ui/A08SeatedWingJoinReview.gd")
const WingJoinFinishReview=preload("res://scripts/ui/A08WingJoinFinishReview.gd")
const MAX_SHARED_LOFTS := 96
static var _loft_cache: Dictionary={}
const MAX_BATCHES:int=64
static var _static_batch_cache:Dictionary={}

static func cached_lofts() -> int:
    return _loft_cache.size()

static func has_model(root: Node3D) -> bool:
    return is_instance_valid(root) and root.has_meta("a08_revision")

static func stage(root: Node3D) -> int:
    return int(root.get_meta("a08_damage",0)) if has_model(root) else 0

static func repaint(root: Node3D, faction: int) -> bool:
    if not has_model(root) or faction < -1 or faction >= 8:
        return false
    var enamel := root.get_meta("a08_enamel") as StandardMaterial3D
    if enamel==null:
        return false
    enamel.albedo_color=Style.faction_color(faction) if faction>=0 else STEEL
    if root.has_meta("a08_surface_enamel"):
        var surface:=root.get_meta("a08_surface_enamel") as StandardMaterial3D
        if surface!=null:
            surface.albedo_color=enamel.albedo_color
    if root.has_meta("a08_end_fin_enamel"):
        var fin:=root.get_meta("a08_end_fin_enamel") as StandardMaterial3D
        if fin!=null: fin.albedo_color=enamel.albedo_color
    if root.has_meta("a08_hardware_door_enamel"):
        var door_material:=root.get_meta("a08_hardware_door_enamel") as StandardMaterial3D
        if door_material!=null: door_material.albedo_color=enamel.albedo_color
    root.set_meta("a08_faction",faction)
    return true

static func _mat(color: Color, roughness: float, metal: float=0.15) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color=color
    m.roughness=roughness
    m.metallic=metal
    return m

static func _group(parent: Node3D, label: String, pos: Vector3=Vector3.ZERO) -> Node3D:
    var n := Node3D.new()
    n.name=label
    n.position=pos
    parent.add_child(n)
    return n

static func _mesh(parent: Node3D, label: String, mesh: Mesh, material: Material, pos: Vector3=Vector3.ZERO) -> MeshInstance3D:
    var n := MeshInstance3D.new()
    n.name=label
    n.mesh=mesh
    n.material_override=material
    n.position=pos
    parent.add_child(n)
    return n

static func _box(parent: Node3D, label: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
    var m := BoxMesh.new()
    m.size=size
    return _mesh(parent,label,m,mat,pos)

static func _ring(z: float, width: float, height: float, sides: int, cy: float=0.0) -> PackedVector3Array:
    var points := PackedVector3Array()
    for i in range(sides):
        var a: float=TAU*float(i)/float(sides)
        points.append(Vector3(width*cos(a),cy+height*sin(a),z))
    return points

static func _wing_ring(x: float, front: float, rear: float, half_height: float, y: float=0.0) -> PackedVector3Array:
    var chord: float=rear-front
    return PackedVector3Array([
        Vector3(x,y,front),Vector3(x,y+half_height,front+chord*0.29),
        Vector3(x,y+half_height*0.65,front+chord*0.77),Vector3(x,y,rear),
        Vector3(x,y-half_height*0.58,front+chord*0.77),Vector3(x,y-half_height,front+chord*0.29)])

# Inspection-only airfoil crown: more physical curvature without changing
# span, chord, hinge locations or mobile geometry. Same six extrema,
# intermediate points stay within the established envelope.
static func _hero_wing_ring(x:float,front:float,rear:float,h:float,y:float=0.0) -> PackedVector3Array:
    var c:float=rear-front
    return PackedVector3Array([
        Vector3(x,y,front),Vector3(x,y+h*0.69,front+c*0.12),
        Vector3(x,y+h,front+c*0.29),Vector3(x,y+h*0.94,front+c*0.50),
        Vector3(x,y+h*0.65,front+c*0.77),Vector3(x,y+h*0.25,front+c*0.92),
        Vector3(x,y,rear),Vector3(x,y-h*0.24,front+c*0.86),
        Vector3(x,y-h*0.58,front+c*0.58),Vector3(x,y-h*0.41,front+c*0.24)])

static func _center(ring: PackedVector3Array) -> Vector3:
    var result := Vector3.ZERO
    for p in ring:
        result+=p
    return result/float(ring.size())

static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outside: Vector3) -> void:
    # Godot front faces use clockwise winding.
    st.add_vertex(a)
    if (b-a).cross(c-a).dot(outside)>0.0:
        st.add_vertex(c)
        st.add_vertex(b)
    else:
        st.add_vertex(b)
        st.add_vertex(c)

static func _loft(parent: Node3D, label: String, rings: Array[PackedVector3Array], mat: Material, smooth: bool=false) -> MeshInstance3D:
    # Share immutable geometry, never instance-specific material or transforms.
    var key: String=str(smooth)+":"+var_to_str(rings)
    var shared := _loft_cache.get(key) as ArrayMesh
    if shared!=null:
        return _mesh(parent,label,shared,mat)
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Smooth only rounded sidewalls; preserve the physical lip at each cap.
    st.set_smooth_group(0 if smooth else -1)
    var sides: int=rings[0].size()
    for i in range(rings.size()-1):
        var mid: Vector3=(_center(rings[i])+_center(rings[i+1]))*0.5
        for j in range(sides):
            var k: int=(j+1)%sides
            var a: Vector3=rings[i][j]
            var b: Vector3=rings[i][k]
            var c: Vector3=rings[i+1][k]
            var d: Vector3=rings[i+1][j]
            var outward: Vector3=(a+b+c+d)*0.25-mid
            _face(st,a,b,c,outward)
            _face(st,a,c,d,outward)
    st.set_smooth_group(-1)
    for end in [0,rings.size()-1]:
        var ring: PackedVector3Array=rings[end]
        var center: Vector3=_center(ring)
        var neighbor: int=1 if end==0 else rings.size()-2
        var outward: Vector3=center-_center(rings[neighbor])
        for j in range(sides):
            _face(st,center,ring[j],ring[(j+1)%sides],outward)
    st.generate_normals()
    var result: ArrayMesh=st.commit()
    if _loft_cache.size()<MAX_SHARED_LOFTS:
        _loft_cache[key]=result
    return _mesh(parent,label,result,mat)

static func build(faction: int=-1, detail: int=8, inspection_finish:bool=true, rear_finish:bool=true, satin_finish:bool=true, panel_finish:bool=true, surface_review:bool=false, relief_review:bool=false, end_finish_review:bool=false, hardware_review:bool=false, structural_review:bool=false, cockpit_review:bool=false, exhaust_review:bool=false, neutral_panel_review:bool=false, seated_wing_join_review:bool=false, wing_join_finish_review:bool=false) -> Node3D:
    var lod: int=6 if detail<=6 else (13 if detail>=13 else 8)
    var sides: int=8 if lod==6 else (16 if lod==13 else 12)
    var root := Node3D.new()
    root.name="Modelo3D_A08"
    root.set_meta("a08_revision",REVISION)
    root.set_meta("a08_lod",lod)
    root.set_meta("a08_damage",0)
    var body := _group(root,"Airframe")
    var paint: Color=Style.faction_color(faction) if faction>=0 and faction<8 else STEEL
    var skin := _mat(Color("#61717e"),0.64,0.32)
    var armor := _mat(Color("#465763"),0.66,0.32)
    var graphite := _mat(Color("#374550"),0.76,0.22)
    var enamel := _mat(paint,0.52,0.24)
    root.set_meta("a08_enamel",enamel)
    root.set_meta("a08_faction",faction)
    var dark := _mat(DARK,0.82,0.13)
    var trim := _mat(TRIM,0.58,0.38)
    var glass := _mat(GLASS,0.30,0.36)
    var soot := _mat(Color("#41484c"),0.95)
    var fire := _mat(Color("#ee762b"),0.72)
    fire.emission_enabled=true
    fire.emission=Color("#d44e19")
    fire.emission_energy_multiplier=0.65
    var hull: Array[PackedVector3Array]=[
        _ring(-1.75,0.10,0.08,sides),_ring(-1.32,0.34,0.20,sides),
        _ring(-0.66,0.48,0.27,sides),_ring(0.34,0.56,0.28,sides),
        _ring(1.13,0.40,0.20,sides),_ring(1.50,0.18,0.11,sides)]
    _loft(body,"Fuselage",hull,skin,true)
    # Blended raised spine: inset into the main skin rather than a floating block.
    var spine: Array[PackedVector3Array]=[
        _ring(-0.48,0.12,0.035,sides,0.245),_ring(-0.17,0.22,0.065,sides,0.25),
        _ring(0.59,0.24,0.068,sides,0.25),_ring(1.15,0.10,0.032,sides,0.17)]
    _loft(body,"DorsalSpine",spine,armor,true)
    var nose: Array[PackedVector3Array]=[
        _ring(-1.754,0.092,0.074,sides),_ring(-1.53,0.231,0.151,sides),
        _ring(-1.40,0.305,0.183,sides)]
    _loft(body,"NoseCap",nose,graphite,true)
    var canopy: Array[PackedVector3Array]=[
        _ring(-1.43,0.095,0.025,sides,0.15),_ring(-1.10,0.22,0.10,sides,0.20),
        _ring(-0.72,0.22,0.105,sides,0.255),_ring(-0.47,0.095,0.04,sides,0.25)]
    if lod>=13:
        # Same opaque glazing and silhouette; soften the point highlights.
        glass.roughness=0.43
        glass.metallic=0.23
        canopy=[
            _ring(-1.43,0.095,0.025,sides,0.15),
            _ring(-1.28,0.173,0.069,sides,0.17),
            _ring(-1.10,0.22,0.10,sides,0.20),
            _ring(-0.92,0.23,0.108,sides,0.23),
            _ring(-0.72,0.22,0.105,sides,0.255),
            _ring(-0.59,0.16,0.076,sides,0.255),
            _ring(-0.47,0.095,0.04,sides,0.25)]
    _loft(body,"OpaqueCanopy",canopy,glass,true)
    for side in [-1,1]:
        var s: float=float(side)
        var wing := _group(body,"Wing_%d"%side,Vector3(s*0.27,0,0))
        var wing_rings: Array[PackedVector3Array]=[
            _wing_ring(0,-0.96,1.16,0.15),
            _wing_ring(s*0.60,-0.44,1.18,0.10),
            _wing_ring(s*1.12,-0.15,1.055,0.075)]
        if lod>=13:
            wing_rings=[
                _hero_wing_ring(0,-0.96,1.16,0.15),
                _hero_wing_ring(s*0.30,-0.70,1.17,0.126),
                _hero_wing_ring(s*0.60,-0.44,1.18,0.10),
                _hero_wing_ring(s*0.86,-0.295,1.1175,0.0875),
                _hero_wing_ring(s*1.12,-0.15,1.055,0.075)]
        _loft(wing,"WingShell",wing_rings,enamel,lod>=13)
        # Nested closed tip avoids coincident caps and open wreck surfaces.
        var tip: Array[PackedVector3Array]=[
            _wing_ring(s*1.10,-0.155,1.045,0.069),
            _wing_ring(s*1.47,0.04,0.97,0.058),
            _wing_ring(s*1.84,0.40,0.72,0.026)]
        if lod>=13:
            tip=[
                _hero_wing_ring(s*1.10,-0.155,1.045,0.069),
                _hero_wing_ring(s*1.47,0.04,0.97,0.058),
                _hero_wing_ring(s*1.67,0.23,0.84,0.042),
                _hero_wing_ring(s*1.84,0.40,0.72,0.026)]
        _loft(wing,"OuterWing",tip,enamel,lod>=13)
        # Closed leading-edge and dorsal panels make the faction wing readable
        # without replacing the approved paint material or detaching in D4.
        var leading: Array[PackedVector3Array]=[
            _wing_ring(s*0.08,-0.87,-0.49,0.042,0.055),
            _wing_ring(s*0.60,-0.45,-0.13,0.033,0.043),
            _wing_ring(s*1.08,-0.17,0.04,0.023,0.031)]
        _loft(wing,"LeadingEdgeArmor",leading,armor)
        var shoulder: Array[PackedVector3Array]=[
            _wing_ring(s*0.06,-0.52,0.83,0.035,0.125),
            _wing_ring(s*0.38,-0.39,0.77,0.025,0.109),
            _wing_ring(s*0.63,-0.20,0.60,0.017,0.090)]
        var shoulder_mesh:=_loft(wing,"DorsalShoulder",shoulder,skin)
        # Isolated QA experiment: the hero shoulder and fuselage cross at
        # the failing right-view sample with only 0.000019 units of clearance.
        # Seat each hero shoulder 0.0005 units inboard; tactical LODs unchanged.
        if lod>=13:shoulder_mesh.position.x=-s*0.0005
        var fin := _group(body,"Fin_%d"%side,Vector3(s*0.43,0.12,0.84))
        var fin_rings: Array[PackedVector3Array]=[
            _ring(-0.12,0.075,0.18,8,0.10),_ring(0.26,0.061,0.31,8,0.22),
            _ring(0.55,0.034,0.17,8,0.18)]
        _loft(fin,"FinShell",fin_rings,enamel,true)
        var fin_root: Array[PackedVector3Array]=[
            _ring(-0.17,0.115,0.060,8,0.02),_ring(0.20,0.117,0.075,8,0.05),
            _ring(0.47,0.065,0.045,8,0.055)]
        _loft(fin,"FinRootFairing",fin_root,armor,true)
        fin.rotation.z=-s*0.22
        var engine := _group(body,"Nacelle_%d"%side,Vector3(s*0.61,-0.10,0.18))
        var nacelle: Array[PackedVector3Array]=[
            _ring(-0.59,0.13,0.11,sides),_ring(-0.36,0.22,0.17,sides),
            _ring(0.55,0.23,0.17,sides),_ring(0.86,0.15,0.12,sides)]
        _loft(engine,"EngineShell",nacelle,skin,true)
        var inlet_lip: Array[PackedVector3Array]=[
            _ring(-0.625,0.10,0.08,sides),_ring(-0.58,0.15,0.115,sides),
            _ring(-0.46,0.19,0.145,sides)]
        _loft(engine,"IntakeLip",inlet_lip,armor,true)
        var inlet_face: Array[PackedVector3Array]=[
            _ring(-0.641,0.086,0.066,sides),_ring(-0.613,0.098,0.077,sides)]
        _loft(engine,"OpaqueIntakeDepth",inlet_face,graphite,true)
        var cowl: Array[PackedVector3Array]=[
            _ring(0.48,0.235,0.176,sides),_ring(0.55,0.239,0.178,sides),
            _ring(0.72,0.203,0.154,sides),_ring(0.81,0.167,0.131,sides)]
        _loft(engine,"AftCowl",cowl,armor,true)
        var exhaust: Array[PackedVector3Array]=[_ring(0.82,0.135,0.105,sides),_ring(0.89,0.12,0.09,sides)]
        _loft(engine,"RecessedExhaust",exhaust,dark,true)
        if lod>=8:
            var exhaust_rim: Array[PackedVector3Array]=[
                _ring(0.80,0.17,0.13,sides),_ring(0.85,0.163,0.126,sides),
                _ring(0.88,0.146,0.114,sides)]
            _loft(engine,"ExhaustCollar",exhaust_rim,trim,true)
        var scar := _box(engine,"Scorch",Vector3(0.11,0.029,0.22),Vector3(s*0.12,0.143,0.20),soot)
        scar.rotation.z=-s*0.46
        scar.rotation.y=s*0.14
        var wing_scar := _box(wing,"WingScorch",Vector3(0.19,0.028,0.31),Vector3(s*0.77,0.092,0.35),soot)
        wing_scar.rotation.y=s*0.32
        var panel: Array[PackedVector3Array]=[
            _wing_ring(s*0.20,-0.36,0.69,0.012,0.124),
            _wing_ring(s*0.48,-0.13,0.63,0.011,0.105)]
        _loft(wing,"ServicePanel",panel,skin)
        var control := _group(wing,"Control",Vector3(s*0.65,0,0.92))
        var control_rings: Array[PackedVector3Array]=[
            _wing_ring(0,-0.015,0.25,0.04),
            _wing_ring(s*0.77,-0.015,0.10,0.025)]
        _loft(control,"ControlShell",control_rings,trim)
        if lod>=8:
            _box(engine,"ServiceRail",Vector3(0.058,0.034,0.49),Vector3(0,0.162,0.16),trim)
            _box(fin,"FinStripe",Vector3(0.09,0.035,0.16),Vector3(0,0.36,0.26),trim)
        if lod>=13:
            for j in range(3):
                _box(engine,"ServiceInset%d"%j,Vector3(0.12,0.018,0.028),Vector3(0,0.16,0.04+float(j)*0.10),dark)
            # Closed contour-following sill, attached to the canopy flank.
            var sill: Array[PackedVector3Array]=[
                _ring(-1.30,0.012,0.010,8,0.198),
                _ring(-1.10,0.014,0.012,8,0.241),
                _ring(-0.88,0.014,0.012,8,0.281),
                _ring(-0.67,0.012,0.010,8,0.298)]
            for j in range(sill.size()):
                var ring:PackedVector3Array=sill[j]
                var offset:float=s*[0.115,0.192,0.200,0.151][j]
                for k in range(ring.size()):
                    ring[k].x+=offset
                sill[j]=ring
            _loft(body,"CanopyFrame_%d"%side,sill,armor,true)
            var access: Array[PackedVector3Array]=[
                _wing_ring(s*0.48,-0.29,0.26,0.010,0.120),
                _wing_ring(s*0.75,-0.11,0.33,0.010,0.093)]
            _loft(wing,"AccessCover",access,graphite)
    # External closed fairing follows the lower fuselage, leaving the animated
    # doors outside the skin. The dark panel is a visual recess, not an open mesh.
    var bay := _group(body,"Bay",Vector3(0,-0.285,0.12))
    _box(bay,"Recess",Vector3(0.65,0.045,0.75),Vector3.ZERO,dark)
    for side in [-1,1]:
        _box(bay,"Rim_%d"%side,Vector3(0.06,0.085,0.78),Vector3(float(side)*0.325,0.01,0),skin)
    for end in [-1,1]:
        _box(bay,"EndRim_%d"%end,Vector3(0.59,0.075,0.055),Vector3(0,0.01,float(end)*0.39),skin)
    for side in [-1,1]:
        var s: float=float(side)
        var door := _group(bay,"Door_%d"%side,Vector3(s*0.30,-0.03,0))
        _box(door,"DoorShell",Vector3(0.30,0.055,0.78),Vector3(-s*0.15,0,0),enamel)
    # Recess rails and a center structural spine remain visible when opened.
    if lod>=8:
        _box(bay,"CenterKeel",Vector3(0.045,0.050,0.68),Vector3(0,-0.024,0),trim)
        for side in [-1,1]:
            _box(bay,"InnerRail_%d"%side,Vector3(0.035,0.037,0.64),Vector3(float(side)*0.245,-0.023,0),armor)
    var effects := _group(root,"Effects")
    var smoke := _group(effects,"Smoke",Vector3(0.64,0.12,0.68))
    for j in range(2 if lod==6 else (4 if lod==8 else 6)):
        var puff: Array[PackedVector3Array]=[
            _ring(-0.11,0.11,0.10,8),_ring(0.0,0.15,0.14,8),_ring(0.12,0.07,0.08,8)]
        var part := _loft(smoke,"Puff%d"%j,puff,soot)
        part.position=Vector3(float(j)*0.055,float(j)*0.085,float(j)*0.11)
    var flame: Array[PackedVector3Array]=[
        _ring(-0.10,0.10,0.09,8),_ring(0.03,0.13,0.10,8),_ring(0.25,0.025,0.025,8)]
    if lod>=13:
        # Critical damage must read independently of the smoke cloud.
        # Root the opaque plume at the right nacelle/wing junction, then
        # curve upward and outboard. No new tactical effect or rule.
        flame=[
            _ring(-0.10,0.075,0.065,8,0.0),
            _ring(0.00,0.13,0.12,8,0.10),
            _ring(0.16,0.10,0.135,8,0.22),
            _ring(0.31,0.022,0.025,8,0.34)]
    _loft(effects,"Fire",flame,fire,lod>=13).position=Vector3(0.98,0.14,0.78) if lod>=13 else Vector3(0.76,0.23,0.93)
    var glow := _mat(Color("#ffd060"),0.69,0.0)
    glow.emission_enabled=true
    glow.emission=Color("#f99b2b")
    glow.emission_energy_multiplier=0.8
    var core: Array[PackedVector3Array]=[
        _ring(-0.09,0.045,0.045,8),_ring(0.02,0.067,0.055,8),_ring(0.19,0.014,0.015,8)]
    if lod>=13:
        core=[
            _ring(-0.075,0.041,0.038,8,0.0),
            _ring(0.025,0.069,0.073,8,0.085),
            _ring(0.15,0.039,0.062,8,0.18),
            _ring(0.235,0.012,0.015,8,0.255)]
    _loft(effects,"FireCore",core,glow,lod>=13).position=Vector3(1.045,0.18,0.79) if lod>=13 else Vector3(0.76,0.32,0.99)
    if lod>=13:
        # A closed scorched skin plate is a damage-stage marker, not a hole.
        var burn: Array[PackedVector3Array]=[
            _wing_ring(0.61,0.31,0.77,0.013,0.106),
            _wing_ring(0.78,0.25,0.76,0.014,0.099),
            _wing_ring(0.93,0.37,0.72,0.010,0.089)]
        _loft(body.get_node("Wing_1"),"CriticalScorch",burn,soot)
        # Inspection-only heat discoloration follows the left aft engine
        # cowl and the lower skin of the right nacelle. Keep the original
        # plume on the right: no second fictitious fire source is needed.
        # Closed thin collars overlap the existing curved skin; no open
        # holes, transparent overlays, or extra tactical geometry.
        var heat := _mat(Color("#352b29"),0.91,0.12)
        var char := _mat(Color("#262b2d"),0.96,0.06)
        var aft_burn: Array[PackedVector3Array]=[
            _ring(0.49,0.239,0.180,sides),
            _ring(0.57,0.241,0.180,sides),
            _ring(0.68,0.218,0.167,sides),
            _ring(0.76,0.191,0.149,sides)]
        _loft(body.get_node("Nacelle_-1"),"CriticalAftHeat",aft_burn,heat,true)
        var ventral_burn: Array[PackedVector3Array]=[
            _ring(-0.09,0.213,0.055,sides,-0.128),
            _ring(0.09,0.218,0.071,sides,-0.129),
            _ring(0.31,0.218,0.071,sides,-0.129),
            _ring(0.48,0.209,0.053,sides,-0.130)]
        _loft(body.get_node("Nacelle_1"),"CriticalVentralChar",ventral_burn,char,true)
        # The left engine cowl is naturally hidden by the wing from rear
        # oblique viewpoints. Place a small asymmetric closed char patch
        # on the exposed upper wing skin, outside the fin and smoke cloud.
        var left_burn: Array[PackedVector3Array]=[
            _wing_ring(-0.66,0.38,0.73,0.012,0.111),
            _wing_ring(-0.87,0.30,0.80,0.013,0.098),
            _wing_ring(-1.04,0.43,0.71,0.010,0.088)]
        _loft(body.get_node("Wing_-1"),"CriticalLeftChar",left_burn,char)
    var flash: Array[PackedVector3Array]=[
        _ring(-0.08,0.07,0.07,8),_ring(0,0.16,0.12,8),_ring(0.18,0.03,0.03,8)]
    _loft(effects,"Impact",flash,fire).position=Vector3(-0.86,0.23,0.23)
    if lod==13 and inspection_finish:
        Finish.apply(root,skin,armor,enamel,trim,rear_finish,satin_finish,panel_finish)
        if surface_review:
            if Finish.apply_surface_review(root,enamel) and relief_review:
                if Finish.apply_relief_review(root) and end_finish_review:
                    if Finish.apply_end_finish_review(root) and hardware_review:
                        if Finish.apply_hardware_review(root) and structural_review:
                            if Finish.apply_structural_panel_review(root) and cockpit_review:
                                if Finish.apply_cockpit_intake_review(root) and exhaust_review:
                                    if ExhaustReview.apply(root) and neutral_panel_review:
                                        if NeutralPanelReview.apply(root) and seated_wing_join_review:
                                            if SeatedWingJoinReview.apply(root) and wing_join_finish_review:
                                                WingJoinFinishReview.apply(root)
    pose(root,"idle",0.0,0)
    return root

static func pose(root: Node3D, action: String, phase: float, damage: int=0) -> bool:
    if not has_model(root) or not is_finite(phase):
        return false
    if action not in ["idle","move","attack","impact","destroy"] or damage<0 or damage>4:
        return false
    var t: float=clampf(phase,0.0,1.0)
    var body := root.get_node("Airframe") as Node3D
    var effects := root.get_node("Effects") as Node3D
    var destroyed: bool=damage==4 or action=="destroy"
    root.set_meta("a08_damage",4 if destroyed else damage)
    body.position=Vector3(0,-0.24*(t if action=="destroy" else 1.0) if destroyed else (0.12*sin(t*PI) if action=="move" else 0.0),0)
    body.rotation=Vector3(0.10*(t if action=="destroy" else 1.0) if destroyed else 0.0,0,0.35*(t if action=="destroy" else 1.0) if destroyed else (0.12*sin(t*TAU) if action=="move" else 0.0))
    for side in [-1,1]:
        var s: float=float(side)
        var wing := body.get_node("Wing_%d"%side) as Node3D
        wing.rotation=Vector3(0,0,-s*0.28 if destroyed and side==1 else 0.0)
        (wing.get_node("OuterWing") as Node3D).visible=not (destroyed and side==1)
        var control := wing.get_node("Control") as Node3D
        control.visible=not (destroyed and side==1)
        control.rotation.x=0.20*sin(t*TAU) if action=="move" and not destroyed else 0.0
        (body.get_node("Nacelle_%d/Scorch"%side) as Node3D).visible=damage>=1 or destroyed
        (wing.get_node("WingScorch") as Node3D).visible=damage>=1 or destroyed
        var door := body.get_node("Bay/Door_%d"%side) as Node3D
        door.rotation.z=s*0.98*sin(t*PI) if action=="attack" and not destroyed else 0.0
    effects.transform=body.transform
    var smoke := effects.get_node("Smoke") as Node3D
    smoke.visible=damage>=2 or destroyed
    smoke.scale=Vector3.ONE*(1.0+0.18*sin(t*TAU) if smoke.visible else 1.0)
    (effects.get_node("Fire") as Node3D).visible=damage>=3 or destroyed
    (effects.get_node("FireCore") as Node3D).visible=damage>=3 or destroyed
    var critical:=body.get_node_or_null("Wing_1/CriticalScorch") as Node3D
    if critical!=null:
        critical.visible=damage>=3 or destroyed
    for path in ["Nacelle_-1/CriticalAftHeat","Nacelle_1/CriticalVentralChar","Wing_-1/CriticalLeftChar"]:
        var heat_mark:=body.get_node_or_null(path) as Node3D
        if heat_mark!=null:
            heat_mark.visible=damage>=3 or destroyed
    var impact:=effects.get_node("Impact") as Node3D
    impact.visible=action=="impact" and t>0.0 and t<0.65
    impact.scale=Vector3.ONE
    return true

# Tactical readability only: reuse the existing flash mesh, with a
# bounded pulse after pose(). Studio LODs and material/geometry stay intact.
static func emphasize_tactical_impact(root:Node3D,phase:float) -> bool:
    if not has_model(root) or not is_finite(phase) or int(root.get_meta("a08_lod",0)) not in [6,8]:
        return false
    var impact:=root.get_node("Effects/Impact") as Node3D
    if not impact.visible:
        return false
    var t:float=clampf(phase/0.65,0.0,1.0)
    impact.scale=Vector3.ONE*(1.40+0.70*sin(PI*t))
    return true

# Tactical wreck only. Reuse the original nacelle fire/smoke meshes;
# the upright plume must remain readable when the fuselage tilts into
# the ground. This is not invoked on living or Studio models.
static func emphasize_tactical_wreck(root:Node3D,fall:float,seconds:float) -> bool:
    if not has_model(root) or stage(root)!=4 or not is_finite(fall) or not is_finite(seconds) or int(root.get_meta("a08_lod",0)) not in [6,8] or not bool(root.get_meta("tarvoka_a08_crash_visual_only",false)):
        return false
    var t:float=clampf(fall,0.0,1.0)
    var effects:=root.get_node("Effects") as Node3D
    var body:=root.get_node("Airframe") as Node3D
    # Blend only the effect frame, not the crashed aircraft pose.
    effects.transform=body.transform.interpolate_with(Transform3D.IDENTITY,t)
    var smoke:=effects.get_node("Smoke") as Node3D
    var flame:=effects.get_node("Fire") as Node3D
    var core:=effects.get_node("FireCore") as Node3D
    smoke.position=Vector3(0.64,0.12,0.68).lerp(Vector3(0.58,0.67,0.70),t)
    smoke.scale=Vector3.ONE*(lerpf(1.0,2.45,t)+0.12*sin(seconds*4.0))
    flame.position=Vector3(0.76,0.23,0.93).lerp(Vector3(0.58,0.34,0.70),t)
    core.position=Vector3(0.76,0.32,0.99).lerp(Vector3(0.58,0.40,0.70),t)
    flame.rotation.x=-PI*0.5*t
    core.rotation.x=-PI*0.5*t
    flame.scale=Vector3.ONE*(lerpf(1.0,2.15,t)+0.08*sin(seconds*11.0))
    core.scale=Vector3.ONE*(lerpf(1.0,2.10,t)+0.08*sin(seconds*11.0))
    return true

# Bounded ambient tick does not overwrite action/body transforms.
static func ambient(root: Node3D,seconds: float) -> bool:
    if not has_model(root) or not is_finite(seconds) or stage(root)<2:
        return false
    var smoke := root.get_node("Effects/Smoke") as Node3D
    smoke.scale=Vector3.ONE*(1.0+0.12*sin(seconds*4.0))
    return true

# Tactical-only rigid batching. Studio build() intentionally remains unbatched.
static func _collect_static_batches(anchor:Node3D, parent:Node3D, relative:Transform3D, buckets:Dictionary) -> void:
    for child in parent.get_children():
        if not child is Node3D:
            continue
        var part:=child as Node3D
        var label:=str(part.name)
        var local:Transform3D=relative*part.transform
        if part is MeshInstance3D:
            if label in ["OuterWing","Scorch","WingScorch"]:
                continue
            var source:=part as MeshInstance3D
            var mat:=source.material_override as StandardMaterial3D
            if source.mesh==null or mat==null or not source.visible or mat.albedo_texture!=null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
                continue
            var id:int=mat.get_instance_id()
            if not buckets.has(id):
                buckets[id]={"material":mat,"sources":[],"transforms":[]}
            buckets[id]["sources"].append(source)
            buckets[id]["transforms"].append(local)
        elif anchor.name=="Airframe" and parent==anchor and (label.begins_with("Fin_") or label.begins_with("Nacelle_") or label=="Bay"):
            _collect_static_batches(anchor,part,local,buckets)
        # Other groups (wings, controls, bay doors, effects) are dynamic.

static func _merge_static_batches(sources:Array, transforms:Array) -> ArrayMesh:
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(sources.size()):
        var source:=sources[i] as MeshInstance3D
        var transform:Transform3D=transforms[i]
        if transform.basis.determinant()<=0.0:
            return null
        var normals_basis:Basis=transform.basis.inverse().transposed()
        for s in range(source.mesh.get_surface_count()):
            var a:Array=source.mesh.surface_get_arrays(s)
            var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
            if vertices.is_empty() or normals.size()!=vertices.size():
                return null
            var indices:PackedInt32Array=PackedInt32Array()
            if a[Mesh.ARRAY_INDEX]!=null:
                indices=a[Mesh.ARRAY_INDEX]
            var count:int=indices.size() if not indices.is_empty() else vertices.size()
            if count%3!=0:
                return null
            for j in range(count):
                var k:int=indices[j] if not indices.is_empty() else j
                if k<0 or k>=vertices.size():
                    return null
                st.set_normal((normals_basis*normals[k]).normalized())
                st.add_vertex(transform*vertices[k])
    return st.commit()

static func batch_tactical(model:Node3D) -> int:
    if not has_model(model) or model.has_meta("a08_static_batches") or str(model.get_meta("a08_revision"))!=REVISION:
        return 0
    if int(model.get_meta("a08_lod")) not in [6,8]:
        return 0
    var body:=model.get_node("Airframe") as Node3D
    var anchors:Array[Node3D]=[body,body.get_node("Wing_-1") as Node3D,body.get_node("Wing_1") as Node3D]
    var saved:int=0
    for anchor in anchors:
        var buckets:Dictionary={}
        _collect_static_batches(anchor,anchor,Transform3D.IDENTITY,buckets)
        var sequence:int=0
        for bucket in buckets.values():
            var sources:Array=bucket["sources"]
            var transforms:Array=bucket["transforms"]
            if sources.size()<2:
                continue
            var key:String=REVISION+":"+str(model.get_meta("a08_lod"))+":"+str(anchor.name)
            var faces:int=0
            for i in range(sources.size()):
                var source:=sources[i] as MeshInstance3D
                key+="|"+str(anchor.get_path_to(source))+":"+str(transforms[i])
                faces+=source.mesh.get_faces().size()
            var mesh:=_static_batch_cache.get(key) as ArrayMesh
            if mesh==null:
                mesh=_merge_static_batches(sources,transforms)
            if mesh==null or mesh.get_faces().size()!=faces:
                continue
            if _static_batch_cache.size()<MAX_BATCHES:
                _static_batch_cache[key]=mesh
            var batch:=MeshInstance3D.new()
            batch.name="RigidBatch_%d"%sequence
            sequence+=1
            batch.mesh=mesh
            batch.material_override=bucket["material"]
            batch.set_meta("a08_static_batch",true)
            anchor.add_child(batch)
            for source in sources:
                (source as MeshInstance3D).set_meta("a08_static_batch_source",true)
                (source as MeshInstance3D).visible=false
            saved+=sources.size()-1
    model.set_meta("a08_static_batches",saved)
    return saved

static func cached_batches() -> int:
    return _static_batch_cache.size()
