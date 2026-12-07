extends RefCounted
# Test-only exact stage prefixes from UnitModels3D.gd blob 002cefd7.
# Historical renders exclude all later geometry; current resources are
# checked independently, without mutating the production factory model.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const G13AA=preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const G13DetailV2=preload("res://scripts/ui/G13DetailV2.gd")
const G13UndercarriageV6=preload("res://scripts/ui/G13UndercarriageV6.gd")
const G13SurfaceV8=preload("res://scripts/ui/G13SurfaceFinishV8.gd")
const G13SilhouetteV10=preload("res://scripts/ui/G13SilhouetteV10.gd")
const G13CabRearV11=preload("res://scripts/ui/G13CabRearFinishV11.gd")
const G13BodyFinishV11=preload("res://scripts/ui/G13BodyFinishV11.gd")
const G13MechanicalV12=preload("res://scripts/ui/G13MechanicalFinishV12.gd")
const G13SurfaceV13=preload("res://scripts/ui/G13SurfaceFinishV13.gd")
const G13SensorsV14=preload("res://scripts/ui/G13SensorSculptV14.gd")
const G13TurretV15=preload("res://scripts/ui/G13TurretFinishV15.gd")
const G13BatchesV16=preload("res://scripts/ui/G13StaticBatchV16.gd")
const G13CannonV18=preload("res://scripts/ui/G13AutocannonSculptV18.gd")
const G13JointV19=preload("res://scripts/ui/G13GunTrunnionV19.gd")
const G13ArmorV20=preload("res://scripts/ui/G13TurretArmorV20.gd")
const G13SidesV21=preload("res://scripts/ui/G13SideArmorV21.gd")
const G13UndersideV22=preload("res://scripts/ui/G13UnderbodyAuditV22.gd")
const G13FrontV23=preload("res://scripts/ui/G13FrontLightingV23.gd")
const G13IntakeV24=preload("res://scripts/ui/G13ArmoredIntakeV24.gd")
const G13TacticalV25=preload("res://scripts/ui/G13TacticalSilhouetteV25.gd")
const G13ArmorV26=preload("res://scripts/ui/G13TacticalArmorV26.gd")
const G13RadarV27=preload("res://scripts/ui/G13ElevatedRadarV27.gd")
const G13DeckV28=preload("res://scripts/ui/G13RadarDeckMountV28.gd")
const G13FoldV29=preload("res://scripts/ui/G13FoldingRadarV29.gd")
const G13PremiumV59=preload("res://scripts/ui/G13PremiumSurfaceV59.gd")
const G13MuzzleV69=preload("res://scripts/ui/G13MuzzleMountFinishV69.gd")
const G13SeamsV49=preload("res://scripts/ui/G13SeamlessSilhouetteV49.gd")

static func _base(faction:int,high:bool)->Node3D:
    var model:=Node3D.new()
    model.name="Modelo3D_aa_mobile"
    if not G13AA.build(model,Models.faction_paint_color(faction),high):
        model.free()
        return null
    model.scale=Vector3.ONE*0.83
    return model

static func mobile(faction:int,stage:int)->Node3D:
    if stage<25 or stage>29:
        return null
    var model:=_base(faction,false)
    if model==null:
        return null
    if not G13TacticalV25.apply(model) or (stage>=26 and not G13ArmorV26.apply(model)) or (stage>=27 and not G13RadarV27.apply(model)) or (stage>=28 and not G13DeckV28.apply(model)) or (stage>=29 and not G13FoldV29.install(model)):
        model.free()
        return null
    return model

static func mobile_v1(faction:int)->Node3D:
    return _base(faction,false)

static func hero_v16(faction:int)->Node3D:
    var model:=_base(faction,true)
    if model==null:
        return null
    var paint:Color=Models.faction_paint_color(faction)
    if not G13DetailV2.apply(model,paint):
        model.free()
        return null
    if not G13UndercarriageV6.install(model):
        model.free()
        return null
    if not G13SurfaceV8.apply(model,paint):
        model.free()
        return null
    if not G13SilhouetteV10.apply(model):
        model.free()
        return null
    if not G13CabRearV11.install(model):
        model.free()
        return null
    if not G13BodyFinishV11.apply(model):
        model.free()
        return null
    if not G13MechanicalV12.install(model):
        model.free()
        return null
    if not G13SurfaceV13.apply(model):
        model.free()
        return null
    if not G13SensorsV14.apply(model):
        model.free()
        return null
    if not G13TurretV15.apply(model):
        model.free()
        return null
    if not G13BatchesV16.apply(model):
        model.free()
        return null
    return model

static func hero_v24(faction:int)->Node3D:
    var model:=hero_v16(faction)
    if model==null:
        return null
    if not G13CannonV18.apply(model):
        model.free()
        return null
    if not G13JointV19.apply(model):
        model.free()
        return null
    if not G13ArmorV20.apply(model):
        model.free()
        return null
    if not G13SidesV21.apply(model):
        model.free()
        return null
    if not G13UndersideV22.apply(model):
        model.free()
        return null
    if not G13FrontV23.apply(model):
        model.free()
        return null
    if not G13IntakeV24.apply(model):
        model.free()
        return null
    return model

static func _current_mobile_valid(model:Node3D,faction:int)->bool:
    for flag in [G13TacticalV25.FLAG,G13ArmorV26.FLAG,G13RadarV27.FLAG,G13DeckV28.FLAG,G13FoldV29.FLAG,G13SeamsV49.FLAG,G13PremiumV59.FLAG,G13MuzzleV69.FLAG]:
        if not bool(model.get_meta(flag,false)):
            return false
    var paint_name:="G13_SideEnamel_1"
    var paint:=model.find_child(paint_name,true,false) as MeshInstance3D
    var old25:Dictionary=model.get_meta(G13TacticalV25.SOURCE,{}).get("new",{})
    var pair:Array=old25.get(paint_name,[])
    var data:Dictionary=model.get_meta(G13PremiumV59.KEY,{})
    var before:Dictionary=data.get("before_materials",{})
    var after:Dictionary=data.get("after_materials",{})
    var old_paint:=before.get(paint_name) as StandardMaterial3D
    var new_paint:=after.get(paint_name) as StandardMaterial3D
    if paint==null or old_paint==null or new_paint==null or pair.size()!=2 or not pair[1] is StandardMaterial3D or not is_same(paint.material_override,new_paint):
        return false
    if not (pair[1] as StandardMaterial3D).albedo_color.is_equal_approx(Models.faction_paint_color(faction).darkened(0.10)):
        return false
    var c:Color=old_paint.albedo_color
    if not new_paint.albedo_color.is_equal_approx(Color.from_hsv(c.h,minf(1.0,c.s*1.15),minf(1.0,c.v*1.10),c.a)):
        return false
    var armor:Dictionary=model.get_meta(G13ArmorV26.SOURCES,{}).get("new",{})
    var finished:Dictionary=model.get_meta(G13SeamsV49.SAVED,{}).get("v49",{})
    for name in [G13ArmorV26.CAB,G13ArmorV26.TURRET,G13ArmorV26.RECEIVER]:
        var old_mesh:=armor.get(name) as ArrayMesh
        var node:=model.find_child(name,true,false) as MeshInstance3D
        if old_mesh==null or old_mesh.get_faces().size()!=144 or node==null or not node.mesh is ArrayMesh:
            return false
        if name!=G13ArmorV26.RECEIVER and (not is_same(node.mesh,finished.get(name)) or node.mesh.get_faces().size()!=384):
            return false
    var gun_data:Dictionary=model.get_meta(G13MuzzleV69.SAVED,{})
    var old_guns:Dictionary=gun_data.get("before_meshes",{})
    var new_guns:Dictionary=gun_data.get("after_meshes",{})
    var pitch:=model.find_child(G13AA.GUNS,true,false) as Node3D
    if pitch==null or old_guns.size()!=4 or new_guns.size()!=4:
        return false
    for side in [-1,1]:
        for is_muzzle in [false,true]:
            var name:String=("G13_RealMuzzle_%d" if is_muzzle else "G13_Autocannon_%d")%side
            var node:=pitch.find_child(name,false,false) as MeshInstance3D
            var old_mesh:=old_guns.get(name) as CylinderMesh
            var count:int=392 if is_muzzle else 336
            if node==null or old_mesh==null or not node.mesh is ArrayMesh or not is_same(node.mesh,new_guns.get(name)) or node.mesh.get_faces().size()!=count*3:
                return false
    return true

static func current_mobile_contract(faction:int)->bool:
    var model:=Models.build("aa_mobile",faction,true,8)
    if model==null:
        return false
    var ok:bool=_current_mobile_valid(model,faction)
    var count:int=Models.inspect_meshes(model)
    for mode in ["idle","scan","move","aim_air","attack_air","aim_ground","attack_ground"]:
        ok=Models.pose_model("aa_mobile",model,mode,0.43) and Models.inspect_meshes(model)==count and ok
    Models.restore_model_pose("aa_mobile",model)
    model.free()
    return ok

static func current_hero_contract()->bool:
    var model:=Models.build("aa_mobile",0,true,13)
    if model==null:
        return false
    var ok:bool=bool(model.get_meta(G13IntakeV24.FLAG,false)) and bool(model.get_meta(G13MuzzleV69.FLAG,false)) and not bool(model.get_meta(G13TacticalV25.FLAG,false))
    var guns:Dictionary=model.get_meta(G13MuzzleV69.SAVED,{}).get("after_meshes",{})
    for side in [-1,1]:
        var label:String="G13_Autocannon_%d"%side
        var tube:=model.find_child(label,true,false) as MeshInstance3D
        ok=tube!=null and tube.mesh is ArrayMesh and is_same(tube.mesh,guns.get(label)) and tube.mesh.get_faces().size()==448*3 and ok
    model.free()
    return ok
