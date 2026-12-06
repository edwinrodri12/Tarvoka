extends SceneTree
# Diagnostic only. Reproduce the exact hero chain without changing the
# historical gate or the art. Source factory blob: 002cefd7689e3ba819bcb64ce6228e32bc8a163f.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const G13AA = preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const G13DetailV2 = preload("res://scripts/ui/G13DetailV2.gd")
const G13UndercarriageV6 = preload("res://scripts/ui/G13UndercarriageV6.gd")
const G13SurfaceV8 = preload("res://scripts/ui/G13SurfaceFinishV8.gd")
const G13SilhouetteV10 = preload("res://scripts/ui/G13SilhouetteV10.gd")
const G13CabRearV11 = preload("res://scripts/ui/G13CabRearFinishV11.gd")
const G13BodyFinishV11 = preload("res://scripts/ui/G13BodyFinishV11.gd")
const G13MechanicalV12 = preload("res://scripts/ui/G13MechanicalFinishV12.gd")
const G13SurfaceV13 = preload("res://scripts/ui/G13SurfaceFinishV13.gd")
const G13SensorsV14 = preload("res://scripts/ui/G13SensorSculptV14.gd")
const G13TurretV15 = preload("res://scripts/ui/G13TurretFinishV15.gd")
const G13BatchesV16 = preload("res://scripts/ui/G13StaticBatchV16.gd")
const G13CannonV18 = preload("res://scripts/ui/G13AutocannonSculptV18.gd")
const G13JointV19 = preload("res://scripts/ui/G13GunTrunnionV19.gd")
const G13ArmorV20 = preload("res://scripts/ui/G13TurretArmorV20.gd")
const G13SidesV21 = preload("res://scripts/ui/G13SideArmorV21.gd")
const G13UndersideV22 = preload("res://scripts/ui/G13UnderbodyAuditV22.gd")
const G13FrontV23 = preload("res://scripts/ui/G13FrontLightingV23.gd")
const G13IntakeV24 = preload("res://scripts/ui/G13ArmoredIntakeV24.gd")
const G13FactionV32 = preload("res://scripts/ui/G13FactionMountFinishV32.gd")
const G13ChassisV33 = preload("res://scripts/ui/G13ChassisFinishV33.gd")
const G13ClosureV34 = preload("res://scripts/ui/G13BodyClosureV34.gd")
const G13RearV35 = preload("res://scripts/ui/G13RearServiceFinishV35.gd")
const G13ProportionsV36 = preload("res://scripts/ui/G13ProportionFinishV36.gd")
const G13RoofRadarV37 = preload("res://scripts/ui/G13RoofRadarFinishV37.gd")
const G13JoineryV38 = preload("res://scripts/ui/G13BodyJoineryV38.gd")
const G13UndersealV39 = preload("res://scripts/ui/G13UndersealFinishV39.gd")
const G13SilhouetteV40 = preload("res://scripts/ui/G13SilhouetteFinishV40.gd")
const G13ContourV41 = preload("res://scripts/ui/G13ContourPolishV41.gd")
const G13ArcEndsV42 = preload("res://scripts/ui/G13ArcTerminationV42.gd")
const G13ExteriorV44 = preload("res://scripts/ui/G13ExteriorFinishV44.gd")
const G13CabV45 = preload("res://scripts/ui/G13CabServiceFinishV45.gd")
const G13WheelV46 = preload("res://scripts/ui/G13WheelMachiningV46.gd")
const G13SurfaceV47 = preload("res://scripts/ui/G13MaterialFinishV47.gd")
const G13SculptV48 = preload("res://scripts/ui/G13SculptFinishV48.gd")
const G13SeamsV49 = preload("res://scripts/ui/G13SeamlessSilhouetteV49.gd")
const G13GlazingV50 = preload("res://scripts/ui/G13GlazingFitV50.gd")
const G13RoofV51 = preload("res://scripts/ui/G13CabRoofIntegrationV51.gd")
const G13RoofRailsV52 = preload("res://scripts/ui/G13RoofShoulderFitV52.gd")
const G13RealismV53 = preload("res://scripts/ui/G13MaterialRealismV53.gd")
const G13RubberV54 = preload("res://scripts/ui/G13RubberSculptV54.gd")
const G13MicroV55 = preload("res://scripts/ui/G13ExteriorMicrofinishV55.gd")
const G13JointV56 = preload("res://scripts/ui/G13MechanicalJointFinishV56.gd")
const G13VisibleV57 = preload("res://scripts/ui/G13TacticalMountReadabilityV57.gd")
const G13VisibleV58 = preload("res://scripts/ui/G13IsometricMechanicalFinishV58.gd")
const G13PremiumV59 = preload("res://scripts/ui/G13PremiumSurfaceV59.gd")
const G13TreadV60 = preload("res://scripts/ui/G13ContinuousTreadV60.gd")
const G13WheelArmorV61 = preload("res://scripts/ui/G13ProductionWheelArmorV61.gd")
const G13GlassV62 = preload("res://scripts/ui/G13OpticalGlazingV62.gd")
const G13FactionV63 = preload("res://scripts/ui/G13FactionReadabilityV63.gd")
const G13EdgesV64 = preload("res://scripts/ui/G13ArmorEdgeFinishV64.gd")
const G13RingV65 = preload("res://scripts/ui/G13TurretRingFinishV65.gd")
const G13MountV66 = preload("res://scripts/ui/G13CannonMountFinishV66.gd")
const G13FeedV67 = preload("res://scripts/ui/G13BreechFeedFinishV67.gd")
const G13EjectorV68 = preload("res://scripts/ui/G13EjectionMechanicsV68.gd")
const G13MuzzleV69 = preload("res://scripts/ui/G13MuzzleMountFinishV69.gd")
var errors:=0

func _initialize()->void:
    call_deferred("_run")

func _measure(model:Node3D)->Dictionary:
    var cab:=model.find_child(G13BodyFinishV11.CAB_SHELL,true,false) as MeshInstance3D
    var turret:=model.find_child(G13BodyFinishV11.TURRET_SHELL,true,false) as MeshInstance3D
    if cab==null or turret==null or cab.mesh==null or turret.mesh==null:
        return {}
    return {"cab":cab.mesh.get_aabb().size,"turret":turret.mesh.get_aabb().size}

func _record(model:Node3D,stage:String,rows:Array[Dictionary])->void:
    var m:=_measure(model)
    if not m.is_empty():
        m["stage"]=stage
        rows.append(m)

func _cab_ok(m:Dictionary)->bool:
    var c:Vector3=m["cab"]
    return c.x<=G13SilhouetteV10.CAB_ENVELOPE.x+0.001 and c.z<=G13SilhouetteV10.CAB_ENVELOPE.z+0.001

func _turret_ok(m:Dictionary)->bool:
    var t:Vector3=m["turret"]
    return t.x<=G13SilhouetteV10.TURRET_ENVELOPE.x+0.001

func _trace(faction:int)->Dictionary:
    var model:=Node3D.new()
    model.name="Modelo3D_aa_mobile"
    var paint:Color=Models.faction_paint_color(faction)
    if not G13AA.build(model,paint,true):
        push_error("G13 diagnostic base failed")
        model.free()
        return {}
    var rows:Array[Dictionary]=[]
    if not G13DetailV2.apply(model,paint):
        push_error("G13 diagnostic stage failed: G13DetailV2")
        model.free()
        return {}
    _record(model,"G13DetailV2",rows)
    if not G13UndercarriageV6.install(model):
        push_error("G13 diagnostic stage failed: G13UndercarriageV6")
        model.free()
        return {}
    _record(model,"G13UndercarriageV6",rows)
    if not G13SurfaceV8.apply(model,paint):
        push_error("G13 diagnostic stage failed: G13SurfaceV8")
        model.free()
        return {}
    _record(model,"G13SurfaceV8",rows)
    if not G13SilhouetteV10.apply(model):
        push_error("G13 diagnostic stage failed: G13SilhouetteV10")
        model.free()
        return {}
    _record(model,"G13SilhouetteV10",rows)
    if not G13CabRearV11.install(model):
        push_error("G13 diagnostic stage failed: G13CabRearV11")
        model.free()
        return {}
    _record(model,"G13CabRearV11",rows)
    if not G13BodyFinishV11.apply(model):
        push_error("G13 diagnostic stage failed: G13BodyFinishV11")
        model.free()
        return {}
    _record(model,"G13BodyFinishV11",rows)
    if not G13MechanicalV12.install(model):
        push_error("G13 diagnostic stage failed: G13MechanicalV12")
        model.free()
        return {}
    _record(model,"G13MechanicalV12",rows)
    if not G13SurfaceV13.apply(model):
        push_error("G13 diagnostic stage failed: G13SurfaceV13")
        model.free()
        return {}
    _record(model,"G13SurfaceV13",rows)
    if not G13SensorsV14.apply(model):
        push_error("G13 diagnostic stage failed: G13SensorsV14")
        model.free()
        return {}
    _record(model,"G13SensorsV14",rows)
    if not G13TurretV15.apply(model):
        push_error("G13 diagnostic stage failed: G13TurretV15")
        model.free()
        return {}
    _record(model,"G13TurretV15",rows)
    if not G13BatchesV16.apply(model):
        push_error("G13 diagnostic stage failed: G13BatchesV16")
        model.free()
        return {}
    _record(model,"G13BatchesV16",rows)
    if not G13CannonV18.apply(model):
        push_error("G13 diagnostic stage failed: G13CannonV18")
        model.free()
        return {}
    _record(model,"G13CannonV18",rows)
    if not G13JointV19.apply(model):
        push_error("G13 diagnostic stage failed: G13JointV19")
        model.free()
        return {}
    _record(model,"G13JointV19",rows)
    if not G13ArmorV20.apply(model):
        push_error("G13 diagnostic stage failed: G13ArmorV20")
        model.free()
        return {}
    _record(model,"G13ArmorV20",rows)
    if not G13SidesV21.apply(model):
        push_error("G13 diagnostic stage failed: G13SidesV21")
        model.free()
        return {}
    _record(model,"G13SidesV21",rows)
    if not G13UndersideV22.apply(model):
        push_error("G13 diagnostic stage failed: G13UndersideV22")
        model.free()
        return {}
    _record(model,"G13UndersideV22",rows)
    if not G13FrontV23.apply(model):
        push_error("G13 diagnostic stage failed: G13FrontV23")
        model.free()
        return {}
    _record(model,"G13FrontV23",rows)
    if not G13IntakeV24.apply(model):
        push_error("G13 diagnostic stage failed: G13IntakeV24")
        model.free()
        return {}
    _record(model,"G13IntakeV24",rows)
    if not G13FactionV32.apply(model):
        push_error("G13 diagnostic stage failed: G13FactionV32")
        model.free()
        return {}
    _record(model,"G13FactionV32",rows)
    if not G13ChassisV33.apply(model):
        push_error("G13 diagnostic stage failed: G13ChassisV33")
        model.free()
        return {}
    _record(model,"G13ChassisV33",rows)
    if not G13ClosureV34.apply(model):
        push_error("G13 diagnostic stage failed: G13ClosureV34")
        model.free()
        return {}
    _record(model,"G13ClosureV34",rows)
    if not G13RearV35.apply(model):
        push_error("G13 diagnostic stage failed: G13RearV35")
        model.free()
        return {}
    _record(model,"G13RearV35",rows)
    if not G13ProportionsV36.apply(model):
        push_error("G13 diagnostic stage failed: G13ProportionsV36")
        model.free()
        return {}
    _record(model,"G13ProportionsV36",rows)
    if not G13RoofRadarV37.apply(model):
        push_error("G13 diagnostic stage failed: G13RoofRadarV37")
        model.free()
        return {}
    _record(model,"G13RoofRadarV37",rows)
    if not G13JoineryV38.apply(model):
        push_error("G13 diagnostic stage failed: G13JoineryV38")
        model.free()
        return {}
    _record(model,"G13JoineryV38",rows)
    if not G13UndersealV39.apply(model):
        push_error("G13 diagnostic stage failed: G13UndersealV39")
        model.free()
        return {}
    _record(model,"G13UndersealV39",rows)
    if not G13SilhouetteV40.apply(model):
        push_error("G13 diagnostic stage failed: G13SilhouetteV40")
        model.free()
        return {}
    _record(model,"G13SilhouetteV40",rows)
    if not G13ContourV41.apply(model):
        push_error("G13 diagnostic stage failed: G13ContourV41")
        model.free()
        return {}
    _record(model,"G13ContourV41",rows)
    if not G13ArcEndsV42.apply(model):
        push_error("G13 diagnostic stage failed: G13ArcEndsV42")
        model.free()
        return {}
    _record(model,"G13ArcEndsV42",rows)
    if not G13ExteriorV44.apply(model):
        push_error("G13 diagnostic stage failed: G13ExteriorV44")
        model.free()
        return {}
    _record(model,"G13ExteriorV44",rows)
    if not G13CabV45.apply(model):
        push_error("G13 diagnostic stage failed: G13CabV45")
        model.free()
        return {}
    _record(model,"G13CabV45",rows)
    if not G13WheelV46.apply(model):
        push_error("G13 diagnostic stage failed: G13WheelV46")
        model.free()
        return {}
    _record(model,"G13WheelV46",rows)
    if not G13SurfaceV47.apply(model):
        push_error("G13 diagnostic stage failed: G13SurfaceV47")
        model.free()
        return {}
    _record(model,"G13SurfaceV47",rows)
    if not G13SculptV48.apply(model):
        push_error("G13 diagnostic stage failed: G13SculptV48")
        model.free()
        return {}
    _record(model,"G13SculptV48",rows)
    if not G13SeamsV49.apply(model):
        push_error("G13 diagnostic stage failed: G13SeamsV49")
        model.free()
        return {}
    _record(model,"G13SeamsV49",rows)
    if not G13GlazingV50.apply(model):
        push_error("G13 diagnostic stage failed: G13GlazingV50")
        model.free()
        return {}
    _record(model,"G13GlazingV50",rows)
    if not G13RoofV51.apply(model):
        push_error("G13 diagnostic stage failed: G13RoofV51")
        model.free()
        return {}
    _record(model,"G13RoofV51",rows)
    if not G13RoofRailsV52.apply(model):
        push_error("G13 diagnostic stage failed: G13RoofRailsV52")
        model.free()
        return {}
    _record(model,"G13RoofRailsV52",rows)
    if not G13RealismV53.apply(model):
        push_error("G13 diagnostic stage failed: G13RealismV53")
        model.free()
        return {}
    _record(model,"G13RealismV53",rows)
    if not G13RubberV54.apply(model):
        push_error("G13 diagnostic stage failed: G13RubberV54")
        model.free()
        return {}
    _record(model,"G13RubberV54",rows)
    if not G13MicroV55.apply(model):
        push_error("G13 diagnostic stage failed: G13MicroV55")
        model.free()
        return {}
    _record(model,"G13MicroV55",rows)
    if not G13JointV56.apply(model):
        push_error("G13 diagnostic stage failed: G13JointV56")
        model.free()
        return {}
    _record(model,"G13JointV56",rows)
    if not G13VisibleV57.apply(model):
        push_error("G13 diagnostic stage failed: G13VisibleV57")
        model.free()
        return {}
    _record(model,"G13VisibleV57",rows)
    if not G13VisibleV58.apply(model):
        push_error("G13 diagnostic stage failed: G13VisibleV58")
        model.free()
        return {}
    _record(model,"G13VisibleV58",rows)
    if not G13PremiumV59.apply(model):
        push_error("G13 diagnostic stage failed: G13PremiumV59")
        model.free()
        return {}
    _record(model,"G13PremiumV59",rows)
    if not G13TreadV60.apply(model):
        push_error("G13 diagnostic stage failed: G13TreadV60")
        model.free()
        return {}
    _record(model,"G13TreadV60",rows)
    if not G13WheelArmorV61.apply(model):
        push_error("G13 diagnostic stage failed: G13WheelArmorV61")
        model.free()
        return {}
    _record(model,"G13WheelArmorV61",rows)
    if not G13GlassV62.apply(model):
        push_error("G13 diagnostic stage failed: G13GlassV62")
        model.free()
        return {}
    _record(model,"G13GlassV62",rows)
    if not G13FactionV63.apply(model):
        push_error("G13 diagnostic stage failed: G13FactionV63")
        model.free()
        return {}
    _record(model,"G13FactionV63",rows)
    if not G13EdgesV64.apply(model):
        push_error("G13 diagnostic stage failed: G13EdgesV64")
        model.free()
        return {}
    _record(model,"G13EdgesV64",rows)
    if not G13RingV65.apply(model):
        push_error("G13 diagnostic stage failed: G13RingV65")
        model.free()
        return {}
    _record(model,"G13RingV65",rows)
    if not G13MountV66.apply(model):
        push_error("G13 diagnostic stage failed: G13MountV66")
        model.free()
        return {}
    _record(model,"G13MountV66",rows)
    if not G13FeedV67.apply(model):
        push_error("G13 diagnostic stage failed: G13FeedV67")
        model.free()
        return {}
    _record(model,"G13FeedV67",rows)
    if not G13EjectorV68.apply(model):
        push_error("G13 diagnostic stage failed: G13EjectorV68")
        model.free()
        return {}
    _record(model,"G13EjectorV68",rows)
    if not G13MuzzleV69.apply(model):
        push_error("G13 diagnostic stage failed: G13MuzzleV69")
        model.free()
        return {}
    _record(model,"G13MuzzleV69",rows)
    var final:=_measure(model)
    model.free()
    return {"rows":rows,"final":final}

func _check(ok:bool,why:String)->void:
    if not ok:
        errors+=1
        push_error("G13 diagnostic: "+why)

func _run()->void:
    var historical:=0
    var matches:=0
    for faction in range(8):
        var traced:=_trace(faction)
        if traced.is_empty():
            _check(false,"trace exists")
            continue
        var previous:Dictionary={}
        var first_cab:=""
        var first_turret:=""
        var after_v11:=false
        for row:Dictionary in traced["rows"]:
            if row["stage"]=="G13BodyFinishV11":
                after_v11=true
                _check(_cab_ok(row) and _turret_ok(row),"historical V11 envelope holds")
                if _cab_ok(row) and _turret_ok(row):
                    historical+=1
            if after_v11 and first_cab.is_empty() and not _cab_ok(row):
                first_cab=row["stage"]
            if after_v11 and first_turret.is_empty() and not _turret_ok(row):
                first_turret=row["stage"]
            if previous.is_empty() or row["cab"]!=previous["cab"] or row["turret"]!=previous["turret"] or row["stage"]=="G13BodyFinishV11":
                print("G13_ENVELOPE_STAGE ",JSON.stringify({"faction":faction,"stage":row["stage"],"cab":str(row["cab"]),"turret":str(row["turret"]),"legacy_cab_ok":_cab_ok(row),"legacy_turret_ok":_turret_ok(row)}))
            previous=row
        var actual:=Models.build("aa_mobile",faction,true,13)
        if actual==null:
            _check(false,"actual current hero exists")
            continue
        var current:=_measure(actual)
        var final:Dictionary=traced["final"]
        var same:bool=not current.is_empty() and current==final
        _check(same,"traced final equals real factory")
        if same:
            matches+=1
        print("G13_ENVELOPE_FINAL ",JSON.stringify({"faction":faction,"first_cab_violation":first_cab,"first_turret_violation":first_turret,"actual_cab":str(current.get("cab")),"actual_turret":str(current.get("turret")),"trace_matches_factory":same}))
        actual.free()
    _check(historical==8 and matches==8,"all eight historical and final snapshots")
    if errors==0:
        print("PASS G13 V11 envelope stage diagnostic: eight historical envelopes and eight exact factory comparisons; not final art approval")
    quit(1 if errors>0 else 0)
