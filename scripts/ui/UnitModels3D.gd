extends RefCounted
class_name TarvokaUnitModels3D

# First actual editable 3D geometry for TARVOKA. These eight models are native
# Godot MeshInstance3D trees, NOT SVG sprites or AI-rendered concept images.
# Tuned to existing approved category silhouettes; no tactical stats live here.
const ROLES := ["line","scout","apc","tank","mlrs","attack_heli","fighter","destroyer","aa_mobile","mobile_aa","ew_mobile","logistics_mobile","infantry_urban","infantry_defense","infantry_antitank","infantry_engineer","infantry_sniper","infantry_logistic","infantry_medic","infantry_commando","uav_recon","fpv","patrol","bomber","missile_boat","submarine","ucav","transport_heli","loitering"]
const VisualStyle = preload("res://scripts/ui/VisualStyle.gd")
const A08Art = preload("res://scripts/ui/A08BomberV1.gd")
static var A08Production: GDScript:
    get:
        if A08Production == null:
            A08Production = load("res://scripts/ui/A08ProductionArt.gd")
        return A08Production
const M02Art = preload("res://scripts/ui/M02MissileBoatV1.gd")
const M06Art = preload("res://scripts/ui/M06SubmarineV1.gd")
const A04Art = preload("res://scripts/ui/A04CombatDroneV1.gd")
const A06Transport = preload("res://scripts/ui/A06TransportHelicopterV1.gd")
const A03Art = preload("res://scripts/ui/A03LoiteringArtV1.gd")
const TankSurface = preload("res://scripts/ui/TankSurface3D.gd")
const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")
const TankDamage = preload("res://scripts/ui/TankDamage3D.gd")
static var BastionDamage: GDScript:
    get:
        if BastionDamage == null:
            BastionDamage = load("res://scripts/ui/BastionDamage3D.gd")
        return BastionDamage
const BastionRig = preload("res://scripts/ui/BastionVisualRig3D.gd")
const G11Art = preload("res://scripts/ui/G11Art3D.gd")
const G11Rig = preload("res://scripts/ui/G11VisualRig3D.gd")
const G11Mobile = preload("res://scripts/ui/G11MobileLOD.gd")
const G13AA = preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const G15EW = preload("res://scripts/ui/G15ElectronicWarfareV1.gd")
const InfantryFamily = preload("res://scripts/ui/InfantryFamilyV1.gd")
const InfantryFinishV2 = preload("res://scripts/ui/InfantrySculptFinishV2.gd")
const GuardGripReview = preload("res://scripts/ui/InfantryGuardGripReview.gd")
static var InfantryVariantsV4: GDScript:
    get:
        if InfantryVariantsV4 == null:
            InfantryVariantsV4 = load("res://scripts/ui/InfantryVariantsV4.gd")
        return InfantryVariantsV4
# Isolated art-review route. The shipped tactical models remain unchanged.
static var MedicStudioSculpt: GDScript:
    get:
        if MedicStudioSculpt == null:
            MedicStudioSculpt = load("res://scripts/ui/MedicStudioSculptReview.gd")
        return MedicStudioSculpt
static var MedicStudioKit: GDScript:
    get:
        if MedicStudioKit == null:
            MedicStudioKit = load("res://scripts/ui/MedicStudioKitReview.gd")
        return MedicStudioKit
static var LogisticStudioPack: GDScript:
    get:
        if LogisticStudioPack == null:
            LogisticStudioPack = load("res://scripts/ui/LogisticStudioPackReview.gd")
        return LogisticStudioPack
const MEDIC_STUDIO_PREVIEW := "tarvoka_medic_studio_preview_v74"
const LOGISTIC_STUDIO_PREVIEW := "tarvoka_logistic_studio_preview_v94"
static var SniperStudioSculpt: GDScript:
    get:
        if SniperStudioSculpt == null:
            SniperStudioSculpt = load("res://scripts/ui/SniperStudioSculptReview.gd")
        return SniperStudioSculpt
static var SniperStudioKit: GDScript:
    get:
        if SniperStudioKit == null:
            SniperStudioKit = load("res://scripts/ui/SniperStudioKitReview.gd")
        return SniperStudioKit
const SNIPER_STUDIO_PREVIEW := "tarvoka_sniper_studio_preview_v97"
static var InfantryEngineerV5: GDScript:
    get:
        if InfantryEngineerV5 == null:
            InfantryEngineerV5 = load("res://scripts/ui/InfantryEngineerSilhouetteV5.gd")
        return InfantryEngineerV5
const InfantryEngineerV6 = preload("res://scripts/ui/InfantryEngineerFinishV6.gd")
static var InfantryEngineerV7: GDScript:
    get:
        if InfantryEngineerV7 == null:
            InfantryEngineerV7 = load("res://scripts/ui/InfantryEngineerCompletenessV7.gd")
        return InfantryEngineerV7
static var InfantryEngineerV8: GDScript:
    get:
        if InfantryEngineerV8 == null:
            InfantryEngineerV8 = load("res://scripts/ui/InfantryEngineerPremiumV8.gd")
        return InfantryEngineerV8
const InfantryEngineerV9 = preload("res://scripts/ui/InfantryEngineerFinishV9.gd")
static var InfantryEngineerV10: GDScript:
    get:
        if InfantryEngineerV10 == null:
            InfantryEngineerV10 = load("res://scripts/ui/InfantryEngineerAnatomyV10.gd")
        return InfantryEngineerV10
static var InfantryEngineerV11: GDScript:
    get:
        if InfantryEngineerV11 == null:
            InfantryEngineerV11 = load("res://scripts/ui/InfantryEngineerMechanicsV11.gd")
        return InfantryEngineerV11
static var InfantryEngineerV12: GDScript:
    get:
        if InfantryEngineerV12 == null:
            InfantryEngineerV12 = load("res://scripts/ui/InfantryEngineerDorsalV12.gd")
        return InfantryEngineerV12
static var InfantryEngineerV13: GDScript:
    get:
        if InfantryEngineerV13 == null:
            InfantryEngineerV13 = load("res://scripts/ui/InfantryEngineerSmoothV13.gd")
        return InfantryEngineerV13
static var InfantryEngineerV14: GDScript:
    get:
        if InfantryEngineerV14 == null:
            InfantryEngineerV14 = load("res://scripts/ui/InfantryEngineerContourV14.gd")
        return InfantryEngineerV14
static var InfantryEngineerV15: GDScript:
    get:
        if InfantryEngineerV15 == null:
            InfantryEngineerV15 = load("res://scripts/ui/InfantryEngineerGearV15.gd")
        return InfantryEngineerV15
static var InfantryEngineerV16: GDScript:
    get:
        if InfantryEngineerV16 == null:
            InfantryEngineerV16 = load("res://scripts/ui/InfantryEngineerSilhouetteV16.gd")
        return InfantryEngineerV16
const InfantryEngineerV17 = preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")
static var EngineerLod8Accessory: GDScript:
    get:
        if EngineerLod8Accessory == null:
            EngineerLod8Accessory = load("res://scripts/ui/InfantryEngineerLod8AccessoryReview.gd")
        return EngineerLod8Accessory
const G16LogisticsV1 = preload("res://scripts/ui/G16ArmoredLogisticsV1.gd")
const G16ExteriorV2 = preload("res://scripts/ui/G16LogisticsExteriorV2.gd")
const G16MechanicsV3 = preload("res://scripts/ui/G16LogisticsMechanicsDamageV3.gd")
const G16SculptV4 = preload("res://scripts/ui/G16LogisticsSculptDamageV4.gd")
const G16MaterialsV5 = preload("res://scripts/ui/G16PremiumMaterialsDamageV5.gd")
const G16ServiceV6 = preload("res://scripts/ui/G16DeployableSupplyHardwareV6.gd")
const A01Recon = preload("res://scripts/ui/A01ReconDroneV1.gd")
const A02Art = preload("res://scripts/ui/A02FpvArtV1.gd")
static var A01Finish: GDScript:
    get:
        if A01Finish == null:
            A01Finish = load("res://scripts/ui/A01ReconFinishV2.gd")
        return A01Finish
static var A01HardwareV3: GDScript:
    get:
        if A01HardwareV3 == null:
            A01HardwareV3 = load("res://scripts/ui/A01ReconFinishV3.gd")
        return A01HardwareV3
static var A01AirfoilV4: GDScript:
    get:
        if A01AirfoilV4 == null:
            A01AirfoilV4 = load("res://scripts/ui/A01ReconAirfoilV4.gd")
        return A01AirfoilV4
static var A01TailV5: GDScript:
    get:
        if A01TailV5 == null:
            A01TailV5 = load("res://scripts/ui/A01ReconTailV5.gd")
        return A01TailV5
static var A01DamageV6: GDScript:
    get:
        if A01DamageV6 == null:
            A01DamageV6 = load("res://scripts/ui/A01ReconDamageV6.gd")
        return A01DamageV6
static var A01WingletV8: GDScript:
    get:
        if A01WingletV8 == null:
            A01WingletV8 = load("res://scripts/ui/A01ReconWingletV8.gd")
        return A01WingletV8
static var A01WingletV9: GDScript:
    get:
        if A01WingletV9 == null:
            A01WingletV9 = load("res://scripts/ui/A01ReconWingletV9.gd")
        return A01WingletV9
static var A01NoseOpticsV10: GDScript:
    get:
        if A01NoseOpticsV10 == null:
            A01NoseOpticsV10 = load("res://scripts/ui/A01ReconNoseOpticsV10.gd")
        return A01NoseOpticsV10
static var A01AirframeV11: GDScript:
    get:
        if A01AirframeV11 == null:
            A01AirframeV11 = load("res://scripts/ui/A01ReconAirframeV11.gd")
        return A01AirframeV11
static var A01WingRootV12: GDScript:
    get:
        if A01WingRootV12 == null:
            A01WingRootV12 = load("res://scripts/ui/A01ReconWingRootV12.gd")
        return A01WingRootV12
static var A01TailOpticsV13: GDScript:
    get:
        if A01TailOpticsV13 == null:
            A01TailOpticsV13 = load("res://scripts/ui/A01ReconTailOpticsV13.gd")
        return A01TailOpticsV13
static var A01DamageFinishV14: GDScript:
    get:
        if A01DamageFinishV14 == null:
            A01DamageFinishV14 = load("res://scripts/ui/A01ReconDamageFinishV14.gd")
        return A01DamageFinishV14
static var G15SculptV2: GDScript:
    get:
        if G15SculptV2 == null:
            G15SculptV2 = load("res://scripts/ui/G15ChassisAndMastFinishV2.gd")
        return G15SculptV2
static var G15ShellV3: GDScript:
    get:
        if G15ShellV3 == null:
            G15ShellV3 = load("res://scripts/ui/G15ShelterCabFinishV3.gd")
        return G15ShellV3
const G15AntennaV4 = preload("res://scripts/ui/G15AntennaMechanicsV4.gd")
const G15FinishDamageV5 = preload("res://scripts/ui/G15AntennaFinishDamageV5.gd")
static var G15ExteriorV6: GDScript:
    get:
        if G15ExteriorV6 == null:
            G15ExteriorV6 = load("res://scripts/ui/G15ArmoredExteriorV6.gd")
        return G15ExteriorV6
static var G15MechanicalV7: GDScript:
    get:
        if G15MechanicalV7 == null:
            G15MechanicalV7 = load("res://scripts/ui/G15MechanicalExteriorV7.gd")
        return G15MechanicalV7
static var G15ContinuityV8: GDScript:
    get:
        if G15ContinuityV8 == null:
            G15ContinuityV8 = load("res://scripts/ui/G15ContinuitySuspensionV8.gd")
        return G15ContinuityV8
static var G15SurfaceV9: GDScript:
    get:
        if G15SurfaceV9 == null:
            G15SurfaceV9 = load("res://scripts/ui/G15ProductionSurfaceV9.gd")
        return G15SurfaceV9
static var G15OpticalV10: GDScript:
    get:
        if G15OpticalV10 == null:
            G15OpticalV10 = load("res://scripts/ui/G15OpticalGlazingV10.gd")
        return G15OpticalV10
static var G15DetailV11: GDScript:
    get:
        if G15DetailV11 == null:
            G15DetailV11 = load("res://scripts/ui/G15Detail360V11.gd")
        return G15DetailV11
static var G13DetailV2: GDScript:
    get:
        if G13DetailV2 == null:
            G13DetailV2 = load("res://scripts/ui/G13DetailV2.gd")
        return G13DetailV2
static var G13UndercarriageV6: GDScript:
    get:
        if G13UndercarriageV6 == null:
            G13UndercarriageV6 = load("res://scripts/ui/G13UndercarriageV6.gd")
        return G13UndercarriageV6
static var G13SurfaceV8: GDScript:
    get:
        if G13SurfaceV8 == null:
            G13SurfaceV8 = load("res://scripts/ui/G13SurfaceFinishV8.gd")
        return G13SurfaceV8
static var G13SilhouetteV10: GDScript:
    get:
        if G13SilhouetteV10 == null:
            G13SilhouetteV10 = load("res://scripts/ui/G13SilhouetteV10.gd")
        return G13SilhouetteV10
static var G13CabRearV11: GDScript:
    get:
        if G13CabRearV11 == null:
            G13CabRearV11 = load("res://scripts/ui/G13CabRearFinishV11.gd")
        return G13CabRearV11
static var G13BodyFinishV11: GDScript:
    get:
        if G13BodyFinishV11 == null:
            G13BodyFinishV11 = load("res://scripts/ui/G13BodyFinishV11.gd")
        return G13BodyFinishV11
static var G13MechanicalV12: GDScript:
    get:
        if G13MechanicalV12 == null:
            G13MechanicalV12 = load("res://scripts/ui/G13MechanicalFinishV12.gd")
        return G13MechanicalV12
static var G13SurfaceV13: GDScript:
    get:
        if G13SurfaceV13 == null:
            G13SurfaceV13 = load("res://scripts/ui/G13SurfaceFinishV13.gd")
        return G13SurfaceV13
static var G13SensorsV14: GDScript:
    get:
        if G13SensorsV14 == null:
            G13SensorsV14 = load("res://scripts/ui/G13SensorSculptV14.gd")
        return G13SensorsV14
static var G13TurretV15: GDScript:
    get:
        if G13TurretV15 == null:
            G13TurretV15 = load("res://scripts/ui/G13TurretFinishV15.gd")
        return G13TurretV15
static var G13BatchesV16: GDScript:
    get:
        if G13BatchesV16 == null:
            G13BatchesV16 = load("res://scripts/ui/G13StaticBatchV16.gd")
        return G13BatchesV16
static var G13CannonV18: GDScript:
    get:
        if G13CannonV18 == null:
            G13CannonV18 = load("res://scripts/ui/G13AutocannonSculptV18.gd")
        return G13CannonV18
static var G13JointV19: GDScript:
    get:
        if G13JointV19 == null:
            G13JointV19 = load("res://scripts/ui/G13GunTrunnionV19.gd")
        return G13JointV19
static var G13ArmorV20: GDScript:
    get:
        if G13ArmorV20 == null:
            G13ArmorV20 = load("res://scripts/ui/G13TurretArmorV20.gd")
        return G13ArmorV20
static var G13SidesV21: GDScript:
    get:
        if G13SidesV21 == null:
            G13SidesV21 = load("res://scripts/ui/G13SideArmorV21.gd")
        return G13SidesV21
static var G13UndersideV22: GDScript:
    get:
        if G13UndersideV22 == null:
            G13UndersideV22 = load("res://scripts/ui/G13UnderbodyAuditV22.gd")
        return G13UndersideV22
static var G13FrontV23: GDScript:
    get:
        if G13FrontV23 == null:
            G13FrontV23 = load("res://scripts/ui/G13FrontLightingV23.gd")
        return G13FrontV23
static var G13IntakeV24: GDScript:
    get:
        if G13IntakeV24 == null:
            G13IntakeV24 = load("res://scripts/ui/G13ArmoredIntakeV24.gd")
        return G13IntakeV24
static var G13TacticalV25: GDScript:
    get:
        if G13TacticalV25 == null:
            G13TacticalV25 = load("res://scripts/ui/G13TacticalSilhouetteV25.gd")
        return G13TacticalV25
static var G13ArmorV26: GDScript:
    get:
        if G13ArmorV26 == null:
            G13ArmorV26 = load("res://scripts/ui/G13TacticalArmorV26.gd")
        return G13ArmorV26
static var G13RadarV27: GDScript:
    get:
        if G13RadarV27 == null:
            G13RadarV27 = load("res://scripts/ui/G13ElevatedRadarV27.gd")
        return G13RadarV27
static var G13DeckV28: GDScript:
    get:
        if G13DeckV28 == null:
            G13DeckV28 = load("res://scripts/ui/G13RadarDeckMountV28.gd")
        return G13DeckV28
static var G13FoldV29: GDScript:
    get:
        if G13FoldV29 == null:
            G13FoldV29 = load("res://scripts/ui/G13FoldingRadarV29.gd")
        return G13FoldV29
static var G13StowageV30: GDScript:
    get:
        if G13StowageV30 == null:
            G13StowageV30 = load("res://scripts/ui/G13RadarStowageV30.gd")
        return G13StowageV30
static var G13GunMountV31: GDScript:
    get:
        if G13GunMountV31 == null:
            G13GunMountV31 = load("res://scripts/ui/G13GunMountFinishV31.gd")
        return G13GunMountV31
static var G13FactionV32: GDScript:
    get:
        if G13FactionV32 == null:
            G13FactionV32 = load("res://scripts/ui/G13FactionMountFinishV32.gd")
        return G13FactionV32
static var G13ChassisV33: GDScript:
    get:
        if G13ChassisV33 == null:
            G13ChassisV33 = load("res://scripts/ui/G13ChassisFinishV33.gd")
        return G13ChassisV33
static var G13ClosureV34: GDScript:
    get:
        if G13ClosureV34 == null:
            G13ClosureV34 = load("res://scripts/ui/G13BodyClosureV34.gd")
        return G13ClosureV34
static var G13RearV35: GDScript:
    get:
        if G13RearV35 == null:
            G13RearV35 = load("res://scripts/ui/G13RearServiceFinishV35.gd")
        return G13RearV35
static var G13ProportionsV36: GDScript:
    get:
        if G13ProportionsV36 == null:
            G13ProportionsV36 = load("res://scripts/ui/G13ProportionFinishV36.gd")
        return G13ProportionsV36
static var G13RoofRadarV37: GDScript:
    get:
        if G13RoofRadarV37 == null:
            G13RoofRadarV37 = load("res://scripts/ui/G13RoofRadarFinishV37.gd")
        return G13RoofRadarV37
static var G13JoineryV38: GDScript:
    get:
        if G13JoineryV38 == null:
            G13JoineryV38 = load("res://scripts/ui/G13BodyJoineryV38.gd")
        return G13JoineryV38
static var G13UndersealV39: GDScript:
    get:
        if G13UndersealV39 == null:
            G13UndersealV39 = load("res://scripts/ui/G13UndersealFinishV39.gd")
        return G13UndersealV39
static var G13SilhouetteV40: GDScript:
    get:
        if G13SilhouetteV40 == null:
            G13SilhouetteV40 = load("res://scripts/ui/G13SilhouetteFinishV40.gd")
        return G13SilhouetteV40
static var G13ContourV41: GDScript:
    get:
        if G13ContourV41 == null:
            G13ContourV41 = load("res://scripts/ui/G13ContourPolishV41.gd")
        return G13ContourV41
static var G13ArcEndsV42: GDScript:
    get:
        if G13ArcEndsV42 == null:
            G13ArcEndsV42 = load("res://scripts/ui/G13ArcTerminationV42.gd")
        return G13ArcEndsV42
static var G13ExteriorV44: GDScript:
    get:
        if G13ExteriorV44 == null:
            G13ExteriorV44 = load("res://scripts/ui/G13ExteriorFinishV44.gd")
        return G13ExteriorV44
static var G13CabV45: GDScript:
    get:
        if G13CabV45 == null:
            G13CabV45 = load("res://scripts/ui/G13CabServiceFinishV45.gd")
        return G13CabV45
static var G13WheelV46: GDScript:
    get:
        if G13WheelV46 == null:
            G13WheelV46 = load("res://scripts/ui/G13WheelMachiningV46.gd")
        return G13WheelV46
static var G13SurfaceV47: GDScript:
    get:
        if G13SurfaceV47 == null:
            G13SurfaceV47 = load("res://scripts/ui/G13MaterialFinishV47.gd")
        return G13SurfaceV47
static var G13SculptV48: GDScript:
    get:
        if G13SculptV48 == null:
            G13SculptV48 = load("res://scripts/ui/G13SculptFinishV48.gd")
        return G13SculptV48
static var G13SeamsV49: GDScript:
    get:
        if G13SeamsV49 == null:
            G13SeamsV49 = load("res://scripts/ui/G13SeamlessSilhouetteV49.gd")
        return G13SeamsV49
static var G13GlazingV50: GDScript:
    get:
        if G13GlazingV50 == null:
            G13GlazingV50 = load("res://scripts/ui/G13GlazingFitV50.gd")
        return G13GlazingV50
static var G13RoofV51: GDScript:
    get:
        if G13RoofV51 == null:
            G13RoofV51 = load("res://scripts/ui/G13CabRoofIntegrationV51.gd")
        return G13RoofV51
static var G13RoofRailsV52: GDScript:
    get:
        if G13RoofRailsV52 == null:
            G13RoofRailsV52 = load("res://scripts/ui/G13RoofShoulderFitV52.gd")
        return G13RoofRailsV52
static var G13RealismV53: GDScript:
    get:
        if G13RealismV53 == null:
            G13RealismV53 = load("res://scripts/ui/G13MaterialRealismV53.gd")
        return G13RealismV53
static var G13RubberV54: GDScript:
    get:
        if G13RubberV54 == null:
            G13RubberV54 = load("res://scripts/ui/G13RubberSculptV54.gd")
        return G13RubberV54
static var G13MicroV55: GDScript:
    get:
        if G13MicroV55 == null:
            G13MicroV55 = load("res://scripts/ui/G13ExteriorMicrofinishV55.gd")
        return G13MicroV55
static var G13JointV56: GDScript:
    get:
        if G13JointV56 == null:
            G13JointV56 = load("res://scripts/ui/G13MechanicalJointFinishV56.gd")
        return G13JointV56
static var G13VisibleV57: GDScript:
    get:
        if G13VisibleV57 == null:
            G13VisibleV57 = load("res://scripts/ui/G13TacticalMountReadabilityV57.gd")
        return G13VisibleV57
static var G13VisibleV58: GDScript:
    get:
        if G13VisibleV58 == null:
            G13VisibleV58 = load("res://scripts/ui/G13IsometricMechanicalFinishV58.gd")
        return G13VisibleV58
static var G13PremiumV59: GDScript:
    get:
        if G13PremiumV59 == null:
            G13PremiumV59 = load("res://scripts/ui/G13PremiumSurfaceV59.gd")
        return G13PremiumV59
static var G13TreadV60: GDScript:
    get:
        if G13TreadV60 == null:
            G13TreadV60 = load("res://scripts/ui/G13ContinuousTreadV60.gd")
        return G13TreadV60
static var G13WheelArmorV61: GDScript:
    get:
        if G13WheelArmorV61 == null:
            G13WheelArmorV61 = load("res://scripts/ui/G13ProductionWheelArmorV61.gd")
        return G13WheelArmorV61
static var G13GlassV62: GDScript:
    get:
        if G13GlassV62 == null:
            G13GlassV62 = load("res://scripts/ui/G13OpticalGlazingV62.gd")
        return G13GlassV62
static var G13FactionV63: GDScript:
    get:
        if G13FactionV63 == null:
            G13FactionV63 = load("res://scripts/ui/G13FactionReadabilityV63.gd")
        return G13FactionV63
static var G13EdgesV64: GDScript:
    get:
        if G13EdgesV64 == null:
            G13EdgesV64 = load("res://scripts/ui/G13ArmorEdgeFinishV64.gd")
        return G13EdgesV64
static var G13RingV65: GDScript:
    get:
        if G13RingV65 == null:
            G13RingV65 = load("res://scripts/ui/G13TurretRingFinishV65.gd")
        return G13RingV65
static var G13MountV66: GDScript:
    get:
        if G13MountV66 == null:
            G13MountV66 = load("res://scripts/ui/G13CannonMountFinishV66.gd")
        return G13MountV66
static var G13FeedV67: GDScript:
    get:
        if G13FeedV67 == null:
            G13FeedV67 = load("res://scripts/ui/G13BreechFeedFinishV67.gd")
        return G13FeedV67
static var G13EjectorV68: GDScript:
    get:
        if G13EjectorV68 == null:
            G13EjectorV68 = load("res://scripts/ui/G13EjectionMechanicsV68.gd")
        return G13EjectorV68
static var G13MuzzleV69: GDScript:
    get:
        if G13MuzzleV69 == null:
            G13MuzzleV69 = load("res://scripts/ui/G13MuzzleMountFinishV69.gd")
        return G13MuzzleV69
const G13LODPolicyV17 = preload("res://scripts/ui/G13LODPolicyV17.gd")
const AttackHelicopterV1 = preload("res://scripts/ui/AttackHelicopterV1.gd")
static var AttackHelicopterCabinV2: GDScript:
    get:
        if AttackHelicopterCabinV2 == null:
            AttackHelicopterCabinV2 = load("res://scripts/ui/AttackHelicopterCabinV2.gd")
        return AttackHelicopterCabinV2
static var AttackHelicopterRotorV3: GDScript:
    get:
        if AttackHelicopterRotorV3 == null:
            AttackHelicopterRotorV3 = load("res://scripts/ui/AttackHelicopterRotorV3.gd")
        return AttackHelicopterRotorV3
static var AttackHelicopterEnginesV4: GDScript:
    get:
        if AttackHelicopterEnginesV4 == null:
            AttackHelicopterEnginesV4 = load("res://scripts/ui/AttackHelicopterEnginesV4.gd")
        return AttackHelicopterEnginesV4
static var AttackHelicopterLandingV5: GDScript:
    get:
        if AttackHelicopterLandingV5 == null:
            AttackHelicopterLandingV5 = load("res://scripts/ui/AttackHelicopterLandingV5.gd")
        return AttackHelicopterLandingV5
static var AttackHelicopterLandingFinishV6: GDScript:
    get:
        if AttackHelicopterLandingFinishV6 == null:
            AttackHelicopterLandingFinishV6 = load("res://scripts/ui/AttackHelicopterLandingFinishV6.gd")
        return AttackHelicopterLandingFinishV6
static var AttackHelicopterReadabilityV7: GDScript:
    get:
        if AttackHelicopterReadabilityV7 == null:
            AttackHelicopterReadabilityV7 = load("res://scripts/ui/AttackHelicopterReadabilityV7.gd")
        return AttackHelicopterReadabilityV7
static var AttackHelicopterSilhouetteV8: GDScript:
    get:
        if AttackHelicopterSilhouetteV8 == null:
            AttackHelicopterSilhouetteV8 = load("res://scripts/ui/AttackHelicopterSilhouetteV8.gd")
        return AttackHelicopterSilhouetteV8
static var AttackHelicopterFinishV10: GDScript:
    get:
        if AttackHelicopterFinishV10 == null:
            AttackHelicopterFinishV10 = load("res://scripts/ui/AttackHelicopterFinishV10.gd")
        return AttackHelicopterFinishV10
static var AttackHelicopterTailV11: GDScript:
    get:
        if AttackHelicopterTailV11 == null:
            AttackHelicopterTailV11 = load("res://scripts/ui/AttackHelicopterTailV11.gd")
        return AttackHelicopterTailV11
static var AttackHelicopterNoseV12: GDScript:
    get:
        if AttackHelicopterNoseV12 == null:
            AttackHelicopterNoseV12 = load("res://scripts/ui/AttackHelicopterNoseV12.gd")
        return AttackHelicopterNoseV12
static var AttackHelicopterDamageV13: GDScript:
    get:
        if AttackHelicopterDamageV13 == null:
            AttackHelicopterDamageV13 = load("res://scripts/ui/AttackHelicopterDamageV13.gd")
        return AttackHelicopterDamageV13
static var AttackHelicopterFactionV14: GDScript:
    get:
        if AttackHelicopterFactionV14 == null:
            AttackHelicopterFactionV14 = load("res://scripts/ui/AttackHelicopterFactionV14.gd")
        return AttackHelicopterFactionV14
static var AttackHelicopterCombatFXV14: GDScript:
    get:
        if AttackHelicopterCombatFXV14 == null:
            AttackHelicopterCombatFXV14 = load("res://scripts/ui/AttackHelicopterCombatFXV14.gd")
        return AttackHelicopterCombatFXV14
static var AttackHelicopterRotorMountV145: GDScript:
    get:
        if AttackHelicopterRotorMountV145 == null:
            AttackHelicopterRotorMountV145 = load("res://scripts/ui/AttackHelicopterRotorMountV145.gd")
        return AttackHelicopterRotorMountV145
static var AttackHelicopterRotorDampersV146: GDScript:
    get:
        if AttackHelicopterRotorDampersV146 == null:
            AttackHelicopterRotorDampersV146 = load("res://scripts/ui/AttackHelicopterRotorDampersV146.gd")
        return AttackHelicopterRotorDampersV146
static var AttackHelicopterDamperFinishV147: GDScript:
    get:
        if AttackHelicopterDamperFinishV147 == null:
            AttackHelicopterDamperFinishV147 = load("res://scripts/ui/AttackHelicopterDamperFinishV147.gd")
        return AttackHelicopterDamperFinishV147
static var AttackHelicopterPitchHingesV148: GDScript:
    get:
        if AttackHelicopterPitchHingesV148 == null:
            AttackHelicopterPitchHingesV148 = load("res://scripts/ui/AttackHelicopterPitchHingesV148.gd")
        return AttackHelicopterPitchHingesV148
static var AttackHelicopterRotorAnchorsV149: GDScript:
    get:
        if AttackHelicopterRotorAnchorsV149 == null:
            AttackHelicopterRotorAnchorsV149 = load("res://scripts/ui/AttackHelicopterRotorAnchorsV149.gd")
        return AttackHelicopterRotorAnchorsV149
static var AttackHelicopterRotorContactV1410: GDScript:
    get:
        if AttackHelicopterRotorContactV1410 == null:
            AttackHelicopterRotorContactV1410 = load("res://scripts/ui/AttackHelicopterRotorContactV1410.gd")
        return AttackHelicopterRotorContactV1410
static var AttackHelicopterBladeRootsV1411: GDScript:
    get:
        if AttackHelicopterBladeRootsV1411 == null:
            AttackHelicopterBladeRootsV1411 = load("res://scripts/ui/AttackHelicopterBladeRootsV1411.gd")
        return AttackHelicopterBladeRootsV1411
static var AttackHelicopterBladeSeamV1412: GDScript:
    get:
        if AttackHelicopterBladeSeamV1412 == null:
            AttackHelicopterBladeSeamV1412 = load("res://scripts/ui/AttackHelicopterBladeSeamV1412.gd")
        return AttackHelicopterBladeSeamV1412
static var AttackHelicopterHubCrownV1413: GDScript:
    get:
        if AttackHelicopterHubCrownV1413 == null:
            AttackHelicopterHubCrownV1413 = load("res://scripts/ui/AttackHelicopterHubCrownV1413.gd")
        return AttackHelicopterHubCrownV1413
static var AttackHelicopterHubWreckV1414: GDScript:
    get:
        if AttackHelicopterHubWreckV1414 == null:
            AttackHelicopterHubWreckV1414 = load("res://scripts/ui/AttackHelicopterHubWreckV1414.gd")
        return AttackHelicopterHubWreckV1414
static var AttackHelicopterHubCutFinishV1415: GDScript:
    get:
        if AttackHelicopterHubCutFinishV1415 == null:
            AttackHelicopterHubCutFinishV1415 = load("res://scripts/ui/AttackHelicopterHubCutFinishV1415.gd")
        return AttackHelicopterHubCutFinishV1415
# Original production P06 sculpt: V1 sealed troop bay, V2 sculpted armored
# running gear, V3 wear/damage and V5 integrated roof/optical finish.
static var APCArtV1: GDScript:
    get:
        if APCArtV1 == null:
            APCArtV1 = load("res://scripts/ui/APCArtV1.gd")
        return APCArtV1
static var APCArmorV2: GDScript:
    get:
        if APCArmorV2 == null:
            APCArmorV2 = load("res://scripts/ui/APCArmorV2.gd")
        return APCArmorV2
static var APCFinishV3: GDScript:
    get:
        if APCFinishV3 == null:
            APCFinishV3 = load("res://scripts/ui/APCFinishV3.gd")
        return APCFinishV3
static var APCDetailV5: GDScript:
    get:
        if APCDetailV5 == null:
            APCDetailV5 = load("res://scripts/ui/APCDetailV5.gd")
        return APCDetailV5
static var APCFinishV6: GDScript:
    get:
        if APCFinishV6 == null:
            APCFinishV6 = load("res://scripts/ui/APCFinishV6.gd")
        return APCFinishV6
static var APCMachineGunV7: GDScript:
    get:
        if APCMachineGunV7 == null:
            APCMachineGunV7 = load("res://scripts/ui/APCMachineGunV7.gd")
        return APCMachineGunV7
static var APCDamageV7: GDScript:
    get:
        if APCDamageV7 == null:
            APCDamageV7 = load("res://scripts/ui/APCDamageV7.gd")
        return APCDamageV7
static var APCRearDesignV10: GDScript:
    get:
        if APCRearDesignV10 == null:
            APCRearDesignV10 = load("res://scripts/ui/APCRearDesignV10.gd")
        return APCRearDesignV10
static var APCExteriorV11: GDScript:
    get:
        if APCExteriorV11 == null:
            APCExteriorV11 = load("res://scripts/ui/APCExteriorV11.gd")
        return APCExteriorV11
static var APCTurretV12: GDScript:
    get:
        if APCTurretV12 == null:
            APCTurretV12 = load("res://scripts/ui/APCTurretV12.gd")
        return APCTurretV12
static var APCSurfaceV13: GDScript:
    get:
        if APCSurfaceV13 == null:
            APCSurfaceV13 = load("res://scripts/ui/APCSurfaceV13.gd")
        return APCSurfaceV13
static var APCWheelV14: GDScript:
    get:
        if APCWheelV14 == null:
            APCWheelV14 = load("res://scripts/ui/APCWheelV14.gd")
        return APCWheelV14
static var APCUndercarriageV15: GDScript:
    get:
        if APCUndercarriageV15 == null:
            APCUndercarriageV15 = load("res://scripts/ui/APCUndercarriageV15.gd")
        return APCUndercarriageV15
static var APCJointFinishV16: GDScript:
    get:
        if APCJointFinishV16 == null:
            APCJointFinishV16 = load("res://scripts/ui/APCJointFinishV16.gd")
        return APCJointFinishV16
static var APCContourV17: GDScript:
    get:
        if APCContourV17 == null:
            APCContourV17 = load("res://scripts/ui/APCContourV17.gd")
        return APCContourV17
static var APCWheelwellV18: GDScript:
    get:
        if APCWheelwellV18 == null:
            APCWheelwellV18 = load("res://scripts/ui/APCWheelwellV18.gd")
        return APCWheelwellV18
static var APCUnifiedFlankV19: GDScript:
    get:
        if APCUnifiedFlankV19 == null:
            APCUnifiedFlankV19 = load("res://scripts/ui/APCUnifiedFlankV19.gd")
        return APCUnifiedFlankV19
static var APCMicrodetailV20: GDScript:
    get:
        if APCMicrodetailV20 == null:
            APCMicrodetailV20 = load("res://scripts/ui/APCMicrodetailV20.gd")
        return APCMicrodetailV20
static var APCMaterialFinishV21: GDScript:
    get:
        if APCMaterialFinishV21 == null:
            APCMaterialFinishV21 = load("res://scripts/ui/APCMaterialFinishV21.gd")
        return APCMaterialFinishV21
static var APCWeatherFinishV22: GDScript:
    get:
        if APCWeatherFinishV22 == null:
            APCWeatherFinishV22 = load("res://scripts/ui/APCWeatherFinishV22.gd")
        return APCWeatherFinishV22
static var APCTireFinishV23: GDScript:
    get:
        if APCTireFinishV23 == null:
            APCTireFinishV23 = load("res://scripts/ui/APCTireFinishV23.gd")
        return APCTireFinishV23
static var APCRubberArchV24: GDScript:
    get:
        if APCRubberArchV24 == null:
            APCRubberArchV24 = load("res://scripts/ui/APCRubberArchV24.gd")
        return APCRubberArchV24
const APCClosedTiresV25 = preload("res://scripts/ui/APCClosedTiresV25.gd")
const APCTacticalV8 = preload("res://scripts/ui/APCTacticalLOD8.gd")
static var APCWeaponAudioV8: GDScript:
    get:
        if APCWeaponAudioV8 == null:
            APCWeaponAudioV8 = load("res://scripts/ui/APCWeaponAudioV8.gd")
        return APCWeaponAudioV8
const APCFullRigV1 = preload("res://scripts/ui/APCVisualRigV1.gd")
const TankFinish = preload("res://scripts/ui/TankFinish3D.gd")
const TankProduction = preload("res://scripts/ui/TankProduction3D.gd")
const TankSilhouette = preload("res://scripts/ui/TankSilhouetteV5.gd")
const TankArt = preload("res://scripts/ui/TankArtV6.gd")
const TankHero = preload("res://scripts/ui/TankHeroV7.gd")
const TankProductionV9 = preload("res://scripts/ui/TankProductionV9.gd")
const TankArmorV10 = preload("res://scripts/ui/TankArmorV10.gd")
const TankSilhouetteV11 = preload("res://scripts/ui/TankSilhouetteV11.gd")
const TankArtV12 = preload("res://scripts/ui/TankArtV12.gd")
const TankDetailV13 = preload("res://scripts/ui/TankDetailV13.gd")
const TankDetailV14 = preload("res://scripts/ui/TankDetailV14.gd")
const TankArmorV15 = preload("res://scripts/ui/TankArmorV15.gd")
const TankFinishV16 = preload("res://scripts/ui/TankFinishV16.gd")
const TankFXV17 = preload("res://scripts/ui/TankFXV17.gd")
const TankSculptV18 = preload("res://scripts/ui/TankSculptV18.gd")
const TankSculptV19 = preload("res://scripts/ui/TankSculptV19.gd")
const TankIntegrationV20 = preload("res://scripts/ui/TankIntegrationV20.gd")
const TankFinishV21 = preload("res://scripts/ui/TankFinishV21.gd")
const TankGunV22 = preload("res://scripts/ui/TankGunV22.gd")
const TankFactionV23 = preload("res://scripts/ui/TankFactionV23.gd")
const TankTacticalV24 = preload("res://scripts/ui/TankTacticalV24.gd")
const TankWearV25 = preload("res://scripts/ui/TankWearV25.gd")
const TankFinalTracksV29 = preload("res://scripts/ui/TankFinalTracksV29.gd")
const TankDamagePolishV30 = preload("res://scripts/ui/TankDamagePolishV30.gd")
const TankHitReactionV30 = preload("res://scripts/ui/TankHitReactionV30.gd")
const TankTrackAlignmentV31 = preload("res://scripts/ui/TankTrackAlignmentV31.gd")
const TANK_PAINT_META := "tarvoka_paint_zone"
const TANK_TURRET := "TorretaGiratoria"
const TANK_BARREL_PIVOT := "ElevacionCanon"
# Orthographic visual footprint, shared by in-game sprite captures and
# the inspection viewer. Each value leaves enough room for hull/rotors.
const PREVIEW_FRAME := {
    "line":3.05,"scout":3.05,"infantry_urban":3.05,
    "infantry_defense":3.05,"infantry_antitank":3.15,
    "infantry_engineer":3.05,"infantry_sniper":3.25,
    "infantry_logistic":3.25,"infantry_medic":3.15,
    "infantry_commando":3.15,"apc":3.55,"tank":3.75,
    "mlrs":4.05,"attack_heli":4.60,"fighter":4.65,"destroyer":5.10,
    "aa_mobile":3.85,"mobile_aa":3.85,"ew_mobile":4.45,
    "logistics_mobile":5.0,"uav_recon":3.65,"fpv":2.85,"bomber":5.5,"missile_boat":5.9,"submarine":6.9,"ucav":5.5,"transport_heli":5.6,"loitering":3.9
}

# G13 art-only LOD selection. Public to studio/stress harnesses, not combat.
static func recommend_g13_art_level(camera_distance:float,visible_g13_count:int,
        is_android:bool,inspection:bool=false,previous_art_level:int=8)->int:
    return G13LODPolicyV17.choose(camera_distance,visible_g13_count,
        is_android,inspection,previous_art_level)

static func preview_frame_height(role: String) -> float:
    return float(PREVIEW_FRAME.get(role,4.50))
const STEEL := Color("#788795")
const ARMOR := Color("#a4adb4")
const DARK := Color("#293a47")
const BLACK := Color("#162630")
const GLASS := Color("#6795ae")
const METAL := Color("#d5dce0")
const ACCENT := Color("#e1a94f")
const RUBBER := Color("#222930")
const CLOTH := Color("#8e9588")
const WATER := Color("#568596")

static func supports(role: String) -> bool:
    return role in ROLES

static func production_asset_path(role: String) -> String:
    # Production-ready GLB files replace native blockouts without touching
    # battles, UI, faction rules or the shared rendering cache.
    return "res://assets/units3d/" + role + ".glb" if supports(role) else ""

static func _imported_model(role: String) -> Node3D:
    var path: String = production_asset_path(role)
    if path.is_empty() or not ResourceLoader.exists(path):
        return null
    var packed: PackedScene = load(path) as PackedScene
    if packed == null:
        push_warning("TARVOKA: invalid 3D scene " + path)
        return null
    var imported: Node = packed.instantiate()
    if imported is Node3D:
        imported.name = "Modelo3D_" + role
        return imported as Node3D
    imported.free()
    push_warning("TARVOKA: 3D model root must be Node3D: " + path)
    return null

static func _material(color: Color, metal: float = 0.15) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.metallic = metal
    mat.roughness = 0.64
    return mat

static func _box(parent: Node3D, label: String, pos: Vector3, extent: Vector3,
        color: Color, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var item := MeshInstance3D.new()
    item.name = label
    var mesh := BoxMesh.new()
    mesh.size = extent
    item.mesh = mesh
    item.material_override = _material(color)
    item.position = pos
    item.rotation_degrees = rotation
    parent.add_child(item)
    return item

static func _cylinder(parent: Node3D, label: String, pos: Vector3,
        radius: float, length: float, color: Color,
        rotation: Vector3 = Vector3.ZERO, sides: int = 12) -> MeshInstance3D:
    var item := MeshInstance3D.new()
    item.name = label
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = length
    mesh.radial_segments = maxi(6,sides)
    item.mesh = mesh
    item.material_override = _material(color,0.22)
    item.position = pos
    item.rotation_degrees = rotation
    parent.add_child(item)
    return item

static func _sphere(parent: Node3D, label: String, pos: Vector3,
        extent: Vector3, color: Color) -> MeshInstance3D:
    var item := MeshInstance3D.new()
    item.name = label
    var mesh := SphereMesh.new()
    mesh.radius = 0.5
    mesh.height = 1.0
    mesh.radial_segments = 12
    mesh.rings = 6
    item.mesh = mesh
    item.material_override = _material(color)
    item.position = pos
    item.scale = extent
    parent.add_child(item)
    return item

static func _hull(parent: Node3D, label: String, points: Array,
        faces: Array, color: Color) -> MeshInstance3D:
    # Model-specific tapered hulls: geometric 3D, not a flat photo decal.
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for face in faces:
        for k in range(1,face.size()-1):
            for index in [face[0],face[k],face[k+1]]:
                var point: Vector3 = points[index]
                surface.set_uv(Vector2(point.x*0.34+0.5,point.z*0.30+0.5))
                surface.add_vertex(point)
    surface.generate_normals()
    var item := MeshInstance3D.new()
    item.name = label
    item.mesh = surface.commit()
    item.material_override = _material(color,0.20)
    parent.add_child(item)
    return item

static func _body(parent: Node3D, label: String, half_width: float,
        front: float, rear: float, bottom: float, top: float,
        color: Color) -> void:
    # Beveled octagonal outline around a six-sided solid armored hull.
    var w := half_width
    var a: Array = [
        Vector3(-w,bottom,-front*0.65),Vector3(w,bottom,-front*0.65),
        Vector3(w,bottom,rear*0.82),Vector3(-w,bottom,rear*0.82),
        Vector3(-w*0.82,top,-front),Vector3(w*0.82,top,-front),
        Vector3(w*0.82,top,rear),Vector3(-w*0.82,top,rear)
    ]
    _hull(parent,label,a,[
        [0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],
        [2,6,7,3],[3,7,4,0]],color)

static func _antenna(parent: Node3D, label: String, pos: Vector3,
        height: float) -> void:
    _cylinder(parent,label,pos+Vector3(0,height*0.5,0),
        0.016,height,DARK,Vector3.ZERO,8)
    _sphere(parent,label+"Tip",pos+Vector3(0,height,0),
        Vector3(0.065,0.065,0.065),ACCENT)

static func _tracks(parent: Node3D, half_width: float, length: float,
        wheels: int = 5) -> void:
    for side in [-1,1]:
        var x: float = float(side)*half_width
        _box(parent,"Oruga%s" % side,Vector3(x,0.28,0),
            Vector3(0.33,0.47,length),RUBBER)
        _box(parent,"Costado%s" % side,Vector3(x,0.39,0),
            Vector3(0.39,0.22,length*0.84),DARK)
        for n in range(wheels):
            var z := -length*0.38+(length*0.76*float(n)/float(maxi(1,wheels-1)))
            _cylinder(parent,"Rueda_%s_%d" % [side,n],
                Vector3(x+float(side)*0.20,0.25,z),0.16,0.065,METAL,
                Vector3(0,0,90),10)

static func _wheels(parent: Node3D, axles: int = 3, wheel_radius: float = 0.28) -> void:
    for side in [-1,1]:
        for n in range(axles):
            var z := -0.87+1.75*float(n)/float(maxi(1,axles-1))
            _cylinder(parent,"Neumatico_%s_%d" % [side,n],
                Vector3(float(side)*0.78,wheel_radius,z),
                wheel_radius,0.26,RUBBER,Vector3(0,0,90),14)
            _cylinder(parent,"Llanta_%s_%d" % [side,n],
                Vector3(float(side)*0.93,wheel_radius,z),
                wheel_radius*0.52,0.03,METAL,Vector3(0,0,90),12)

static func _person(root: Node3D, special: bool) -> void:
    var person := Node3D.new()
    person.name = "Infanteria_3D"
    root.add_child(person)
    if special:
        person.rotation_degrees.y = -16.0
    # Each humanoid element is actual shaded 3D material with depth.
    for side in [-1,1]:
        var x: float = float(side)*0.20
        _box(person,"Bota%d" % side,Vector3(x,0.11,-0.13),
            Vector3(0.22,0.21,0.43),BLACK)
        _box(person,"Pierna%d" % side,Vector3(x,0.52,0.02),
            Vector3(0.24,0.72,0.27),CLOTH,
            Vector3(10 if special else 0,0,0))
        _box(person,"Rodillera%d" % side,Vector3(x,0.51,-0.15),
            Vector3(0.21,0.20,0.075),DARK)
        _box(person,"Brazo%d" % side,Vector3(float(side)*0.42,1.40,-0.12),
            Vector3(0.20,0.63,0.23),CLOTH,Vector3(30,0,float(side)*24))
        _box(person,"Hombrera%d" % side,Vector3(float(side)*0.40,1.66,0.0),
            Vector3(0.27,0.17,0.30),STEEL)
        _box(person,"Municion%d" % side,Vector3(float(side)*0.28,1.23,-0.22),
            Vector3(0.16,0.22,0.08),ARMOR)
    _box(person,"TorsoBlindado",Vector3(0,1.43,0),
        Vector3(0.75,0.70,0.40),STEEL)
    _box(person,"Chaleco",Vector3(0,1.42,-0.25),
        Vector3(0.66,0.42,0.15),DARK)
    _box(person,"Mochila",Vector3(0,1.45,0.32),
        Vector3(0.54,0.65,0.27),ARMOR)
    _cylinder(person,"Cuello",Vector3(0,1.89,0),
        0.13,0.17,CLOTH)
    _sphere(person,"Casco",Vector3(0,2.11,0),
        Vector3(0.53,0.48,0.50),STEEL)
    _box(person,"Visor",Vector3(0,2.12,-0.265),
        Vector3(0.44,0.17,0.08),GLASS)
    _box(person,"HombreraIdentificacion",Vector3(-0.43,1.66,-0.02),
        Vector3(0.04,0.12,0.25),ACCENT)
    if special:
        for side in [-1,1]:
            _cylinder(person,"OpticaTermica%d" % side,
                Vector3(float(side)*0.17,2.31,-0.31),
                0.085,0.23,BLACK,Vector3(90,0,0),10)
            _sphere(person,"Sensor%d" % side,
                Vector3(float(side)*0.17,2.31,-0.47),
                Vector3(0.13,0.13,0.06),GLASS)
        _antenna(person,"Radio",Vector3(0.24,1.8,0.32),0.43)
    # Weapon with distinct receiver, long barrel, stock, scope and muzzle.
    var rifle := Node3D.new()
    rifle.name = "FusilTactico"
    person.add_child(rifle)
    rifle.position = Vector3(0.1,1.42,-0.45)
    rifle.rotation_degrees = Vector3(0,12 if special else -8,7)
    _box(rifle,"Receptor",Vector3(0,0,0),
        Vector3(0.58,0.17,0.24),BLACK)
    _box(rifle,"Culata",Vector3(-0.40,-0.025,0),
        Vector3(0.38,0.17,0.18),DARK)
    _cylinder(rifle,"Canon",Vector3(0.54,0,0),
        0.055,0.68,BLACK,Vector3(0,0,90))
    _box(rifle,"Optica",Vector3(0.05,0.14,-0.015),
        Vector3(0.20,0.14,0.13),ARMOR)
    _box(rifle,"Cargador",Vector3(0.02,-0.20,0),
        Vector3(0.16,0.28,0.14),DARK)

static func _apc(root: Node3D) -> void:
    # P06 Bastion v4: native Godot geometry, a distinct 6x6 APC rather than
    # a scaled tank or passenger vehicle. Forward is negative Z.
    # The large hull pieces are complete closed solids; no visible hollow rear.
    var chassis := Node3D.new()
    chassis.name = "Bastion_P06_Casco"
    root.add_child(chassis)
    _body(chassis,"Monocasco6x6",0.78,1.37,1.35,0.55,1.34,STEEL)
    _body(chassis,"SobrecascoInclinado",0.70,1.20,1.22,1.21,1.47,ARMOR)
    _box(chassis,"FrenteGlacis",Vector3(0,0.99,-1.30),
        Vector3(1.20,0.38,0.085),STEEL.darkened(0.09),Vector3(-25,0,0))
    _box(chassis,"Parachoques",Vector3(0,0.48,-1.41),
        Vector3(1.36,0.16,0.15),DARK)
    _box(chassis,"TechoBlindadoSellado",Vector3(0,1.48,0.13),
        Vector3(1.28,0.095,1.99),STEEL.darkened(0.06))
    _box(chassis,"UnionTechoFrontal",Vector3(0,1.48,-0.98),
        Vector3(1.06,0.085,0.22),DARK)
    _box(chassis,"PortonTraseroBlindado",Vector3(0,0.98,1.385),
        Vector3(1.18,0.91,0.11),STEEL.darkened(0.14))
    _box(chassis,"PanelCentralRampa",Vector3(0,0.94,1.454),
        Vector3(0.94,0.66,0.028),ARMOR)
    for side in [-1,1]:
        var sign: float = float(side)
        _box(chassis,"BisagraRampa%s" % side,
            Vector3(sign*0.55,1.37,1.46),
            Vector3(0.12,0.10,0.11),BLACK)
        _box(chassis,"CierreRampa%s" % side,
            Vector3(sign*0.43,0.69,1.48),
            Vector3(0.095,0.16,0.06),DARK)
        _box(chassis,"PeldañoPosterior%s" % side,
            Vector3(sign*0.40,0.42,1.48),
            Vector3(0.33,0.09,0.23),DARK)
        # Each tyre is a real cylinder with a recessed dark sidewall,
        # separate metal hub and visible fixing bolts.
        _box(chassis,"CajaGuardabarros%s" % side,
            Vector3(sign*0.77,0.90,0),
            Vector3(0.19,0.14,2.65),DARK)
        for axle in range(3):
            var z: float = -0.91+float(axle)*0.91
            # Steering pivot holds the entire wheel assembly at the axle,
            # and a nested spin pivot keeps tyre, rim, hub and bolts coherent.
            var steering := Node3D.new()
            steering.name = "DireccionP06_%s_%d" % [side,axle]
            steering.position = Vector3(sign*0.79,0.355,z)
            chassis.add_child(steering)
            var wheel := Node3D.new()
            wheel.name = "GiroRuedaP06_%s_%d" % [side,axle]
            steering.add_child(wheel)
            _cylinder(wheel,"NeumaticoBastion%s_%d" % [side,axle],
                Vector3.ZERO,0.35,0.30,RUBBER,Vector3(0,0,90),20)
            _cylinder(wheel,"PerfilNeumatico%s_%d" % [side,axle],
                Vector3(sign*0.15,0,0),0.274,0.025,BLACK,
                Vector3(0,0,90),20)
            _cylinder(wheel,"RinBlindado%s_%d" % [side,axle],
                Vector3(sign*0.175,0,0),0.165,0.034,
                STEEL.darkened(0.16),Vector3(0,0,90),14)
            _cylinder(wheel,"BujeCentral%s_%d" % [side,axle],
                Vector3(sign*0.198,0,0),0.065,0.045,
                DARK,Vector3(0,0,90),12)
            for bolt in range(6):
                var angle: float = TAU*float(bolt)/6.0
                _sphere(wheel,"Tuerca%s_%d_%d" % [side,axle,bolt],
                    Vector3(sign*0.211,cos(angle)*0.118,
                        sin(angle)*0.118),
                    Vector3(0.034,0.034,0.034),METAL)
            # Segmented wheel arches with black relief, rather than
            # squared passenger-car wheel housings.
            _box(chassis,"ArcoAlto%s_%d" % [side,axle],
                Vector3(sign*0.82,0.75,z),
                Vector3(0.23,0.075,0.54),DARK)
            for edge in [-1,1]:
                _box(chassis,"ArcoExtremo%s_%d_%d" % [side,axle,edge],
                    Vector3(sign*0.82,0.65,z+float(edge)*0.31),
                    Vector3(0.23,0.19,0.075),DARK,
                    Vector3(float(edge)*19,0,0))
        # Armor modules and discrete paint panels can take any of the eight
        # official factions without tinting the whole APC.
        for panel in range(3):
            var pz: float = -0.66+float(panel)*0.77
            _box(chassis,"BlindajeLateral%s_%d" % [side,panel],
                Vector3(sign*0.75,1.15,pz),
                Vector3(0.16,0.35,0.56),ARMOR,
                Vector3(0,0,sign*9))
            _paint_box(chassis,"FaccionAPCPanel%s_%d" % [side,panel],
                Vector3(sign*0.846,1.29,pz),
                Vector3(0.018,0.070,0.34),"dark")
            _box(chassis,"JuntaLateral%s_%d" % [side,panel],
                Vector3(sign*0.845,1.13,pz+0.30),
                Vector3(0.023,0.31,0.023),BLACK)
        _box(chassis,"EspejoBlindado%s" % side,
            Vector3(sign*0.69,1.28,-1.20),
            Vector3(0.16,0.20,0.11),BLACK)
        _box(chassis,"PilotoTrasero%s" % side,
            Vector3(sign*0.57,0.76,1.46),
            Vector3(0.115,0.18,0.04),Color("#a34237"))
        _antenna(chassis,"RadioBastion%s" % side,
            Vector3(sign*0.54,1.54,0.96),0.63 if side<0 else 0.48)
    _box(chassis,"CristalConductorProtegido",Vector3(-0.34,1.23,-1.22),
        Vector3(0.31,0.16,0.065),GLASS,Vector3(-18,0,0))
    _box(chassis,"CristalCopilotoProtegido",Vector3(0.34,1.23,-1.22),
        Vector3(0.31,0.16,0.065),GLASS,Vector3(-18,0,0))
    _box(chassis,"MarcoCentralVisores",Vector3(0,1.27,-1.25),
        Vector3(0.09,0.23,0.086),DARK,Vector3(-18,0,0))
    for side in [-1,1]:
        _box(chassis,"FaroDelantero%s" % side,
            Vector3(float(side)*0.53,0.67,-1.37),
            Vector3(0.18,0.13,0.055),METAL)
        _box(chassis,"ProtectorFaro%s" % side,
            Vector3(float(side)*0.53,0.75,-1.41),
            Vector3(0.23,0.045,0.05),DARK)
    for slit in range(5):
        _box(chassis,"RejillaRefrigeracion_%d" % slit,
            Vector3(-0.38+float(slit)*0.19,1.54,0.78),
            Vector3(0.09,0.025,0.27),BLACK)
    _box(chassis,"EscotillaTripulacion",Vector3(-0.35,1.565,-0.42),
        Vector3(0.38,0.064,0.43),DARK)
    _box(chassis,"AsaEscotilla",Vector3(-0.35,1.625,-0.39),
        Vector3(0.24,0.045,0.055),METAL)

    var remote := Node3D.new()
    remote.name = "TorretaRemotaP06"
    remote.position = Vector3(0.17,1.55,0.08)
    root.add_child(remote)
    _cylinder(remote,"AnilloTorreta",Vector3.ZERO,0.27,0.11,
        BLACK,Vector3.ZERO,14)
    _box(remote,"BaseEstabilizada",Vector3(0,0.21,0),
        Vector3(0.49,0.30,0.50),DARK)
    _body(remote,"CarcasaSensores",0.29,0.32,0.33,0.30,0.56,ARMOR)
    _box(remote,"FrontalElectrooptico",Vector3(-0.12,0.40,-0.34),
        Vector3(0.20,0.19,0.085),GLASS)
    _sphere(remote,"OpticaTermica",Vector3(-0.12,0.40,-0.40),
        Vector3(0.11,0.11,0.045),BLACK)
    # Elevation and recoil are limited to the weapon, never the whole turret.
    var gun := Node3D.new()
    gun.name = "ElevacionArmaP06"
    gun.position = Vector3(0.13,0.42,-0.06)
    remote.add_child(gun)
    _cylinder(gun,"AmetralladoraRemota",Vector3(0,0,-0.49),
        0.040,0.86,BLACK,Vector3(90,0,0),12)
    _cylinder(gun,"BocachaRemota",Vector3(0,0,-0.93),
        0.064,0.11,DARK,Vector3(90,0,0),12)
    var flash := Node3D.new()
    flash.name = "EfectoFogonazoP06"
    flash.position = Vector3(0,0,-1.02)
    gun.add_child(flash)
    _tank_effect_mesh(flash,"LuzDisparoP06",Vector3(0,0,-0.10),
        Vector3(0.21,0.22,0.43),Color(1,0.74,0.28,0.88),true)
    flash.visible = false
    var discharge := Node3D.new()
    discharge.name = "EfectoHumoDisparoP06"
    discharge.position = Vector3(0,0,-1.08)
    gun.add_child(discharge)
    _tank_effect_mesh(discharge,"HumoBocaP06",Vector3(0,0,-0.11),
        Vector3(0.36,0.26,0.35),Color(0.52,0.57,0.60,0.35))
    discharge.visible = false
    var dust := Node3D.new()
    dust.name = "EfectoPolvoRuedasP06"
    root.add_child(dust)
    for side in [-1,1]:
        _tank_effect_mesh(dust,"PolvoP06%s" % side,
            Vector3(float(side)*0.92,0.15,1.20),
            Vector3(0.43,0.24,0.57),Color(0.60,0.57,0.49,0.30))
    dust.visible = false
    _box(remote,"CajaAlimentacion",Vector3(0.30,0.36,0.08),
        Vector3(0.24,0.24,0.30),STEEL)
    _paint_box(remote,"FaccionAPC_Torre",Vector3(0,0.58,0.10),
        Vector3(0.34,0.026,0.26))

# Small alpha-blended 3D effects belong to the rig. They are only shown
# during real tactical actions, not as permanently glowing weapons.
static func _tank_effect_mesh(parent: Node3D, label: String,
        pos: Vector3, volume: Vector3, tint: Color,
        emissive: bool = false) -> MeshInstance3D:
    var mesh: MeshInstance3D = _sphere(parent,label,pos,volume,tint)
    var material := StandardMaterial3D.new()
    material.albedo_color = tint
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    if emissive:
        material.emission_enabled = true
        material.emission = Color("#FDC675")
    mesh.material_override = material
    return mesh

# MBT v2: recognizable modern low-profile armor, compound sloped glacis, turret,
# side skirt ERA, optic/cupola detail and an articulated long smoothbore cannon.
# This is in-game editable 3D geometry; no insignias, decals or faction crests.
static func _paint_box(parent: Node3D, label: String, pos: Vector3,
        dimensions: Vector3, zone: String = "accent",
        rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var item: MeshInstance3D = _box(parent,label,pos,dimensions,ARMOR,rotation)
    item.set_meta(TANK_PAINT_META,zone)
    return item

static func _paint_panels(node: Node, color: Color) -> int:
    var count := 0
    if node is MeshInstance3D and (node.has_meta(TANK_PAINT_META) or node.name.begins_with("Faccion")):
        var shape: MeshInstance3D = node as MeshInstance3D
        # The "Faccion*" naming convention survives glTF import; meshes may
        # also mark a more explicit zone using metadata in native Godot models.
        var zone: String = str(node.get_meta(TANK_PAINT_META,"dark" if node.name.contains("Franja") else "accent"))
        var original: StandardMaterial3D = shape.material_override as StandardMaterial3D
        var naval_finish: bool = original != null and shape.get_meta("destroyer_surface_v15",false)
        var fighter_finish: bool=bool(shape.get_meta("fighter_enamel_v314",false))
        var material: StandardMaterial3D = original.duplicate(not naval_finish and not fighter_finish) as StandardMaterial3D if original != null else StandardMaterial3D.new()
        if zone=="naval_muted" and shape.get_meta("destroyer_chromatic_hierarchy_v125",false):
            # V1.25: restrained secondary faction pigment, distinct from roof.
            material.albedo_color = Color("#596773").lerp(color,0.46)
        elif zone=="naval_lower" and shape.get_meta("destroyer_bridge_lower_v130",false):
            material.albedo_color = Color("#394754").lerp(color,0.52)
        elif zone=="fighter_structural" and fighter_finish:
            # Broad factory coating, not a saturated sticker over bare metal.
            material.albedo_color=Color("#56636d").lerp(color,0.58)
        else:
            material.albedo_color = color.darkened(0.31) if zone == "dark" else color
        if not naval_finish and not fighter_finish:
            material.metallic = 0.16
            material.roughness = 0.68
        shape.material_override = material
        count += 1
    for child in node.get_children():
        count += _paint_panels(child,color)
    return count

static func faction_paint_color(faction: int) -> Color:
    # Muted military enamel: official faction hue, reserved for a handful
    # of replaceable panels, never an all-over body tint.
    var source: Color = VisualStyle.faction_color(faction)
    return Color("#364955").lerp(source,0.86) if faction >= 0 and faction < VisualStyle.FACTIONS.size() else ARMOR

static func apply_faction_palette(model: Node3D, faction: int) -> int:
    if A03Art.has_model(model):
        return 1 if A03Art.repaint(model,faction) else 0
    if A04Art.has_model(model):
        return 1 if A04Art.repaint(model,faction) else 0
    if is_instance_valid(model) and model.has_meta(A06Transport.FLAG):
        return 1 if A06Transport.repaint(model,faction) else 0
    if A08Art.has_model(model):
        return 1 if A08Art.repaint(model,faction) else 0
    if M02Art.has_model(model):
        return 1 if M02Art.repaint(model,faction) else 0
    if M06Art.has_model(model):
        return 1 if M06Art.repaint(model,faction) else 0
    # Independently generated models receive independent StandardMaterial3D
    # instances; recoloring a tank cannot modify any other unit.
    if model == null or faction < -1 or faction >= VisualStyle.FACTIONS.size():
        return 0
    var naval: bool = model.has_meta("destroyer_art_revision") or model.has_meta("patrol_art_revision")
    if faction < 0 and not naval:
        return 0
    # The neutral naval livery must not be mistaken for the grey faction.
    var paint: Color = Color("#4F626A") if faction < 0 else faction_paint_color(faction)
    var painted: int = _paint_panels(model,paint)
    if naval:
        painted += _destroyer_repaint_hull(model,paint)
    return painted

static func paintable_count(model: Node) -> int:
    if model == null:
        return 0
    var total := 1 if model is MeshInstance3D and (model.has_meta(TANK_PAINT_META) or model.name.begins_with("Faccion") or model.has_meta("destroyer_stripe_vertices")) else 0
    for child in model.get_children():
        total += paintable_count(child)
    return total

static func _tank(root: Node3D) -> void:
    # Hull footprint stays within old model bounds so 24x18/40x30 maps and
    # the existing orthographic camera still display the complete silhouette.
    var hull := Node3D.new()
    hull.name = "ChasisBlindado"
    root.add_child(hull)
    _body(hull,"MonocascoBlindajeCompuesto",0.86,1.47,1.45,0.36,0.96,STEEL)
    _body(hull,"PlacaGlacisInclinada",0.75,1.47,-0.12,0.84,1.06,STEEL.darkened(0.06))
    _box(hull,"NervioProa",Vector3(0.0,0.68,-1.35),
        Vector3(1.30,0.18,0.12),DARK)
    _box(hull,"PlacaBasalFrontal",Vector3(0,0.46,-1.33),
        Vector3(1.36,0.17,0.12),ARMOR,Vector3(26,0,0))
    _box(hull,"CubiertaMotor",Vector3(0,0.99,0.89),
        Vector3(1.36,0.10,0.80),DARK)
    for n in range(8):
        _box(hull,"RejillaMotor_%02d" % n,Vector3(-0.49+float(n%4)*0.33,1.055,
            0.61+float(int(n/4))*0.32),Vector3(0.21,0.024,0.23),BLACK)
    for n in range(3):
        _box(hull,"LamasRefrigeracion_%02d" % n,
            Vector3(-0.38+float(n)*0.38,1.055,1.26),
            Vector3(0.24,0.02,0.08),METAL)
    _box(hull,"TapaConductor",Vector3(-0.40,1.04,-0.78),
        Vector3(0.31,0.07,0.38),DARK)
    _box(hull,"PeriscopioConductor",Vector3(-0.40,1.11,-1.02),
        Vector3(0.24,0.13,0.10),GLASS)
    for side in [-1,1]:
        var sign: float = float(side)
        var x: float = sign*0.94
        _box(hull,"BandaOruga%s" % side,Vector3(x,0.32,0),
            Vector3(0.37,0.47,2.84),RUBBER)
        _box(hull,"GuiaOruga%s" % side,Vector3(sign*0.91,0.51,0),
            Vector3(0.42,0.14,2.70),DARK)
        # Continuous visible tread edges, not seven isolated wheels. Their
        # closed dark profile is independent of the faction-colored skirts.
        _box(hull,"CintaSuperiorOruga%s" % side,Vector3(sign*1.213,0.52,0),
            Vector3(0.12,0.135,2.50),RUBBER)
        _box(hull,"CintaInferiorOruga%s" % side,Vector3(sign*1.213,0.09,0),
            Vector3(0.12,0.13,2.50),RUBBER)
        for end in [-1,1]:
            _cylinder(hull,"ExtremoCinta%s_%s" % [side,end],
                Vector3(sign*1.225,0.305,float(end)*1.23),
                0.28,0.075,RUBBER,Vector3(0,0,90),18)
        for t in range(15):
            var offset: float = -1.21 + float(t)*0.173
            _box(hull,"EslabonTreadSuperior%s_%02d" % [side,t],
                Vector3(sign*1.281,0.58,offset),
                Vector3(0.075,0.045,0.105),DARK)
            _box(hull,"EslabonTreadInferior%s_%02d" % [side,t],
                Vector3(sign*1.281,0.05,offset),
                Vector3(0.075,0.045,0.105),DARK)
        for n in range(7):
            var z: float = -1.13+float(n)*0.38
            _cylinder(hull,"Rodillo%s_%02d" % [side,n],
                Vector3(sign*1.14,0.29,z),0.16,0.065,STEEL.darkened(0.19),
                Vector3(0,0,90),12)
            _cylinder(hull,"BujeOscuro%s_%02d" % [side,n],
                Vector3(sign*1.18,0.29,z),0.07,0.035,BLACK,
                Vector3(0,0,90),10)
        for n in range(10):
            var z: float = -1.24+float(n)*0.277
            _box(hull,"ZapataOruga%s_%02d" % [side,n],
                Vector3(sign*1.158,0.11,z),Vector3(0.038,0.08,0.24),DARK)
        # Painted replaceable upper skirt modules, not full hull camouflage.
        for n in range(5):
            var z: float = -1.07+float(n)*0.54
            # On the physical 242323 capture the broad enamel rectangles
            # looked like bright passenger-bus side panels. Keep all fourteen
            # original paint zones, but make color an armored identification
            # stripe over a dark removable steel skirt, not the whole skirt.
            _box(hull,"FaldonBase%s_%02d" % [side,n],
                Vector3(sign*1.180,0.69,z),
                Vector3(0.087,0.34,0.49),DARK)
            _paint_box(hull,"FaccionFaldon%s_%02d" % [side,n],
                Vector3(sign*1.235,0.72,z),
                Vector3(0.024,0.135,0.433))
            _box(hull,"SeparadorFaldon%s_%02d" % [side,n],
                Vector3(sign*1.223,0.69,z+0.255),
                Vector3(0.071,0.38,0.022),BLACK)
        for n in range(4):
            var z: float = -1.00+float(n)*0.58
            _box(hull,"ModuloERAChasis%s_%02d" % [side,n],
                Vector3(sign*0.755,1.013,z),
                Vector3(0.26,0.12,0.43),ARMOR)
        _box(hull,"GuardabarrosFrontal%s" % side,
            Vector3(sign*1.13,0.69,-1.39),
            Vector3(0.42,0.16,0.29),DARK)
        _box(hull,"EscapePosterior%s" % side,
            Vector3(sign*0.79,0.81,1.38),
            Vector3(0.22,0.17,0.13),BLACK)

    var turret := Node3D.new()
    turret.name = TANK_TURRET
    turret.position = Vector3(0,1.11,-0.15)
    root.add_child(turret)
    _cylinder(root,"AnilloDeGiro",Vector3(0,1.045,-0.15),
        0.64,0.18,BLACK,Vector3.ZERO,16)
    # Low, sloped turret and composite front cheeks; center is turret-local.
    _body(turret,"TorreBlindada",0.69,0.92,0.71,0.0,0.43,STEEL)
    _body(turret,"SobreblindajeTorre",0.57,0.67,0.45,0.39,0.53,STEEL.darkened(0.10))
    for side in [-1,1]:
        var sign: float = float(side)
        _box(turret,"MejillaBlindada%s" % side,
            Vector3(sign*0.45,0.23,-0.70),
            Vector3(0.37,0.37,0.42),STEEL,
            Vector3(-13,sign*19,0))
        for n in range(3):
            _box(turret,"ProteccionERA%s_%d" % [side,n],
                Vector3(sign*0.675,0.245,-0.45+float(n)*0.39),
                Vector3(0.10,0.25,0.31),DARK)
        # Short accent strips and the roof identification panels can be
        # colored without requiring eight separate tank meshes.
        _paint_box(turret,"FaccionFranjaTorre%s" % side,
            Vector3(sign*0.72,0.407,0.12),
            Vector3(0.063,0.075,0.63),"dark")
        _paint_box(turret,"FaccionPlacaSuperior%s" % side,
            Vector3(sign*0.37,0.547,0.04),
            Vector3(0.29,0.027,0.31))
        _box(turret,"CestaEquipamiento%s" % side,
            Vector3(sign*0.57,0.23,0.67),
            Vector3(0.27,0.24,0.32),DARK)
        for smoke in range(3):
            _cylinder(turret,"LanzaFumigenas%s_%d" % [side,smoke],
                Vector3(sign*(0.71+float(smoke)*0.055),0.38,-0.38+float(smoke)*0.13),
                0.051,0.22,BLACK,Vector3(0,0,69),8)
        _antenna(turret,"AntenaTorre%s" % side,
            Vector3(sign*0.52,0.52,0.54),0.52 if side<0 else 0.67)

    var gun := Node3D.new()
    gun.name = TANK_BARREL_PIVOT
    gun.position = Vector3(0.0,0.235,-0.56)
    turret.add_child(gun)
    _cylinder(gun,"Canon120mm",Vector3(0.0,0,-1.18),
        0.103,2.54,DARK,Vector3(90,0,0),16)
    _cylinder(gun,"ManguitoTermico",Vector3(0.0,0,-0.82),
        0.146,0.76,STEEL,Vector3(90,0,0),14)
    _cylinder(gun,"ExtractorGases",Vector3(0.0,0,-1.12),
        0.17,0.30,ARMOR,Vector3(90,0,0),14)
    _cylinder(gun,"BocaCanon",Vector3(0.0,0,-2.46),
        0.139,0.08,BLACK,Vector3(90,0,0),14)
    _box(gun,"EscudoMantlete",Vector3(0,0.025,-0.28),
        Vector3(0.48,0.37,0.22),ARMOR)
    _box(turret,"PantallaTermica",Vector3(0.47,0.62,-0.41),
        Vector3(0.27,0.25,0.34),DARK)
    _box(turret,"CristalTermico",Vector3(0.47,0.63,-0.602),
        Vector3(0.21,0.12,0.025),GLASS)
    _cylinder(turret,"BaseEscotillaComandante",Vector3(-0.37,0.55,0.12),
        0.26,0.12,BLACK,Vector3.ZERO,14)
    _cylinder(turret,"EscotillaComandante",Vector3(-0.37,0.628,0.12),
        0.24,0.07,STEEL,Vector3.ZERO,14)
    for n in range(6):
        var a: float = float(n)*TAU/6.0
        _box(turret,"VisorComandante_%d" % n,
            Vector3(-0.37+cos(a)*0.23,0.61,0.12+sin(a)*0.23),
            Vector3(0.075,0.11,0.08),GLASS)
    var rws := Node3D.new()
    rws.name = "ArmaSecundariaEstabilizada"
    rws.position = Vector3(-0.37,0.72,0.12)
    turret.add_child(rws)
    _box(rws,"ReceptorAmetralladora",Vector3(0,0.15,-0.09),
        Vector3(0.23,0.20,0.33),BLACK)
    _cylinder(rws,"CanonAmetralladora",Vector3(0,0.145,-0.39),
        0.029,0.68,BLACK,Vector3(90,0,0),10)
    _box(rws,"MunicionAmetralladora",Vector3(0.18,0.15,0.04),
        Vector3(0.16,0.22,0.23),DARK)
    _box(rws,"CamaraArma",Vector3(-0.12,0.27,-0.15),
        Vector3(0.12,0.12,0.15),GLASS)
    var muzzle_flash := Node3D.new()
    muzzle_flash.name = "EfectoFogonazoCanon"
    gun.add_child(muzzle_flash)
    muzzle_flash.position = Vector3(0.0,0.0,-2.53)
    _tank_effect_mesh(muzzle_flash,"NucleoLuminoso",Vector3(0,0,-0.12),
        Vector3(0.42,0.37,0.74),Color(1,0.72,0.21,0.9),true)
    _tank_effect_mesh(muzzle_flash,"LuzFogonazo",Vector3(0,0,-0.34),
        Vector3(0.19,0.25,0.88),Color(1,0.91,0.58,0.95),true)
    muzzle_flash.visible = false

    var smoke := Node3D.new()
    smoke.name = "EfectoHumoCanon"
    gun.add_child(smoke)
    smoke.position = Vector3(0.0,0.11,-2.67)
    _tank_effect_mesh(smoke,"NubeHumo",Vector3(0,0,-0.12),
        Vector3(0.52,0.37,0.54),Color(0.55,0.60,0.64,0.43))
    _tank_effect_mesh(smoke,"VahoHumo",Vector3(0.15,0.24,-0.21),
        Vector3(0.36,0.42,0.40),Color(0.70,0.75,0.78,0.26))
    smoke.visible = false

    var dust := Node3D.new()
    dust.name = "EfectoPolvoOrugas"
    root.add_child(dust)
    for side in [-1,1]:
        _tank_effect_mesh(dust,"NubePolvo%s" % side,
            Vector3(float(side)*1.15,0.17,1.42),
            Vector3(0.59,0.39,0.63),Color(0.55,0.52,0.44,0.34))
    dust.visible = false

    var battle_damage := Node3D.new()
    battle_damage.name = "EfectoImpactoBlindaje"
    turret.add_child(battle_damage)
    _tank_effect_mesh(battle_damage,"EscarchaHumo",
        Vector3(0.46,0.68,-0.35),
        Vector3(0.68,0.45,0.51),Color(0.12,0.14,0.16,0.48))
    battle_damage.visible = false
    # No shields or faction logos anywhere in the model.

static func _mlrs(root: Node3D) -> void:
    _body(root,"ChasisLanzacohetes",0.83,1.45,1.35,0.28,0.88,STEEL)
    _tracks(root,0.84,2.63,6)
    _box(root,"Cabina",Vector3(0,0.92,-0.89),
        Vector3(1.23,0.58,0.70),ARMOR)
    _box(root,"CristalCabina",Vector3(0,1.06,-1.25),
        Vector3(0.91,0.18,0.06),GLASS)
    var pod := Node3D.new()
    pod.name = "CestaLanzacohetesElevada"
    root.add_child(pod)
    pod.position = Vector3(0.0,1.35,0.32)
    pod.rotation_degrees.x = 25
    _box(pod,"BloqueLanzador",Vector3(0,0,0.15),
        Vector3(1.15,0.82,1.22),DARK)
    for x in range(4):
        for y in range(3):
            _cylinder(pod,"Tubo_%d_%d" % [x,y],
                Vector3(-0.42+float(x)*0.28,-0.26+float(y)*0.25,-0.47),
                0.102,0.21,BLACK,Vector3(90,0,0),12)
            _cylinder(pod,"Borde_%d_%d" % [x,y],
                Vector3(-0.42+float(x)*0.28,-0.26+float(y)*0.25,-0.59),
                0.115,0.035,METAL,Vector3(90,0,0),12)
    for side in [-1,1]:
        _box(pod,"Bisagra_%s" % side,
            Vector3(float(side)*0.69,-0.36,0.14),
            Vector3(0.18,0.27,0.45),STEEL)
    _antenna(root,"RadioCohetes",Vector3(0.55,1.18,0.78),0.42)

static func _rotor(parent: Node3D, y: float, width: float, rotor_count: int = 4) -> void:
    _cylinder(parent,"Mastil",Vector3(0,y-0.10,0),
        0.06,0.37,DARK)
    _cylinder(parent,"Cabezal",Vector3(0,y+0.10,0),
        0.22,0.13,ARMOR,Vector3.ZERO,10)
    for n in range(rotor_count):
        var blade := _box(parent,"Pala_%d" % n,
            Vector3(0,y+0.12,0),Vector3(0.09,0.035,width*1.9),
            BLACK,Vector3(0,float(n)*180.0/float(rotor_count),0))
        blade.position = Vector3.ZERO+Vector3(0,y+0.12,0)

static func _helicopter(root: Node3D) -> void:
    _sphere(root,"Fuselaje",Vector3(0,0.85,0),
        Vector3(1.10,0.95,2.20),STEEL)
    _sphere(root,"CabinaCristal",Vector3(0,0.88,-0.70),
        Vector3(0.83,0.63,1.00),GLASS)
    _box(root,"MotorIzq",Vector3(-0.30,1.35,0.47),
        Vector3(0.39,0.28,0.75),DARK)
    _box(root,"MotorDer",Vector3(0.30,1.35,0.47),
        Vector3(0.39,0.28,0.75),DARK)
    _box(root,"Cola",Vector3(0,0.94,1.79),
        Vector3(0.21,0.25,2.47),ARMOR)
    _box(root,"Estabilizador",Vector3(0,0.98,2.75),
        Vector3(1.40,0.07,0.30),STEEL)
    _box(root,"AletaVertical",Vector3(0,1.22,2.73),
        Vector3(0.10,0.71,0.43),DARK)
    _rotor(root,1.76,1.48,4)
    _cylinder(root,"RotorCola",Vector3(0.16,1.32,2.97),
        0.09,0.11,DARK,Vector3(0,0,90),8)
    for side in [-1,1]:
        var x: float = float(side)*0.82
        _box(root,"AlaCorta%s" % side,Vector3(x,0.76,0.13),
            Vector3(1.16,0.09,0.34),STEEL)
        for n in range(3):
            _cylinder(root,"Cohete%s_%d" % [side,n],
                Vector3(x+float(side)*0.19,0.62,-0.09+float(n)*0.13),
                0.07,0.73,DARK,Vector3(90,0,0),10)
        _box(root,"Patin%s" % side,Vector3(float(side)*0.40,0.22,0.03),
            Vector3(0.07,0.08,1.70),BLACK)
        _box(root,"SoportePatin%s" % side,Vector3(float(side)*0.40,0.40,0.12),
            Vector3(0.08,0.48,0.09),METAL)
    _sphere(root,"SensorMorro",Vector3(0,0.60,-1.18),
        Vector3(0.29,0.29,0.31),DARK)
    _sphere(root,"OpticaMorro",Vector3(0,0.59,-1.36),
        Vector3(0.16,0.13,0.07),GLASS)

static func _fighter(root: Node3D) -> void:
    _body(root,"FuselajeCaza",0.41,1.90,1.46,0.54,0.92,STEEL)
    _sphere(root,"Canopy",Vector3(0,0.98,-0.58),
        Vector3(0.58,0.31,0.88),GLASS)
    _box(root,"Nariz",Vector3(0,0.70,-1.91),
        Vector3(0.33,0.19,1.12),ARMOR)
    for side in [-1,1]:
        var sign: float = float(side)
        # Tapered wing as an actual 3D triangular prism with finite thickness.
        var a: Array = [
            Vector3(sign*0.22,0.67,-0.26),
            Vector3(sign*1.88,0.65,0.66),
            Vector3(sign*0.36,0.67,0.80),
            Vector3(sign*0.22,0.76,-0.26),
            Vector3(sign*1.88,0.74,0.66),
            Vector3(sign*0.36,0.76,0.80)
        ]
        _hull(root,"AlaDelta%s" % side,a,
            [[0,2,1],[3,4,5],[0,1,4,3],[1,2,5,4],[2,0,3,5]],ARMOR)
        _box(root,"Motor%s" % side,
            Vector3(sign*0.26,0.58,1.20),
            Vector3(0.35,0.27,0.80),DARK)
        _box(root,"ColaVertical%s" % side,
            Vector3(sign*0.35,1.07,1.43),
            Vector3(0.11,0.89,0.46),STEEL,Vector3(0,sign*18,sign*14))
        _box(root,"Timón%s" % side,
            Vector3(sign*0.78,0.62,1.45),
            Vector3(1.05,0.08,0.49),DARK)
        for n in range(2):
            _cylinder(root,"MisilAla%s_%d" % [side,n],
                Vector3(sign*(0.86+float(n)*0.30),0.48,0.56+float(n)*0.1),
                0.072,0.85,METAL,Vector3(90,0,0),10)
    _cylinder(root,"Tobera",Vector3(0,0.62,1.62),
        0.24,0.23,BLACK,Vector3(90,0,0),16)

# Fighter V1: native, opaque aerodynamic volumes. Visual-only candidate.
# Godot front faces are clockwise: orient each convex face toward the solid.
# A07 fixed geometry has a finite vocabulary (three real LODs).
# Cache Mesh resources, NEVER Nodes, materials, transforms or damage.
# A full serialized shape key avoids relying on a truncated hash.
const FIGHTER_MESH_CACHE_LIMIT: int=160
# One canonical candidate revision shared by native art, Studio and Pages.
const FIGHTER_CANDIDATE_REVISION: String="3.27"
static var _fighter_mesh_cache: Dictionary={}
static var _fighter_surface_grain: ImageTexture
static var _fighter_smoke_sculpt: ArrayMesh
static var _fighter_flash_meshes: Dictionary={}
static var _fighter_flame_meshes: Dictionary={}

static func _fighter_cached_hull(root: Node3D,label: String,points: Array,
        faces: Array,tint: Color) -> MeshInstance3D:
    var key: String=Marshalls.raw_to_base64(var_to_bytes([label,points,faces]))
    var shared: ArrayMesh=_fighter_mesh_cache.get(key) as ArrayMesh
    if shared==null:
        var created:=_hull(root,label,points,faces,tint)
        if _fighter_mesh_cache.size()<FIGHTER_MESH_CACHE_LIMIT:
            _fighter_mesh_cache[key]=created.mesh
        return created
    var item:=MeshInstance3D.new()
    item.name=label
    item.mesh=shared
    item.material_override=_material(tint,0.20)
    root.add_child(item)
    return item

static func fighter_cached_mesh_count() -> int:
    return _fighter_mesh_cache.size()

static func _fighter_solid(root: Node3D, label: String, points: Array,
        faces: Array, tint: Color) -> MeshInstance3D:
    var center := Vector3.ZERO
    for p in points:
        center += p as Vector3
    center /= float(points.size())
    var corrected: Array = []
    for source in faces:
        var face: Array = source.duplicate()
        var a: Vector3 = points[face[0]]
        var b: Vector3 = points[face[1]]
        var c: Vector3 = points[face[2]]
        if (b-a).cross(c-a).dot(a-center)>0.0:
            face.reverse()
        corrected.append(face)
    return _fighter_cached_hull(root,label,points,corrected,tint)

static func _fighter_loft(root: Node3D, label: String, stations: Array,
        sides: int, tint: Color) -> MeshInstance3D:
    var points: Array = []
    var faces: Array = []
    for station in stations:
        for j in range(sides):
            var angle: float = TAU*float(j)/float(sides)
            points.append(Vector3(cos(angle)*float(station[1]),
                float(station[2])+sin(angle)*float(station[3]),float(station[0])))
    for i in range(stations.size()-1):
        for j in range(sides):
            var k: int = (j+1)%sides
            faces.append([i*sides+j,i*sides+k,(i+1)*sides+k,(i+1)*sides+j])
    var first: Array = []
    var last: Array = []
    for j in range(sides):
        first.append(j)
        last.append((stations.size()-1)*sides+j)
    faces.append(first)
    faces.append(last)
    # Axial ring order is deterministic even on non-convex taper changes.
    # Side faces above use mathematical outward normals; Godot needs reverse.
    for i in range(faces.size()-2):
        faces[i].reverse()
    faces[faces.size()-1].reverse()
    return _fighter_cached_hull(root,label,points,faces,tint)

static func _fighter_wing_top(x: float) -> float:
    return 0.80-(x-0.28)*0.12/1.64

static func _fighter_wing_bottom(x: float) -> float:
    return 0.65-(x-0.28)*0.01/1.64

# Closed faceted control surface, aligned to the same physical hinge line.
# No tactical movement or collision information lives in these joints.
static func _fighter_wing_points(s: float, plan: Array) -> Array:
    var vertices: Array = []
    for upper in [false,true]:
        for p in plan:
            var point: Vector2=p
            vertices.append(Vector3(s*point.x,
                _fighter_wing_top(point.x) if upper else _fighter_wing_bottom(point.x),
                point.y))
    return vertices

# Physical shallow panels fit the exact planar wing surface. Their buried
# side stays inside the original solid; no coplanar decal or floating trim.
static func _fighter_skin_panel(root: Node3D,label: String,side: float,
        plan: Array,upper: bool,tint: Color) -> MeshInstance3D:
    var points: Array=[]
    for depth in [-0.009,0.009]:
        for p in plan:
            var uv: Vector2=p
            var surface: float=_fighter_wing_top(uv.x) if upper else _fighter_wing_bottom(uv.x)
            points.append(Vector3(side*uv.x,surface+float(depth),uv.y))
    return _fighter_solid(root,label,points,
        [[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]],tint)

# A three-ring profile replaces the vertical leading wall with two sloping
# facets. The original mid-edge and hinge silhouette are unchanged; existing
# upper and lower panels remain within their original planar support surfaces.
static func _fighter_profiled_wing(root: Node3D,label: String,s: float,plan: Array,tint: Color) -> MeshInstance3D:
    var points: Array=[]
    for layer in range(3):
        for k in range(4):
            var p: Vector2=plan[k]
            if layer!=1 and k<2:
                var inset: float=(0.10 if k==0 else 0.22) if layer==0 else (0.045 if k==0 else 0.12)
                p=p.lerp(plan[3-k],inset)
            points.append(Vector3(s*p.x,lerpf(_fighter_wing_bottom(p.x),_fighter_wing_top(p.x),float(layer)*0.5),p.y))
    var quads: Array=[[0,1,2,3],[8,11,10,9]]
    for layer in range(2):
        for k in range(4):
            var n: int=(k+1)%4
            quads.append([layer*4+k,layer*4+n,(layer+1)*4+n,(layer+1)*4+k])
    # Triangulate before orienting mirrored faces so both wings retain
    # precisely the same diagonal across each nonplanar bevel.
    var triangles: Array=[]
    for q in quads:
        triangles.append([q[0],q[1],q[2]])
        triangles.append([q[0],q[2],q[3]])
    return _fighter_solid(root,label,points,triangles,tint)

static func _fighter_control_surface(root: Node3D, side: int, tint: Color, art_level: int) -> void:
    var s: float=float(side)
    # Interpolate the leading and trailing planform edges at a shared z.
    var hinge_z: float=0.78
    var inner_x: float=lerpf(0.28,0.34,(hinge_z+0.79)/1.83)
    var outer_x: float=lerpf(1.92,1.80,(hinge_z-0.55)/0.38)
    var main_plan: Array=[Vector2(0.28,-0.79),Vector2(1.92,0.55),
        Vector2(outer_x,hinge_z),Vector2(inner_x,hinge_z)]
    var faces: Array=[[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]]
    var wing: MeshInstance3D
    if art_level>=8:
        wing=_fighter_profiled_wing(root,"FighterV1_Ala%s"%side,s,main_plan,tint)
    else:
        wing=_fighter_solid(root,"FighterV1_Ala%s"%side,_fighter_wing_points(s,main_plan),faces,tint)
    _fighter_pbr(wing,0.24,0.72)
    (wing.material_override as StandardMaterial3D).metallic_specular=0.27
    wing.set_meta("fighter_enamel_v314",true)
    wing.set_meta(TANK_PAINT_META,"fighter_structural")
    var joint:=Node3D.new()
    joint.name="FighterFlap%s"%side
    joint.position=Vector3(s*inner_x,
        (_fighter_wing_top(inner_x)+_fighter_wing_bottom(inner_x))*0.5,hinge_z)
    var axis_end:=Vector3(s*outer_x,
        (_fighter_wing_top(outer_x)+_fighter_wing_bottom(outer_x))*0.5,hinge_z)
    joint.set_meta("fighter_hinge_axis",(axis_end-joint.position).normalized())
    root.add_child(joint)
    var rear: Array=_fighter_wing_points(s,[Vector2(inner_x,hinge_z+0.008),
        Vector2(outer_x-0.004,hinge_z+0.008),Vector2(1.80,0.93),Vector2(0.34,1.04)])
    for i in range(rear.size()):
        var v: Vector3=rear[i]
        rear[i]=v-joint.position
    var flap_skin:=_fighter_solid(joint,"FighterV3_FlapSkin",rear,faces,tint.darkened(0.08))
    _fighter_pbr(flap_skin,0.17,0.77)
    if art_level>=8:
        # Flush segmented control-surface skins: both are part of the moving
        # joint, not static plates on the airframe. The narrow exposed neutral
        # gap between them reads as a mechanical separation.
        var inner_panel:=_fighter_skin_panel(joint,"FighterFlapInner%s"%side,s,
            [Vector2(0.48,0.810),Vector2(1.10,0.810),Vector2(1.10,0.950),Vector2(0.48,0.990)],
            true,Color("#75828a"))
        inner_panel.position=-joint.position
        _fighter_pbr(inner_panel,0.38,0.64)
        var outer_panel:=_fighter_skin_panel(joint,"FighterFlapOuter%s"%side,s,
            [Vector2(1.22,0.810),Vector2(1.69,0.810),Vector2(1.69,0.907),Vector2(1.22,0.940)],
            true,Color("#68777f"))
        outer_panel.position=-joint.position
        _fighter_pbr(outer_panel,0.43,0.59)
    # The tiny closed hinge body bridges the deliberate seam at neutral.
    var hinge_points: Array=[]
    for v in _fighter_wing_points(s,[Vector2(inner_x+0.025,hinge_z-0.008),
            Vector2(outer_x-0.025,hinge_z-0.008),Vector2(outer_x-0.025,hinge_z+0.010),
            Vector2(inner_x+0.025,hinge_z+0.010)]):
        var point: Vector3=v
        point.y=lerpf(point.y,joint.position.y,0.75)
        hinge_points.append(point)
    var hinge:=_fighter_solid(root,"FighterHinge%s"%side,hinge_points,faces,tint.darkened(0.18))
    _fighter_pbr(hinge,0.47,0.58)

# Closed annular decorative nozzle: real circular opening, not a black sticker.
static func _fighter_annulus(root: Node3D,label: String,center: Vector3,
        radius: float,inner: float,depth: float,sides: int,tint: Color) -> MeshInstance3D:
    var points: Array=[]
    var faces: Array=[]
    for ring in [[radius,-depth*0.5],[radius,depth*0.5],
            [inner,-depth*0.5],[inner,depth*0.5]]:
        for j in range(sides):
            var angle: float=TAU*float(j)/float(sides)
            points.append(center+Vector3(cos(angle)*float(ring[0]),sin(angle)*float(ring[0]),float(ring[1])))
    for j in range(sides):
        var k: int=(j+1)%sides
        faces.append([j,sides+j,sides+k,k])
        faces.append([2*sides+j,2*sides+k,3*sides+k,3*sides+j])
        faces.append([j,k,2*sides+k,2*sides+j])
        faces.append([sides+j,3*sides+j,3*sides+k,sides+k])
    return _fighter_cached_hull(root,label,points,faces,tint)

# Narrow opaque canopy bands are closed annular solids fitted to the
# underlying canopy stations. Glass and enamel keep independent PBR materials.
static func _fighter_canopy_band(root: Node3D, label: String, start: Vector4,
        finish: Vector4, sides: int, tint: Color) -> MeshInstance3D:
    var points: Array=[]
    var faces: Array=[]
    for ring in [Vector2(1.035,0.0),Vector2(1.035,1.0),
            Vector2(0.965,0.0),Vector2(0.965,1.0)]:
        var section: Vector4=start.lerp(finish,ring.y)
        for j in range(sides):
            var angle: float=TAU*float(j)/float(sides)
            points.append(Vector3(cos(angle)*section.y*ring.x,
                section.z+sin(angle)*section.w*ring.x,section.x))
    for j in range(sides):
        var k: int=(j+1)%sides
        faces.append([j,sides+j,sides+k,k])
        faces.append([2*sides+j,2*sides+k,3*sides+k,3*sides+j])
        faces.append([j,k,2*sides+k,2*sides+j])
        faces.append([sides+j,3*sides+j,3*sides+k,sides+k])
    return _fighter_cached_hull(root,label,points,faces,tint)

# Sealed underside access panel follows the real polygon rings.
static func _fighter_belly_panel(root: Node3D, sides: int) -> MeshInstance3D:
    var front:=Vector4(0.15,0.48,0.71,0.27)
    var rear:=Vector4(0.92,0.44,0.68,0.24)
    var first: int=int(ceil(float(sides)*0.60))
    var last: int=int(floor(float(sides)*0.90))
    var count: int=last-first+1
    var points: Array=[]
    var faces: Array=[]
    for ring in [Vector2(1.045,0.20),Vector2(1.045,0.72),
            Vector2(0.985,0.20),Vector2(0.985,0.72)]:
        var section: Vector4=front.lerp(rear,ring.y)
        for j in range(first,last+1):
            var angle: float=TAU*float(j)/float(sides)
            points.append(Vector3(cos(angle)*section.y*ring.x,
                section.z+sin(angle)*section.w*ring.x,section.x))
    for j in range(count-1):
        var k: int=j+1
        faces.append([j,count+j,count+k,k])
        faces.append([2*count+j,2*count+k,3*count+k,3*count+j])
        faces.append([j,k,2*count+k,2*count+j])
        faces.append([count+j,3*count+j,3*count+k,count+k])
    var end_index: int=count-1
    faces.append([0,2*count,3*count,count])
    faces.append([end_index,count+end_index,3*count+end_index,2*count+end_index])
    return _fighter_cached_hull(root,"FighterBellyAccess",points,faces,Color("#59666e"))

# Fictional shallow intake collar. The front aperture is a genuine annular
# opening with a recessed dark termination, not a black flat decal.
static func _fighter_intake(root: Node3D,side: float,detail: int,tint: Color) -> void:
    var sides: int=8 if detail<13 else 10
    var points: Array=[]
    var faces: Array=[]
    # Two ellipses: broad front lip, tapered rear collar, recessed interior.
    # Coordinates are artistic only, fitted to the existing wing/nacelle.
    for section in [Vector4(-0.59,0.14,0.105,0.42),Vector4(-0.27,0.13,0.09,0.36),
            Vector4(-0.59,0.105,0.072,0.42),Vector4(-0.27,0.086,0.056,0.36)]:
        for j in range(sides):
            var angle: float=TAU*float(j)/float(sides)
            points.append(Vector3(side*section.w+cos(angle)*section.y,
                0.60+sin(angle)*section.z,section.x))
    for j in range(sides):
        var k: int=(j+1)%sides
        faces.append([j,sides+j,sides+k,k])
        faces.append([2*sides+j,2*sides+k,3*sides+k,3*sides+j])
        faces.append([j,k,2*sides+k,2*sides+j])
        faces.append([sides+j,3*sides+j,3*sides+k,sides+k])
    var inlet:=_fighter_cached_hull(root,"FighterV35_Intake%s"%int(side),points,faces,tint)
    _fighter_pbr(inlet,0.30,0.52)
    var recess:=_fighter_loft(root,"FighterV35_IntakeRecess%s"%int(side),[
        [-0.295,0.088,0.60,0.058],[-0.265,0.090,0.60,0.060]],sides,Color("#222b31"))
    recess.position.x=side*0.36
    _fighter_pbr(recess,0.05,0.88)

static func _fighter_pbr(mesh: MeshInstance3D, metallic: float, roughness: float) -> void:
    var mat:=mesh.material_override as StandardMaterial3D
    if mat!=null:
        mat.metallic=metallic
        mat.roughness=roughness

# Dorsal service covers follow the same adjacent polygon-ring faces as
# the original airframe. No box hovering above curved skin.
static func _fighter_dorsal_cover(root: Node3D, side: int, tint: Color) -> MeshInstance3D:
    var front:=Vector4(0.15,0.48,0.71,0.27)
    var rear:=Vector4(0.92,0.44,0.68,0.24)
    var index: int=2 if side>0 else 5
    var surface: Array=[]
    for section in [front.lerp(rear,0.22),front.lerp(rear,0.70)]:
        for j in [index,index+1]:
            var angle: float=TAU*float(j)/16.0
            surface.append(Vector3(cos(angle)*section.y,
                section.z+sin(angle)*section.w,section.x))
    var ordered: Array=[surface[0],surface[1],surface[3],surface[2]]
    var normal: Vector3=(ordered[1]-ordered[0]).cross(ordered[3]-ordered[0]).normalized()
    if normal.y<0.0:
        normal=-normal
    var center: Vector3=(ordered[0]+ordered[1]+ordered[2]+ordered[3])*0.25
    var points: Array=[]
    for depth in [-0.006,0.008]:
        for p in ordered:
            var point: Vector3=p
            points.append(center.lerp(point,0.88)+normal*float(depth))
    return _fighter_solid(root,"FighterV1_PanelServicio%s"%side,points,
        [[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]],tint)

# Shared immutable, mipmapped finish following Bastion's native PBR approach.
# Materials remain per instance; the low fleet LOD uses untextured solids.
static func _fighter_apply_microfinish(root: Node3D) -> void:
    if _fighter_surface_grain==null:
        var image:=Image.create(64,64,false,Image.FORMAT_RGBA8)
        for y in range(64):
            for x in range(64):
                var fine: float=float((x*73+y*151+x*y*29+17)%251)/250.0
                var brushed: float=float((x*3+y*7)%19)/18.0
                var shade: float=0.82+0.18*(0.68*fine+0.32*brushed)
                image.set_pixel(x,y,Color(shade,shade,shade,1.0))
        image.generate_mipmaps()
        _fighter_surface_grain=ImageTexture.create_from_image(image)
    for node in root.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        var label: String=str(part.name)
        if not (label=="FighterV1_Fuselaje" or label=="FighterBellyAccess" or
                label.begins_with("FighterV3_Nacela") or label.begins_with("FighterNacelle") or label.begins_with("FighterShoulder") or label.begins_with("FighterV1_Deriva") or
                label.begins_with("FighterV1_Ala") or label.begins_with("FighterV1_Tobera") or label.begins_with("FighterNozzlePetals") or label.begins_with("FighterCanopySill") or label=="FighterCanopyFairing" or
                label.begins_with("FighterV1_PanelServicio") or label.begins_with("FighterV35_Wing") or
                label.begins_with("FighterV35_LowerAccess") or label.begins_with("FighterWingAccess") or label.begins_with("FighterWingSeam") or label.begins_with("FighterFinLeading") or label.begins_with("FighterFinTrailing") or label.begins_with("FighterAftSpine") or label.begins_with("FighterFlapInner") or label.begins_with("FighterFlapOuter") or label=="FighterV3_FlapSkin" or
                label.begins_with("FighterHinge") or bool(part.get_meta("fighter_enamel_v314",false))):
            continue
        var mat:=part.material_override as StandardMaterial3D
        if mat==null:
            continue
        mat.albedo_texture=_fighter_surface_grain
        if bool(part.get_meta("fighter_enamel_v314",false)):
            mat.roughness_texture=_fighter_surface_grain
        mat.uv1_triplanar=true
        mat.uv1_scale=Vector3(2.4,2.4,2.4)
        mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

# Primary enamel and darker underside share an authored material hierarchy.
static func _fighter_enamel(part: MeshInstance3D, secondary: bool=false) -> void:
    part.set_meta("fighter_enamel_v314",true)
    part.set_meta(TANK_PAINT_META,"dark" if secondary else "accent")
    _fighter_pbr(part,0.16 if secondary else 0.22,0.79 if secondary else 0.74)
    (part.material_override as StandardMaterial3D).metallic_specular=0.28

# A sealed side stripe follows one actual polygon face of the forward fuselage.
static func _fighter_nose_enamel(root: Node3D, side: int, sides: int, tint: Color) -> MeshInstance3D:
    var front:=Vector4(-1.35,0.30,0.75,0.22)
    var rear:=Vector4(-0.68,0.43,0.75,0.29)
    var index: int=1 if sides>=16 else 0
    if side<0:
        index=int(sides/2.0)-1-index
    return _fighter_ring_enamel(root,"FaccionFighterMorro%s"%side,side,sides,index,front,rear,tint)

# Reuse fitted ring-face geometry for the aft dorsal shoulders.
static func _fighter_ring_enamel(root: Node3D,label: String,side: int,sides: int,index: int,front: Vector4,rear: Vector4,tint: Color,secondary: bool=false) -> MeshInstance3D:
    var surface: Array=[]
    for section in [front.lerp(rear,0.08),front.lerp(rear,0.82)]:
        for j in [index,index+1]:
            var angle: float=TAU*float(j)/float(sides)
            surface.append(Vector3(cos(angle)*section.y,
                section.z+sin(angle)*section.w,section.x))
    var ordered: Array=[surface[0],surface[1],surface[3],surface[2]]
    var normal: Vector3=(ordered[1]-ordered[0]).cross(ordered[3]-ordered[0]).normalized()
    if normal.x*side<0.0:
        normal=-normal
    var center: Vector3=(ordered[0]+ordered[1]+ordered[2]+ordered[3])*0.25
    var points: Array=[]
    for depth in [-0.006,0.009]:
        for p in ordered:
            var point: Vector3=p
            points.append(center.lerp(point,0.92)+normal*float(depth))
    var panel:=_fighter_solid(root,label,points,
        [[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]],tint)
    _fighter_enamel(panel,secondary)
    return panel

# Two closed layers on the exposed rear nacelle facet: a dark mechanical
# gasket and its smaller satin service cover. No floating rivets or new shader.
static func _fighter_nacelle_access(root: Node3D, side: int, sides: int) -> void:
    var front:=Vector4(0.98,0.23,0.64,0.17)
    var rear:=Vector4(1.53,0.18,0.64,0.14)
    var index: int=0 if side>0 else int(sides/2.0)-1
    var surface: Array=[]
    for station in [front.lerp(rear,0.22),front.lerp(rear,0.86)]:
        for j in [index,index+1]:
            var angle: float=TAU*float(j)/float(sides)
            surface.append(Vector3(float(side)*0.24+cos(angle)*station.y,
                station.z+sin(angle)*station.w,station.x))
    var ordered: Array=[surface[0],surface[1],surface[3],surface[2]]
    var outward: Vector3=(ordered[1]-ordered[0]).cross(ordered[3]-ordered[0]).normalized()
    if outward.x*side<0.0:
        outward=-outward
    var center: Vector3=(ordered[0]+ordered[1]+ordered[2]+ordered[3])*0.25
    for layer in range(2):
        var points: Array=[]
        var depths: Array=[-0.004,0.006] if layer==0 else [0.003,0.012]
        var inset: float=0.94 if layer==0 else 0.67
        for depth in depths:
            for p in ordered:
                var point: Vector3=p
                points.append(center.lerp(point,inset)+outward*float(depth))
        var part:=_fighter_solid(root,("FighterNacelleSeal%s" if layer==0 else "FighterNacelleCover%s")%side,
            points,[[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]],
            Color("#2f3940") if layer==0 else Color("#68747a"))
        _fighter_pbr(part,0.35 if layer==0 else 0.54,0.74 if layer==0 else 0.64)
        (part.material_override as StandardMaterial3D).metallic_specular=0.32

# Two nested closed layers on the real upper-side fuselage facet.
static func _fighter_shoulder_access(root: Node3D, side: int, sides: int) -> void:
    var front:=Vector4(-0.68,0.43,0.75,0.29)
    var rear:=Vector4(0.15,0.48,0.71,0.27)
    var surface: Array=[]
    for station in [front.lerp(rear,0.15),front.lerp(rear,0.82)]:
        var a: float=TAU/float(sides)
        var b: float=2.0*a
        var pa:=Vector3(float(side)*cos(a)*station.y,station.z+sin(a)*station.w,station.x)
        var pb:=Vector3(float(side)*cos(b)*station.y,station.z+sin(b)*station.w,station.x)
        # Coarser ring facets need a narrower inboard margin at the canopy.
        for t in [0.08,0.56 if sides<16 else 0.64]:
            surface.append(pa.lerp(pb,float(t)))
    var ordered: Array=[surface[0],surface[1],surface[3],surface[2]]
    var normal: Vector3=(ordered[1]-ordered[0]).cross(ordered[3]-ordered[0]).normalized()
    if normal.y<0.0:
        normal=-normal
    var center: Vector3=(ordered[0]+ordered[1]+ordered[2]+ordered[3])*0.25
    for layer in range(2):
        var points: Array=[]
        var depths: Array=[-0.003,0.005] if layer==0 else [0.002,0.010]
        var inset: float=0.96 if layer==0 else 0.68
        for depth in depths:
            for p in ordered:
                var point: Vector3=p
                points.append(center.lerp(point,inset)+normal*float(depth))
        var part:=_fighter_solid(root,("FighterShoulderSeal%s" if layer==0 else "FighterShoulderCover%s")%side,
            points,[[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]],
            Color("#303d46") if layer==0 else Color("#65717a"))
        _fighter_pbr(part,0.29 if layer==0 else 0.48,0.78 if layer==0 else 0.66)
        (part.material_override as StandardMaterial3D).metallic_specular=0.30

# A closed curved skin follows the actual longitudinal rings. This is
# deliberately broad factory-painted bodywork, not a decal or a new silhouette.
static func _fighter_curved_skin(root: Node3D,label: String,stations: Array,sides: int,
        first: int,last: int,outer: float,inner: float,tint: Color) -> MeshInstance3D:
    var width: int=last-first+1
    var rows: int=stations.size()
    var layer_size: int=width*rows
    var points: Array=[]
    var faces: Array=[]
    for scale_ in [outer,inner]:
        for station in stations:
            var section: Vector4=station
            for j in range(first,last+1):
                var angle: float=TAU*float(j)/float(sides)
                points.append(Vector3(cos(angle)*section.y*float(scale_),
                    section.z+sin(angle)*section.w*float(scale_),section.x))
    for r in range(rows-1):
        for j in range(width-1):
            var a: int=r*width+j
            var b: int=a+width
            faces.append([a,a+1,b+1,b])
            faces.append([layer_size+a,layer_size+b,layer_size+b+1,layer_size+a+1])
        var left: int=r*width
        var right: int=left+width-1
        faces.append([left,left+width,layer_size+left+width,layer_size+left])
        faces.append([right,layer_size+right,layer_size+right+width,right+width])
    for j in range(width-1):
        var end: int=(rows-1)*width+j
        faces.append([j,layer_size+j,layer_size+j+1,j+1])
        faces.append([end,end+1,layer_size+end+1,layer_size+end])
    # All constructed faces use mathematical outward winding; Godot uses clockwise.
    for face in faces:
        face.reverse()
    return _fighter_cached_hull(root,label,points,faces,tint)

# The exposed nacelle rim stays open. Discrete closed metallic petals are
# fitted to its polygon faces; darker spaces between them read as seams.
static func _fighter_nozzle_petals(root: Node3D,side: int,sides: int) -> MeshInstance3D:
    var points: Array=[]
    var faces: Array=[]
    var center:=Vector3(float(side)*0.24,0.64,0.0)
    for j in range(0,sides,2):
        var start: float=TAU*float(j)/float(sides)
        var end: float=TAU*float(j+1)/float(sides)
        var direction_a:=Vector3(cos(start),sin(start),0.0)
        var direction_b:=Vector3(cos(end),sin(end),0.0)
        var vertices: Array=[]
        for ring in [Vector2(0.143,1.835),Vector2(0.143,1.948),
                Vector2(0.152,1.835),Vector2(0.158,1.948)]:
            for u in [0.08,0.92]:
                var section: Vector2=ring
                var point: Vector3=center+direction_a.lerp(direction_b,float(u))*section.x
                point.z=section.y
                vertices.append(point)
        var centroid:=Vector3.ZERO
        for vertex in vertices:
            centroid+=vertex as Vector3
        centroid/=8.0
        var offset: int=points.size()
        points.append_array(vertices)
        for raw in [[0,1,3,2],[4,6,7,5],[0,4,5,1],[2,3,7,6],[0,2,6,4],[1,5,7,3]]:
            var face: Array=raw.duplicate()
            var a: Vector3=vertices[face[0]]
            var b: Vector3=vertices[face[1]]
            var c: Vector3=vertices[face[2]]
            if (b-a).cross(c-a).dot(a-centroid)>0.0:
                face.reverse()
            for k in range(face.size()):
                face[k]=int(face[k])+offset
            faces.append(face)
    var petals:=_fighter_cached_hull(root,"FighterNozzlePetals%s"%side,points,faces,Color("#7c8589"))
    _fighter_pbr(petals,0.68,0.52)
    (petals.material_override as StandardMaterial3D).metallic_specular=0.34
    return petals

# Convex clipped service panels follow the same planar wing surface at every vertex.
static func _fighter_chamfer_plan(plan: Array, scale_: float, cut: float) -> Array:
    var center:=Vector2.ZERO
    for vertex in plan:
        center+=vertex as Vector2
    center/=float(plan.size())
    var scaled: Array=[]
    for vertex in plan:
        scaled.append(center.lerp(vertex as Vector2,scale_))
    var result: Array=[]
    for i in range(scaled.size()):
        var corner: Vector2=scaled[i]
        var previous: Vector2=scaled[(i+scaled.size()-1)%scaled.size()]
        var following: Vector2=scaled[(i+1)%scaled.size()]
        result.append(corner.lerp(previous,cut))
        result.append(corner.lerp(following,cut))
    return result

static func _fighter_wing_hatch_layer(root: Node3D,label: String,side: float,
        plan: Array,low: float,high: float,tint: Color) -> MeshInstance3D:
    var points: Array=[]
    var faces: Array=[]
    var count: int=plan.size()
    var lower: Array=[]
    var upper: Array=[]
    for depth in [low,high]:
        for uv_ in plan:
            var uv: Vector2=uv_
            points.append(Vector3(side*uv.x,_fighter_wing_top(uv.x)+float(depth),uv.y))
    for i in range(count):
        lower.append(i)
        upper.append(count+i)
        var following: int=(i+1)%count
        faces.append([i,following,count+following,count+i])
    faces.append(lower)
    faces.append(upper)
    return _fighter_solid(root,label,points,faces,tint)

# A dark fitted gasket, inset satin hatch and restrained spanwise seam replace
# the simple rectangular wing patch. The hero latch is supported by the lid.
static func _fighter_wing_service(root: Node3D,side: int,hero: bool) -> void:
    var s: float=float(side)
    var plan: Array=[Vector2(0.83,0.15),Vector2(1.09,0.29),Vector2(1.08,0.44),Vector2(0.79,0.35)]
    var gasket:=_fighter_wing_hatch_layer(root,"FighterV35_WingAccess%s"%side,s,
        _fighter_chamfer_plan(plan,1.0,0.16),-0.009,0.009,Color("#303d46"))
    _fighter_pbr(gasket,0.24,0.78)
    var lid:=_fighter_wing_hatch_layer(root,"FighterWingAccessLid%s"%side,s,
        _fighter_chamfer_plan(plan,0.80,0.20),0.006,0.017,Color("#65717a"))
    _fighter_pbr(lid,0.40,0.62)
    var seam:=_fighter_wing_hatch_layer(root,"FighterWingSeam%s"%side,s,
        [Vector2(0.52,0.64),Vector2(1.14,0.64),Vector2(1.14,0.657),Vector2(0.52,0.657)],
        -0.002,0.0035,Color("#35434d"))
    _fighter_pbr(seam,0.18,0.82)
    if hero:
        var latch:=_fighter_wing_hatch_layer(root,"FighterWingAccessLatch%s"%side,s,
            [Vector2(0.919,0.292),Vector2(0.969,0.292),Vector2(0.969,0.308),Vector2(0.919,0.308)],
            0.016,0.0225,Color("#939da5"))
        _fighter_pbr(latch,0.56,0.46)

# Fitted erosion-resistant edges on the actual fin leading and trailing faces.
# Four inset points follow the original face; the hidden layer overlaps it.
static func _fighter_fin_edge(root: Node3D,fin: Array,side: int,leading: bool) -> void:
    var a: Vector3=fin[0 if leading else 1]
    var b: Vector3=fin[4 if leading else 5]
    var c: Vector3=fin[7 if leading else 6]
    var d: Vector3=fin[3 if leading else 2]
    var outward: Vector3=(b-a).cross(d-a).normalized()
    if outward.z*(-1.0 if leading else 1.0)<0.0:
        outward=-outward
    var points: Array=[]
    for depth in [-0.004,0.010]:
        for uv_ in [Vector2(0.10,0.10),Vector2(0.90,0.10),Vector2(0.90,0.93),Vector2(0.10,0.93)]:
            var uv: Vector2=uv_
            var point: Vector3=a.lerp(d,uv.y).lerp(b.lerp(c,uv.y),uv.x)
            points.append(point+outward*float(depth))
    var edge_label: String="FighterFinLeading" if leading else "FighterFinTrailing"
    var strip:=_fighter_solid(root,"%s%s"%[edge_label,side],points,
        [[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]],
        Color("#78848c") if leading else Color("#69747c"))
    _fighter_pbr(strip,0.54,0.59)
    (strip.material_override as StandardMaterial3D).metallic_specular=0.29

static func _fighter_v1(model: Node3D, faction: int, art_level: int) -> void:
    var hero: bool=art_level>=13
    var root := Node3D.new()
    root.name = "FighterAirframe"
    model.add_child(root)
    var skin := Color("#56636d")
    var edge := Color("#343f49")
    var canopy := Color("#345263")
    var sides: int = 16 if hero else (10 if art_level>=8 else 8)
    var body:=_fighter_loft(root,"FighterV1_Fuselaje",[
        [-2.43,0.035,0.72,0.035],[-1.98,0.15,0.72,0.12],
        [-1.35,0.30,0.75,0.22],[-0.68,0.43,0.75,0.29],
        [0.15,0.48,0.71,0.27],[0.92,0.44,0.68,0.24],
        [1.53,0.35,0.67,0.19],[1.88,0.27,0.67,0.15]],sides,skin)
    _fighter_pbr(body,0.34,0.68)
    (body.material_override as StandardMaterial3D).metallic_specular=0.30
    # Matte ceramic radome follows the forward loft and ends before the painted nose.
    # The closed cap overlaps the original volume; no open gap or floating ring.
    var radome:=_fighter_loft(root,"FighterRadome",[
        [-2.432,0.0359,0.72,0.0359],[-2.02,0.14325,0.72,0.1150]],sides,Color("#35434b"))
    _fighter_pbr(radome,0.06,0.89)
    (radome.material_override as StandardMaterial3D).metallic_specular=0.24
    # Broad top paint breaks the long gray fuselage into an intentional livery.
    var first: int=int(floor(float(sides)*0.125))
    var last: int=int(ceil(float(sides)*0.375))
    var nose_a:=Vector4(-1.98,0.15,0.72,0.12)
    var nose_b:=Vector4(-1.35,0.30,0.75,0.22)
    var spine_a:=Vector4(0.15,0.48,0.71,0.27)
    var spine_b:=Vector4(0.92,0.44,0.68,0.24)
    var nose_paint:=_fighter_curved_skin(root,"FaccionFighterProa",
        [nose_a.lerp(nose_b,0.12),nose_a.lerp(nose_b,0.94)],sides,first,last,1.012,0.985,faction_paint_color(faction))
    _fighter_enamel(nose_paint)
    var spine_paint:=_fighter_curved_skin(root,"FaccionFighterLomo",
        [spine_a.lerp(spine_b,0.045),spine_a.lerp(spine_b,0.955)],sides,first,last,1.012,0.985,faction_paint_color(faction))
    _fighter_enamel(spine_paint)
    if art_level>=8:
        # Fitted aft service spine between the twin fins, clear of the nozzles.
        # The lid overlaps the gasket radially, with exposed end bands.
        var aft_front:=Vector4(1.53,0.35,0.67,0.19)
        var aft_rear:=Vector4(1.88,0.27,0.67,0.15)
        var aft_first: int=int(floor(float(sides)*0.25-0.5))
        var aft_last: int=int(ceil(float(sides)*0.25+0.5))
        var aft_seal:=_fighter_curved_skin(root,"FighterAftSpineSeal",
            [aft_front.lerp(aft_rear,0.12),aft_front.lerp(aft_rear,0.90)],sides,aft_first,aft_last,1.027,0.985,Color("#303940"))
        _fighter_pbr(aft_seal,0.22,0.83)
        var aft_lid:=_fighter_curved_skin(root,"FighterAftSpineLid",
            [aft_front.lerp(aft_rear,0.22),aft_front.lerp(aft_rear,0.78)],sides,aft_first,aft_last,1.065,1.019,Color("#859097"))
        _fighter_pbr(aft_lid,0.52,0.57)
        (aft_lid.material_override as StandardMaterial3D).metallic_specular=0.30
    _fighter_pbr(_fighter_belly_panel(root,sides),0.20,0.68)
    var glazing := _fighter_loft(root,"FighterV1_Cabina",[
        [-1.34,0.075,0.93,0.035],[-1.03,0.21,0.98,0.15],
        [-0.62,0.23,1.00,0.19],[-0.22,0.18,0.94,0.10],
        [-0.04,0.07,0.91,0.035]],sides,canopy)
    var glass_mat := glazing.material_override as StandardMaterial3D
    # Opaque blue-gray optical coating: dielectric-biased highlights, not chrome.
    glass_mat.roughness = 0.29
    glass_mat.metallic = 0.18
    glass_mat.metallic_specular = 0.62
    # Both band sections are linearly interpolated from the real glass loft.
    # Avoid a free-floating strip or full cap over the glass.
    var front_a:=Vector4(-1.34,0.075,0.93,0.035)
    var front_b:=Vector4(-1.03,0.21,0.98,0.15)
    var band:=_fighter_canopy_band(root,"FighterCanopyFrameFront",
        front_a.lerp(front_b,0.86),front_b,sides,edge)
    _fighter_pbr(band,0.58,0.45)
    if art_level>=8:
        # Distinct optical windshield and solid aft transition fairing.
        # The latter must emerge from the fuselage, not follow buried glass.
        # Its lower section is embedded, and the tapered end blends into the spine.
        var screen:=_fighter_curved_skin(root,"FighterWindshield",
            [front_a.lerp(front_b,0.04),front_a.lerp(front_b,0.82)],
            sides,0,int(sides/2.0),1.025,0.985,Color("#42677b"))
        _fighter_pbr(screen,0.12,0.36)
        (screen.material_override as StandardMaterial3D).metallic_specular=0.48
        var fairing:=_fighter_loft(root,"FighterCanopyFairing",[
            [-0.216,0.20,0.953,0.101],[-0.075,0.22,0.948,0.110],
            [0.12,0.145,0.920,0.075]],sides,Color("#78858e"))
        _fighter_pbr(fairing,0.31,0.71)
        (fairing.material_override as StandardMaterial3D).metallic_specular=0.29
    if hero:
        var rear_a:=Vector4(-0.62,0.23,1.00,0.19)
        var rear_b:=Vector4(-0.22,0.18,0.94,0.10)
        var rear_band:=_fighter_canopy_band(root,"FighterCanopyFrameRear",
            rear_a.lerp(rear_b,0.88),rear_b,sides,edge)
        _fighter_pbr(rear_band,0.58,0.45)
    for side in [-1,1]:
        var s: float = float(side)
        if art_level>=8:
            var rail_first: int=0 if side>0 else int(sides/2.0)-1
            var rail:=_fighter_curved_skin(root,"FighterCanopySill%s"%side,
                [Vector4(-1.03,0.21,0.98,0.15),Vector4(-0.62,0.23,1.00,0.19),Vector4(-0.22,0.18,0.94,0.10)],
                sides,rail_first,rail_first+1,1.025,0.982,Color("#28343c"))
            _fighter_pbr(rail,0.44,0.61)
        _fighter_control_surface(root,side,skin,art_level)
        _fighter_nose_enamel(root,side,sides,faction_paint_color(faction))
        if art_level>=8:
            _fighter_shoulder_access(root,side,sides)
        # Subtle darker material break along the swept leading edge.
        var trim:=_fighter_skin_panel(root,"FighterV35_WingEdge%s"%side,s,
            [Vector2(0.52,-0.49),Vector2(1.71,0.48),Vector2(1.65,0.55),Vector2(0.55,-0.37)],
            true,skin.darkened(0.16))
        _fighter_pbr(trim,0.30,0.59)
        if art_level>=8:
            _fighter_wing_service(root,side,hero)
        if hero:
            var panel_bottom:=_fighter_skin_panel(root,"FighterV35_LowerAccess%s"%side,s,
                [Vector2(0.76,0.25),Vector2(1.19,0.34),Vector2(1.19,0.57),Vector2(0.73,0.48)],
                false,skin.darkened(0.07))
            _fighter_pbr(panel_bottom,0.20,0.68)
        var fin: Array = [
            Vector3(s*0.27,0.66,0.85),Vector3(s*0.25,0.66,1.73),
            Vector3(s*0.52,1.51,1.51),Vector3(s*0.49,1.51,1.19),
            Vector3(s*0.35,0.66,0.85),Vector3(s*0.33,0.66,1.73),
            Vector3(s*0.56,1.51,1.51),Vector3(s*0.53,1.51,1.19)]
        var tail:=_fighter_solid(root,"FighterV1_Deriva%s"%side,fin,
            [[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]],edge)
        _fighter_pbr(tail,0.37,0.55)
        if art_level>=8:
            _fighter_fin_edge(root,fin,side,true)
            _fighter_fin_edge(root,fin,side,false)
        # Side livery lies inside the actual outer tail triangle; visible
        # from low tactical camera angles as well as the dorsal wing panels.
        var a: Vector3=fin[4]
        var b: Vector3=fin[5]
        var d: Vector3=fin[6]
        var badge_points: Array=[]
        var outward: Vector3=(b-a).cross(d-a).normalized()
        if outward.x*s<0.0:
            outward=-outward
        for offset in [-0.004,0.008]:
            for uv in [Vector2(0.07,0.15),Vector2(0.77,0.15),Vector2(0.07,0.86)]:
                badge_points.append(a+(b-a)*uv.x+(d-a)*uv.y+outward*float(offset))
        var tail_badge:=_fighter_solid(root,"FaccionFighterDeriva%s"%side,badge_points,
            [[0,1,2],[3,5,4],[0,3,4,1],[1,4,5,2],[2,5,3,0]],faction_paint_color(faction))
        _fighter_enamel(tail_badge)
        if art_level>=8:
            # The inboard face should read as the same aircraft from above.
            var inner_a: Vector3=fin[0]
            var inner_b: Vector3=fin[1]
            var inner_d: Vector3=fin[2]
            var inward: Vector3=(inner_b-inner_a).cross(inner_d-inner_a).normalized()
            if inward.x*s>0.0:
                inward=-inward
            var inner_points: Array=[]
            for depth in [-0.004,0.008]:
                for uv in [Vector2(0.08,0.16),Vector2(0.76,0.16),Vector2(0.08,0.84)]:
                    inner_points.append(inner_a+(inner_b-inner_a)*uv.x+(inner_d-inner_a)*uv.y+inward*float(depth))
            var inside:=_fighter_solid(root,"FaccionFighterDerivaInterior%s"%side,inner_points,
                [[0,1,2],[3,5,4],[0,3,4,1],[1,4,5,2],[2,5,3,0]],faction_paint_color(faction))
            _fighter_enamel(inside,true)
            var dorsal_index: int=int(sides/4.0)-1
            if side<0:
                dorsal_index=int(sides/2.0)-1-dorsal_index
            _fighter_ring_enamel(root,"FaccionFighterEspina%s"%side,side,sides,dorsal_index,
                Vector4(0.92,0.44,0.68,0.24),Vector4(1.53,0.35,0.67,0.19),faction_paint_color(faction),true)
        # Swept enamel follows the wing silhouette, rather than a tiny square.
        # It clears the leading trim, access panels and moving flap.
        var livery_plan: Array=[Vector2(1.22,0.34),Vector2(1.64,0.57),
            Vector2(1.61,0.73),Vector2(1.22,0.65)]
        var dorsal_mark:=_fighter_skin_panel(root,"FaccionFighterFranja%s"%side,s,
            livery_plan,true,faction_paint_color(faction))
        _fighter_enamel(dorsal_mark)
        # Matching ventral enamel is part of the closed wing skin, not a floating decal.
        # Retain the low-cost fleet silhouette; detailed tactical and review LODs
        # expose faction identity even when the aircraft banks or is seen below.
        if art_level>=8:
            var ventral:=_fighter_skin_panel(root,"FaccionFighterVentral%s"%side,s,
                livery_plan,false,faction_paint_color(faction))
            _fighter_enamel(ventral,true)
        # Twin closed side volumes merge into the central fuselage; low
        # contrast inset dark openings keep a recognizable aircraft silhouette.
        var nacelle:=_fighter_loft(root,"FighterV3_Nacela%s"%side,[
            [-0.82,0.035,0.66,0.045],[-0.46,0.17,0.65,0.14],
            [0.15,0.23,0.64,0.18],[0.98,0.23,0.64,0.17],
            [1.53,0.18,0.64,0.14],[1.86,0.145,0.64,0.13]],sides,skin.darkened(0.05))
        nacelle.position.x=s*0.24
        _fighter_pbr(nacelle,0.38,0.56)
        if art_level>=8:
            _fighter_nacelle_access(root,side,sides)
        _fighter_intake(root,s,art_level,edge)
        var nozzle:=_fighter_annulus(root,"FighterV1_Tobera%s"%side,Vector3(s*0.24,0.64,1.89),
            0.145,0.105,0.15,sides,Color("#505960"))
        _fighter_pbr(nozzle,0.64,0.43)
        if art_level>=8:
            _fighter_nozzle_petals(root,side,sides)
        # The former dark cylinder sat inside the solid fuselage end (z=1.88).
        # Move a fitted, opaque termination behind that end but inside the
        # annular rim (rear lip z=1.965). The visible opening is truly recessed.
        var outlet:=_fighter_loft(root,"FighterV1_Salida%s"%side,[
            [1.89,0.106,0.64,0.106],[1.91,0.106,0.64,0.106]],sides,Color("#202428"))
        outlet.position.x=s*0.24
        _fighter_pbr(outlet,0.0,0.94)
        (outlet.material_override as StandardMaterial3D).metallic_specular=0.16
        # Recessed annular metallic lining behind the original open nozzle lip.
        # It overlaps the termination by 0.003; the dark central disk stays visible.
        if art_level>=8:
            var liner:=_fighter_annulus(root,"FighterExhaustLiner%s"%side,Vector3(s*0.24,0.64,1.916),
                0.094,0.064,0.018,sides,Color("#717b80"))
            _fighter_pbr(liner,0.58,0.63)
            (liner.material_override as StandardMaterial3D).metallic_specular=0.31
        if hero:
            var cover:=_fighter_dorsal_cover(root,side,skin.darkened(0.17))
            _fighter_pbr(cover,0.26,0.62)
            _sphere(root,"FighterV1_Luz%s"%side,Vector3(s*1.86,0.67,0.73),
                Vector3(0.08,0.055,0.13),Color("#a34c42") if side<0 else Color("#46956c"))
    # Fixed preallocated visuals; only the child rig moves, not the tactical root.
    _fighter_damage_setup(root,art_level)
    if art_level<8:
        for effect_name in ["FighterDamageScar","FighterDamageScorch","FighterImpactFlash","FighterAttackFlash"]:
            var effect:=root.get_node_or_null(effect_name) as MeshInstance3D
            if effect!=null and effect.mesh is SphereMesh:
                var primitive:=effect.mesh as SphereMesh
                primitive.radial_segments=8
                primitive.rings=4
    model.set_meta("fighter_art_revision","V3 candidate")
    model.set_meta("fighter_fx_revision","3.1")
    model.set_meta("fighter_surface_revision","3.2")
    model.set_meta("fighter_damage_readability_revision","3.2")
    model.set_meta("fighter_effect_finish_revision","3.4")
    model.set_meta("fighter_panel_finish_revision","3.5")
    model.set_meta("fighter_ventral_finish_revision","3.7")
    model.set_meta("fighter_dorsal_finish_revision","3.8")
    model.set_meta("fighter_optical_finish_revision","3.9")
    model.set_meta("fighter_microfinish_revision","3.10")
    model.set_meta("fighter_smoke_finish_revision","3.11")
    model.set_meta("fighter_damage_finish_revision","3.12")
    model.set_meta("fighter_livery_finish_revision","3.13")
    model.set_meta("fighter_faction_art_revision","3.14")
    model.set_meta("fighter_satin_art_revision","3.15")
    model.set_meta("fighter_mechanical_finish_revision","3.16")
    model.set_meta("fighter_dorsal_identity_revision","3.17")
    model.set_meta("fighter_wing_service_revision","3.18")
    model.set_meta("fighter_radome_fin_revision","3.19")
    model.set_meta("fighter_aft_spine_revision","3.20")
    model.set_meta("fighter_flap_finish_revision","3.21")
    model.set_meta("fighter_exhaust_finish_revision","3.22")
    model.set_meta("fighter_canopy_finish_revision","3.23")
    model.set_meta("fighter_wing_profile_revision","3.24")
    if art_level>=8:
        _fighter_apply_microfinish(root)
    model.set_meta("fighter_candidate_revision",FIGHTER_CANDIDATE_REVISION)
    # Save instance material colors; do not darken faction markings.
    for part_name in ["FighterV1_Fuselaje","FighterV1_Cabina","FighterBellyAccess",
            "FighterV3_Nacela-1","FighterV3_Nacela1","FighterV1_Deriva-1","FighterV1_Deriva1",
            "FighterV1_PanelServicio-1","FighterV1_PanelServicio1",
            "FighterNacelleSeal-1","FighterNacelleSeal1","FighterNacelleCover-1","FighterNacelleCover1",
            "FighterShoulderSeal-1","FighterShoulderSeal1","FighterShoulderCover-1","FighterShoulderCover1",
            "FighterNozzlePetals-1","FighterNozzlePetals1","FighterCanopySill-1","FighterCanopySill1",
            "FighterRadome","FighterFinLeading-1","FighterFinLeading1","FighterFinTrailing-1","FighterFinTrailing1",
            "FighterAftSpineSeal","FighterAftSpineLid","FighterV35_WingAccess-1","FighterV35_WingAccess1",
            "FighterWingAccessLid-1","FighterWingAccessLid1","FighterWingAccessLatch-1","FighterWingAccessLatch1",
            "FighterWingSeam-1","FighterWingSeam1",
            "FighterFlap-1/FighterFlapInner-1","FighterFlap1/FighterFlapInner1",
            "FighterFlap-1/FighterFlapOuter-1","FighterFlap1/FighterFlapOuter1",
            "FighterFlap-1/FighterV3_FlapSkin","FighterFlap1/FighterV3_FlapSkin",
            "FighterHinge-1","FighterHinge1","FighterExhaustLiner-1","FighterExhaustLiner1",
            "FighterWindshield","FighterCanopyFairing","FighterCanopyFrameFront","FighterCanopyFrameRear"]:
        var part:=root.get_node_or_null(part_name) as MeshInstance3D
        if part!=null and part.material_override is StandardMaterial3D:
            part.set_meta("fighter_base_albedo",(part.material_override as StandardMaterial3D).albedo_color)
    model.set_meta("fighter_art_lod",art_level)
    model.set_meta("fighter_damage_stage",0)
    apply_faction_palette(model,faction)
    set_fighter_damage(model,0)

# All effects are stylized 3D presentation. No tactical HP or damage calculation.
static func _fighter_effect_volume(root: Node3D, label: String, pos: Vector3,
        extent: Vector3, stations: Array, sides: int, tint: Color) -> MeshInstance3D:
    # The existing closed loft uses Z as its long axis. Rotate it upright;
    # scale and animation stay in local coordinates with no new mesh per frame.
    var mesh := _fighter_loft(root,label,stations,sides,tint)
    mesh.position=pos
    mesh.rotation_degrees.x=-90.0
    mesh.scale=extent
    return mesh

# Closed stylized flame with offset rings and irregular radii.
static func _fighter_flame_volume(root: Node3D, sides: int) -> MeshInstance3D:
    var stations: Array=[
        Vector4(-0.50,0.30,0.00,0.26),Vector4(-0.32,0.48,0.04,0.39),
        Vector4(-0.07,0.34,-0.07,0.29),Vector4(0.23,0.23,-0.18,0.21),
        Vector4(0.50,0.055,-0.30,0.05)]
    var offsets: Array=[0.0,-0.04,0.06,0.16,0.30]
    var points: Array=[]
    var faces: Array=[]
    for i in range(stations.size()):
        var section: Vector4=stations[i]
        for j in range(sides):
            var angle: float=TAU*float(j)/float(sides)
            var ripple: float=1.0+0.10*sin(angle*3.0+float(i)*0.8)
            points.append(Vector3(float(offsets[i])+cos(angle)*section.y*ripple,
                section.z+sin(angle)*section.w*ripple,section.x))
    for i in range(stations.size()-1):
        for j in range(sides):
            var k: int=(j+1)%sides
            faces.append([(i+1)*sides+j,(i+1)*sides+k,i*sides+k,i*sides+j])
    var first: Array=[]
    var last: Array=[]
    for j in range(sides):
        first.append(j)
        last.append((stations.size()-1)*sides+j)
    faces.append(first)
    last.reverse()
    faces.append(last)
    var mesh:=_fighter_cached_hull(root,"FighterDamageFlame",points,faces,Color("#cf5d22"))
    if sides>=10:
        # Preserve the sealed sculpt and its normals; add a warm-to-dark
        # pigment gradient in a separate immutable mesh shared by both tongues.
        if not _fighter_flame_meshes.has(sides):
            var arrays: Array=mesh.mesh.surface_get_arrays(0)
            var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            var colors:=PackedColorArray()
            for p in vertices:
                var t: float=clampf(p.z+0.5,0.0,1.0)
                var pigment: Color=Color("#fff2b0").lerp(Color("#ffad48"),smoothstep(0.0,0.48,t))
                pigment=pigment.lerp(Color("#bc3618"),smoothstep(0.48,1.0,t))
                colors.append(pigment)
            arrays[Mesh.ARRAY_COLOR]=colors
            var graded:=ArrayMesh.new()
            graded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
            _fighter_flame_meshes[sides]=graded
        mesh.mesh=_fighter_flame_meshes[sides] as ArrayMesh
        var mat:=mesh.material_override as StandardMaterial3D
        mat.albedo_color=Color.WHITE
        mat.vertex_color_use_as_albedo=true
    mesh.position=Vector3(0.64,1.04,0.50)
    mesh.rotation_degrees=Vector3(-90,0,-8)
    mesh.scale=Vector3(0.44,0.40,0.62)
    mesh.set_meta("fighter_fx_rest",mesh.transform)
    return mesh

# Irregular, smooth shaded closed smoke volume. One immutable indexed mesh
# serves all detailed puffs and aircraft. Local pigment grades toward the
# crown, reducing the hard visual transition between individual lobes.
static func _fighter_organic_smoke_mesh() -> ArrayMesh:
    if _fighter_smoke_sculpt!=null:
        return _fighter_smoke_sculpt
    const SIDES: int=10
    var rings: Array[Vector4]=[Vector4(-0.455,0.14,0.13,-0.035),
        Vector4(-0.34,0.34,0.31,-0.055),Vector4(-0.19,0.47,0.43,-0.025),
        Vector4(-0.025,0.51,0.46,0.035),Vector4(0.14,0.46,0.42,0.07),
        Vector4(0.30,0.35,0.32,0.09),Vector4(0.43,0.19,0.18,0.10)]
    var points:=PackedVector3Array([Vector3(-0.04,0,-0.5)])
    for i in range(rings.size()):
        var section: Vector4=rings[i]
        for j in range(SIDES):
            var angle: float=TAU*float(j)/float(SIDES)
            var ripple: float=1.0+0.10*sin(3.0*angle+0.73*float(i))+0.055*cos(5.0*angle-0.61*float(i))
            points.append(Vector3(section.w+cos(angle)*section.y*ripple,
                0.045*sin(float(i)*0.8)+sin(angle)*section.z*ripple,section.x))
    points.append(Vector3(0.10,0.045*sin(6.0*0.8),0.5))
    var indices:=PackedInt32Array()
    for j in range(SIDES):
        var k: int=(j+1)%SIDES
        indices.append_array(PackedInt32Array([0,1+j,1+k]))
        for i in range(rings.size()-1):
            var a: int=1+i*SIDES+j
            var b: int=1+i*SIDES+k
            indices.append_array(PackedInt32Array([a,b+SIDES,b,a,a+SIDES,b+SIDES]))
        var q: int=1+(rings.size()-1)*SIDES
        indices.append_array(PackedInt32Array([points.size()-1,q+k,q+j]))
    var normals:=PackedVector3Array()
    normals.resize(points.size())
    for i in range(0,indices.size(),3):
        var a: int=indices[i]
        var b: int=indices[i+1]
        var c: int=indices[i+2]
        var outward: Vector3=-(points[b]-points[a]).cross(points[c]-points[a])
        for k in [a,b,c]:
            normals[k]=normals[k]+outward
    var pigment:=PackedColorArray()
    for i in range(points.size()):
        normals[i]=normals[i].normalized()
        var p: Vector3=points[i]
        var shade: float=clampf(lerpf(0.62,1.0,p.z+0.5)+0.045*sin(8.0*p.x+11.0*p.y+7.0*p.z),0.60,1.0)
        pigment.append(Color(shade,shade,shade,1.0))
    var arrays: Array=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=points
    arrays[Mesh.ARRAY_INDEX]=indices
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_COLOR]=pigment
    _fighter_smoke_sculpt=ArrayMesh.new()
    _fighter_smoke_sculpt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return _fighter_smoke_sculpt

# Closed directional bursts: the bullet reads as a compact sharp spark,
# while the explosive hit has a broader irregular crown. Both are opaque,
# shared immutable meshes and never generated in the animation loop.
static func _fighter_burst_mesh(heavy: bool) -> ArrayMesh:
    if _fighter_flash_meshes.has(heavy):
        return _fighter_flash_meshes[heavy] as ArrayMesh
    var spokes: int=9 if heavy else 6
    var sides: int=spokes*2
    var points:=PackedVector3Array([Vector3(0,0.32 if heavy else 0.26,0),
        Vector3(0,-0.23 if heavy else -0.18,0)])
    for j in range(sides):
        var angle: float=TAU*float(j)/float(sides)
        var radius: float=(0.48+0.035*sin(float(j)*1.7)) if j%2==0 else (0.27 if heavy else 0.14)
        points.append(Vector3(cos(angle)*radius,0,sin(angle)*radius))
    var indices:=PackedInt32Array()
    for j in range(sides):
        var a: int=2+j
        var b: int=2+(j+1)%sides
        indices.append_array(PackedInt32Array([0,a,b,1,b,a]))
    # Above ordering is mathematical inward (Godot clockwise).
    var surface:=SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for index in indices:
        surface.add_vertex(points[index])
    surface.generate_normals()
    var mesh:=surface.commit()
    _fighter_flash_meshes[heavy]=mesh
    return mesh

static func _fighter_damage_setup(root: Node3D, art_level: int) -> void:
    var hero: bool=art_level>=13
    var fx_sides: int=12 if hero else (10 if art_level>=8 else 8)
    # Closed conformal damage marks belong to the intact right wing.
    var scar:=_fighter_skin_panel(root,"FighterDamageScar",1.0,
        [Vector2(0.57,0.02),Vector2(0.77,0.08),Vector2(0.77,0.34),Vector2(0.56,0.23)],
        true,Color("#25292d"))
    _fighter_pbr(scar,0.05,0.91)
    scar.visible=false
    var scorch:=_fighter_skin_panel(root,"FighterDamageScorch",1.0,
        [Vector2(0.51,0.43),Vector2(0.70,0.43),Vector2(0.80,0.69),Vector2(0.54,0.73)],
        true,Color("#40332d"))
    _fighter_pbr(scorch,0.0,0.96)
    scorch.visible=false
    # V3.1 D3 was entirely occluded in the actual render. Keep smoke above
    # the wing-root damage rather than inside the twin fins.
    # Rounded, overlapping puffs originate at the scorched wing root.
    # LOD6 retains the 76-triangle mesh; detailed LODs share the sculpt.
    var smoke := _fighter_effect_volume(root,"FighterDamageSmoke",Vector3(0.71,1.08,0.74),
        Vector3(0.57,0.52,0.60),[
        [-0.50,0.12,0.0,0.13],[-0.30,0.39,0.02,0.38],
        [0.0,0.50,-0.02,0.46],[0.30,0.38,0.04,0.38],
        [0.50,0.11,0.03,0.12]],8,Color("#3b4044"))
    _fighter_pbr(smoke,0.0,0.95)
    if art_level>=8:
        smoke.mesh=_fighter_organic_smoke_mesh()
        var smoke_mat:=smoke.material_override as StandardMaterial3D
        smoke_mat.albedo_color=Color("#596066")
        smoke_mat.vertex_color_use_as_albedo=true
        smoke.position=Vector3(0.71,1.10,0.74)
        smoke.scale=Vector3(0.58,0.54,0.70)
        smoke.set_meta("fighter_organic_smoke_revision","3.25")
    smoke.set_meta("fighter_fx_rest",smoke.transform)
    smoke.visible = false
    # At LOD8/13, split the previous single smoke blob into two overlapping
    # rising lobes. Reuse the sealed mesh; only the transform/material differs.
    if art_level>=8:
        var lobe:=MeshInstance3D.new()
        lobe.name="FighterSmokeLobe"
        lobe.mesh=smoke.mesh
        lobe.material_override=_material(Color("#5d646a"),0.0)
        _fighter_pbr(lobe,0.0,0.96)
        (lobe.material_override as StandardMaterial3D).vertex_color_use_as_albedo=true
        root.add_child(lobe)
        lobe.position=Vector3(0.78,1.32,0.88)
        lobe.rotation_degrees=Vector3(-70,0,-14)
        lobe.scale=Vector3(0.64,0.58,0.62)
        lobe.set_meta("fighter_fx_rest",lobe.transform)
        lobe.visible=false
        if hero:
            var crown:=MeshInstance3D.new()
            crown.name="FighterSmokeCrown"
            crown.mesh=smoke.mesh
            crown.material_override=_material(Color("#626970"),0.0)
            _fighter_pbr(crown,0.0,0.97)
            (crown.material_override as StandardMaterial3D).vertex_color_use_as_albedo=true
            root.add_child(crown)
            crown.position=Vector3(0.90,1.54,1.03)
            crown.rotation_degrees=Vector3(-60,0,18)
            crown.scale=Vector3(0.57,0.52,0.55)
            crown.set_meta("fighter_fx_rest",crown.transform)
            crown.visible=false
    var flame:=_fighter_flame_volume(root,fx_sides)
    var glow: StandardMaterial3D = flame.material_override as StandardMaterial3D
    glow.emission_enabled = true
    glow.emission = Color("#e95016")
    glow.emission_energy_multiplier=0.95
    glow.roughness=0.92
    flame.visible = false
    if art_level>=8:
        # The smaller brighter tongue protrudes from the outer shape rather
        # than being completely enclosed/occluded like the former D3 flame.
        var core:=MeshInstance3D.new()
        core.name="FighterFlameTongue"
        core.mesh=flame.mesh
        core.material_override=_material(Color("#ffc16b"),0.0)
        var core_mat:=core.material_override as StandardMaterial3D
        core_mat.roughness=0.88
        core_mat.vertex_color_use_as_albedo=true
        core_mat.emission_enabled=true
        core_mat.emission=Color("#ffac44")
        core_mat.emission_energy_multiplier=0.9
        root.add_child(core)
        core.position=Vector3(0.75,1.01,0.40)
        core.rotation_degrees=Vector3(-113,0,12)
        core.scale=Vector3(0.24,0.22,0.46)
        core.set_meta("fighter_fx_rest",core.transform)
        core.visible=false
    var impact := _sphere(root,"FighterImpactFlash",Vector3(0.0,0.98,0.18),
        Vector3(0.28,0.28,0.28),Color("#f4c56a"))
    var flash_mat: StandardMaterial3D = impact.material_override as StandardMaterial3D
    flash_mat.emission_enabled = true
    flash_mat.emission = Color("#f4c56a")
    if art_level>=8:
        impact.mesh=_fighter_burst_mesh(false)
        impact.set_meta("fighter_bullet_mesh",impact.mesh)
        impact.set_meta("fighter_blast_mesh",_fighter_burst_mesh(true))
    impact.visible = false
    var attack_flash:=_sphere(root,"FighterAttackFlash",Vector3(0.0,0.72,-2.47),
        Vector3(0.15,0.15,0.22),Color("#f2d28a"))
    var attack_mat:=attack_flash.material_override as StandardMaterial3D
    attack_mat.emission_enabled=true
    attack_mat.emission=Color("#e9bb68")
    var attack_mesh:=attack_flash.mesh as SphereMesh
    attack_mesh.radial_segments=8
    attack_mesh.rings=4
    attack_flash.visible=false
    # A distinct closed stub replaces the intact right wing at D4.
    var stump: Array = [
        Vector3(0.28,0.65,-0.79),Vector3(0.86,0.65,-0.18),
        Vector3(0.72,0.65,0.40),Vector3(0.34,0.65,1.04),
        Vector3(0.28,0.80,-0.79),Vector3(0.86,0.75,-0.18),
        Vector3(0.72,0.73,0.40),Vector3(0.34,0.77,1.04)]
    var wreck := _fighter_solid(root,"FighterWreckWing",stump,
        [[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]],Color("#41474c"))
    if art_level>=8:
        # A star-shaped footprint with alternating torn tips and notches.
        # The cap fan center is inside every edge; explicit triangles avoid
        # diagonal ambiguity on the uneven upper fracture surface.
        wreck.mesh=_fighter_fracture_mesh(root,wreck.mesh)
    wreck.visible = false
    var debris := _fighter_solid(root,"FighterWreckDebris",[
        Vector3(-0.22,-0.035,-0.12),Vector3(0.22,-0.035,0.01),
        Vector3(0.13,-0.035,0.13),Vector3(-0.16,-0.035,0.08),
        Vector3(-0.22,0.035,-0.12),Vector3(0.22,0.035,0.01),
        Vector3(0.13,0.035,0.13),Vector3(-0.16,0.035,0.08)],
        [[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]],Color("#454b51"))
    debris.position=Vector3(1.02,0.69,0.56)
    debris.visible = false

static func _fighter_fracture_mesh(root: Node3D, fallback: Mesh) -> Mesh:
    var outline: Array[Vector2]=[Vector2(0.28,-0.79),Vector2(0.70,-0.38),
        Vector2(0.84,-0.24),Vector2(0.65,-0.10),Vector2(0.91,0.04),
        Vector2(0.68,0.18),Vector2(0.79,0.38),Vector2(0.55,0.60),Vector2(0.34,1.04)]
    var heights: Array[float]=[0.80,0.75,0.82,0.71,0.81,0.70,0.79,0.73,0.77]
    var points: Array=[]
    var faces: Array=[]
    var n: int=outline.size()
    for p in outline:
        points.append(Vector3(p.x,0.65,p.y))
    for i in range(n):
        points.append(Vector3(outline[i].x,heights[i],outline[i].y))
    points.append(Vector3(0.40,0.65,-0.10))
    points.append(Vector3(0.40,0.76,-0.10))
    for i in range(n):
        var j: int=(i+1)%n
        faces.append([2*n,j,i])
        faces.append([2*n+1,n+i,n+j])
        faces.append([i,j,n+j])
        faces.append([i,n+j,n+i])
    var temporary:=_fighter_cached_hull(root,"FighterFractureSculpt",points,faces,Color("#41474c"))
    var result: Mesh=temporary.mesh
    root.remove_child(temporary)
    temporary.free()
    return result if result!=null else fallback

static func fighter_damage_stage(model: Node3D) -> int:
    return int(model.get_meta("fighter_damage_stage",0)) if is_instance_valid(model) else 0

static func _fighter_rig(model: Node3D) -> Node3D:
    if not is_instance_valid(model) or not model.has_meta("fighter_art_revision"):
        return null
    return model.get_node_or_null("FighterAirframe") as Node3D

static func _fighter_visible(rig: Node3D, part: String, enabled: bool) -> void:
    var node := rig.get_node_or_null(part) as Node3D
    if node != null:
        node.visible = enabled

# Preserve immutable intact-wing transforms; the detailed wreck plume
# originates on the remaining torn wing rather than the missing outer skin.
static func _fighter_fx_stage_rest(model: Node3D, fx: Node3D) -> Transform3D:
    var rest: Transform3D=fx.get_meta("fighter_fx_rest",fx.transform)
    if fighter_damage_stage(model)==4:
        # The low-detail plume has a shorter flat base than the detailed
        # sculpt; place both on the remaining wing, with per-layer clearance.
        var y_offset: float=-0.05
        if fx.name=="FighterDamageFlame":
            y_offset=-0.025
        elif fx.name=="FighterDamageSmoke" and int(model.get_meta("fighter_art_lod",0))<8:
            y_offset=-0.065
        rest.origin+=Vector3(-0.17,y_offset,-0.44)
    return rest

static func set_fighter_damage(model: Node3D, stage: int) -> bool:
    var rig := _fighter_rig(model)
    if rig==null or stage<0 or stage>4:
        return false
    model.set_meta("fighter_damage_stage",stage)
    # Readable D3/D4 at tactical zoom, with no cumulative color drift.
    for part_name in ["FighterV1_Fuselaje","FighterV1_Cabina","FighterBellyAccess",
            "FighterV3_Nacela-1","FighterV3_Nacela1","FighterV1_Deriva-1","FighterV1_Deriva1",
            "FighterV1_PanelServicio-1","FighterV1_PanelServicio1",
            "FighterNacelleSeal-1","FighterNacelleSeal1","FighterNacelleCover-1","FighterNacelleCover1",
            "FighterShoulderSeal-1","FighterShoulderSeal1","FighterShoulderCover-1","FighterShoulderCover1",
            "FighterNozzlePetals-1","FighterNozzlePetals1","FighterCanopySill-1","FighterCanopySill1",
            "FighterRadome","FighterFinLeading-1","FighterFinLeading1","FighterFinTrailing-1","FighterFinTrailing1",
            "FighterAftSpineSeal","FighterAftSpineLid","FighterV35_WingAccess-1","FighterV35_WingAccess1",
            "FighterWingAccessLid-1","FighterWingAccessLid1","FighterWingAccessLatch-1","FighterWingAccessLatch1",
            "FighterWingSeam-1","FighterWingSeam1",
            "FighterFlap-1/FighterFlapInner-1","FighterFlap1/FighterFlapInner1",
            "FighterFlap-1/FighterFlapOuter-1","FighterFlap1/FighterFlapOuter1",
            "FighterFlap-1/FighterV3_FlapSkin","FighterFlap1/FighterV3_FlapSkin",
            "FighterHinge-1","FighterHinge1","FighterExhaustLiner-1","FighterExhaustLiner1",
            "FighterWindshield","FighterCanopyFairing","FighterCanopyFrameFront","FighterCanopyFrameRear"]:
        var part:=rig.get_node_or_null(part_name) as MeshInstance3D
        if part!=null and part.has_meta("fighter_base_albedo") and part.material_override is StandardMaterial3D:
            var base_color: Color=part.get_meta("fighter_base_albedo")
            var char_amount: float=0.0 if stage<3 else (0.15 if stage==3 else 0.43)
            (part.material_override as StandardMaterial3D).albedo_color=base_color.darkened(char_amount)
    _fighter_visible(rig,"FighterDamageScar",stage>=1 and stage<4)
    _fighter_visible(rig,"FighterDamageScorch",stage>=2 and stage<4)
    _fighter_visible(rig,"FighterDamageSmoke",stage>=2)
    _fighter_visible(rig,"FighterDamageFlame",stage>=3)
    _fighter_visible(rig,"FighterSmokeLobe",stage>=2)
    _fighter_visible(rig,"FighterSmokeCrown",stage>=2)
    _fighter_visible(rig,"FighterFlameTongue",stage>=3)
    for name_ in ["FighterDamageSmoke","FighterSmokeLobe","FighterSmokeCrown","FighterDamageFlame","FighterFlameTongue"]:
        var fx:=rig.get_node_or_null(name_) as Node3D
        if fx!=null:
            fx.transform=_fighter_fx_stage_rest(model,fx)
    _fighter_visible(rig,"FighterV1_Ala1",stage<4)
    _fighter_visible(rig,"FighterFlap1",stage<4)
    _fighter_visible(rig,"FighterHinge1",stage<4)
    _fighter_visible(rig,"FaccionFighterFranja1",stage<4)
    _fighter_visible(rig,"FaccionFighterVentral1",stage<4)
    _fighter_visible(rig,"FighterV1_Luz1",stage<4)
    _fighter_visible(rig,"FighterV35_WingEdge1",stage<4)
    _fighter_visible(rig,"FighterV35_WingAccess1",stage<4)
    _fighter_visible(rig,"FighterWingAccessLid1",stage<4)
    _fighter_visible(rig,"FighterWingAccessLatch1",stage<4)
    _fighter_visible(rig,"FighterWingSeam1",stage<4)
    _fighter_visible(rig,"FighterV35_LowerAccess1",stage<4)
    _fighter_visible(rig,"FighterWreckWing",stage==4)
    _fighter_visible(rig,"FighterWreckDebris",stage==4)
    return pose_fighter(model,"idle",0.0)

# Per-instance, deterministic visual throttle. No lights, particles, tactical
# effects or material allocation per frame; D4 and Stop always extinguish it.
static func _fighter_exhaust_pose(rig: Node3D,stage: int,kind: String,t: float) -> void:
    var active: bool=stage<4 and kind in ["move","hover","attack","aim"]
    var energy: float=(0.30+0.72*sin(PI*t))*(0.60 if stage==3 else 1.0) if active else 0.0
    for side in [-1,1]:
        var liner:=rig.get_node_or_null("FighterExhaustLiner%s"%side) as MeshInstance3D
        var outlet:=rig.get_node_or_null("FighterV1_Salida%s"%side) as MeshInstance3D
        # Low detail uses the existing recessed outlet; detailed versions
        # illuminate only the fitted ring so the center remains dark.
        var surface: MeshInstance3D=liner if liner!=null else outlet
        if surface==null or not surface.material_override is StandardMaterial3D:
            continue
        var mat:=surface.material_override as StandardMaterial3D
        mat.emission_enabled=active
        mat.emission=Color("#e78b48")
        mat.emission_energy_multiplier=energy

static func pose_fighter(model: Node3D, kind: String, progress: float) -> bool:
    var rig := _fighter_rig(model)
    if rig==null or not kind in ["idle","move","hover","aim","attack","hit","hit_bullet","hit_explosive","damage","damaged","destroy","sink"]:
        return false
    if kind in ["destroy","sink"] and fighter_damage_stage(model)<4:
        if not set_fighter_damage(model,4):
            return false
    var t: float = clampf(progress,0.0,1.0)
    var wave: float = sin(PI*t)
    _fighter_exhaust_pose(rig,fighter_damage_stage(model),kind,t)
    rig.position = Vector3.ZERO
    rig.rotation_degrees = Vector3.ZERO
    for side in [-1,1]:
        var flap:=rig.get_node_or_null("FighterFlap%s"%side) as Node3D
        if flap!=null:
            var axis: Vector3=flap.get_meta("fighter_hinge_axis",Vector3.RIGHT)
            var angle: float=0.0
            if fighter_damage_stage(model)<4:
                if kind in ["move","hover"]:
                    angle=12.0*sin(TAU*t)
                elif kind in ["aim","attack"]:
                    angle=9.0*wave*float(side)
            flap.basis=Basis(axis,deg_to_rad(angle))
    _fighter_visible(rig,"FighterAttackFlash",false)
    var debris:=rig.get_node_or_null("FighterWreckDebris") as Node3D
    if debris!=null:
        debris.position=Vector3(1.02,0.69,0.56)
        debris.rotation_degrees=Vector3.ZERO
    var impact:=rig.get_node_or_null("FighterImpactFlash") as MeshInstance3D
    if impact!=null:
        # Resolve the final pose once. During sustained heavy impacts the
        # previous implementation rebound bullet then blast meshes and
        # colors every frame, even when the final appearance was unchanged.
        var hit_pose: bool=fighter_damage_stage(model)<4 and kind in ["hit","hit_bullet","hit_explosive","damage","damaged"]
        var heavy_flash: bool=hit_pose and kind=="hit_explosive"
        impact.position=Vector3(0.24,0.85,0.95) if heavy_flash else Vector3(0.0,0.98,0.18)
        impact.scale=Vector3.ONE*((0.36+0.24*wave) if heavy_flash else 0.28)
        impact.visible=hit_pose and t>0.04 and t<(0.55 if heavy_flash else 0.38)
        if impact.has_meta("fighter_bullet_mesh"):
            var sculpted_blast: bool=heavy_flash and impact.has_meta("fighter_blast_mesh")
            var desired_mesh: Mesh=impact.get_meta("fighter_blast_mesh" if sculpted_blast else "fighter_bullet_mesh") as Mesh
            var desired_color: Color=Color("#f4a64e") if sculpted_blast else Color("#f4c56a")
            if impact.mesh!=desired_mesh:
                impact.mesh=desired_mesh
            var flash_mat:=impact.material_override as StandardMaterial3D
            if not flash_mat.albedo_color.is_equal_approx(desired_color):
                flash_mat.albedo_color=desired_color
            if not flash_mat.emission.is_equal_approx(desired_color):
                flash_mat.emission=desired_color
    if fighter_damage_stage(model)==4:
        var fall: float = t if kind in ["destroy","sink"] else 1.0
        rig.rotation_degrees = Vector3(13.0*fall,0.0,24.0*fall)
        rig.position.y = -0.32*fall
        if debris!=null:
            debris.position+=Vector3(0.40,-0.42,0.17)*fall
            debris.rotation_degrees=Vector3(42,63,70)*fall
        return true
    match kind:
        "move","hover":
            rig.position.y = 0.12*wave
            rig.rotation_degrees.x = -6.0*wave
            rig.rotation_degrees.z = 8.0*sin(TAU*t)
        "aim","attack":
            rig.rotation_degrees.x = -9.0*wave
            rig.position.y = 0.08*wave
            _fighter_visible(rig,"FighterAttackFlash",kind=="attack" and t>0.14 and t<0.28)
        "hit","hit_bullet","hit_explosive","damage","damaged":
            var heavy: bool=kind=="hit_explosive"
            rig.rotation_degrees.z = (16.0 if heavy else 10.0)*wave
            rig.position.x = (0.07 if heavy else 0.035)*sin(TAU*t)

    return true

static func animate_fighter_damage(model: Node3D, seconds: float) -> bool:
    var rig := _fighter_rig(model)
    if rig==null:
        return false
    var smoke := rig.get_node_or_null("FighterDamageSmoke") as Node3D
    var fire := rig.get_node_or_null("FighterDamageFlame") as Node3D
    if smoke!=null and smoke.visible:
        smoke.transform=_fighter_fx_stage_rest(model,smoke)
        var puff: float = 1.0+0.12*sin(seconds*3.4)
        smoke.scale*=puff
        smoke.rotation_degrees.z+=5.0*sin(seconds*1.8)
    if fire!=null and fire.visible:
        fire.transform=_fighter_fx_stage_rest(model,fire)
        fire.scale*=1.0+0.12*sin(seconds*9.0)
        fire.rotation_degrees.z+=7.0*sin(seconds*7.0)
    var lobe:=rig.get_node_or_null("FighterSmokeLobe") as Node3D
    if lobe!=null and lobe.visible:
        lobe.transform=_fighter_fx_stage_rest(model,lobe)
        lobe.position+=Vector3(0.04*sin(seconds*2.4),0.035*sin(seconds*3.1),0.035*cos(seconds*2.0))
        lobe.scale*=1.0+0.10*sin(seconds*2.7+1.1)
    var crown:=rig.get_node_or_null("FighterSmokeCrown") as Node3D
    if crown!=null and crown.visible:
        crown.transform=_fighter_fx_stage_rest(model,crown)
        crown.position+=Vector3(0.04*sin(seconds*1.9+0.8),0.035*sin(seconds*2.5+0.4),0.04*sin(seconds*2.1))
        crown.scale*=1.0+0.10*sin(seconds*2.2+1.4)
        crown.rotation_degrees.z+=6.0*sin(seconds*1.7)
    var core:=rig.get_node_or_null("FighterFlameTongue") as Node3D
    if core!=null and core.visible:
        core.transform=_fighter_fx_stage_rest(model,core)
        core.scale*=1.0+0.14*sin(seconds*11.0+0.9)
        core.rotation_degrees.z+=9.0*sin(seconds*8.0)
    return true

# V1 naval silhouette: joined closed transverse stations, with a separate
# conformal deck and opaque faction markings. Presentation only.
# V1.34: explicit decorative atlas regions instead of blended triplanar
# projection. Both sides use the same longitudinal coordinates.
static func _destroyer_hull_uv(point: Vector3, side: int, cap: bool,
        low: Vector3, high: Vector3) -> Vector2:
    var extent: Vector3 = high-low
    var u: float = clampf((point.z-low.z)/maxf(extent.z,0.001),0.0,1.0)
    var y: float = clampf((point.y-low.y)/maxf(extent.y,0.001),0.0,1.0)
    var x: float = clampf((point.x-low.x)/maxf(extent.x,0.001),0.0,1.0)
    if cap:
        return Vector2(lerpf(0.02,0.98,x),lerpf(0.77,0.98,y))
    if side in [3,4,5,9,10,11]:
        return Vector2(lerpf(0.02,0.98,u),lerpf(0.02,0.60,y))
    return Vector2(lerpf(0.02,0.98,u),lerpf(0.63,0.74,x))

static func _destroyer_shell(root: Node3D, label: String, stations: Array,
        tint: Color, painted_hull: bool = false, inspection_hull: bool = false) -> MeshInstance3D:
    var points: Array = []
    var faces: Array = []
    # Chamfer all transverse corners with a pair of nearby points.
    # Interpolation preserves the established silhouette and contact heights.
    for station in stations:
        var z: float = station[0]
        var w: float = station[1]
        var bottom: float = station[2]
        var top: float = station[3]
        var ring: Array[Vector3] = [
            Vector3(-w*0.86,top,z),Vector3(w*0.86,top,z),
            Vector3(w,lerpf(bottom,top,0.64),z),
            Vector3(w*0.67,bottom,z),Vector3(-w*0.67,bottom,z),
            Vector3(-w,lerpf(bottom,top,0.64),z)]
        for i in range(6):
            points.append(ring[i].lerp(ring[(i+5)%6],0.10))
            points.append(ring[i].lerp(ring[(i+1)%6],0.10))
    var count: int = 12
    for ring in range(stations.size()-1):
        for i in range(count):
            var j: int = (i+1)%count
            var a: int = ring*count
            var b: int = a+count
            faces.append([a+i,a+j,b+j,b+i])
    var front: Array = []
    var rear: Array = []
    var last: int = (stations.size()-1)*count
    for i in range(count):
        front.append(count-1-i)
        rear.append(last+i)
    faces.append(front)
    faces.append(rear)
    if not painted_hull:
        # Keep chamfered volumes closed, but separate the smoothing groups
        # of each longitudinal panel and the end caps. The sides of the
        # bridge, mast and deck no longer shade like inflated plastic.
        var facets := SurfaceTool.new()
        facets.begin(Mesh.PRIMITIVE_TRIANGLES)
        for face_index in range(faces.size()):
            var face: Array = faces[face_index]
            var panel: int = face_index % count if face_index < (stations.size()-1)*count else count+face_index-(stations.size()-1)*count
            for k in range(1,face.size()-1):
                for index in [face[0],face[k],face[k+1]]:
                    var point: Vector3 = points[index]
                    facets.set_smooth_group(panel)
                    facets.set_uv(Vector2(point.x*0.34+0.5,point.z*0.30+0.5))
                    facets.add_vertex(point)
        facets.generate_normals()
        var solid := MeshInstance3D.new()
        solid.name = label
        solid.mesh = facets.commit()
        solid.material_override = _material(tint,0.20)
        solid.set_meta("destroyer_hard_panels",true)
        root.add_child(solid)
        return solid
    # One sealed exterior, with a color band embedded in the surface.
    # No second shell, polygon offset, intersecting stripe or detached badge.
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var stripe_vertices := PackedInt32Array()
    var stripe_shades := PackedFloat32Array()
    var low: Vector3 = points[0]
    var high: Vector3 = points[0]
    if inspection_hull:
        for vertex in points:
            var p: Vector3 = vertex
            low = low.min(p)
            high = high.max(p)
    var vertex_index: int = 0
    for face_index in range(faces.size()):
        var face: Array = faces[face_index]
        var side: int = face_index % count
        var stripe: bool = face_index < (stations.size()-1)*count and side in [3,4,10,11]
        var under: bool = face_index < (stations.size()-1)*count and side in [5,6,7,8,9]
        var tone: Color = ARMOR if stripe else (Color("#465966") if under else tint)
        for k in range(1,face.size()-1):
            for index in [face[0],face[k],face[k+1]]:
                var point: Vector3 = points[index]
                if inspection_hull:
                    # Independent broad surface normals: top, flanks, underside
                    # and caps. Preserve every point and faction pigment.
                    var group: int = 0
                    if face_index >= (stations.size()-1)*count:
                        group = 4+face_index-(stations.size()-1)*count
                    elif side in [2,3,4,5]:
                        group = 1
                    elif side in [6,7,8]:
                        group = 2
                    elif side in [9,10,11,0]:
                        group = 3
                    surface.set_smooth_group(group)
                if inspection_hull:
                    surface.set_uv(_destroyer_hull_uv(point,side,face_index >= (stations.size()-1)*count,low,high))
                else:
                    surface.set_uv(Vector2(point.x*0.34+0.5,point.z*0.30+0.5))
                surface.set_color(tone)
                surface.add_vertex(point)
                if stripe:
                    stripe_vertices.append(vertex_index)
                    if inspection_hull:
                        # Existing quad surfaces carry a dark narrow trim
                        # and larger restrained faction fields. No decal
                        # geometry, alpha, or additional draw surface.
                        var segment: int = int(face_index/count)
                        var shade: float = 0.40 if side in [4,10] else 0.12
                        if side in [3,11] and segment in [0,1,5,6,12,13]:
                            shade = 0.27
                        stripe_shades.append(shade)
                vertex_index += 1
    surface.generate_normals()
    if inspection_hull:
        surface.generate_tangents()
    var item := MeshInstance3D.new()
    item.name = label
    item.mesh = surface.commit()
    var material: StandardMaterial3D = _material(Color.WHITE,0.20)
    material.vertex_color_use_as_albedo = true
    material.vertex_color_is_srgb = true
    item.material_override = material
    item.set_meta("destroyer_stripe_vertices",stripe_vertices)
    if inspection_hull:
        item.set_meta("destroyer_hull_normals_v131",true)
        item.set_meta("destroyer_stripe_shades_v133",stripe_shades)
        item.set_meta("destroyer_hull_uv_v134",true)
    root.add_child(item)
    return item

static func _destroyer_repaint_hull(root: Node3D, paint: Color) -> int:
    var hull: MeshInstance3D = root.get_node_or_null("CascoNaval") as MeshInstance3D
    if hull == null or not hull.has_meta("destroyer_stripe_vertices"):
        return 0
    var arrays: Array = hull.mesh.surface_get_arrays(0)
    var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
    var indices: PackedInt32Array = hull.get_meta("destroyer_stripe_vertices")
    var shades: PackedFloat32Array = hull.get_meta("destroyer_stripe_shades_v133",PackedFloat32Array())
    var shaded: bool = shades.size()==indices.size() and not shades.is_empty()
    for i in range(indices.size()):
        var index: int = indices[i]
        colors[index] = paint.lerp(Color("#35434E"),shades[i]) if shaded else paint
    arrays[Mesh.ARRAY_COLOR] = colors
    var fresh := ArrayMesh.new()
    fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    hull.mesh = fresh
    return 1

# Only the naval model receives this opaque procedural surface treatment.
# No transparency or battle logic is introduced.
static var _destroyer_steel_texture: ImageTexture
static var _destroyer_normal_texture: ImageTexture
static var _destroyer_rough_texture: ImageTexture
static var _destroyer_livery_texture: ImageTexture
static var _destroyer_panel_texture: ImageTexture
static var _destroyer_panel_roughness: ImageTexture
static var _destroyer_hull_pigment: ImageTexture
static var _destroyer_deck_pigment: ImageTexture
static var _destroyer_glass_pigment: ImageTexture
static var _destroyer_cloud_mesh: ArrayMesh
static var _destroyer_flame_mesh: ArrayMesh

static func _destroyer_grain() -> ImageTexture:
    if _destroyer_steel_texture != null:
        return _destroyer_steel_texture
    var img: Image = Image.create(64,64,false,Image.FORMAT_RGBA8)
    for y in range(64):
        for x in range(64):
            var u: float = TAU*float(x)/64.0
            var v: float = TAU*float(y)/64.0
            var grain: float = 0.5+0.5*sin(u*19.0+cos(v*7.0))*cos(v*17.0-u*3.0)
            var mottling: float = 0.5+0.25*sin(3.0*u+2.0*v+sin(5.0*v))+0.25*cos(2.0*u-3.0*v)
            # Break the conspicuous repeating bands in the V1.19 real renders.
            # Low-amplitude neutral grain retains pigment and broad form.
            var patina: float = 0.5+0.5*cos(u)*sin(v)
            var shade: float = 0.89+0.035*grain+0.045*mottling+0.03*patina
            img.set_pixel(x,y,Color(shade,shade,shade,1.0))
    img.generate_mipmaps()
    _destroyer_steel_texture = ImageTexture.create_from_image(img)
    return _destroyer_steel_texture

# Subtle satin-metal relief shared by inspection models, periodic at texture edges.
static func _destroyer_relief() -> ImageTexture:
    if _destroyer_normal_texture != null:
        return _destroyer_normal_texture
    var img := Image.create(64,64,false,Image.FORMAT_RGBA8)
    for y in range(64):
        for x in range(64):
            var u: float = TAU*float(x)/64.0
            var v: float = TAU*float(y)/64.0
            var dx: float = 0.018*cos(u*5.0+v*3.0+sin(v*4.0))+0.012*sin(u*17.0-v*13.0)
            var dy: float = 0.016*cos(v*7.0-u*3.0+sin(u*2.0))+0.010*sin(v*19.0+u*11.0)
            var normal: Vector3 = Vector3(dx,dy,1.0).normalized()
            img.set_pixel(x,y,Color(normal.x*0.5+0.5,normal.y*0.5+0.5,normal.z*0.5+0.5,1.0))
    img.generate_mipmaps()
    _destroyer_normal_texture = ImageTexture.create_from_image(img)
    return _destroyer_normal_texture

# Shared greyscale roughness microstructure, separate from pigment.
# Godot multiplies this channel by the authored material roughness.
static func _destroyer_roughness() -> ImageTexture:
    if _destroyer_rough_texture != null:
        return _destroyer_rough_texture
    var img := Image.create(64,64,false,Image.FORMAT_RGBA8)
    for y in range(64):
        for x in range(64):
            var u: float = TAU*float(x)/64.0
            var v: float = TAU*float(y)/64.0
            var shade: float = 0.91+0.04*cos(u*2.0+v)*sin(v*3.0)+0.025*sin(u*13.0+v*2.0+cos(v*5.0))
            img.set_pixel(x,y,Color(shade,shade,shade,1.0))
    img.generate_mipmaps()
    _destroyer_rough_texture = ImageTexture.create_from_image(img)
    return _destroyer_rough_texture

# A shared low-poly irregular cloud; smooth radial displacement keeps the
# existing indexed topology. Analytic gradient corrects the displaced normals.
static func _destroyer_cloud() -> ArrayMesh:
    if _destroyer_cloud_mesh != null:
        return _destroyer_cloud_mesh
    var source := SphereMesh.new()
    source.radius = 0.5
    source.height = 1.0
    source.radial_segments = 12
    source.rings = 6
    var arrays: Array = source.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var colors := PackedColorArray()
    for i in range(vertices.size()):
        var direction: Vector3 = vertices[i].normalized()
        var p: float = 7.0*direction.x+3.0*direction.y
        var q: float = 5.0*direction.z-2.0*direction.y
        var h: float = 6.0*direction.y+3.0*direction.z
        var lobe: float = 4.0*direction.x-5.0*direction.z+2.0*direction.y
        var radius: float = 1.0+0.15*sin(p)*cos(q)+0.08*cos(h)+0.06*sin(lobe)
        var gradient: Vector3 = 0.15*cos(p)*cos(q)*Vector3(7,3,0)-0.15*sin(p)*sin(q)*Vector3(0,-2,5)-0.08*sin(h)*Vector3(0,6,3)+0.06*cos(lobe)*Vector3(4,2,-5)
        var tangent_gradient: Vector3 = gradient-direction*gradient.dot(direction)
        vertices[i] *= radius
        normals[i] = (direction-tangent_gradient/radius).normalized()
        # Opaque soot shading, bright lobe crowns and dark valleys.
        var value: float = clampf(0.82+0.14*direction.y+0.11*sin(p)*cos(q)+0.07*sin(lobe),0.52,1.0)
        # Artistic smoke only: soften the density of the upper lobes.
        # Never reuse this mesh/material for solid ship components.
        var density: float = clampf(0.78-0.17*direction.y+0.09*sin(p)*cos(q),0.52,0.96)
        colors.append(Color(value,value,value,density))
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_TANGENT] = null
    _destroyer_cloud_mesh = ArrayMesh.new()
    _destroyer_cloud_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return _destroyer_cloud_mesh

# Closed stylized flame with the same topology as the former sphere.
# Analytic inverse-transpose normals for the taper and curved tip.
static func _destroyer_flame() -> ArrayMesh:
    if _destroyer_flame_mesh != null:
        return _destroyer_flame_mesh
    var source := SphereMesh.new()
    source.radius = 0.5
    source.height = 1.0
    source.radial_segments = 12
    source.rings = 6
    var arrays: Array = source.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var colors := PackedColorArray()
    for i in range(vertices.size()):
        var point: Vector3 = vertices[i]
        var normal: Vector3 = normals[i]
        var h: float = clampf(point.y+0.5,0.0,1.0)
        var taper: float = 1.16-0.84*h
        var bend: float = 0.18*h*h
        vertices[i] = Vector3(taper*point.x+bend,point.y,taper*point.z)
        var nx: float = normal.x/taper
        var nz: float = normal.z/taper
        normals[i] = Vector3(nx,normal.y-nx*(-0.84*point.x+0.36*h)-nz*(-0.84*point.z),nz).normalized()
        var tint: Color = Color("#F27828").lerp(Color("#FFF2AB"),h/0.32) if h<0.32 else Color("#FFF2AB").lerp(Color("#E64A20"),(h-0.32)/0.68)
        colors.append(tint)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_TANGENT] = null
    _destroyer_flame_mesh = ArrayMesh.new()
    _destroyer_flame_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return _destroyer_flame_mesh

# Original fictional twin-chevron insignia, a neutral pigment mask.
# Multiplication by the faction enamel retains the official palette.
static func _destroyer_livery() -> ImageTexture:
    if _destroyer_livery_texture != null:
        return _destroyer_livery_texture
    var img := Image.create(128,48,false,Image.FORMAT_RGBA8)
    for y in range(48):
        for x in range(128):
            var u: float = (float(x)+0.5)/128.0
            var v: float = (float(y)+0.5)/48.0
            var shade: float = 0.98
            if u<0.045 or u>0.955 or v<0.09 or v>0.91:
                shade = 0.65
            elif v>0.19 and v<0.81:
                var slash: float = absf(v-0.5)*0.23
                if absf(u-0.43-slash)<0.028 or absf(u-0.57-slash)<0.028:
                    shade = 0.39
            img.set_pixel(x,y,Color(shade,shade,shade,1.0))
    img.generate_mipmaps()
    _destroyer_livery_texture = ImageTexture.create_from_image(img)
    return _destroyer_livery_texture

static func _destroyer_livery_uv(part: MeshInstance3D, width: float, height: float, side: int) -> void:
    var arrays: Array = part.mesh.surface_get_arrays(0)
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uv := PackedVector2Array()
    for point in points:
        # Opposite sides read in the same bow-to-stern direction.
        uv.append(Vector2(clampf(0.5+point.x*float(side)/width,0.0,1.0),clampf(0.5-point.y/height,0.0,1.0)))
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_TANGENT] = null
    var mapped := ArrayMesh.new()
    mapped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    part.mesh = mapped
    part.set_meta("destroyer_integrated_livery",true)

# One opaque authored sheet for the large naval superstructure surfaces.
# Local projection is normalized to each closed shell, with no repeated tiles.
# Panel seams are pigment/roughness only, never cutouts or extra geometry.
static func _destroyer_panel_atlas() -> void:
    if _destroyer_panel_texture != null:
        return
    var pigment := Image.create(128,128,false,Image.FORMAT_RGBA8)
    var roughness := Image.create(128,128,false,Image.FORMAT_RGBA8)
    for y in range(128):
        for x in range(128):
            var u: float = (float(x)+0.5)/128.0
            var v: float = (float(y)+0.5)/128.0
            var border: float = minf(minf(u,1.0-u),minf(v,1.0-v))
            var seam: float = minf(absf(u-0.34),absf(u-0.68))
            var joint: bool = border<0.021 or (seam<0.009 and v>0.12 and v<0.88)
            var edge: bool = border<0.035 or (seam<0.021 and v>0.12 and v<0.88)
            var tone: float = 0.96+0.018*sin(u*TAU*3.0+cos(v*TAU*2.0))
            if joint:
                tone = 0.70
            elif edge:
                tone = 0.995
            elif u>0.34 and u<0.68:
                tone *= 0.96
            var r: float = 0.92 if joint else (0.82 if edge else 0.88+0.03*sin(u*TAU)*cos(v*TAU))
            pigment.set_pixel(x,y,Color(tone,tone,tone,1.0))
            roughness.set_pixel(x,y,Color(r,r,r,1.0))
    pigment.generate_mipmaps()
    roughness.generate_mipmaps()
    _destroyer_panel_texture = ImageTexture.create_from_image(pigment)
    _destroyer_panel_roughness = ImageTexture.create_from_image(roughness)

# V1.24: single opaque decorative hull sheet with staggered divisions.
# Neutral pigment multiplies existing vertex colours; no new surfaces.
static func _destroyer_hull_sheet() -> ImageTexture:
    if _destroyer_hull_pigment != null:
        return _destroyer_hull_pigment
    var img := Image.create(256,256,false,Image.FORMAT_RGBA8)
    for y in range(256):
        for x in range(256):
            var u: float = (float(x)+0.5)/256.0
            var v: float = (float(y)+0.5)/256.0
            var tone: float = 0.96+0.012*sin(u*TAU*3.0+v*TAU)+0.009*cos(v*TAU*4.0-u*TAU)
            # Only the side island has panel graphics. Neutral padding
            # prevents dark lines bleeding into deck and end-cap islands.
            if v<0.615:
                var z: float = clampf((u-0.02)/0.96,0.0,1.0)
                var h: float = clampf((v-0.02)/0.58,0.0,1.0)
                var columns: Array = [0.16,0.38,0.61,0.83] if h>0.57 else [0.25,0.50,0.75]
                var joint: bool = false
                var rim: bool = false
                for column in columns:
                    var distance: float = absf(z-float(column))
                    joint = joint or distance<0.006
                    rim = rim or distance<0.012
                var horizontal: float = absf(h-0.57)
                joint = joint or (horizontal<0.011 and z>0.08 and z<0.92)
                rim = rim or (horizontal<0.024 and z>0.08 and z<0.92)
                var field: bool = ((z>0.20 and z<0.34) or (z>0.65 and z<0.79)) and h>0.68 and h<0.90
                if joint:
                    tone = 0.72
                elif rim:
                    tone = 0.995
                elif field:
                    tone *= 0.88
                elif h<0.57:
                    tone *= 0.95
            img.set_pixel(x,y,Color(tone,tone,tone,1.0))
    img.generate_mipmaps()
    _destroyer_hull_pigment = ImageTexture.create_from_image(img)
    return _destroyer_hull_pigment

static func _destroyer_apply_hull_sheet(part: MeshInstance3D, mat: StandardMaterial3D) -> void:
    mat.uv1_scale = Vector3.ONE
    mat.uv1_offset = Vector3.ZERO
    mat.uv1_triplanar = false
    mat.albedo_texture = _destroyer_hull_sheet()
    mat.normal_scale = 0.12
    part.set_meta("destroyer_hull_sheet_v124",true)
    part.set_meta("destroyer_hull_graphic_v133",true)
    part.set_meta("destroyer_hull_atlas_v134",true)

# V1.26: opaque decorative deck pigment; symmetric graphic rhythm,
# independent of the landing-area mesh and its existing markings.
static func _destroyer_deck_sheet() -> ImageTexture:
    if _destroyer_deck_pigment != null:
        return _destroyer_deck_pigment
    var img := Image.create(256,256,false,Image.FORMAT_RGBA8)
    for y in range(256):
        for x in range(256):
            var u: float = (float(x)+0.5)/256.0
            var v: float = (float(y)+0.5)/256.0
            var a: float = absf(u-0.5)
            var b: float = absf(v-0.5)
            # Symmetric motif tolerates either triplanar orientation.
            var outer: float = maxf(a,b)
            var inner: float = minf(a,b)
            var tone: float = 0.95+0.018*sin(u*TAU*7.0)*sin(v*TAU*7.0)
            if outer>0.29 and inner<0.28:
                tone = 0.88
            if absf(outer-0.29)<0.008 and inner<0.28:
                tone = 0.99
            if absf(inner-0.28)<0.006 and outer>0.29:
                tone = 0.82
            img.set_pixel(x,y,Color(tone,tone,tone,1.0))
    img.generate_mipmaps()
    _destroyer_deck_pigment = ImageTexture.create_from_image(img)
    return _destroyer_deck_pigment

static func _destroyer_apply_deck_sheet(part: MeshInstance3D, mat: StandardMaterial3D) -> void:
    var bounds: AABB = part.get_aabb()
    var extent: Vector3 = bounds.size
    mat.uv1_scale = Vector3(0.90/maxf(extent.x,0.01),0.90/maxf(extent.y,0.01),0.90/maxf(extent.z,0.01))
    mat.uv1_offset = Vector3(0.5,0.5,0.5)-bounds.get_center()*mat.uv1_scale
    mat.uv1_triplanar = true
    mat.uv1_triplanar_sharpness = 8.0
    mat.albedo_texture = _destroyer_deck_sheet()
    part.set_meta("destroyer_deck_sheet_v126",true)

# V1.27: stylized opaque glazing, painted light rather than transparent glass.
# The same small texture is reused by every bridge pane, without extra geometry.
static func _destroyer_glass_sheet() -> ImageTexture:
    if _destroyer_glass_pigment != null:
        return _destroyer_glass_pigment
    var img := Image.create(64,64,false,Image.FORMAT_RGBA8)
    for y in range(64):
        for x in range(64):
            var u: float = (float(x)+0.5)/64.0
            var v: float = (float(y)+0.5)/64.0
            var shade: float = 0.59+0.31*v
            var rim: float = minf(minf(u,1.0-u),minf(v,1.0-v))
            if rim<0.045:
                shade *= 0.76
            elif absf(v-0.77)<0.024:
                shade = 0.99
            img.set_pixel(x,y,Color(shade,shade,shade,1.0))
    img.generate_mipmaps()
    _destroyer_glass_pigment = ImageTexture.create_from_image(img)
    return _destroyer_glass_pigment

static func _destroyer_apply_glass_sheet(part: MeshInstance3D, mat: StandardMaterial3D) -> void:
    var bounds: AABB = part.get_aabb()
    var extent: Vector3 = bounds.size
    mat.uv1_scale = Vector3(0.94/maxf(extent.x,0.01),0.94/maxf(extent.y,0.01),0.94/maxf(extent.z,0.01))
    mat.uv1_offset = Vector3(0.5,0.5,0.5)-bounds.get_center()*mat.uv1_scale
    mat.uv1_triplanar = true
    mat.uv1_triplanar_sharpness = 8.0
    mat.albedo_color = Color("#547C91")
    mat.albedo_texture = _destroyer_glass_sheet()
    mat.metallic = 0.08
    mat.roughness = 0.20
    part.set_meta("destroyer_glass_sheet_v127",true)

static func _destroyer_apply_panel_atlas(part: MeshInstance3D, mat: StandardMaterial3D) -> void:
    _destroyer_panel_atlas()
    var bounds: AABB = part.get_aabb()
    # The existing local shell positions provide a stable 3D projection.
    # Godot triplanar coordinates are centered and scaled per axis.
    var extent: Vector3 = bounds.size
    mat.uv1_scale = Vector3(0.90/maxf(extent.x,0.01),0.90/maxf(extent.y,0.01),0.90/maxf(extent.z,0.01))
    mat.uv1_offset = Vector3(0.5,0.5,0.5)-bounds.get_center()*mat.uv1_scale
    mat.uv1_triplanar = true
    mat.uv1_triplanar_sharpness = 8.0
    mat.albedo_texture = _destroyer_panel_texture
    mat.roughness_texture = _destroyer_panel_roughness
    mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
    # The micro-normal is retained at low amplitude, no simulated holes.
    mat.normal_scale = 0.14
    part.set_meta("destroyer_panel_atlas_v123",true)

static func _destroyer_finish(node: Node, detail: bool) -> void:
    if node is MeshInstance3D:
        var part: MeshInstance3D = node as MeshInstance3D
        var mat: StandardMaterial3D = part.material_override as StandardMaterial3D
        if mat != null:
            var label: String = str(part.name)
            mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
            mat.cull_mode = BaseMaterial3D.CULL_BACK
            var family: String = "steel"
            mat.metallic = 0.32
            mat.roughness = 0.56
            if label.begins_with("Cristal") or label.begins_with("Lente"):
                family = "optics"
                mat.metallic = 0.12
                mat.roughness = 0.24
            elif label.begins_with("Faccion") or part.has_meta(TANK_PAINT_META):
                family = "enamel"
                mat.metallic = 0.13
                mat.roughness = 0.49
            elif label.begins_with("Junta") or label.begins_with("Marco") or label.begins_with("BasePoste"):
                family = "gasket"
                mat.metallic = 0.0
                mat.roughness = 0.86
            elif label.contains("Pasamanos") or label.contains("Baranda") or label.contains("Amarre") or label.contains("Tirador") or label.begins_with("Remache") or label.begins_with("BisagraTapa"):
                family = "hardware"
                mat.metallic = 0.60
                mat.roughness = 0.43
            elif detail and label in ["CarcasaVisual","Cubo","PalaVisual","SoporteInferior"]:
                family = "propulsion"
                mat.metallic = 0.56 if label=="PalaVisual" or label=="Cubo" else 0.42
                mat.roughness = 0.44 if label=="PalaVisual" or label=="Cubo" else 0.61
            elif label.begins_with("MarcaHelipuerto"):
                family = "marking"
                mat.metallic = 0.0
                mat.roughness = 0.73
            elif label == "Cubierta" or label == "Helipuerto":
                family = "deck"
                mat.metallic = 0.04
                mat.roughness = 0.82
            elif label.contains("Estela") or label.begins_with("Espuma"):
                family = "foam"
                mat.metallic = 0.0
                mat.roughness = 0.88
            elif label == "CascoNaval":
                family = "hull"
                mat.metallic = 0.28
                mat.roughness = 0.62
            elif label.begins_with("Humo"):
                family = "smoke"
                mat.metallic = 0.0
                mat.roughness = 1.0
                if part.get_meta("destroyer_organic_plume_v135",false):
                    mat.vertex_color_use_as_albedo = true
                    mat.vertex_color_is_srgb = true
                    mat.metallic_specular = 0.12
                    if part.get_meta("destroyer_soft_smoke_v136",false):
                        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
                        mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
                        mat.albedo_color.a = float(part.get_meta("destroyer_smoke_density_v136"))
            elif label.begins_with("Marca_") or label.begins_with("MarcaCostado") or label.begins_with("Quemadura"):
                family = "scar"
                mat.metallic = 0.0
                mat.roughness = 0.94
            elif label.begins_with("Fuego") or label.begins_with("Impacto") or label == "DestelloVisual":
                family = "effect"
                mat.metallic = 0.0
                mat.roughness = 0.75
                mat.emission_enabled = true
                mat.emission = mat.albedo_color
                mat.emission_energy_multiplier = 0.8
                if part.has_meta("destroyer_tapered_flame"):
                    mat.vertex_color_use_as_albedo = true
                    mat.emission = Color("#F66A24")
                    mat.emission_energy_multiplier = 0.38
            if detail and (label in ["CascoNaval","Cubierta","Helipuerto","CarcasaInferior","Puente","TechoPuente","CarcasaMastil","CarcasaTorreta","RegistroProa","TapaBiselada"] or label.begins_with("RegistroPopa") or label.begins_with("TapaModulo_") or label.begins_with("RegistroServicio_") or label.begins_with("TapaServicioCubierta_") or label.begins_with("PuertaServicio_") or label=="PuertaPosterior" or label in ["CarcasaVisual","SoporteInferior","PalaVisual","TimonVisual"]):
                mat.albedo_texture = _destroyer_grain()
                mat.uv1_triplanar = true
                mat.uv1_triplanar_sharpness = 4.0
                mat.uv1_scale = Vector3(5.0,5.0,5.0) if family=="deck" else Vector3(3.0,3.0,3.0)
                mat.normal_enabled = true
                mat.normal_texture = _destroyer_relief()
                mat.normal_scale = 0.48 if family=="deck" else (0.16 if family=="enamel" else (0.22 if family=="hull" else 0.28))
                if family!="enamel":
                    mat.roughness_texture = _destroyer_roughness()
                    mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
            if detail and part.get_meta("destroyer_mast_trim_v132",false):
                mat.albedo_color = Color("#495864")
                mat.metallic = 0.22
                mat.roughness = 0.72
            if detail and label=="CascoNaval":
                _destroyer_apply_hull_sheet(part,mat)
                mat.roughness = 0.80
                mat.metallic = 0.14
                mat.metallic_specular = 0.30
                part.set_meta("destroyer_hull_satin_v131",true)
            if detail and label=="Cubierta":
                _destroyer_apply_deck_sheet(part,mat)
            if detail and label.begins_with("Cristal"):
                _destroyer_apply_glass_sheet(part,mat)
            if detail and part.get_meta("destroyer_round_rail_v129",false):
                family = "hardware"
                mat.albedo_color = Color("#81929E")
                mat.metallic = 0.46
                mat.roughness = 0.48
            if detail and (label.begins_with("MarcoFrontal_") or label.begins_with("MarcoLateral_")):
                mat.albedo_color = Color("#303C46")
                mat.roughness = 0.78
                part.set_meta("destroyer_glass_frame_v127",true)
            if detail and label in ["CarcasaInferior","Puente","TechoPuente","CarcasaMastil"]:
                _destroyer_apply_panel_atlas(part,mat)
            if detail and part.get_meta("destroyer_integrated_livery",false):
                mat.albedo_texture = _destroyer_livery()
                mat.uv1_triplanar = false
                mat.roughness = 0.52
            part.set_meta("destroyer_finish_family",family)
            part.set_meta("destroyer_surface_v15",true)
    for child in node.get_children():
        _destroyer_finish(child,detail)

# Closed beveled exterior insert using the established shell winding.
# Local Z is the shallow depth; a quarter-turn adapts it to a side wall.
static func _destroyer_insert(parent: Node3D, label: String, center: Vector3,
        extent: Vector3, tint: Color, side_wall: bool = false) -> MeshInstance3D:
    var half: Vector3 = extent*0.5
    var part: MeshInstance3D = _destroyer_shell(parent,label,
        [[-half.z,half.x*0.92,-half.y*0.92,half.y*0.92],
         [-half.z*0.55,half.x,-half.y,half.y],
         [half.z*0.55,half.x,-half.y,half.y],
         [half.z,half.x*0.92,-half.y*0.92,half.y*0.92]],tint)
    part.position = center
    if side_wall:
        part.rotation_degrees.y = 90.0
    part.set_meta("destroyer_beveled_insert",true)
    return part

# Native solid bridge: compact footprint between existing forward deck
# equipment and aft landing area. Windows are opaque inserts, not planes.
static func _destroyer_bridge(root: Node3D, art_level: int) -> void:
    var bridge: Node3D = Node3D.new()
    bridge.name = "Superestructura"
    root.add_child(bridge)
    var foundation: Array = [
        [0.13,0.39,0.785,0.94],[0.22,0.49,0.785,0.94],
        [0.63,0.49,0.785,0.94],[0.75,0.38,0.785,0.94]]
    _destroyer_shell(bridge,"ZocaloNaval",foundation,DARK)
    var lower: Array = [
        [0.16,0.35,0.92,1.19],[0.23,0.46,0.92,1.19],
        [0.59,0.46,0.92,1.19],[0.70,0.35,0.92,1.19]]
    var lower_skin: MeshInstance3D = _destroyer_shell(bridge,"CarcasaInferior",lower,STEEL)
    if art_level>=13:
        lower_skin.set_meta(TANK_PAINT_META,"naval_lower")
        lower_skin.set_meta("destroyer_bridge_lower_v130",true)
    var upper: Array = [
        [0.13,0.36,1.16,1.48],[0.23,0.47,1.16,1.48],
        [0.54,0.47,1.16,1.48],[0.66,0.36,1.16,1.48]]
    var bridge_skin: MeshInstance3D = _destroyer_shell(bridge,"Puente",upper,ARMOR)
    if art_level>=13:
        bridge_skin.set_meta(TANK_PAINT_META,"naval_muted")
        bridge_skin.set_meta("destroyer_chromatic_hierarchy_v125",true)
    var roof: Array = [
        [0.115,0.37,1.465,1.54],[0.21,0.49,1.465,1.54],
        [0.55,0.49,1.465,1.54],[0.68,0.37,1.465,1.54]]
    if art_level>=13:
        # A continuous sculpted cap with sloping ends; central support
        # height, footprint and underlying window/door interfaces retained.
        roof = [[0.115,0.37,1.465,1.505],[0.155,0.43,1.465,1.525],
                [0.21,0.49,1.465,1.54],[0.55,0.49,1.465,1.54],
                [0.61,0.44,1.465,1.525],[0.68,0.37,1.465,1.505]]
    var roof_panel: MeshInstance3D = _destroyer_shell(bridge,"TechoPuente",roof,STEEL)
    if art_level>=13:
        roof_panel.set_meta("destroyer_roof_sculpt_v130",true)
    roof_panel.set_meta(TANK_PAINT_META,"accent")
    var window_tint := Color("#38566A")
    for i in range(3):
        var x: float = float(i - 1) * 0.19
        if art_level >= 13:
            _destroyer_insert(bridge,"MarcoFrontal_%d" % i,Vector3(x,1.375,0.126),
                Vector3(0.181,0.145,0.048),DARK)
            _destroyer_insert(bridge,"CristalFrontal_%d" % i,Vector3(x,1.375,0.100),
                Vector3(0.147,0.111,0.027),window_tint)
        else:
            _box(bridge,"MarcoFrontal_%d" % i,Vector3(x,1.375,0.119),
                Vector3(0.181,0.145,0.035),DARK)
            _box(bridge,"CristalFrontal_%d" % i,Vector3(x,1.375,0.099),
                Vector3(0.147,0.111,0.023),window_tint)
    for side in [-1,1]:
        var sign: float = float(side)
        for i in range(2):
            var z: float = 0.30 + float(i) * 0.16
            if art_level >= 13:
                _destroyer_insert(bridge,"MarcoLateral_%d_%d" % [side,i],
                    Vector3(sign*0.441,1.37,z),Vector3(0.145,0.14,0.060),DARK,true)
                _destroyer_insert(bridge,"CristalLateral_%d_%d" % [side,i],
                    Vector3(sign*0.470,1.37,z),Vector3(0.113,0.107,0.028),window_tint,true)
            else:
                _box(bridge,"MarcoLateral_%d_%d" % [side,i],Vector3(sign*0.445,1.37,z),
                    Vector3(0.045,0.14,0.145),DARK)
                _box(bridge,"CristalLateral_%d_%d" % [side,i],Vector3(sign*0.470,1.37,z),
                    Vector3(0.026,0.107,0.113),window_tint)
        if art_level>=13:
            # Keep the painted plate above the ventilation and ahead of the door.
            var badge: MeshInstance3D = _destroyer_insert(bridge,"FaccionPuente_%d" % side,
                Vector3(sign*0.42,1.145,0.35),Vector3(0.24,0.075,0.075),ARMOR,true)
            _destroyer_livery_uv(badge,0.24,0.075,side)
        else:
            _box(bridge,"FaccionPuente_%d" % side,Vector3(sign*0.43,1.11,0.41),
                Vector3(0.07,0.085,0.29),ARMOR)
        if art_level>=13:
            _destroyer_insert(bridge,"PuertaServicio_%d" % side,Vector3(sign*0.425,1.045,0.55),
                Vector3(0.15,0.19,0.047),DARK.lerp(STEEL,0.15),true)
        else:
            _box(bridge,"PuertaServicio_%d" % side,Vector3(sign*0.425,1.045,0.55),
                Vector3(0.047,0.19,0.15),DARK)
        _box(bridge,"TiradorServicio_%d" % side,Vector3(sign*0.453,1.055,0.56),
            Vector3(0.021,0.055,0.025),METAL)
    if art_level>=13:
        var mount: MeshInstance3D = _destroyer_insert(bridge,"ApoyoMastil",
            Vector3(0,1.55,0.28),Vector3(0.29,0.08,0.29),DARK)
        mount.set_meta("destroyer_mast_trim_v132",true)
    else:
        _box(bridge,"ApoyoMastil",Vector3(0,1.55,0.28),
            Vector3(0.29,0.08,0.29),DARK)
    # Aft-facing inspection and service details, attached to the existing wall.
    _box(bridge,"MarcoPosterior",Vector3(0,1.045,0.702),
        Vector3(0.31,0.21,0.034),DARK)
    if art_level>=13:
        _destroyer_insert(bridge,"PuertaPosterior",Vector3(0,1.045,0.724),
            Vector3(0.25,0.17,0.019),STEEL)
    else:
        _box(bridge,"PuertaPosterior",Vector3(0,1.045,0.724),
            Vector3(0.25,0.17,0.019),STEEL)
    _box(bridge,"TiradorPosterior",Vector3(0.083,1.045,0.740),
        Vector3(0.025,0.060,0.019),METAL)
    if art_level >= 13:
        for side in [-1,1]:
            var sign: float = float(side)
            _box(bridge,"MarcoVentilacion_%d" % side,Vector3(sign*0.424,1.035,0.32),
                Vector3(0.036,0.115,0.16),DARK)
            for i in range(4):
                _box(bridge,"LamaVentilacion_%d_%d" % [side,i],
                    Vector3(sign*0.447,0.993+float(i)*0.027,0.32),
                    Vector3(0.020,0.012,0.13),METAL)
        for i in range(3):
            _box(bridge,"RefuerzoPosterior_%d" % i,Vector3(-0.18+float(i)*0.18,1.35,0.662),
                Vector3(0.032,0.13,0.035),STEEL)

# Fictional game-art deck modules; no weapon specifications or game rules.
static func _destroyer_deck_equipment(root: Node3D, art_level: int) -> void:
    var detail: bool = art_level >= 13
    var sides: int = 20 if detail else 12
    _cylinder(root,"BaseTorreProa",Vector3(0,0.845,-1.14),
        0.30,0.10,DARK,Vector3.ZERO,sides)
    _cylinder(root,"AnilloTorreProa",Vector3(0,0.916,-1.14),
        0.27,0.065,STEEL,Vector3.ZERO,sides)
    var turret := Node3D.new()
    turret.name = "TorretaNavalPivot"
    turret.position = Vector3(0,0.936,-1.14)
    root.add_child(turret)
    var shell: Array = [
        [-0.24,0.16,-0.008,0.24],[-0.14,0.255,-0.008,0.34],
        [0.15,0.255,-0.008,0.34],[0.23,0.16,-0.008,0.24]]
    _destroyer_shell(turret,"CarcasaTorreta",shell,STEEL)
    _box(turret,"FaccionTorreta",Vector3(0,0.342,0.055),
        Vector3(0.28,0.038,0.19),ARMOR)
    var pivot := Node3D.new()
    pivot.name = "CanonNavalPivot"
    pivot.position = Vector3(0,0.155,-0.21)
    turret.add_child(pivot)
    _box(pivot,"UnionVisual",Vector3(0,0,-0.025),
        Vector3(0.19,0.17,0.16),DARK)
    _cylinder(pivot,"CanonNaval",Vector3(0,0,-0.30),
        0.068,0.52,METAL,Vector3(90,0,0),sides)
    if detail:
        for side in [-1,1]:
            _box(turret,"PanelServicio_%d" % side,
                Vector3(float(side)*0.219,0.16,0.055),
                Vector3(0.038,0.13,0.18),ARMOR)
    var deck := Node3D.new()
    deck.name = "ModuloCubierta"
    root.add_child(deck)
    _box(deck,"ZocaloModulo",Vector3(0,0.825,-0.34),
        Vector3(0.73,0.09,0.70),DARK)
    _box(deck,"MarcoModulo",Vector3(0,0.887,-0.34),
        Vector3(0.69,0.08,0.65),STEEL)
    for x in range(4):
        for z in range(3):
            var pos := Vector3(-0.255+float(x)*0.17,0.937,-0.55+float(z)*0.20)
            if detail:
                var cover: MeshInstance3D = _destroyer_insert(deck,"TapaModulo_%d_%d" % [x,z],pos,
                    Vector3(0.145,0.175,0.035),DARK.lerp(STEEL,0.24))
                cover.rotation_degrees.x = 90.0
            else:
                _box(deck,"TapaModulo_%d_%d" % [x,z],pos,
                    Vector3(0.145,0.035,0.175),DARK)
            if detail:
                _box(deck,"BisagraTapa_%d_%d" % [x,z],pos+Vector3(0,0.024,0.061),
                    Vector3(0.10,0.027,0.035),ARMOR)
    for side in [-1,1]:
        var sign: float = float(side)
        _box(root,"CajaServicioCubierta_%d" % side,
            Vector3(sign*0.45,0.879,-0.48),
            Vector3(0.15,0.16,0.31),STEEL)
        var service_panel: MeshInstance3D
        if detail:
            service_panel = _destroyer_insert(root,"TapaServicioCubierta_%d" % side,
                Vector3(sign*0.45,0.97,-0.48),Vector3(0.17,0.04,0.32),ARMOR)
            service_panel.set_meta("destroyer_cover_sculpt_v128",true)
        else:
            service_panel = _box(root,"TapaServicioCubierta_%d" % side,
                Vector3(sign*0.45,0.97,-0.48),Vector3(0.17,0.04,0.32),ARMOR)
        service_panel.set_meta(TANK_PAINT_META,"accent")

# Fictional navigation silhouette: rigid closed meshes, independent
# visual rotation, and detail tiers. Does not affect detection or combat.
static func _destroyer_navigation(root: Node3D, art_level: int) -> void:
    var detail: bool = art_level >= 13
    var sides: int = 20 if detail else 10
    var mast := Node3D.new()
    mast.name = "TorreMastil"
    mast.position = Vector3(0,1.585,0.28)
    root.add_child(mast)
    var sections: Array = [
        [-0.13,0.125,-0.015,0.22],[-0.075,0.14,-0.015,0.43],
        [0.075,0.14,-0.015,0.43],[0.13,0.125,-0.015,0.22]]
    if detail:
        sections = [[-0.13,0.125,-0.015,0.22],[-0.10,0.135,-0.015,0.31],
                    [-0.075,0.14,-0.015,0.43],[0.075,0.14,-0.015,0.43],
                    [0.10,0.135,-0.015,0.31],[0.13,0.125,-0.015,0.22]]
    var mast_skin: MeshInstance3D = _destroyer_shell(mast,"CarcasaMastil",sections,STEEL)
    if detail:
        mast_skin.set_meta("destroyer_mast_contour_v132",true)
        var cap: MeshInstance3D = _destroyer_insert(mast,"PlataformaSuperior",
            Vector3(0,0.425,0),Vector3(0.31,0.07,0.29),DARK)
        cap.set_meta("destroyer_mast_trim_v132",true)
    else:
        _box(mast,"PlataformaSuperior",Vector3(0,0.425,0),
            Vector3(0.31,0.07,0.29),DARK)
    _cylinder(mast,"BaseSensor",Vector3(0,0.48,0),
        0.10,0.07,STEEL,Vector3.ZERO,sides)
    var rotor := Node3D.new()
    rotor.name = "RadarPivot"
    rotor.position = Vector3(0,0.52,0)
    mast.add_child(rotor)
    _box(rotor,"SoporteRadar",Vector3(0,0.04,0),
        Vector3(0.16,0.10,0.15),DARK)
    var panel: Array = [
        [-0.07,0.32,0.06,0.17],[-0.035,0.39,0.06,0.24],
        [0.035,0.39,0.06,0.24],[0.07,0.32,0.06,0.17]]
    var radar_skin: MeshInstance3D = _destroyer_shell(rotor,"Radar",panel,ARMOR)
    if detail:
        radar_skin.set_meta(TANK_PAINT_META,"accent")
    _box(rotor,"FrenteSensor",Vector3(0,0.148,-0.077),
        Vector3(0.56,0.105,0.024),DARK)
    if detail:
        for i in range(5):
            _box(rotor,"DetalleSensor_%d" % i,
                Vector3(-0.22+float(i)*0.11,0.148,-0.094),
                Vector3(0.068,0.074,0.014),STEEL)
    for side in [-1,1]:
        var sign: float = float(side)
        _box(mast,"SoporteLateral_%d" % side,Vector3(sign*0.16,0.24,0.04),
            Vector3(0.15,0.065,0.15),STEEL)
        _box(mast,"SensorLateral_%d" % side,Vector3(sign*0.195,0.30,0.04),
            Vector3(0.13,0.095,0.13),DARK)
        _box(root,"BaseAntena_%d" % side,Vector3(sign*0.26,1.56,0.49),
            Vector3(0.13,0.07,0.12),STEEL)
        _antenna(root,"RadarRadio%s" % side,Vector3(sign*0.26,1.59,0.49),0.35)
        _box(root,"LuzNavegacion_%d" % side,Vector3(sign*0.37,1.53,0.30),
            Vector3(0.10,0.09,0.13),DARK)
        _box(root,"LenteNavegacion_%d" % side,Vector3(sign*0.42,1.54,0.30),
            Vector3(0.025,0.055,0.085),Color("#C94B47") if side < 0 else Color("#48AD85"))
        if detail:
            for i in range(3):
                _box(mast,"Peldano_%d_%d" % [side,i],
                    Vector3(sign*0.14,0.075+float(i)*0.09,0.09),
                    Vector3(0.07,0.022,0.09),METAL)
    # These legacy root-level nodes are physically mounted on the bridge.
    # Keep their public paths, but bind their cosmetic damage pose to the roof.
    for child in root.get_children():
        var label: String = str(child.name)
        if child is Node3D and (label.begins_with("BaseAntena_") or label.begins_with("RadarRadio") or label.begins_with("LuzNavegacion_") or label.begins_with("LenteNavegacion_")):
            child.set_meta("destroyer_bridge_attachment",true)
    root.set_meta("destroyer_navigation_revision","1.3")

# Studio-only pose; rotation is independent of the mast and all game data.
static func pose_destroyer_radar(root: Node3D, progress: float) -> bool:
    if root == null or root.get_meta("destroyer_navigation_revision","") != "1.3":
        return false
    var pivot: Node3D = root.get_node_or_null("TorreMastil/RadarPivot") as Node3D
    if pivot == null:
        return false
    pivot.rotation_degrees.y = fposmod(progress,1.0)*360.0
    return true

# Aft deck and stylized propulsion silhouettes for the fictional game model.
# Dimensions below are artistic scene units, not real ship specifications.
# V1.29: low-segment, capped decorative rails for the inspection model.
static func _destroyer_round_rail(parent: Node3D, label: String, pos: Vector3,
        radius: float, length: float, horizontal: bool = false) -> MeshInstance3D:
    var rail: MeshInstance3D = _cylinder(parent,label,pos,radius,length,STEEL,
        Vector3(90,0,0) if horizontal else Vector3.ZERO,8)
    var cylinder: CylinderMesh = rail.mesh as CylinderMesh
    cylinder.rings = 0
    rail.set_meta("destroyer_round_rail_v129",true)
    return rail

static func _destroyer_aft(root: Node3D, art_level: int) -> void:
    var detail: bool = art_level >= 13
    var sides: int = 20 if detail else 10
    var aft := Node3D.new()
    aft.name = "ConjuntoPopa"
    root.add_child(aft)
    var landing: Array = [
        [0.79,0.49,0.784,0.836],[0.86,0.63,0.784,0.836],
        [1.32,0.57,0.784,0.836],[1.44,0.46,0.784,0.836]]
    _destroyer_shell(aft,"Helipuerto",landing,DARK)
    for side in [-1,1]:
        var sign: float = float(side)
        _box(aft,"MarcaHelipuerto_%d" % side,Vector3(sign*0.15,0.842,1.11),
            Vector3(0.055,0.014,0.36),METAL)
        var aft_accent: MeshInstance3D = _box(aft,"BordeHelipuerto_%d" % side,Vector3(sign*0.41,0.843,1.11),
            Vector3(0.055 if detail else 0.035,0.020,0.35),ARMOR)
        aft_accent.set_meta(TANK_PAINT_META,"accent")
        _box(aft,"BaseAmarre_%d" % side,Vector3(sign*0.32,0.824,1.49),
            Vector3(0.17,0.065,0.13),STEEL)
        _cylinder(aft,"Amarre_%d" % side,Vector3(sign*0.32,0.904,1.49),
            0.048,0.105,DARK,Vector3.ZERO,sides)
        _box(aft,"LuzPopa_%d" % side,Vector3(sign*0.38,0.855,1.40),
            Vector3(0.07,0.055,0.075),METAL)
        if detail:
            for i in range(3):
                var z: float = 0.86 + float(i)*0.16
                _destroyer_round_rail(aft,"PostePopa_%d_%d" % [side,i],
                    Vector3(sign*0.49,0.914,z),0.0175,0.18)
            _destroyer_round_rail(aft,"PasamanosPopa_%d" % side,
                Vector3(sign*0.49,0.997,1.02),0.0175,0.35,true)
            for i in range(3):
                var z: float = 0.86 + float(i)*0.16
                _cylinder(aft,"BasePostePopa_%d_%d" % [side,i],
                    Vector3(sign*0.49,0.837,z),0.027,0.020,DARK,Vector3.ZERO,8)
        var group := Node3D.new()
        group.name = "Propulsion_%d" % side
        group.position = Vector3(sign*0.31,0.18,1.34)
        aft.add_child(group)
        _cylinder(group,"CarcasaVisual",Vector3(0,0.04,-0.09),
            0.105,0.30,STEEL,Vector3(90,0,0),sides)
        var rotor := Node3D.new()
        rotor.name = "HelicePivot"
        rotor.position = Vector3(0,0.02,0.10)
        group.add_child(rotor)
        _cylinder(rotor,"Cubo",Vector3.ZERO,0.061,0.12,METAL,Vector3(90,0,0),sides)
        # Three abstract rounded lobes; only a visible rotation effect.
        for i in range(3):
            var blade := Node3D.new()
            blade.name = "Lobulo_%d" % i
            blade.rotation.z = float(i)*TAU/3.0
            rotor.add_child(blade)
            if detail:
                # Closed faceted art insert, not a functional propulsion design.
                # Preserve the original pivot and abstract blade envelope.
                var lobe: MeshInstance3D = _destroyer_insert(blade,"PalaVisual",
                    Vector3(0,0.081,0),Vector3(0.085,0.16,0.045),STEEL.lerp(METAL,0.25))
                lobe.set_meta("destroyer_propulsion_finish",true)
            else:
                _sphere(blade,"PalaVisual",Vector3(0,0.081,0),
                    Vector3(0.085,0.16,0.045),ARMOR)
        _box(group,"SoporteInferior",Vector3(0,0.07,-0.18),
            Vector3(0.14,0.19,0.14),STEEL)
        var rudder := Node3D.new()
        rudder.name = "TimonPivot"
        rudder.position = Vector3(0,0.09,0.23)
        group.add_child(rudder)
        _destroyer_shell(rudder,"TimonVisual",
            [[-0.02,0.048,-0.13,0.15],[0.07,0.052,-0.14,0.15],
             [0.16,0.032,-0.08,0.11]],DARK)
    _box(aft,"MarcaHelipuertoCentro",Vector3(0,0.842,1.11),
        Vector3(0.30,0.014,0.06),METAL)
    if detail:
        for side in [-1,1]:
            var sign: float = float(side)
            for i in range(3):
                _box(aft,"AnclajeCubierta_%d_%d" % [side,i],
                    Vector3(sign*0.32,0.842,0.92+float(i)*0.17),
                    Vector3(0.034,0.014,0.034),METAL)
            var aft_cover: MeshInstance3D = _destroyer_insert(aft,"RegistroPopa_%d" % side,
                Vector3(sign*0.20,0.819,1.51),Vector3(0.14,0.10,0.04),STEEL)
            aft_cover.rotation_degrees.x = 90.0
            _box(aft,"JuntaRegistroPopa_%d" % side,Vector3(sign*0.20,0.839,1.51),
                Vector3(0.095,0.009,0.017),DARK)
    # Static wake is purely decorative and may be hidden for inspection.
    var wake := Node3D.new()
    wake.name = "EstelaEspuma"
    wake.position = Vector3(0,0.07,1.66)
    root.add_child(wake)
    root.set_meta("destroyer_aft_revision","1.4")

static func pose_destroyer_aft(root: Node3D, progress: float, steering: float = 0.0) -> bool:
    if root == null or root.get_meta("destroyer_aft_revision","") != "1.4":
        return false
    for side in [-1,1]:
        var group: Node3D = root.get_node_or_null("ConjuntoPopa/Propulsion_%d" % side) as Node3D
        if group == null:
            return false
        var rotor: Node3D = group.get_node("HelicePivot") as Node3D
        var rudder: Node3D = group.get_node("TimonPivot") as Node3D
        rotor.rotation.z = float(side)*fposmod(progress,1.0)*TAU
        rudder.rotation_degrees.y = clampf(steering,-1.0,1.0)*25.0
    return true

# Extra closed cosmetic deck surfaces, readably attached at both detail tiers.
static func _destroyer_trim(root: Node3D, art_level: int) -> void:
    var trim := Node3D.new()
    trim.name = "AcabadoNavalV18"
    root.add_child(trim)
    for side in [-1,1]:
        var sign: float = float(side)
        var points: Array[Vector3] = [
            Vector3(sign*0.19,0.812,-2.10),Vector3(sign*0.43,0.812,-1.54),
            Vector3(sign*0.59,0.812,-0.91),Vector3(sign*0.65,0.812,0.0),
            Vector3(sign*0.61,0.812,0.89),Vector3(sign*0.44,0.812,1.48)]
        for i in range(points.size()-1):
            var v: Vector3 = points[i+1]-points[i]
            var rim: MeshInstance3D = _box(trim,"BordeCubierta_%d_%d" % [side,i],
                (points[i]+points[i+1])*0.5,Vector3(0.026,0.037,v.length()+0.025),DARK)
            rim.rotation.y = atan2(v.x,v.z)
        for i in range(3 if art_level >= 13 else 1):
            var z: float = -0.77+float(i)*0.28
            # The service cover must penetrate the closed deck slightly.
            # The previous lower face was at y=0.806, above the deck's 0.802.
            if art_level>=13:
                var service_cover: MeshInstance3D = _destroyer_insert(trim,"RegistroServicio_%d_%d" % [side,i],
                    Vector3(sign*0.55,0.811,z),Vector3(0.105,0.032,0.11),STEEL)
                service_cover.set_meta("destroyer_cover_sculpt_v128",true)
            else:
                _box(trim,"RegistroServicio_%d_%d" % [side,i],
                    Vector3(sign*0.55,0.811,z),Vector3(0.105,0.032,0.11),STEEL)
        if art_level >= 13:
            for i in range(3):
                var z: float = 0.15+float(i)*0.22
                _destroyer_round_rail(trim,"PostePasillo_%d_%d" % [side,i],
                    Vector3(sign*0.62,0.887,z),0.013,0.17)
            _destroyer_round_rail(trim,"BarandaPasillo_%d" % side,
                Vector3(sign*0.62,0.963,0.37),0.0135,0.47,true)
            for i in range(3):
                var z: float = 0.15+float(i)*0.22
                _cylinder(trim,"BasePostePasillo_%d_%d" % [side,i],
                    Vector3(sign*0.62,0.805,z),0.025,0.019,DARK,Vector3.ZERO,8)
    if art_level >= 13:
        var bow_cover: MeshInstance3D = _destroyer_insert(trim,"RegistroProa",
            Vector3(0,0.820,-1.91),Vector3(0.20,0.16,0.040),STEEL)
        bow_cover.rotation_degrees.x = 90.0
        _box(trim,"JuntaRegistroProa",Vector3(0,0.840,-1.91),
            Vector3(0.135,0.009,0.020),DARK)
    else:
        _box(trim,"RegistroProa",Vector3(0,0.819,-1.91),
            Vector3(0.20,0.035,0.16),STEEL)
    root.set_meta("destroyer_visual_review_v18",true)
    if art_level >= 13:
        # Closed chamfered cosmetic covers anchored into the existing deck.
        for side in [-1,1]:
            var cover := Node3D.new()
            cover.name = "RelieveServicio_%d" % side
            cover.position = Vector3(float(side)*0.43,0.0,0.78)
            trim.add_child(cover)
            _destroyer_shell(cover,"TapaBiselada",
                [[-0.075,0.065,0.79,0.845],[-0.050,0.080,0.79,0.87],
                 [0.050,0.080,0.79,0.87],[0.075,0.065,0.79,0.845]],STEEL)
            _box(cover,"JuntaServicio",Vector3(0,0.869,0),
                Vector3(0.095,0.010,0.018),DARK)
            for x in [-1,1]:
                _box(cover,"RemacheVisual_%d" % x,Vector3(float(x)*0.043,0.869,0.037),
                    Vector3(0.018,0.012,0.018),METAL)
    root.set_meta("destroyer_finish_v113",true)

# Refine longitudinal curvature only in the inspection mesh. Original
# stations remain exact, midpoints stay inside their neighbouring widths
# and vertical extents; hull and deck consume the same refined stations.
static func _destroyer_refined_stations(stations: Array) -> Array:
    var refined: Array = []
    for i in range(stations.size()-1):
        var left: Array = stations[i]
        var right: Array = stations[i+1]
        var before: Array = stations[maxi(0,i-1)]
        var after: Array = stations[mini(stations.size()-1,i+2)]
        var dz: float = float(right[0])-float(left[0])
        var middle: Array = [0.5*(float(left[0])+float(right[0]))]
        refined.append(left)
        for k in range(1,4):
            var a: float = float(left[k])
            var b: float = float(right[k])
            var slope_a: float = (b-float(before[k]))/(float(right[0])-float(before[0]))
            var slope_b: float = (float(after[k])-a)/(float(after[0])-float(left[0]))
            var midpoint: float = 0.5*(a+b)+0.125*dz*(slope_a-slope_b)
            middle.append(clampf(midpoint,minf(a,b),maxf(a,b)))
        refined.append(middle)
    refined.append(stations.back())
    return refined

static func _destroyer(root: Node3D, art_level: int = 10) -> void:
    var stations: Array = [
        [-2.46,0.045,0.36,0.76],[-2.15,0.24,0.18,0.76],
        [-1.56,0.62,0.15,0.76],[-0.92,0.82,0.14,0.76],
        [0.0,0.90,0.14,0.76],[0.90,0.85,0.14,0.76],
        [1.51,0.66,0.17,0.76],[1.72,0.48,0.22,0.76]]
    if art_level >= 13:
        stations = _destroyer_refined_stations(stations)
    root.set_meta("destroyer_profile_stations",stations.size())
    _destroyer_shell(root,"CascoNaval",stations,STEEL,true,art_level>=13)
    var deck_stations: Array = []
    for station in stations:
        deck_stations.append([station[0],station[1]*0.86,0.738,0.802])
    # Mid-value non-slip deck separates the light superstructure and dark trim.
    _destroyer_shell(root,"Cubierta",deck_stations,Color("#657481"))
    root.set_meta("destroyer_art_revision","1.36")
    _destroyer_bridge(root,art_level)
    _destroyer_navigation(root,art_level)
    _destroyer_deck_equipment(root,art_level)
    _destroyer_aft(root,art_level)
    _destroyer_trim(root,art_level)
    _destroyer_motion_setup(root,art_level)
    _destroyer_damage_setup(root,art_level)

# Purely cosmetic game animation, independent of tactical simulation.
static func _destroyer_motion_setup(root: Node3D, art_level: int) -> void:
    var pivot: Node3D = root.get_node("TorretaNavalPivot/CanonNavalPivot") as Node3D
    var flash: MeshInstance3D = _sphere(pivot,"DestelloVisual",Vector3(0,0,-0.60),
        Vector3(0.19,0.19,0.23),Color("#FFD18A"))
    flash.hide()
    var wake: Node3D = root.get_node("EstelaEspuma") as Node3D
    var count: int = 5 if art_level >= 13 else 2
    for i in range(count):
        var patch: MeshInstance3D = _sphere(wake,"EspumaVisual_%d" % i,
            Vector3(0,0.015,0.13+float(i)*0.12),
            Vector3(0.27+float(i)*0.15,0.022,0.17),Color("#C6E1DF"))
        patch.hide()
    root.set_meta("destroyer_motion_v16",true)

# Reversible stylized game damage. All effects are preallocated, opaque,
# and independent of the simulation. Root transforms remain caller-owned.
static func _destroyer_damage_setup(root: Node3D, art_level: int) -> void:
    var fx := Node3D.new()
    fx.name = "DanoNavalVisual"
    root.add_child(fx)
    # D1 marks sit ahead of the turret, in exposed deck space, with
    # thin closed geometry penetrating the deck instead of floating above it.
    var scar_positions: Array[Vector3] = [
        Vector3(-0.18,0.802,-1.73),Vector3(0.16,0.802,-1.69),
        Vector3(0.0,0.802,-1.62),Vector3(-0.20,0.802,-1.56),
        Vector3(0.21,0.802,-1.57)]
    for i in range(5):
        var scar: MeshInstance3D = _box(fx,"Marca_%d" % i,scar_positions[i],
            Vector3(0.10+float(i%2)*0.025,0.018,0.14),Color("#242B30"),Vector3(0,float(i*31-35),0))
        scar.hide()
    for i in range(5 if art_level >= 13 else 3):
        var step: float = float(i)
        var smoke: MeshInstance3D = _sphere(fx,"Humo_%d" % i,
            Vector3(0.23+0.085*step,1.36+0.23*step,0.50+0.045*step),
            Vector3(0.27+0.095*step,0.31+0.075*step,0.29+0.075*step),
            Color("#303840").lerp(Color("#737A7E"),step/5.0))
        if art_level>=13:
            smoke.mesh = _destroyer_cloud()
            # A connected plume with staggered lobes instead of a vertical
            # stack of equally spaced balls. All dimensions are art units.
            smoke.position = [Vector3(0.22,1.30,0.53),Vector3(0.29,1.49,0.57),
                Vector3(0.39,1.68,0.63),Vector3(0.48,1.88,0.67),Vector3(0.63,2.04,0.73)][i]
            smoke.scale = [Vector3(0.29,0.39,0.31),Vector3(0.36,0.38,0.35),
                Vector3(0.44,0.42,0.40),Vector3(0.51,0.43,0.48),Vector3(0.60,0.48,0.53)][i]
            smoke.rotation_degrees = Vector3(11.0*step,53.0*step,-9.0+17.0*step)
            smoke.set_meta("destroyer_irregular_cloud",true)
            smoke.set_meta("destroyer_organic_plume_v135",true)
            smoke.set_meta("destroyer_soft_smoke_v136",true)
            smoke.set_meta("destroyer_smoke_density_v136",0.96-step*0.075)
            # Intentional effect transparency, not part of the opaque ship.
            smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        smoke.set_meta("destroyer_fx_rest",smoke.transform)
        smoke.hide()
    # All flames share the aft deck contact plane. No floating fire.
    for i in range(4 if art_level >= 13 else 2):
        var height: float = [0.34,0.43,0.29,0.37][i]
        var flame: MeshInstance3D = _sphere(fx,"Fuego_%d" % i,
            Vector3(-0.19+float(i%2)*0.33,0.830+height*0.5,0.88+float(i/2)*0.12),
            Vector3(0.19,height,0.18),Color.WHITE if art_level>=13 else Color("#FF9435"))
        if art_level>=13:
            flame.mesh = _destroyer_flame()
            flame.rotation_degrees.y = 35.0+float(i)*83.0
            flame.set_meta("destroyer_tapered_flame",true)
        flame.set_meta("destroyer_fx_rest",flame.transform)
        flame.hide()
    _box(fx,"FragmentoCubierta",Vector3(0.35,0.87,0.84),
        Vector3(0.22,0.06,0.25),STEEL,Vector3(15,20,18)).hide()
    _sphere(fx,"ImpactoBreve",Vector3(0.42,0.86,-0.72),
        Vector3(0.14,0.16,0.14),Color("#FFD9A1")).hide()
    _sphere(fx,"ImpactoAmplio",Vector3(0.39,0.91,-0.72),
        Vector3(0.36,0.31,0.34),Color("#F19456")).hide()
    # Marks on the exposed walkways, rather than underneath deck equipment.
    for side in [-1,1]:
        var sign: float = float(side)
        _box(fx,"MarcaCostado_%d" % side,Vector3(sign*0.60,0.799,-0.65),
            Vector3(0.10,0.018,0.21),Color("#30363B"),Vector3(0,side*22,0)).hide()
        _box(fx,"Quemadura_%d" % side,Vector3(sign*0.24,0.836,1.18),
            Vector3(0.22,0.018,0.23),Color("#393031"),Vector3(0,side*16,0)).hide()
    var lid: Node3D = root.get_node("ModuloCubierta/TapaModulo_3_2") as Node3D
    lid.set_meta("naval_rest_transform",lid.transform)
    var hinge: Node3D = root.get_node_or_null("ModuloCubierta/BisagraTapa_3_2") as Node3D
    if hinge != null:
        hinge.set_meta("naval_rest_transform",hinge.transform)
    for child in root.get_children():
        if child is Node3D:
            child.set_meta("naval_rest_transform",child.transform)
    root.set_meta("destroyer_damage_stage",0)

static func set_destroyer_damage(root: Node3D, stage: int, progress: float = 0.0) -> bool:
    if root == null or not root.has_node("DanoNavalVisual"):
        return false
    var d: int = clampi(stage,0,4)
    var t: float = clampf(progress,0.0,1.0)
    # Reset from stored transforms rather than accumulating offsets.
    root.set_meta("destroyer_damage_stage",0)
    restore_destroyer_pose(root)
    var fx: Node3D = root.get_node("DanoNavalVisual") as Node3D
    for child in root.get_children():
        if child is Node3D and child.has_meta("naval_rest_transform"):
            child.transform = child.get_meta("naval_rest_transform")
    for child in fx.get_children():
        var label: String = str(child.name)
        if child.has_meta("destroyer_fx_rest"):
            (child as Node3D).transform = child.get_meta("destroyer_fx_rest")
        (child as Node3D).visible = (label.begins_with("Marca") and d>=1) or (label.begins_with("Humo") and d>=2) or (label.begins_with("Fuego") and d>=3) or (label=="FragmentoCubierta" and d>=3) or (label.begins_with("Quemadura") and d>=3)
        if label.begins_with("Humo"):
            var index: int = int(label.get_slice("_",1))
            var plume: Node3D = child as Node3D
            plume.visible = d>=3 or (d==2 and index<3)
            if d==2:
                plume.scale *= 0.78
                plume.position.y -= float(index)*0.035
    var mast: Node3D = root.get_node("TorreMastil") as Node3D
    var bridge: Node3D = root.get_node("Superestructura") as Node3D
    var lid: Node3D = root.get_node("ModuloCubierta/TapaModulo_3_2") as Node3D
    lid.transform = lid.get_meta("naval_rest_transform")
    if d >= 2:
        mast.rotation_degrees.z = 12.0
        lid.rotation_degrees.z = -12.0
        lid.position.y += 0.015
    if d >= 3:
        mast.rotation_degrees.z = 28.0
        var hinge := Vector3(0,0.80,0.41)
        var lean := Basis(Vector3.BACK,deg_to_rad(-5.0))
        bridge.transform = Transform3D(lean,hinge-lean*hinge)
        var bridge_rest: Transform3D = bridge.get_meta("naval_rest_transform")
        var roof_delta: Transform3D = bridge.transform*bridge_rest.affine_inverse()
        # Move the mast's base with the roof, preserving its independent lean.
        var mast_rest: Transform3D = mast.get_meta("naval_rest_transform")
        mast.position = roof_delta*mast_rest.origin
        for child in root.get_children():
            if child is Node3D and child.get_meta("destroyer_bridge_attachment",false):
                var attachment_rest: Transform3D = child.get_meta("naval_rest_transform")
                child.transform = roof_delta*attachment_rest
        lid.rotation_degrees.z = -28.0
        lid.position += Vector3(0.025,0.025,0.0)
    var deck_hinge: Node3D = root.get_node_or_null("ModuloCubierta/BisagraTapa_3_2") as Node3D
    if deck_hinge != null:
        var lid_rest: Transform3D = lid.get_meta("naval_rest_transform")
        var hinge_rest: Transform3D = deck_hinge.get_meta("naval_rest_transform")
        deck_hinge.transform = lid.transform*lid_rest.affine_inverse()*hinge_rest
    if d == 4:
        var tilt := Basis(Vector3.BACK,deg_to_rad(22.0*t))
        for child in root.get_children():
            if child is Node3D:
                var initial: Transform3D = child.transform
                child.transform = Transform3D(tilt*initial.basis,tilt*initial.origin+Vector3(0,-2.85*t,0))
    var wake: Node3D = root.get_node("EstelaEspuma") as Node3D
    wake.visible = d < 3
    root.set_meta("destroyer_damage_stage",d)
    root.set_meta("destroyer_sink_phase",t if d==4 else 0.0)
    return true

# Periodic cosmetic motion: deterministic from rest, never affects combat.
static func animate_destroyer_damage(root: Node3D, phase: float) -> bool:
    if root == null or not root.has_node("DanoNavalVisual"):
        return false
    var stage: int = int(root.get_meta("destroyer_damage_stage",0))
    if stage < 2 or stage >= 4:
        return false
    var fx: Node3D = root.get_node("DanoNavalVisual") as Node3D
    for child in fx.get_children():
        if not child is Node3D or not child.has_meta("destroyer_fx_rest"):
            continue
        var item: Node3D = child as Node3D
        var label: String = str(item.name)
        var i: float = float(int(label.get_slice("_",1)))
        var rest: Transform3D = item.get_meta("destroyer_fx_rest")
        var wave: float = sin(phase*TAU+i*0.82)
        item.transform = rest
        if label.begins_with("Humo"):
            if stage==2:
                item.scale *= 0.78
                item.position.y -= i*0.035
            var amplitude: float = 0.65 if stage==2 else 1.0
            item.position += Vector3(0.032*wave,0.045*wave,0.024*cos(phase*TAU+i))*amplitude
            item.scale *= 1.0+0.085*wave*amplitude
            if item.get_meta("destroyer_organic_plume_v135",false):
                var ripple: float = sin(phase*TAU*2.0+i*1.17)
                item.position += Vector3(0.012*i*wave,0.012*ripple,0.009*i*ripple)*amplitude
                item.scale *= Vector3(1.0+0.035*ripple,1.0-0.025*ripple,1.0+0.028*ripple)
                item.rotate_y(0.09*ripple*amplitude)
        elif label.begins_with("Fuego"):
            var flicker: float = wave
            if item.has_meta("destroyer_tapered_flame"):
                flicker = 0.70*wave+0.30*sin(phase*TAU*3.0+i*1.91)
            var stretch: float = 1.0+0.18*flicker
            # Keep the lower end at its authored contact plane while flickering.
            item.scale *= Vector3(1.0-0.06*flicker,stretch,1.0-0.06*flicker)
            item.position.y += rest.basis.get_scale().y*0.5*(stretch-1.0)
    return true

static func pose_destroyer(root: Node3D, kind: String, progress: float,
        target_heading: Vector2i = Vector2i(0,-1)) -> bool:
    if root == null or not root.get_meta("destroyer_motion_v16",false):
        return false
    if kind not in ["idle","move","attack","fire","aim","hit","hit_bullet","hit_blast"]:
        return false
    if int(root.get_meta("destroyer_damage_stage",0)) >= 3:
        return false
    var t: float = clampf(progress,0.0,1.0)
    var turret: Node3D = root.get_node("TorretaNavalPivot") as Node3D
    var pivot: Node3D = turret.get_node("CanonNavalPivot") as Node3D
    var barrel: Node3D = pivot.get_node("CanonNaval") as Node3D
    var flash: Node3D = pivot.get_node("DestelloVisual") as Node3D
    var wake: Node3D = root.get_node("EstelaEspuma") as Node3D
    var moving: bool = kind == "move"
    var firing: bool = kind in ["attack","fire"]
    var aiming: bool = firing or kind == "aim"
    var pulse: float = sin(t*TAU)
    var impact: float = sin(t*PI) if kind in ["hit","hit_bullet","hit_blast"] else 0.0
    var recoil: float = sin(clampf(t/0.38,0.0,1.0)*PI) if firing else 0.0
    turret.rotation.y = atan2(-float(target_heading.x),-float(target_heading.y)) if aiming and target_heading != Vector2i.ZERO else 0.0
    pivot.rotation_degrees.x = -4.0*recoil
    barrel.position.z = -0.30+0.065*recoil
    flash.visible = firing and t > 0.01 and t < 0.18
    var small_hit: Node3D = root.get_node("DanoNavalVisual/ImpactoBreve") as Node3D
    var big_hit: Node3D = root.get_node("DanoNavalVisual/ImpactoAmplio") as Node3D
    small_hit.visible = kind in ["hit","hit_bullet"] and t > 0.0 and t < 0.27
    big_hit.visible = kind == "hit_blast" and t > 0.0 and t < 0.42
    pose_destroyer_radar(root,t)
    pose_destroyer_aft(root,t*2.0 if moving else t*0.25,0.4*pulse if moving else 0.0)
    # Preserve the map heading, scale and position owned by the caller.
    root.rotation_degrees.x = (1.8 if moving else 0.7)*pulse
    root.rotation_degrees.z = (2.0 if moving else 0.8)*sin(t*TAU) + 2.0*impact
    for child in wake.get_children():
        if child is MeshInstance3D:
            var patch: MeshInstance3D = child as MeshInstance3D
            var index: int = int(str(patch.name).get_slice("_",1))
            patch.visible = moving and t > 0.0 and t < 1.0
            patch.position.z = 0.13+float(index)*0.12+0.08*pulse
    return true

static func restore_destroyer_pose(root: Node3D) -> void:
    if root == null or not root.get_meta("destroyer_motion_v16",false):
        return
    if int(root.get_meta("destroyer_damage_stage",0)) < 3:
        pose_destroyer(root,"idle",0.0)


# M01: original fictional coastal patrol silhouette. Reuses only the
# verified closed-shell geometry helper, not the destroyer's model or rules.
# V1.11: conform purely decorative closed relief to the existing sealed hull.
# Project each point onto the outermost triangle in the YZ plane.
static func _patrol_hull_surface_x(faces: PackedVector3Array, side: int, y: float, z: float) -> float:
    var outer: float=-INF
    var q:=Vector2(y,z)
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        var ab:=Vector2(b.y-a.y,b.z-a.z)
        var ac:=Vector2(c.y-a.y,c.z-a.z)
        var aq: Vector2=q-Vector2(a.y,a.z)
        var det: float=ab.cross(ac)
        if absf(det)<0.00000001:
            continue
        var u: float=aq.cross(ac)/det
        var v: float=ab.cross(aq)/det
        if u>=-0.00001 and v>=-0.00001 and u+v<=1.00001:
            var hit_x: float=a.x+u*(b.x-a.x)+v*(c.x-a.x)
            outer=maxf(outer,float(side)*hit_x)
    return float(side)*outer

static func _patrol_service_plate(root: Node3D, faces: PackedVector3Array, side: int) -> void:
    var points: Array=[]
    # Eight corners, same 12-triangle closed volume as the previous box.
    for corner in [Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,-1,1),Vector3(-1,-1,1),Vector3(-1,1,-1),Vector3(1,1,-1),Vector3(1,1,1),Vector3(-1,1,1)]:
        var y: float=0.405+corner.y*0.020
        var z: float=0.12+corner.z*0.095
        var x: float=_patrol_hull_surface_x(faces,side,y,z)
        if not is_finite(x):
            push_warning("M01 decorative plate projection failed")
            var fallback: MeshInstance3D=_box(root,"PlacaServicio_%d"%side,Vector3(float(side)*0.518,0.389,0.12),Vector3(0.016,0.08,0.19),STEEL)
            fallback.set_meta("patrol_rest",fallback.transform)
            return
        var offset: float=0.012 if corner.x*float(side)>0.0 else -0.004
        points.append(Vector3(x+float(side)*offset,y,z))
    # Godot front faces are clockwise when viewed from outside.
    # Keep the original triangulation diagonal; swap the second and last
    # corner of each quad to reverse winding without changing its shape.
    var plate: MeshInstance3D=_hull(root,"PlacaServicio_%d"%side,points,
        [[0,3,2,1],[4,5,6,7],[0,1,5,4],[1,2,6,5],[2,3,7,6],[3,0,4,7]],STEEL)
    plate.set_meta("patrol_conformal_plate_v111",true)
    plate.set_meta("patrol_rest",plate.transform)

# V1.12 inspection-only hard-surface finish. A full chamfered box has
# six central quads, twelve edge quads and eight corner triangles (44
# triangles). Preserve the original bounds, local transform and material.
static func _patrol_bevel_face(surface: SurfaceTool, points: Array[Vector3]) -> void:
    var center := Vector3.ZERO
    for point in points:
        center += point
    # Godot uses clockwise winding for front faces.
    if (points[1]-points[0]).cross(points[2]-points[0]).dot(center)>0.0:
        points.reverse()
    var normal: Vector3=-(points[1]-points[0]).cross(points[2]-points[0]).normalized()
    for i in range(1,points.size()-1):
        for point in [points[0],points[i],points[i+1]]:
            surface.set_normal(normal)
            surface.set_uv(Vector2(point.x,point.y))
            surface.add_vertex(point)

static func _patrol_beveled_box(extent: Vector3) -> ArrayMesh:
    var h: Vector3=extent*0.5
    var inset: Vector3=h*0.80
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Main planar faces.
    for axis in range(3):
        var b: int=(axis+1)%3
        var c: int=(axis+2)%3
        for sign in [-1.0,1.0]:
            var face: Array[Vector3]=[]
            for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
                var point := Vector3.ZERO
                point[axis]=h[axis]*sign
                point[b]=inset[b]*corner.x
                point[c]=inset[c]*corner.y
                face.append(point)
            _patrol_bevel_face(surface,face)
    # Beveled edges, each joins two adjacent planar faces.
    for axis in range(3):
        var b: int=(axis+1)%3
        var c: int=(axis+2)%3
        for sb in [-1.0,1.0]:
            for sc in [-1.0,1.0]:
                var p := Vector3.ZERO
                p[axis]=-inset[axis]
                p[b]=h[b]*sb
                p[c]=inset[c]*sc
                var q: Vector3=p
                q[axis]=inset[axis]
                var t: Vector3=q
                t[b]=inset[b]*sb
                t[c]=h[c]*sc
                var u: Vector3=t
                u[axis]=-inset[axis]
                var edge: Array[Vector3]=[p,q,t,u]
                _patrol_bevel_face(surface,edge)
    # Triangular closed corner caps.
    for sx in [-1.0,1.0]:
        for sy in [-1.0,1.0]:
            for sz in [-1.0,1.0]:
                var corner: Array[Vector3]=[
                    Vector3(h.x*sx,inset.y*sy,inset.z*sz),
                    Vector3(inset.x*sx,h.y*sy,inset.z*sz),
                    Vector3(inset.x*sx,inset.y*sy,h.z*sz)]
                _patrol_bevel_face(surface,corner)
    return surface.commit()

static func _patrol_hard_surface(root: Node3D) -> void:
    for child in root.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=child as MeshInstance3D
        var label: String=str(part.name)
        if not (part.mesh is BoxMesh):
            continue
        if not (label.begins_with("MarcoPatrulla_") or label.begins_with("MarcoFrontalPatrulla_") or label.begins_with("Cristal") or label in ["MarcoTrasero","PuertaTrasera","ViseraFrontal","RegistroPopaPatrulla"]):
            continue
        var extent: Vector3=(part.mesh as BoxMesh).size
        part.mesh=_patrol_beveled_box(extent)
        part.set_meta("patrol_bevel_v112",true)

# V1.13: fit the access hardware to the final chamfered cabin, not
# its nominal box width. Keep both original nodes and one surface each.
static func _patrol_access_face(surface: SurfaceTool, points: Array[Vector3], outward: Vector3) -> void:
    for i in range(1,points.size()-1):
        var tri: Array[Vector3]=[points[0],points[i],points[i+1]]
        if (tri[1]-tri[0]).cross(tri[2]-tri[0]).dot(outward)>0.0:
            var swap: Vector3=tri[1]
            tri[1]=tri[2]
            tri[2]=swap
        var normal: Vector3=-(tri[1]-tri[0]).cross(tri[2]-tri[0]).normalized()
        for p in tri:
            surface.set_normal(normal)
            surface.set_uv(Vector2(p.z,p.y))
            surface.add_vertex(p)

static func _patrol_fit_access(bridge: Node3D) -> void:
    var cabin: MeshInstance3D=bridge.get_node("CarcasaCabina") as MeshInstance3D
    var faces: PackedVector3Array=cabin.mesh.get_faces()
    for side in [-1,1]:
        var sign: float=float(side)
        var door: MeshInstance3D=bridge.get_node("PuertaPatrulla_%d"%side) as MeshInstance3D
        var grip: MeshInstance3D=bridge.get_node("PasamanosPuerta_%d"%side) as MeshInstance3D
        var vertices: Array[Vector3]=[]
        for corner in [Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,-1,1),Vector3(-1,-1,1),Vector3(-1,1,-1),Vector3(1,1,-1),Vector3(1,1,1),Vector3(-1,1,1)]:
            var y: float=0.790+corner.y*0.085
            var z: float=0.335+corner.z*0.055
            var x: float=_patrol_hull_surface_x(faces,side,y,z)
            if not is_finite(x):
                push_error("M01 V1.13 cabin door projection failed")
                return
            vertices.append(Vector3(x+sign*(0.018 if corner.x*sign>0.0 else -0.005),y,z))
        var panel := SurfaceTool.new()
        panel.begin(Mesh.PRIMITIVE_TRIANGLES)
        var quads: Array=[[0,3,2,1],[4,5,6,7],[0,1,5,4],[1,2,6,5],[2,3,7,6],[3,0,4,7]]
        var normals: Array[Vector3]=[Vector3.DOWN,Vector3.UP,Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT]
        for i in range(quads.size()):
            var quad: Array[Vector3]=[]
            for index in quads[i]:
                quad.append(vertices[index])
            _patrol_access_face(panel,quad,normals[i])
        # One closed extruded C-section. Both end mounts overlap the
        # door; the raised center leaves a real opening for the hand.
        var profile:=PackedVector2Array([Vector2(0.004,0.735),Vector2(0.058,0.735),
            Vector2(0.058,0.854),Vector2(0.004,0.854),Vector2(0.004,0.837),
            Vector2(0.040,0.837),Vector2(0.040,0.752),Vector2(0.004,0.752)])
        var indices: PackedInt32Array=Geometry2D.triangulate_polygon(profile)
        if indices.size()!=18:
            push_error("M01 V1.13 grip triangulation failed")
            return
        var grip_points: Array[Vector3]=[]
        for z in [0.360,0.378]:
            for uv in profile:
                var x: float=_patrol_hull_surface_x(faces,side,uv.y,z)
                if not is_finite(x):
                    push_error("M01 V1.13 grip projection failed")
                    return
                grip_points.append(Vector3(x+sign*uv.x,uv.y,z))
        var handle := SurfaceTool.new()
        handle.begin(Mesh.PRIMITIVE_TRIANGLES)
        for end in range(2):
            for i in range(0,indices.size(),3):
                var cap: Array[Vector3]=[grip_points[end*8+indices[i]],grip_points[end*8+indices[i+1]],grip_points[end*8+indices[i+2]]]
                _patrol_access_face(handle,cap,Vector3.FORWARD if end==0 else Vector3.BACK)
        for i in range(8):
            var j: int=(i+1)%8
            var edge: Vector2=profile[j]-profile[i]
            var quad: Array[Vector3]=[grip_points[i],grip_points[j],grip_points[8+j],grip_points[8+i]]
            _patrol_access_face(handle,quad,Vector3(sign*edge.y,-edge.x,0.0))
        door.mesh=panel.commit()
        door.position=Vector3.ZERO
        door.set_meta("patrol_access_v113",true)
        grip.mesh=handle.commit()
        grip.position=Vector3.ZERO
        grip.set_meta("patrol_grip_v113",true)

# V1.14: preserve source topology and articulation while replacing the
# generic oval rotor appearance with a mirrored swept, pitched blade.
static func _patrol_blade_sculpt(source: SphereMesh, side: int) -> ArrayMesh:
    var arrays: Array=source.surface_get_arrays(0)
    var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var sign: float=float(side)
    for i in range(vertices.size()):
        var p: Vector3=vertices[i]
        var n: Vector3=normals[i]
        var t: float=clampf(p.y+0.5,0.0,1.0)
        var width: float=0.72+0.55*sin(PI*t)
        var width_d: float=0.55*PI*cos(PI*t)
        var depth: float=0.55+0.20*sin(PI*t)
        var depth_d: float=0.20*PI*cos(PI*t)
        var pitch: float=sign*(0.32-0.18*t)
        var pitch_d: float=-sign*0.18
        var bend: float=sign*(0.32*t*t-0.10)
        var bend_d: float=sign*0.64*t
        vertices[i]=Vector3(p.x*width+bend,p.y,p.z*depth+pitch*p.x)
        # Inverse transpose of the local deformation Jacobian.
        var nz: float=n.z/depth
        var nx: float=(n.x-pitch*nz)/width
        var ny: float=n.y-(p.x*width_d+bend_d)*nx-(p.z*depth_d+p.x*pitch_d)*nz
        normals[i]=Vector3(nx,ny,nz).normalized()
    arrays[Mesh.ARRAY_VERTEX]=vertices
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_TANGENT]=null
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result

# V1.15: opaque beveled navigation lens and dark integrated base,
# one closed solid and one surface, using authored vertex pigment.
static func _patrol_navigation_lens(extent: Vector3, tint: Color) -> ArrayMesh:
    var source: ArrayMesh=_patrol_beveled_box(extent)
    var arrays: Array=source.surface_get_arrays(0)
    var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var colors:=PackedColorArray()
    colors.resize(vertices.size())
    for i in range(vertices.size()):
        var t: float=clampf(vertices[i].y/extent.y+0.5,0.0,1.0)
        colors[i]=Color("#273239").lerp(tint,smoothstep(0.30,0.68,t))
    arrays[Mesh.ARRAY_COLOR]=colors
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result

static func _patrol_equipment_sculpt(root: Node3D) -> void:
    for child in root.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=child as MeshInstance3D
        if part.mesh is BoxMesh and str(part.name) in ["BaseProaPatrulla","DetalleFrontal","PlacaMastil","TravesanoMastil","CaraSensor"]:
            part.mesh=_patrol_beveled_box((part.mesh as BoxMesh).size)
            part.set_meta("patrol_equipment_v114",true)
        elif part.mesh is BoxMesh and str(part.name).begins_with("LuzNavegacion_"):
            var tint: Color=Color("#E87D49") if str(part.name).ends_with("_-1") else Color("#58C5A4")
            part.mesh=_patrol_navigation_lens((part.mesh as BoxMesh).size,tint)
            part.set_meta("patrol_lens_v115",true)
    for side in [-1,1]:
        var rotor: Node3D=root.get_node("RotorPatrulla_%d"%side) as Node3D
        for child in rotor.find_children("PalaVisual","MeshInstance3D",true,false):
            var blade: MeshInstance3D=child as MeshInstance3D
            var source: SphereMesh=blade.mesh as SphereMesh
            blade.set_meta("patrol_blade_source_faces",source.get_faces().size())
            blade.mesh=_patrol_blade_sculpt(source,side)
            blade.rotation_degrees.z=float(side)*12.0
            blade.set_meta("patrol_blade_v114",true)

# V1.19: irregular expanding smoke with a broader crown and narrow source.
# Explicit indexed poles and 18 rings: 254 vertices, 504 nondegenerate
# triangles, one surface per plume. Preserve the total inspection budget.
static func _patrol_plume_mesh(upper: bool, origin: Vector3, extent: Vector3) -> ArrayMesh:
    const SIDES: int=14
    const RINGS: int=18
    var source:=PackedVector3Array([Vector3(0,-0.5,0)])
    for k in range(1,RINGS+1):
        var latitude: float=PI*float(k)/float(RINGS+1)
        for j in range(SIDES):
            var angle: float=TAU*float(j)/float(SIDES)
            source.append(Vector3(0.5*sin(latitude)*cos(angle),-0.5*cos(latitude),0.5*sin(latitude)*sin(angle)))
    source.append(Vector3(0,0.5,0))
    var indices:=PackedInt32Array()
    for j in range(SIDES):
        indices.append_array(PackedInt32Array([0,1+(j+1)%SIDES,1+j]))
    for k in range(RINGS-1):
        for j in range(SIDES):
            var a: int=1+k*SIDES+j
            var b: int=1+k*SIDES+(j+1)%SIDES
            var c: int=a+SIDES
            var d: int=b+SIDES
            indices.append_array(PackedInt32Array([a,b,c,b,d,c]))
    for j in range(SIDES):
        indices.append_array(PackedInt32Array([1+(RINGS-1)*SIDES+j,1+(RINGS-1)*SIDES+(j+1)%SIDES,source.size()-1]))
    var vertices:=PackedVector3Array()
    var normals:=PackedVector3Array()
    var colors:=PackedColorArray()
    var phase: float=1.7 if upper else 0.3
    var axis_a:=Vector3(5,4,3)
    var axis_b:=Vector3(3,-6,4)
    var axis_c:=Vector3(7,2,-6)
    for p in source:
        var u: float=axis_a.dot(p)+phase
        var v: float=axis_b.dot(p)-phase*0.7
        var w: float=axis_c.dot(p)+phase*0.8
        var f: float=1.0+0.09*sin(u)+0.05*cos(v)+0.025*sin(w)
        var gradient: Vector3=0.09*cos(u)*axis_a-0.05*sin(v)*axis_b+0.025*cos(w)*axis_c
        var q: Vector3=p*f
        var n: Vector3=p.normalized()
        var n1: Vector3=n/f-gradient*(p.dot(n)/(f*(f+gradient.dot(p))))
        var t: float=q.y+0.5
        var ax: float=TAU*1.4
        var az: float=TAU*1.35
        var sx: float=0.72+0.62*t+0.18*sin(ax*t+phase)
        var sz: float=0.74+0.59*t+0.16*cos(az*t+phase)
        var dx: float=0.12*(sin(TAU*t+phase)-sin(phase))+0.25*t*t
        var dz: float=0.50*t*t+0.12*sin(TAU*t)
        var sxp: float=0.62+0.18*ax*cos(ax*t+phase)
        var szp: float=0.59-0.16*az*sin(az*t+phase)
        var dxp: float=0.12*TAU*cos(TAU*t+phase)+0.50*t
        var dzp: float=t+0.12*TAU*cos(TAU*t)
        var point:=Vector3(q.x*sx+dx,q.y,q.z*sz+dz)
        var nx: float=n1.x/sx
        var nz: float=n1.z/sz
        var ny: float=n1.y-nx*(q.x*sxp+dxp)-nz*(q.z*szp+dzp)
        vertices.append(point)
        normals.append(Vector3(nx,ny,nz).normalized())
        var sample: Vector3=origin+point*extent
        var mottling: float=0.035*sin(14.0*sample.x+9.0*sample.y+7.0*sample.z)*cos(11.0*sample.z-5.0*sample.y)
        var shade: float=clampf(lerpf(0.53,1.0,clampf((sample.y-0.82)/0.85,0.0,1.0))+mottling,0.48,1.0)
        colors.append(Color(shade,shade,shade,1.0))
    var arrays: Array=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=vertices
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_COLOR]=colors
    arrays[Mesh.ARRAY_INDEX]=indices
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result

static func _patrol(root: Node3D, detail: int) -> void:
    var stations: Array = [[-1.72,0.045,0.30,0.59],[-1.47,0.20,0.18,0.57],
        [-1.08,0.37,0.105,0.55],[-0.76,0.47,0.09,0.53],
        [0.0,0.55,0.08,0.53],[0.72,0.52,0.09,0.53],
        [1.20,0.43,0.14,0.53]]
    _destroyer_shell(root,"CascoNaval",stations,STEEL,true)
    var deck: Array = []
    # Inset both deck end caps from the hull end caps. Their overlapping
    # vertical intervals otherwise share an exact plane and can z-fight.
    # Keep all transverse rings, triangle counts and contact heights.
    for station_index in range(stations.size()):
        var p: Array = stations[station_index]
        var deck_z: float = float(p[0])
        if station_index==0:
            deck_z+=0.012
        elif station_index==stations.size()-1:
            deck_z-=0.012
        deck.append([deck_z,float(p[1])*0.94,float(p[3])-0.015,float(p[3])+0.035])
    _destroyer_shell(root,"CubiertaPatrulla",deck,DARK)
    var bridge := Node3D.new()
    bridge.name = "CabinaPatrulla"
    root.add_child(bridge)
    _destroyer_shell(bridge,"ZocaloCabina",[[-0.56,0.24,0.55,0.68],[-0.39,0.36,0.55,0.68],[0.35,0.36,0.55,0.68],[0.49,0.27,0.55,0.68]],STEEL)
    _destroyer_shell(bridge,"CarcasaCabina",[[-0.44,0.24,0.66,1.05],[-0.29,0.33,0.66,1.05],[0.27,0.33,0.66,1.05],[0.40,0.26,0.66,1.05]],STEEL)
    var roof_sections: Array = [[-0.46,0.25,1.03,1.10],[-0.28,0.36,1.03,1.10],
        [0.28,0.36,1.03,1.10],[0.43,0.27,1.03,1.10]]
    if detail>=13:
        roof_sections = [[-0.46,0.25,1.03,1.065],[-0.39,0.31,1.03,1.09],
            [-0.28,0.36,1.03,1.10],[0.28,0.36,1.03,1.10],
            [0.36,0.32,1.03,1.09],[0.43,0.27,1.03,1.065]]
    var roof: MeshInstance3D = _destroyer_shell(bridge,"FaccionTechoCabina",roof_sections,ARMOR)
    if detail>=13:
        roof.set_meta("patrol_cabin_roof_v17",true)
    for side in [-1,1]:
        var sign: float = float(side)
        for i in range(2):
            _box(bridge,"MarcoPatrulla_%d_%d" % [side,i],Vector3(sign*0.307,0.91,-0.13+float(i)*0.22),Vector3(0.048,0.16,0.19),DARK)
            _box(bridge,"CristalPatrulla_%d_%d" % [side,i],Vector3(sign*0.335,0.91,-0.13+float(i)*0.22),Vector3(0.020,0.124,0.15),Color("#38596C"))
        _box(bridge,"PuertaPatrulla_%d" % side,Vector3(sign*0.295,0.77,0.29),Vector3(0.040,0.18,0.13),DARK)
        _box(root,"FaccionBandaCubierta_%d" % side,Vector3(sign*0.32,0.571,0.74),Vector3(0.08,0.022,0.35),ARMOR)
        _box(root,"DefensaLateral_%d" % side,Vector3(sign*0.46,0.47,0.47),Vector3(0.11,0.11,0.39),RUBBER)
        if detail >= 13:
            for i in range(3):
                _box(root,"PostePatrulla_%d_%d" % [side,i],Vector3(sign*0.34,0.65,0.57+float(i)*0.17),Vector3(0.025,0.19,0.025),STEEL)
            _box(root,"BarandaPatrulla_%d" % side,Vector3(sign*0.34,0.736,0.74),Vector3(0.025,0.026,0.37),STEEL)
    for i in range(2):
        _box(bridge,"MarcoFrontalPatrulla_%d" % i,Vector3(-0.10+float(i)*0.20,0.92,-0.448),Vector3(0.195,0.155,0.030),DARK)
        _box(bridge,"CristalFrontalPatrulla_%d" % i,Vector3(-0.10+float(i)*0.20,0.92,-0.47),Vector3(0.16,0.12,0.020),Color("#38596C"))
    _box(root,"AmarreProa",Vector3(0,0.603,-1.28),Vector3(0.14,0.06,0.07),METAL)
    if detail >= 13:
        for side in [-1,1]:
            var sign: float = float(side)
            var points: Array[Vector3] = [Vector3(sign*0.13,0.602,-1.47),
                Vector3(sign*0.27,0.582,-1.08),Vector3(sign*0.35,0.566,-0.76),
                Vector3(sign*0.43,0.566,0.0),Vector3(sign*0.40,0.566,0.72),
                Vector3(sign*0.32,0.566,1.20)]
            for i in range(points.size()-1):
                var v: Vector3 = points[i+1]-points[i]
                var rim: MeshInstance3D = _box(root,"BordePatrulla_%d_%d" % [side,i],
                    (points[i]+points[i+1])*0.5,Vector3(0.024,0.030,v.length()+0.014),STEEL)
                rim.basis=Basis.looking_at(v.normalized(),Vector3.UP,true)
    if detail >= 13:
        for side in [-1,1]:
            var sign: float = float(side)
            var line: Array[Vector3] = [Vector3(sign*0.44,0.478,-0.76),Vector3(sign*0.52,0.478,0.0),Vector3(sign*0.49,0.478,0.72)]
            for i in range(line.size()-1):
                var segment: Vector3 = line[i+1]-line[i]
                var trim: MeshInstance3D = _box(root,"RefuerzoCasco_%d_%d" % [side,i],(line[i]+line[i+1])*0.5,Vector3(0.035,0.028,segment.length()+0.008),DARK)
                trim.rotation.y = atan2(segment.x,segment.z)
            _box(bridge,"FaccionPanelCabina_%d" % side,Vector3(sign*0.323,0.713,-0.075),Vector3(0.025,0.055,0.31),ARMOR)
    _box(root,"RegistroPopaPatrulla",Vector3(0,0.58,0.82),Vector3(0.36,0.04,0.37),STEEL)
    _box(root,"BaseProaPatrulla",Vector3(0,0.58,-0.91),Vector3(0.30,0.06,0.32),DARK)
    var turret := Node3D.new()
    turret.name = "ModuloVisualPatrulla"
    turret.position = Vector3(0,0.61,-0.91)
    root.add_child(turret)
    _cylinder(turret,"AsientoModulo",Vector3(0,0.035,0),0.12,0.07,STEEL)
    _destroyer_shell(turret,"CarcasaModulo",[[-0.14,0.08,0.065,0.20],[-0.07,0.12,0.065,0.20],[0.10,0.12,0.065,0.20],[0.14,0.09,0.065,0.20]],ARMOR)
    _box(turret,"DetalleFrontal",Vector3(0,0.145,-0.18),Vector3(0.055,0.055,0.18),DARK)
    _sphere(turret,"DestelloVisual",Vector3(0,0.145,-0.29),Vector3(0.16,0.16,0.20),Color("#FFCA77")).hide()
    for side in [-1,1]:
        var sign: float = float(side)
        _cylinder(root,"PropulsionEstilizada_%d" % side,Vector3(sign*0.22,0.19,1.07),0.08,0.24,DARK,Vector3(90,0,0))
        _box(root,"SoportePopa_%d" % side,Vector3(sign*0.22,0.29,1.04),Vector3(0.10,0.19,0.18),STEEL)
        _box(root,"AmarrePatrulla_%d" % side,Vector3(sign*0.26,0.59,1.01),Vector3(0.10,0.055,0.065),METAL)
    var mast := Node3D.new()
    mast.name = "MastilPatrulla"
    mast.position = Vector3(0,1.10,0.11)
    root.add_child(mast)
    _box(mast,"PlacaMastil",Vector3(0,0.025,0),Vector3(0.20,0.055,0.22),DARK)
    _destroyer_shell(mast,"SoporteMastil",[[-0.075,0.065,0.04,0.28],[-0.035,0.075,0.04,0.34],[0.05,0.065,0.04,0.34],[0.09,0.045,0.04,0.25]],STEEL)
    _box(mast,"RefuerzoMastil",Vector3(0,0.13,0.10),Vector3(0.07,0.21,0.035),DARK,Vector3(-28,0,0))
    _cylinder(mast,"EjeSensor",Vector3(0,0.318,0),0.055,0.07,METAL)
    if detail >= 13:
        _box(mast,"TravesanoMastil",Vector3(0,0.235,0.015),Vector3(0.22,0.045,0.06),STEEL)
        for side in [-1,1]:
            _cylinder(mast,"AntenaVisual_%d" % side,Vector3(float(side)*0.09,0.30,0.015),0.012,0.14,DARK,Vector3(0,0,float(side)*14),8)
    var radar := Node3D.new()
    radar.name = "RadarPatrulla"
    radar.position.y = 0.34
    mast.add_child(radar)
    _destroyer_shell(radar,"SensorOpaco",[[-0.06,0.14,0.01,0.095],[-0.035,0.17,0.01,0.095],[0.035,0.17,0.01,0.095],[0.06,0.14,0.01,0.095]],DARK)
    _box(radar,"CaraSensor",Vector3(0,0.052,-0.065),Vector3(0.25,0.055,0.018),STEEL)
    # Independent sealed relief pieces, with a recognizable cabin and deck.
    _box(bridge,"MarcoTrasero",Vector3(0,0.85,0.407),Vector3(0.24,0.29,0.032),DARK)
    _box(bridge,"PuertaTrasera",Vector3(0,0.85,0.430),Vector3(0.19,0.23,0.022),STEEL)
    _box(bridge,"TiradorTrasero",Vector3(0.065,0.84,0.446),Vector3(0.022,0.058,0.025),METAL)
    _box(bridge,"ViseraFrontal",Vector3(0,1.025,-0.46),Vector3(0.46,0.045,0.16),DARK)
    _box(mast,"FaccionPanelMastil",Vector3(0,0.19,0.065),Vector3(0.085,0.20,0.025),ARMOR)
    for side in [-1,1]:
        var sign: float = float(side)
        _box(bridge,"LuzNavegacion_%d" % side,Vector3(sign*0.32,1.105,0.12),Vector3(0.075,0.056,0.075),Color("#E87D49") if side < 0 else Color("#58C5A4"))
        _box(root,"EscalonPopa_%d" % side,Vector3(sign*0.27,0.575,0.49),Vector3(0.12,0.045,0.16),STEEL)
        var rotor := Node3D.new()
        rotor.name = "RotorPatrulla_%d" % side
        # Visual shaft joins the existing stern fairing and the rotor hub.
        _cylinder(root,"UnionRotor_%d" % side,Vector3(sign*0.22,0.13,1.13),0.043,0.23,DARK,Vector3(90,0,0),10)
        rotor.position = Vector3(sign*0.22,0.13,1.25)
        root.add_child(rotor)
        _cylinder(rotor,"CentroRotor",Vector3.ZERO,0.045,0.09,STEEL,Vector3(90,0,0))
        for blade in range(3):
            var pivot := Node3D.new()
            pivot.rotation.z = float(blade)*TAU/3.0
            rotor.add_child(pivot)
            var blade_mesh: MeshInstance3D = _sphere(pivot,"PalaVisual",Vector3(0,0.063,0),Vector3(0.070,0.13,0.027),METAL)
            blade_mesh.rotation_degrees.z = 18.0
        _cylinder(root,"RematePopa_%d" % side,Vector3(sign*0.34,0.23,1.12),0.04,0.10,STEEL,Vector3(90,0,0),8)
        if detail >= 13:
            for i in range(3):
                _box(bridge,"RelieveVentilacion_%d_%d" % [side,i],Vector3(sign*0.351,0.73+float(i)*0.034,0.17),Vector3(0.025,0.015,0.10),METAL)
            for i in range(3):
                _box(root,"RegistroPasillo_%d_%d" % [side,i],Vector3(sign*0.36,0.574,-0.35+float(i)*0.25),Vector3(0.08,0.018,0.12),STEEL)
    var wake := Node3D.new()
    wake.name = "EstelaPatrulla"
    root.add_child(wake)
    for i in range(4 if detail >= 13 else 2):
        _sphere(wake,"Espuma_%d" % i,Vector3(0,0.14,1.28+float(i)*0.13),Vector3(0.25+float(i)*0.12,0.025,0.18),Color("#C5E3E4")).hide()
    # Service markings and rails contact the deck without changing silhouette.
    for side in [-1,1]:
        var sign: float = float(side)
        _box(root,"PasoAntideslizante_%d" % side,Vector3(sign*0.385,0.569,0.19),Vector3(0.09,0.012,0.45),DARK)
        if detail >= 13:
            for i in range(4):
                _box(root,"RelievePaso_%d_%d" % [side,i],Vector3(sign*0.385,0.580,0.03+float(i)*0.10),Vector3(0.075,0.012,0.019),STEEL)
            _box(bridge,"PasamanosPuerta_%d" % side,Vector3(sign*0.31,0.85,0.35),Vector3(0.025,0.16,0.026),METAL)
    var fx := Node3D.new()
    fx.name = "DanoPatrulla"
    root.add_child(fx)
    _box(fx,"Marca",Vector3(0.25,0.602,-0.73),Vector3(0.19,0.022,0.19),Color("#25292D"),Vector3(0,18,0)).hide()
    _patrol_smoke(fx,"Humo",Vector3(0.21,1.10,0.40),0.23,detail)
    _patrol_smoke(fx,"HumoSuperior",Vector3(0.29,1.37,0.45),0.29,detail)
    _patrol_flame(fx,"Fuego",Vector3(-0.25,0.76,0.48),0.39,detail)
    _patrol_flame(fx,"FuegoSecundario",Vector3(0.20,0.59,0.61),0.31,detail)
    _box(fx,"MarcaPasillo",Vector3(0.37,0.593,-0.22),Vector3(0.14,0.022,0.19),Color("#252B30"),Vector3(0,-18,0)).hide()
    _sphere(fx,"ImpactoVisualPatrulla",Vector3(0.34,0.92,-0.12),Vector3(0.18,0.18,0.18),Color("#EFC18B")).hide()
    _box(fx,"Fragmento",Vector3(0.21,0.66,0.82),Vector3(0.18,0.055,0.18),STEEL,Vector3(15,22,30)).hide()
    for child in fx.get_children():
        if child is Node3D and (str(child.name).begins_with("Humo") or str(child.name).begins_with("Fuego")):
            child.set_meta("patrol_effect_rest",child.transform)
    if detail <= 6:
        for piece in root.find_children("*","MeshInstance3D",true,false):
            var part: MeshInstance3D = piece as MeshInstance3D
            if part.mesh is SphereMesh:
                var sphere_mesh: SphereMesh = part.mesh as SphereMesh
                sphere_mesh.radial_segments = 8
                sphere_mesh.rings = 4
    for child in root.get_children():
        if child is Node3D:
            child.set_meta("patrol_rest",child.transform)
    if detail>=13:
        _patrol_hard_surface(root)
        _patrol_fit_access(bridge)
        _patrol_equipment_sculpt(root)
    root.set_meta("patrol_art_revision","1.21")
    root.set_meta("patrol_lod",detail)
    root.set_meta("patrol_damage",0)
    root.set_meta("patrol_sink_phase",0.0)

# Small closed, tapered stylized effects, never transparent billboards.
# V1.9: stylized visual-only flame sculpture. The same indexed, capped
# primitive is warped continuously; no new triangles or draw surfaces.
static func _patrol_flame_sculpt(source: CylinderMesh, variant: int = 0) -> ArrayMesh:
    var arrays: Array = source.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var height: float = source.height
    var colors:=PackedColorArray()
    colors.resize(vertices.size())
    for i in range(vertices.size()):
        var point: Vector3 = vertices[i]
        var n: Vector3 = normals[i]
        var t: float = clampf(point.y/height+0.5,0.0,1.0)
        var phase: float=float(variant)*1.3
        var ripple: float=sin(TAU*t+phase)
        var scale: float=0.78+(0.30+0.10*ripple)*sin(PI*t)
        var slope: float=((0.30+0.10*ripple)*PI*cos(PI*t)+0.10*TAU*cos(TAU*t+phase)*sin(PI*t))/height
        var drift: float=float([-0.30,0.26,0.45][clampi(variant,0,2)])
        var bend: float=drift*height*t*t
        var bend_slope: float=2.0*drift*t
        vertices[i]=Vector3(point.x*scale+bend,point.y,point.z*scale)
        normals[i]=Vector3(n.x/scale,n.y-(n.x*(slope*point.x+bend_slope)+n.z*slope*point.z)/scale,n.z/scale).normalized()
        colors[i]=Color("#FFD178").lerp(Color("#F6A044"),smoothstep(0.10,0.62,t)).lerp(Color("#B53C16"),smoothstep(0.52,1.0,t))
    arrays[Mesh.ARRAY_VERTEX]=vertices
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_COLOR]=colors
    # No tangent-space textures are used on the flame.
    arrays[Mesh.ARRAY_TANGENT]=null
    var result := ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result

static func _patrol_flame(parent: Node3D, label: String, pos: Vector3, height: float, detail: int) -> void:
    var group := Node3D.new()
    group.name = label
    group.position = pos
    parent.add_child(group)
    var count: int = 3 if detail >= 13 else 2
    if detail>=13:
        # Both sources meet the actual deck, rather than hovering beside it.
        group.position.y=0.565
        group.position.z+=0.045
    for i in range(count):
        var h: float = height*(1.0-float(i)*0.19)
        var center:=Vector3((float(i)-0.7)*0.048,h*0.48,0.008*float(i))
        var tilt:=Vector3(5,0,-9.0+float(i)*11.0)
        if detail>=13:
            h=height*1.20*float([1.0,0.72,0.86][i])
            center=Vector3((float(i)-0.8)*0.065,h*0.47,float([-0.028,0.024,0.066][i]))
            tilt=Vector3(float([-4.0,8.0,14.0][i]),0,float([-6.0,8.0,-12.0][i]))
        var flame: MeshInstance3D = _cylinder(group,"FuegoLengua_%d" % i,center,h*0.24,h,Color("#D97C42") if i == 0 else Color("#F2B96C"),tilt,8)
        var tapered: CylinderMesh = flame.mesh as CylinderMesh
        tapered.top_radius = 0.008
        tapered.bottom_radius = h*0.24
        if detail>=13:
            flame.set_meta("patrol_flame_source_faces",tapered.get_faces().size())
            flame.set_meta("patrol_flame_source_height",h)
            flame.mesh=_patrol_flame_sculpt(tapered,i)
            flame.set_meta("patrol_flame_v114",true)
            flame.set_meta("patrol_flame_pigment_v115",true)
            flame.set_meta("patrol_combustion_v117",true)
            flame.set_meta("patrol_flame_sculpt_v19",true)
    group.hide()

# A file, so that the ready-made boat draws with this same one.
static func _patrol_smoke_shader() -> Shader:
    if _patrol_soft_smoke_shader==null:
        _patrol_soft_smoke_shader=load("res://assets/shaders/patrol_smoke.gdshader")
    return _patrol_soft_smoke_shader

# V1.20: only the two inspection plumes use intentional soft alpha.
# Mesh topology, transforms, and tactical material path remain unchanged.
static func _patrol_smoke_material(upper: bool) -> ShaderMaterial:
    var mat:=ShaderMaterial.new()
    mat.shader=_patrol_smoke_shader()
    mat.set_shader_parameter("density",0.82 if upper else 0.96)
    mat.set_shader_parameter("phase",1.7 if upper else 0.3)
    return mat

# Strict allowlist for inspection-only smoke; no hull/glass/material exemption.
static func is_patrol_soft_smoke(part: MeshInstance3D) -> bool:
    if part==null or not part.get_meta("patrol_soft_smoke_v120",false) or str(part.name)!="HumoNube_0":
        return false
    if part.get_parent()==null or str(part.get_parent().name) not in ["Humo","HumoSuperior"]:
        return false
    var mat: ShaderMaterial=part.material_override as ShaderMaterial
    return mat!=null and mat.shader!=null and mat.shader==_patrol_smoke_shader() and part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# V1.21: advect the smoke pigment with the existing normalized FX clock.
# Per-mesh material instances retain independent phases; the shader is shared.
static func _patrol_smoke_phase(group: Node3D, cycle: float) -> void:
    if group.get_child_count()!=1 or not is_finite(cycle):
        return
    var cloud: MeshInstance3D=group.get_child(0) as MeshInstance3D
    if not is_patrol_soft_smoke(cloud):
        return
    var mat: ShaderMaterial=cloud.material_override as ShaderMaterial
    var origin: float=1.7 if str(group.name)=="HumoSuperior" else 0.3
    mat.set_shader_parameter("phase",origin+TAU*fposmod(cycle,1.0))

static func _patrol_smoke(parent: Node3D, label: String, pos: Vector3, extent: float, detail: int) -> void:
    var group := Node3D.new()
    group.name = label
    group.position = pos
    parent.add_child(group)
    if detail>=13:
        var upper: bool=label=="HumoSuperior"
        # Root the inspection smoke in the actual aft combustion rather
        # than the cabin's rear wall. Both groups retain their tactical
        # origins; only the LOD13 child offsets and lower height change.
        var offset:=Vector3(0.055,0.09,0.28) if upper else Vector3(-0.015,0.03,0.225)
        var dimensions:=Vector3(0.40,0.56,0.38) if upper else Vector3(0.36,0.90,0.35)
        var cloud:=MeshInstance3D.new()
        cloud.name="HumoNube_0"
        cloud.position=offset
        cloud.scale=dimensions
        cloud.mesh=_patrol_plume_mesh(upper,pos+offset,dimensions)
        cloud.material_override=_patrol_smoke_material(upper)
        cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        cloud.set_meta("patrol_soft_smoke_v120",true)
        cloud.set_meta("patrol_plume_v119",true)
        cloud.set_meta("patrol_cloud_pigment_v115",true)
        cloud.set_meta("patrol_smoke_finish_v19",true)
        group.add_child(cloud)
    else:
        for i in range(2):
            var f: float=float(i)
            var cloud: MeshInstance3D=_sphere(group,"HumoNube_%d" % i,Vector3(f*0.035-0.035,f*0.033,f*0.018),Vector3(extent*(1.05+0.08*f),extent*1.32,extent*(0.96+0.04*f)),Color("#505961").lerp(Color("#727C83"),f/3.0))
            cloud.set_meta("patrol_smoke_finish_v19",true)
    group.hide()

static func set_patrol_damage(root: Node3D, stage: int, phase: float = 0.0) -> bool:
    if root == null or not root.has_meta("patrol_art_revision"):
        return false
    var d: int = clampi(stage,0,4)
    root.set_meta("patrol_damage",d)
    # Cosmetic sink progress belongs to the model, not its current LOD.
    var sink_phase: float=clampf(phase,0.0,1.0) if d==4 else 0.0
    root.set_meta("patrol_sink_phase",sink_phase)
    root.rotation_degrees.x = 0.0
    root.rotation_degrees.z = 0.0
    for child in root.get_children():
        if child is Node3D and child.has_meta("patrol_rest"):
            child.transform = child.get_meta("patrol_rest")
    for foam in root.get_node("EstelaPatrulla").get_children():
        (foam as Node3D).hide()
    (root.get_node("ModuloVisualPatrulla/DestelloVisual") as Node3D).hide()
    (root.get_node("MastilPatrulla/RadarPatrulla") as Node3D).rotation.y = 0.0
    var effects: Node3D = root.get_node("DanoPatrulla") as Node3D
    for child in effects.get_children():
        if child is Node3D and child.has_meta("patrol_effect_rest"):
            child.transform = child.get_meta("patrol_effect_rest")
    (effects.get_node("ImpactoVisualPatrulla") as Node3D).hide()
    (effects.get_node("Marca") as Node3D).visible = d >= 1
    (effects.get_node("Humo") as Node3D).visible = d >= 2
    (effects.get_node("Fuego") as Node3D).visible = d >= 3
    (effects.get_node("HumoSuperior") as Node3D).visible = d >= 2
    if int(root.get_meta("patrol_lod",0))>=13:
        _patrol_smoke_phase(effects.get_node("Humo") as Node3D,0.0)
        _patrol_smoke_phase(effects.get_node("HumoSuperior") as Node3D,0.0)
    (effects.get_node("FuegoSecundario") as Node3D).visible = d >= 3
    (effects.get_node("MarcaPasillo") as Node3D).visible = d >= 1
    (effects.get_node("Fragmento") as Node3D).visible = d >= 3
    var hatch: Node3D = root.get_node("RegistroPopaPatrulla") as Node3D
    if d >= 2:
        hatch.rotation_degrees.z = -14.0 if d == 2 else -28.0
        hatch.position.y += 0.025 if d == 2 else 0.055
    var mast: Node3D = root.get_node("MastilPatrulla") as Node3D
    mast.rotation_degrees.z = 0.0 if d < 2 else (13.0 if d == 2 else 30.0)
    if d == 4:
        var t: float=sink_phase
        var tilt := Basis(Vector3.BACK,deg_to_rad(25.0*t))
        for child in root.get_children():
            if child is Node3D:
                var rest: Transform3D = child.transform
                child.transform = Transform3D(tilt*rest.basis,tilt*rest.origin+Vector3(0,-2.2*t,0))
    return true

static func animate_patrol_damage(root: Node3D, phase: float) -> bool:
    if root == null or not root.has_meta("patrol_art_revision") or not is_finite(phase):
        return false
    var stage: int = int(root.get_meta("patrol_damage",0))
    if stage < 2 or stage >= 4:
        return false
    var effects: Node3D = root.get_node("DanoPatrulla") as Node3D
    var i: int = 0
    for child in effects.get_children():
        if child is Node3D and child.has_meta("patrol_effect_rest"):
            var effect: Node3D = child as Node3D
            effect.transform = effect.get_meta("patrol_effect_rest")
            var wave: float = sin(phase*TAU+float(i)*0.9)
            if str(effect.name).begins_with("Humo"):
                effect.position += Vector3(0.035*wave,0.05*wave,0.02*cos(phase*TAU))
                effect.scale *= 1.0+0.08*wave
                if int(root.get_meta("patrol_lod",0))>=13:
                    _patrol_smoke_phase(effect,phase)
            else:
                effect.scale *= Vector3(1.0,1.0+0.16*wave,1.0)
            i += 1
    return true

static func pose_patrol(root: Node3D, kind: String, phase: float, heading: Vector2i = Vector2i(0,-1)) -> bool:
    if root == null or not root.has_meta("patrol_art_revision") or int(root.get_meta("patrol_damage",0)) >= 4:
        return false
    if kind not in ["idle","move","hit","damage","damaged","attack","fire","aim"]:
        return false
    var t: float = clampf(phase,0.0,1.0)
    var wave: float = sin(t*TAU)
    var impact: Node3D = root.get_node("DanoPatrulla/ImpactoVisualPatrulla") as Node3D
    impact.visible = kind in ["hit","damage","damaged"] and t > 0.02 and t < 0.27
    root.rotation_degrees.x = wave*(1.8 if kind == "move" else 0.5)
    root.rotation_degrees.z = wave*(2.5 if kind == "move" else 0.7)
    var radar: Node3D = root.get_node("MastilPatrulla/RadarPatrulla") as Node3D
    radar.rotation.y = t*TAU
    for side in [-1,1]:
        var rotor: Node3D = root.get_node("RotorPatrulla_%d" % side) as Node3D
        rotor.rotation.z = float(side)*t*TAU if kind == "move" else 0.0
    var module: Node3D = root.get_node("ModuloVisualPatrulla") as Node3D
    var action: bool = kind in ["attack","fire","aim"]
    module.rotation.y = atan2(-float(heading.x),-float(heading.y)) if action and heading != Vector2i.ZERO else 0.0
    (module.get_node("DestelloVisual") as Node3D).visible = kind in ["attack","fire"] and t > 0.02 and t < 0.20
    for foam in root.get_node("EstelaPatrulla").get_children():
        (foam as Node3D).visible = kind == "move" and t > 0.0 and t < 1.0
    return true

# Patrol-only opaque material finish. The validated destroyer stays untouched.
# V1.8: decorative grayscale enamel only. The official faction pigment
# remains the material albedo; no added geometry or real-world equipment.
static var _patrol_enamel_sheet: ImageTexture
static func _patrol_ornamental_enamel() -> ImageTexture:
    if _patrol_enamel_sheet != null:
        return _patrol_enamel_sheet
    var image: Image = Image.create(128,128,false,Image.FORMAT_RGBA8)
    for y in range(128):
        for x in range(128):
            var u: float = absf((float(x)+0.5)/128.0-0.5)
            var v: float = absf((float(y)+0.5)/128.0-0.5)
            var edge: float = maxf(u,v)
            var shade: float = 0.96
            if edge<0.43 and u+v<0.75:
                shade=0.75
            if edge<0.39 and u+v<0.70:
                shade=0.94
            if u<0.23 and v<0.27:
                shade=0.82
            if u<0.20 and v<0.24:
                shade=0.96
            if absf(u-0.32)<0.022 and absf(v-0.32)<0.022:
                shade=0.68
            if u<0.055 and absf(v-0.32)<0.015:
                shade=0.79
            image.set_pixel(x,y,Color(shade,shade,shade,1.0))
    image.generate_mipmaps()
    _patrol_enamel_sheet=ImageTexture.create_from_image(image)
    return _patrol_enamel_sheet

# V1.10: opaque neutral decorative surfaces. Two cached textures;
# the official faction vertex/material pigment and geometry stay untouched.
static var _patrol_hull_sheet: ImageTexture
static var _patrol_deck_sheet: ImageTexture
static func _patrol_surface_sheet(deck: bool) -> ImageTexture:
    if deck and _patrol_deck_sheet != null:
        return _patrol_deck_sheet
    if not deck and _patrol_hull_sheet != null:
        return _patrol_hull_sheet
    var image: Image=Image.create(128,128,false,Image.FORMAT_RGBA8)
    for y in range(128):
        for x in range(128):
            var u: float=absf((float(x)+0.5)/128.0-0.5)
            var v: float=absf((float(y)+0.5)/128.0-0.5)
            var edge: float=maxf(u,v)
            var shade: float=0.96
            if deck:
                if edge<0.43:
                    shade=0.78
                if edge<0.40:
                    shade=0.94
                if u<0.24 and v<0.30:
                    shade=0.84
                if u<0.22 and v<0.28:
                    shade=0.97
                if absf(u-0.34)<0.014 and v<0.24:
                    shade=0.73
            else:
                if edge<0.46:
                    shade=0.91
                if absf(u-0.31)<0.012 and v<0.41:
                    shade=0.76
                if absf(v-0.32)<0.014 and u<0.43:
                    shade=0.80
                if edge<0.27:
                    shade=0.97
            var grain: float=0.012*sin(float(x*11+y*17))*cos(float(x*7-y*3))
            shade=clampf(shade+grain,0.0,1.0)
            image.set_pixel(x,y,Color(shade,shade,shade,1.0))
    image.generate_mipmaps()
    var sheet: ImageTexture=ImageTexture.create_from_image(image)
    if deck:
        _patrol_deck_sheet=sheet
    else:
        _patrol_hull_sheet=sheet
    return sheet

static func _patrol_fit_surface(part: MeshInstance3D, mat: StandardMaterial3D, deck: bool) -> void:
    var bounds: AABB=part.get_aabb()
    var extent: Vector3=bounds.size
    mat.uv1_scale=Vector3(0.94/maxf(extent.x,0.01),0.94/maxf(extent.y,0.01),0.94/maxf(extent.z,0.01))
    mat.uv1_offset=Vector3.ONE*0.5-bounds.get_center()*mat.uv1_scale
    mat.uv1_triplanar=true
    mat.uv1_triplanar_sharpness=8.0
    mat.texture_repeat=false
    mat.albedo_texture=_patrol_surface_sheet(deck)
    mat.roughness=0.79 if deck else 0.70
    part.set_meta("patrol_surface_v110",true)

# Shared neutral hardware panel: gasket, raised inner panel and inset
# fastener heads. No transparency, no separate decal geometry or draw calls.
static var _patrol_hardware_texture: ImageTexture
static var _patrol_soft_smoke_shader: Shader
static func _patrol_hardware_sheet() -> ImageTexture:
    if _patrol_hardware_texture!=null:
        return _patrol_hardware_texture
    var image: Image=Image.create(128,128,false,Image.FORMAT_RGBA8)
    for y in range(128):
        for x in range(128):
            var u: float=absf((float(x)+0.5)/128.0-0.5)
            var v: float=absf((float(y)+0.5)/128.0-0.5)
            var edge: float=maxf(u,v)
            var shade: float=0.93
            if edge<0.43 and u+v<0.78:
                shade=0.69
            if edge<0.40 and u+v<0.73:
                shade=0.87
            if u<0.32 and v<0.30 and u+v<0.55:
                shade=0.96
            var fastener: float=Vector2(u-0.34,v-0.34).length()
            if fastener<0.031:
                shade=0.54
            if fastener<0.020:
                shade=0.87
            if fastener<0.009:
                shade=0.60
            shade=clampf(shade+0.012*sin(float(x*13+y*3)),0.0,1.0)
            image.set_pixel(x,y,Color(shade,shade,shade,1.0))
    image.generate_mipmaps()
    _patrol_hardware_texture=ImageTexture.create_from_image(image)
    return _patrol_hardware_texture

static func _patrol_finish(node: Node, detail: bool) -> void:
    if node is MeshInstance3D:
        var part: MeshInstance3D = node as MeshInstance3D
        var mat: StandardMaterial3D = part.material_override as StandardMaterial3D
        if mat != null:
            var label: String = str(part.name)
            # Keep M01 isolated from the frozen M05-specific UV atlas and FX.
            mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
            mat.cull_mode = BaseMaterial3D.CULL_BACK
            mat.metallic = 0.12
            mat.roughness = 0.65
            if detail and label=="CascoNaval":
                _patrol_fit_surface(part,mat,false)
            if detail and (label=="FaccionTechoCabina" or label.begins_with("FaccionPanelCabina_")):
                var enamel_bounds: AABB = part.get_aabb()
                var enamel_extent: Vector3 = enamel_bounds.size
                mat.uv1_scale = Vector3(0.94/maxf(enamel_extent.x,0.01),0.94/maxf(enamel_extent.y,0.01),0.94/maxf(enamel_extent.z,0.01))
                mat.uv1_offset = Vector3.ONE*0.5-enamel_bounds.get_center()*mat.uv1_scale
                mat.uv1_triplanar = true
                mat.uv1_triplanar_sharpness = 8.0
                mat.texture_repeat = false
                mat.albedo_texture = _patrol_ornamental_enamel()
                mat.roughness = 0.72
                part.set_meta("patrol_ornament_v18",true)
            if label.begins_with("Cristal"):
                mat.metallic = 0.03
                mat.albedo_color = Color("#41647C")
                mat.roughness = 0.27
                if detail:
                    var bounds: AABB = part.get_aabb()
                    var extent: Vector3 = bounds.size
                    mat.uv1_scale = Vector3(0.94/maxf(extent.x,0.01),0.94/maxf(extent.y,0.01),0.94/maxf(extent.z,0.01))
                    mat.uv1_offset = Vector3.ONE*0.5-bounds.get_center()*mat.uv1_scale
                    mat.uv1_triplanar = true
                    mat.uv1_triplanar_sharpness = 8.0
                    mat.albedo_texture = _destroyer_glass_sheet()
                    mat.albedo_color = Color("#547C91")
                    mat.metallic = 0.08
                    mat.roughness = 0.20
                    part.set_meta("patrol_optical_finish_v17",true)
            elif detail and label.begins_with("Marco"):
                mat.albedo_color = Color("#303C46")
                mat.metallic = 0.04
                mat.roughness = 0.80
            elif detail and label=="ZocaloCabina":
                mat.albedo_color = Color("#414F5A")
                mat.albedo_texture = _destroyer_grain()
                mat.uv1_triplanar = true
                mat.uv1_scale = Vector3(3,3,3)
                mat.roughness = 0.80
                part.set_meta("patrol_cabin_plinth_v17",true)
            elif label.begins_with("Humo") or label.begins_with("Espuma"):
                mat.metallic = 0.0
                mat.roughness = 1.0
                if detail and part.get_meta("patrol_cloud_pigment_v115",false):
                    mat.vertex_color_use_as_albedo=true
                    mat.specular_mode=BaseMaterial3D.SPECULAR_DISABLED
            elif label.begins_with("Fuego"):
                mat.metallic = 0.0
                mat.roughness = 0.92
                mat.emission_enabled = true
                mat.emission = mat.albedo_color
                mat.emission_energy_multiplier = 0.42
                if detail and part.get_meta("patrol_flame_pigment_v115",false):
                    mat.albedo_color=Color.WHITE
                    mat.vertex_color_use_as_albedo=true
                    mat.emission=Color("#A94E1D")
                    mat.emission_energy_multiplier=0.28
            elif label.begins_with("Impacto") or label == "DestelloVisual" or label.begins_with("LuzNavegacion"):
                mat.metallic = 0.0
                mat.emission_enabled = true
                mat.emission = mat.albedo_color
                mat.emission_energy_multiplier = 0.75
                if detail and part.get_meta("patrol_lens_v115",false):
                    mat.albedo_color=Color.WHITE
                    mat.vertex_color_use_as_albedo=true
                    mat.roughness=0.24
                    mat.emission=Color("#263036")
                    mat.emission_energy_multiplier=0.16
            elif label.begins_with("RefuerzoCasco") or label.begins_with("DefensaLateral"):
                mat.metallic = 0.0
                mat.roughness = 0.94
            elif detail and (label in ["RegistroPopaPatrulla","PuertaTrasera"] or label.begins_with("EscalonPopa_")):
                _patrol_fit_surface(part,mat,true)
                mat.albedo_color=Color("#53616B") if label.begins_with("EscalonPopa_") else Color("#788B96")
                mat.roughness=0.88 if label.begins_with("EscalonPopa_") else 0.78
                part.set_meta("patrol_aft_finish_v111",true)
            elif detail and label=="CubiertaPatrulla":
                _patrol_fit_surface(part,mat,true)
                part.set_meta("patrol_surface_finish_v17",true)
            elif detail and label=="CarcasaCabina":
                mat.albedo_texture = _destroyer_grain()
                mat.uv1_triplanar = true
                mat.uv1_scale = Vector3(3,3,3)
                mat.roughness = 0.62
                part.set_meta("patrol_surface_finish_v17",true)
            # V1.12 distinguish coated armor, metal hardware, gaskets and glazing.
            # Reuse a single opaque panel texture for the two large service covers.
            if detail:
                if label in ["PuertaTrasera","RegistroPopaPatrulla"]:
                    mat.albedo_texture=_patrol_hardware_sheet()
                    mat.metallic=0.36
                    mat.roughness=0.55
                    part.set_meta("patrol_hardware_v112",true)
                elif label in ["CarcasaModulo","BaseProaPatrulla","PlacaMastil","TravesanoMastil","SoporteMastil","RefuerzoMastil"]:
                    _patrol_fit_surface(part,mat,false)
                    mat.albedo_texture=_patrol_hardware_sheet()
                    mat.albedo_color=Color("#536773") if label in ["CarcasaModulo","SoporteMastil"] else Color("#34434D")
                    mat.metallic=0.30
                    mat.roughness=0.58
                elif label in ["DetalleFrontal","SensorOpaco","CaraSensor"]:
                    _patrol_fit_surface(part,mat,false)
                    mat.albedo_texture=_destroyer_glass_sheet() if label=="CaraSensor" else _destroyer_grain()
                    mat.albedo_color=Color("#435E70") if label=="CaraSensor" else Color("#293740")
                    mat.metallic=0.22
                    mat.roughness=0.30 if label=="CaraSensor" else 0.68
                elif label=="PalaVisual" or label=="CentroRotor" or label.begins_with("UnionRotor_") or label.begins_with("PropulsionEstilizada_"):
                    mat.albedo_color=Color("#77868A") if label=="PalaVisual" else Color("#465259")
                    mat.metallic=0.48
                    mat.roughness=0.46
                elif label.begins_with("PuertaPatrulla_"):
                    _patrol_fit_surface(part,mat,false)
                    mat.albedo_texture=_patrol_hardware_sheet()
                    mat.albedo_color=Color("#627784")
                    mat.metallic=0.28
                    mat.roughness=0.60
                elif label.begins_with("Marco") or label=="ViseraFrontal":
                    mat.metallic=0.16
                    mat.roughness=0.68
                elif label.begins_with("Pasamanos") or label.begins_with("Tirador") or label.begins_with("Amarre") or label.begins_with("Baranda"):
                    mat.metallic=0.48
                    mat.roughness=0.44
                elif label=="CarcasaCabina":
                    mat.metallic=0.10
    for child in node.get_children():
        _patrol_finish(child,detail)

static func build(role: String, faction: int = -1, finish_enabled: bool = true, art_level: int = 10, engineer_lod8_accessories: bool = true) -> Node3D:
    if not supports(role):
        return null
    if role=="bomber":
        return A08Production.build(faction,art_level) if finish_enabled else A08Art.build(faction,art_level)
    if role=="missile_boat":
        return M02Art.build(faction,art_level)
    if role=="submarine":
        return M06Art.build(faction,art_level)
    if role=="ucav":
        return A04Art.build(faction,art_level)
    if role=="transport_heli":
        return A06Transport.build(faction,art_level)
    if role=="loitering":
        return A03Art.build(faction,art_level)
    var imported: Node3D = _imported_model(role)
    if imported != null:
        if role == "tank":
            apply_faction_palette(imported,faction)
            TankDamage.prepare(imported)
        elif role == "apc":
            apply_faction_palette(imported,faction)
            BastionDamage.prepare(imported)
        return imported
    # Authored native 3D mesh fallback, never a fake 2D illustration.
    var model := Node3D.new()
    model.name = "Modelo3D_" + role
    match role:
        "line","scout","infantry_urban","infantry_defense","infantry_antitank","infantry_engineer","infantry_sniper","infantry_logistic","infantry_medic","infantry_commando":
            # One genuine native infantry family; level variants do not invent
            # new tactical classes or alter established battle unit IDs.
            if not InfantryFamily.build(model,role,faction_paint_color(faction),
                    finish_enabled and art_level >= 13):
                _person(model,role == "scout")
            elif finish_enabled and art_level>=8:
                if not InfantryFinishV2.apply(model,faction_paint_color(faction),art_level>=13):
                    push_warning("Infantry V2 organic solid sculpt/PBR not applied")
                elif InfantryVariantsV4.supports(role):
                    if not InfantryVariantsV4.apply(model,role,
                            faction_paint_color(faction),art_level>=13):
                        push_warning("Approved infantry specialist kit not applied: "+role)
                elif role=="infantry_engineer":
                    if not InfantryEngineerV5.apply(model,role,
                            faction_paint_color(faction),art_level>=13):
                        push_warning("Engineer V5 construction silhouette not applied")
                    elif not InfantryEngineerV6.apply(model,role,
                            faction_paint_color(faction),art_level>=13):
                        push_warning("Engineer V6 360 finish and animation rig not applied")
                    elif not InfantryEngineerV7.apply(model,role,
                            faction_paint_color(faction),art_level>=13):
                        push_warning("Engineer V7 enclosed rear helmet, neck and joint completion missing")
                    elif not InfantryEngineerV8.apply(model,
                            faction_paint_color(faction),art_level>=13):
                        push_warning("Engineer V8 beveled shield, sculpted shoulders and detailed rifle missing")
                    elif not InfantryEngineerV9.apply(model,
                            faction_paint_color(faction),art_level>=13):
                        push_warning("Engineer V9 helmet, accurate glove grips and anchored dorsal hardware missing")
                    elif not InfantryEngineerV10.apply(model,
                            faction_paint_color(faction),art_level>=13):
                        push_warning("Engineer V10 anatomical arm taper, chest contour and tool fingers missing")
                    elif not InfantryEngineerV11.apply(model,
                            faction_paint_color(faction),art_level>=13):
                        push_warning("Engineer V11 closed shaped torso, mechanical shield hinges and moving socket joints missing")
                    elif not InfantryEngineerV12.apply(model,
                            faction_paint_color(faction),art_level>=13):
                        push_warning("Engineer V12 sculpted dorsal pouches and sealed exterior shield layers missing")
                    elif not InfantryEngineerV13.apply(model,art_level>=13):
                        push_warning("Engineer V13 smooth and sealed rounded surfaces missing")
                    elif not InfantryEngineerV14.apply(model,art_level>=13):
                        push_warning("Engineer V14 anatomical helmet/shoulder/neck/chest contours missing")
                    elif not InfantryEngineerV15.apply(model,art_level>=13):
                        push_warning("Engineer V15 rounded rifle, straps and shield-edge art missing")
                    elif not InfantryEngineerV16.apply(model,art_level>=13):
                        push_warning("Engineer V16 unified torso, pelvis and leg silhouette missing")
                    elif not InfantryEngineerV17.apply(model,art_level>=13):
                        push_warning("Engineer V17 organic outer armor silhouette and closed knee pads missing")
                    elif art_level==8 and engineer_lod8_accessories:
                        # Fail closed to the existing approved LOD8 on art drift.
                        if not EngineerLod8Accessory.install(model):
                            push_warning("Engineer LOD8 measured accessory optimization skipped")
        "apc":
            # Art level 8 is a separate native lightweight *same silhouette*
            # profile for eight-player Android boards. Older art-level 6
            # remains accessible for backwards-compatible P06 visual tests.
            if not finish_enabled and art_level==8:
                if not APCTacticalV8.build(model,faction_paint_color(faction)):
                    _apc(model)
            elif not (finish_enabled and art_level >= 13):
                _apc(model)
        "tank":
            _tank(model)
        "mlrs":
            # G11: preserve the hero sculpt in Studio; batch wheels and tubes
            # into a lighter native 3D model for the Android battle camera.
            if not (finish_enabled and art_level >= 13):
                if not G11Mobile.build(model,faction_paint_color(faction),art_level):
                    _mlrs(model)
        "attack_heli":
            if not (finish_enabled and art_level >= 13):
                _helicopter(model)
        "uav_recon":
            # A01 is an original unarmed fixed-wing drone; do not reuse
            # the A05 HAT-29 attack helicopter or expose its weapons.
            if not A01Recon.build(model,faction_paint_color(faction),
                    finish_enabled and art_level>=13):
                return null
            # V2 is an additive, opaque physical finish, including Android
            # LOD8 high-contrast faction markings and rotating EO/IR glass.
            if finish_enabled and art_level>=8:
                if not A01Finish.apply(model,faction_paint_color(faction),
                        art_level>=13):
                    push_warning("A01 V2 wing edge, faction paint or gimbal PBR failed")
                elif not A01HardwareV3.apply(model,faction_paint_color(faction),
                        art_level>=13):
                    push_warning("A01 V3 propeller, winglet or camera bearings failed")
                elif not A01AirfoilV4.apply(model,art_level>=13):
                    push_warning("A01 V4 closed aerofoil and root fairings failed")
                elif not A01TailV5.apply(model,faction_paint_color(faction),art_level>=13):
                    push_warning("A01 V5 closed V-tail sculpt and boom fairings failed")
                elif not A01DamageV6.prepare(model,art_level>=13):
                    push_warning("A01 V6 reversible native visual damage rig missing")
                elif not A01WingletV8.apply(model,faction_paint_color(faction),art_level>=13):
                    push_warning("A01 V8 swept closed wingtip fins failed")
                elif not A01WingletV9.apply(model,faction_paint_color(faction),art_level>=13):
                    push_warning("A01 V9 conformal winglet enamel or root fairings failed")
                elif not A01NoseOpticsV10.apply(model,faction_paint_color(faction),art_level>=13):
                    push_warning("A01 V10 sealed sculpt nose or moving gimbal optics failed")
                elif not A01AirframeV11.apply(model,faction_paint_color(faction),art_level>=13):
                    push_warning("A01 V11 sealed tapered body and conformal faction panels failed")
                elif not A01WingRootV12.apply(model,art_level>=13):
                    push_warning("A01 V12 closed sculpted wing shoulders failed")
                elif not A01TailOpticsV13.apply(model,faction_paint_color(faction),art_level>=13):
                    push_warning("A01 V13 conformal V-tail and moving EOIR guard failed")
                elif not A01DamageFinishV14.apply(model,art_level>=13):
                    push_warning("A01 V14 sealed aircraft scars or real D4 fractured wing failed")
        "fpv":
            if not A02Art.build(model,faction_paint_color(faction),finish_enabled and art_level>=13):
                return null
        "fighter":
            if finish_enabled and art_level>=6:
                _fighter_v1(model,faction,art_level)
            else:
                _fighter(model)
        "patrol":
            _patrol(model,art_level)
            apply_faction_palette(model,faction)
            if art_level>=13:
                # Repainting replaces the ArrayMesh. Conform to the final,
                # actually rendered geometry, rather than an earlier copy.
                var final_hull: MeshInstance3D=model.get_node("CascoNaval") as MeshInstance3D
                var final_faces: PackedVector3Array=final_hull.mesh.get_faces()
                for side in [-1,1]:
                    _patrol_service_plate(model,final_faces,side)
            _patrol_finish(model,art_level >= 13)
        "destroyer":
            _destroyer(model,art_level)
            apply_faction_palette(model,faction)
            _destroyer_finish(model,art_level >= 13)
        "logistics_mobile":
            # G16 remains Studio visual-only. Tactical role logistics is
            # unchanged; V2 is genuine Godot mesh detail on the same V1 rig.
            if not G16LogisticsV1.build(model,
                    faction_paint_color(faction),finish_enabled and art_level>=13):
                return null
            if finish_enabled and art_level>=8:
                if not G16ExteriorV2.apply(model,faction_paint_color(faction)):
                    push_warning("G16 V2 opaque hard-surface cab, 6 wheels and articulated crane missing")
                elif not G16MechanicsV3.apply(model,faction_paint_color(faction)):
                    push_warning("G16 V3 six spring packs, working ammo lids, sealed fuel services and native damage missing")
                elif not G16SculptV4.apply(model,faction_paint_color(faction)):
                    push_warning("G16 V4 sealed bevelled armor, physical faction panels or damaged vehicle fragments missing")
                elif not G16MaterialsV5.apply(model,faction_paint_color(faction)):
                    push_warning("G16 V5 opaque coated glazing, 3D surface microdetail and thermal damage missing")
                elif not G16ServiceV6.apply(model,faction_paint_color(faction)):
                    push_warning("G16 V6 physical hose, articulated coupling and service lid missing")
        "ew_mobile":
            # G15 is an art-only communications carrier; not a tactical class.
            if not G15EW.build(model,faction_paint_color(faction),
                    finish_enabled and art_level>=13):
                return null
            if not G15SculptV2.apply(model):
                push_warning("G15 V2 curved 6x6 wheel arches and mast gussets not installed")
            elif not G15ShellV3.apply(model):
                push_warning("G15 V3 closed armored EW shelters, roof and bulged tires not installed")
            elif not G15AntennaV4.apply(model,faction_paint_color(faction)):
                push_warning("G15 V4 physical antennas, bearings and moving hydraulic actuator not installed")
            elif not G15FinishDamageV5.apply(model,faction_paint_color(faction)):
                push_warning("G15 V5 panel surface finish and staged 3D damage are not installed")
            elif not G15ExteriorV6.apply(model,faction_paint_color(faction)):
                push_warning("G15 V6 native armored panels, sealed reflective windows and cooling not installed")
            elif not G15MechanicalV7.apply(model,faction_paint_color(faction)):
                push_warning("G15 V7 chassis details, 6x6 suspension and welded seams not installed")
            elif not G15ContinuityV8.apply(model,faction_paint_color(faction)):
                push_warning("G15 V8 closed armor bridges, satin metal and native 6x6 coil springs not installed")
            elif not G15SurfaceV9.apply(model,faction_paint_color(faction)):
                push_warning("G15 V9 PBR armor and rubber tread wheel machining not installed")
            elif not G15OpticalV10.apply(model,faction_paint_color(faction)):
                push_warning("G15 V10 physical curved glazing, seals and EW rear service art not installed")
            elif not G15DetailV11.apply(model,faction_paint_color(faction)):
                push_warning("G15 V11 360 wheel shoulders and true cab wipers not installed")
        "aa_mobile", "mobile_aa":
            # G13 V69 now serves Studio aa_mobile and the existing playable
            # BattleSession mobile_aa role without changing combat rules.
            if not G13AA.build(model,faction_paint_color(faction),
                    finish_enabled and art_level>=13):
                return null
            if finish_enabled and art_level>=13:
                if not G13DetailV2.apply(model,faction_paint_color(faction)):
                    push_warning("G13 V2 detail failed to apply")
                if not G13UndercarriageV6.install(model):
                    push_warning("G13 V6 undercarriage failed to apply")
                if not G13SurfaceV8.apply(model,faction_paint_color(faction)):
                    push_warning("G13 V8 surface finish failed to apply")
                if not G13SilhouetteV10.apply(model):
                    push_warning("G13 V10 silhouette failed to apply")
                if not G13CabRearV11.install(model):
                    push_warning("G13 V11 roof/rear finish failed to apply")
                if not G13BodyFinishV11.apply(model):
                    push_warning("G13 V11 body finish failed to apply")
                if not G13MechanicalV12.install(model):
                    push_warning("G13 V12 mechanics failed to apply")
                if not G13SurfaceV13.apply(model):
                    push_warning("G13 V13 exterior finish failed to apply")
                if not G13SensorsV14.apply(model):
                    push_warning("G13 V14 sensor sculpture failed to apply")
                if not G13TurretV15.apply(model):
                    push_warning("G13 V15 turret junction finish failed to apply")
                if not G13BatchesV16.apply(model):
                    push_warning("G13 V16 static GPU batching failed to apply")
                if not G13CannonV18.apply(model):
                    push_warning("G13 V18 cannon-only sculpt failed to apply")
                if not G13JointV19.apply(model):
                    push_warning("G13 V19 gun joint art integration failed to apply")
                if not G13ArmorV20.apply(model):
                    push_warning("G13 V20 turret-to-hull armor finishing failed to apply")
                if not G13SidesV21.apply(model):
                    push_warning("G13 V21 side armor sculpt failed to apply")
                if not G13UndersideV22.apply(model):
                    push_warning("G13 V22 360-degree underbody detail pass failed to apply")
                if not G13FrontV23.apply(model):
                    push_warning("G13 V23 recessed headlight sculpture failed to apply")
                if not G13IntakeV24.apply(model):
                    push_warning("G13 V24 frontal intake finish failed to apply")
                if not G13FactionV32.apply(model):
                    push_warning("G13 V32 faction accents failed on hero LOD13")
                if not G13ChassisV33.apply(model):
                    push_warning("G13 V33 chassis sculpt failed on hero LOD13")
                if not G13ClosureV34.apply(model):
                    push_warning("G13 V34 panel seams and bumper finish failed on hero LOD13")
                if not G13RearV35.apply(model):
                    push_warning("G13 V35 rear hatch/exhausts failed on hero LOD13")
                if not G13ProportionsV36.apply(model):
                    push_warning("G13 V36 sculpted arch/rear transitions failed on hero LOD13")
                if not G13RoofRadarV37.apply(model):
                    push_warning("G13 V37 cab roof and engine hood finish failed on hero LOD13")
                if not G13JoineryV38.apply(model):
                    push_warning("G13 V38 roof cap and side joinery failed on hero LOD13")
                if not G13UndersealV39.apply(model):
                    push_warning("G13 V39 cab underseal and bumper finish failed on hero LOD13")
                if not G13SilhouetteV40.apply(model):
                    push_warning("G13 V40 curved outboard wheel arches failed on hero LOD13")
                if not G13ContourV41.apply(model):
                    push_warning("G13 V41 sculpted wheel contours failed on hero LOD13")
                if not G13ArcEndsV42.apply(model):
                    push_warning("G13 V42 wheel-arch termination failed on hero LOD13")
                if not G13ExteriorV44.apply(model):
                    push_warning("G13 V44 real 3D exterior/faction detailing failed on hero LOD13")
                if not G13CabV45.apply(model):
                    push_warning("G13 V45 native cab and gun receiver finish failed on hero LOD13")
                if not G13WheelV46.apply(model):
                    push_warning("G13 V46 machined four-wheel sculpt failed on hero LOD13")
                if not G13SurfaceV47.apply(model):
                    push_warning("G13 V47 individual PBR surface finish failed on hero LOD13")
                if not G13SculptV48.apply(model):
                    push_warning("G13 V48 major closed cab/turret/roof sculpt failed on hero LOD13")
                if not G13SeamsV49.apply(model):
                    push_warning("G13 V49 seamless cab/window/turret loft failed on hero LOD13")
                if not G13GlazingV50.apply(model):
                    push_warning("G13 V50 native sealed side/windshield fit failed on hero LOD13")
                if not G13RoofV51.apply(model):
                    push_warning("G13 V51 native integrated roof and brow failed on hero LOD13")
                if not G13RoofRailsV52.apply(model):
                    push_warning("G13 V52 roof shoulder integration failed on hero LOD13")
                if not G13RealismV53.apply(model):
                    push_warning("G13 V53 real metal/rubber materials failed on hero LOD13")
                if not G13RubberV54.apply(model):
                    push_warning("G13 V54 rounded rubber tires failed on hero LOD13")
                if not G13MicroV55.apply(model):
                    push_warning("G13 V55 PBR paint grain and panel gaskets failed on hero LOD13")
                if not G13JointV56.apply(model):
                    push_warning("G13 V56 suspension and turret joints failed on hero LOD13")
                if not G13VisibleV57.apply(model):
                    push_warning("G13 V57 visible fender mounts failed on hero LOD13")
                if not G13VisibleV58.apply(model):
                    push_warning("G13 V58 isometric steel hardware finish failed on hero LOD13")
                if not G13PremiumV59.apply(model):
                    push_warning("G13 V59 Bastion-density rubber, reflected glass and faction paint missing on hero LOD13")
                if not G13TreadV60.apply(model):
                    push_warning("G13 V60 continuous circumferential tread and molded sidewalls missing on LOD13")
                if not G13WheelArmorV61.apply(model):
                    push_warning("G13 V61 P06-grade open machined spokes and armor PBR missing LOD13")
                if not G13GlassV62.apply(model):
                    push_warning("G13 V62 optical cab glass reflection missing on hero LOD13")
                if not G13FactionV63.apply(model):
                    push_warning("G13 V63 visible physical faction identification missing on hero LOD13")
                if not G13EdgesV64.apply(model):
                    push_warning("G13 V64 recessed hard-surface armor seams missing on hero LOD13")
                if not G13RingV65.apply(model):
                    push_warning("G13 V65 chamfered turret bearing and armored union missing on LOD13")
                if not G13MountV66.apply(model):
                    push_warning("G13 V66 machined twin cannon trunnion and barrel collars missing on LOD13")
                if not G13FeedV67.apply(model):
                    push_warning("G13 V67 closed ejection/feeder hatches missing on LOD13")
                if not G13EjectorV68.apply(model):
                    push_warning("G13 V68 physical ejection channels and machined cooling ribs missing on LOD13")
                if not G13MuzzleV69.apply(model):
                    push_warning("G13 V69 physically slotted dual muzzle brakes and moving anchor hubs missing on LOD13")
            elif art_level>=8:
                # Low-cost 3D readability: reuses existing gun/radar/faction
                # meshes, adds no draw objects, never alters V24 hero art.
                if not G13TacticalV25.apply(model):
                    push_warning("G13 V25 tactical silhouette failed to apply")
                if not G13ArmorV26.apply(model):
                    push_warning("G13 V26 faceted LOD8 armor failed to apply")
                if not G13RadarV27.apply(model):
                    push_warning("G13 V27 tactical search radar sculpture failed to apply")
                if not G13DeckV28.apply(model):
                    push_warning("G13 V28 physical radar deck support failed to apply")
                if not G13FoldV29.install(model):
                    push_warning("G13 V29 rear-facing radar hinge failed to install")
                if not G13StowageV30.apply(model):
                    push_warning("G13 V30 radar stowage cradle failed to apply")
                if not G13GunMountV31.apply(model):
                    push_warning("G13 V31 gun mount guards failed to apply")
                if not G13FactionV32.apply(model):
                    push_warning("G13 V32 gun fasteners/faction accents failed on LOD8")
                if not G13ChassisV33.apply(model):
                    push_warning("G13 V33 chassis sculpt failed on tactical LOD8")
                if not G13ClosureV34.apply(model):
                    push_warning("G13 V34 panel seams and bumper finish failed on tactical LOD8")
                if not G13RearV35.apply(model):
                    push_warning("G13 V35 rear hatch/exhausts failed on tactical LOD8")
                if not G13ProportionsV36.apply(model):
                    push_warning("G13 V36 sculpted arch/rear transitions failed on tactical LOD8")
                if not G13RoofRadarV37.apply(model):
                    push_warning("G13 V37 cab roof and radar cradle finish failed on tactical LOD8")
                if not G13JoineryV38.apply(model):
                    push_warning("G13 V38 roof cap and side joinery failed on tactical LOD8")
                if not G13UndersealV39.apply(model):
                    push_warning("G13 V39 cab underseal and bumper finish failed on tactical LOD8")
                if not G13SilhouetteV40.apply(model):
                    push_warning("G13 V40 curved outboard wheel arches failed on tactical LOD8")
                if not G13ContourV41.apply(model):
                    push_warning("G13 V41 sculpted wheel contours failed on tactical LOD8")
                if not G13ArcEndsV42.apply(model):
                    push_warning("G13 V42 wheel-arch termination failed on tactical LOD8")
                if not G13ExteriorV44.apply(model):
                    push_warning("G13 V44 real 3D exterior/faction detailing failed on tactical LOD8")
                if not G13CabV45.apply(model):
                    push_warning("G13 V45 native cab and gun receiver finish failed on tactical LOD8")
                if not G13WheelV46.apply(model):
                    push_warning("G13 V46 machined four-wheel sculpt failed on tactical LOD8")
                if not G13SurfaceV47.apply(model):
                    push_warning("G13 V47 individual PBR surface finish failed on tactical LOD8")
                if not G13SculptV48.apply(model):
                    push_warning("G13 V48 major closed cab/turret/roof sculpt failed on tactical LOD8")
                if not G13SeamsV49.apply(model):
                    push_warning("G13 V49 seamless cab/window/turret loft failed on tactical LOD8")
                if not G13GlazingV50.apply(model):
                    push_warning("G13 V50 native windshield fit failed on tactical LOD8")
                if not G13RoofV51.apply(model):
                    push_warning("G13 V51 native integrated roof and brow failed on tactical LOD8")
                if not G13RoofRailsV52.apply(model):
                    push_warning("G13 V52 roof shoulder integration failed on tactical LOD8")
                if not G13RealismV53.apply(model):
                    push_warning("G13 V53 real metal/rubber materials failed on tactical LOD8")
                if not G13VisibleV57.apply(model):
                    push_warning("G13 V57 single-batch tactical mechanical mounts failed on LOD8")
                if not G13VisibleV58.apply(model):
                    push_warning("G13 V58 isometric tactical finish failed on LOD8")
                if not G13PremiumV59.apply(model):
                    push_warning("G13 V59 optimized rubber, reflected glass and faction paint missing on Android LOD8")
                if not G13TreadV60.apply(model):
                    push_warning("G13 V60 lightweight continuous tread and molded sidewalls missing on LOD8")
                if not G13WheelArmorV61.apply(model):
                    push_warning("G13 V61 optimized open machined spokes and armor PBR missing LOD8")
                if not G13GlassV62.apply(model):
                    push_warning("G13 V62 tactical cab glass reflection missing on LOD8")
                if not G13FactionV63.apply(model):
                    push_warning("G13 V63 faction recognition badges missing on Android LOD8")
                if not G13EdgesV64.apply(model):
                    push_warning("G13 V64 beveled original steel panels and hatches missing on LOD8")
                if not G13RingV65.apply(model):
                    push_warning("G13 V65 efficient rotating turret joint sculpt missing on LOD8")
                if not G13MountV66.apply(model):
                    push_warning("G13 V66 low-draw hollow articulated cannon mount missing on LOD8")
                if not G13FeedV67.apply(model):
                    push_warning("G13 V67 integrated moving receiver feed details missing on LOD8")
                if not G13EjectorV68.apply(model):
                    push_warning("G13 V68 compact machined gun steel and mobile cheek finish missing on LOD8")
                if not G13MuzzleV69.apply(model):
                    push_warning("G13 V69 performance-scaled ported twin gun barrels missing on Android LOD8")
    if role in ["line","scout"]:
        model.scale = Vector3.ONE * 0.82
        model.position.y = -0.58
    elif role in ["attack_heli","fighter","destroyer","patrol"]:
        model.scale = Vector3.ONE * 0.77
        model.position.y = -0.11
    elif InfantryFamily.supports(role):
        # Infantry boots stay above ground, unlike legacy vehicle proxies.
        model.scale=Vector3.ONE*0.83
        model.position.y=0.0
    elif role=="ew_mobile" or role=="logistics_mobile":
        model.scale=Vector3.ONE*0.83
        model.position.y=0.0
    elif role in ["aa_mobile","mobile_aa"]:
        # Grounded four-wheel AA chassis: its 0.33m wheel centers must NOT
        # inherit the -0.27m offset used by old tracked 3D proxies.
        # The 0.31m radii now sit above the terrain with 0.017m margin.
        model.scale=Vector3.ONE*0.83
        model.position.y=0.0
    else:
        model.scale = Vector3.ONE * 0.83
        model.position.y = -0.27
    # G11 shares the launcher role with the tactical atlas without altering stats.
    if role == "mlrs" and finish_enabled and art_level >= 13:
        G11Art.build(model,faction_paint_color(faction))
    if role == "attack_heli" and finish_enabled and art_level >= 13:
        if AttackHelicopterV1.build(model,faction_paint_color(faction)):
            if AttackHelicopterCabinV2.apply(model,faction_paint_color(faction)):
                if AttackHelicopterRotorV3.apply(model,faction_paint_color(faction)):
                    if AttackHelicopterEnginesV4.apply(model,faction_paint_color(faction)):
                        if AttackHelicopterLandingV5.apply(model,faction_paint_color(faction)):
                            if AttackHelicopterLandingFinishV6.apply(model,faction_paint_color(faction)):
                                if AttackHelicopterReadabilityV7.apply(model,faction_paint_color(faction)):
                                    if AttackHelicopterSilhouetteV8.apply(model,faction_paint_color(faction)):
                                        if AttackHelicopterFinishV10.apply(model,faction_paint_color(faction)):
                                            if AttackHelicopterTailV11.apply(model,faction_paint_color(faction)):
                                                if AttackHelicopterNoseV12.apply(model,faction_paint_color(faction)):
                                                    if AttackHelicopterDamageV13.apply(model,faction_paint_color(faction)):
                                                        if not AttackHelicopterFactionV14.apply(model,faction_paint_color(faction),faction):
                                                            push_warning("A01 V14 faction identity coat could not be applied")
                                                        if not AttackHelicopterCombatFXV14.apply(model):
                                                            push_warning("A01 V14 combat animation effects could not be applied")
                                                        if not AttackHelicopterRotorMountV145.apply(model):
                                                            push_warning("A01 V14.5 main rotor mounting did not build")
                                                        if not AttackHelicopterRotorDampersV146.apply(model):
                                                            push_warning("A01 V14.6 rotor vibration dampers did not build")
                                                        if not AttackHelicopterDamperFinishV147.apply(model):
                                                            push_warning("A01 V14.7 physical damper finish did not build")
                                                        if not AttackHelicopterPitchHingesV148.apply(model):
                                                            push_warning("A01 V14.8 mechanical blade pitch hinges did not build")
                                                        if not AttackHelicopterRotorAnchorsV149.apply(model):
                                                            push_warning("A01 V14.9 grounded rotor root seats did not build")
                                                        if not AttackHelicopterRotorContactV1410.apply(model):
                                                            push_warning("A01 V14.10 bevel/contact pass did not build")
                                                        if not AttackHelicopterBladeRootsV1411.apply(model):
                                                            push_warning("A01 V14.11 sculpted original blade roots did not build")
                                                        if not AttackHelicopterBladeSeamV1412.apply(model):
                                                            push_warning("A01 V14.12 swept aerodynamic seam did not build")
                                                        if not AttackHelicopterHubCrownV1413.apply(model):
                                                            push_warning("A01 V14.13 enclosed rotor hub crown did not build")
                                                        if not AttackHelicopterHubWreckV1414.apply(model):
                                                            push_warning("A01 V14.14 authentic crown wreck pieces did not build")
                                                        if not AttackHelicopterHubCutFinishV1415.apply(model):
                                                            push_warning("A01 V14.15 enclosed machined fracture faces did not build")
    # Studio-quality P06 is the actual sculpted V5 source, never the
    # simplified P06 procedural prototype shown in the previous web release.
    # Battle map LOD (art_level <= 10) stays lightweight by default.
    if role == "apc" and finish_enabled and art_level >= 13:
        var enamel: Color = faction_paint_color(faction)
        if APCArtV1.apply(model,enamel):
            if APCArmorV2.apply(model,enamel):
                if APCFinishV3.apply(model,enamel):
                    if APCDetailV5.apply(model,enamel):
                        if art_level >= 14:
                            if APCFinishV6.apply(model,enamel):
                                if APCMachineGunV7.prepare(model):
                                    APCWeaponAudioV8.prepare(model)
                                if APCDamageV7.prepare(model):
                                    if APCRearDesignV10.apply(model,enamel):
                                        if APCExteriorV11.apply(model,enamel):
                                            if APCTurretV12.apply(model,enamel):
                                                if APCSurfaceV13.apply(model,enamel):
                                                    if APCWheelV14.apply(model,enamel):
                                                        if APCUndercarriageV15.apply(model,enamel):
                                                            if APCJointFinishV16.apply(model,enamel):
                                                                if APCContourV17.apply(model,enamel):
                                                                    if APCWheelwellV18.apply(model,enamel):
                                                                        if APCUnifiedFlankV19.apply(model,enamel):
                                                                            if APCMicrodetailV20.apply(model,enamel):
                                                                                if APCMaterialFinishV21.apply(model,enamel):
                                                                                    if APCWeatherFinishV22.apply(model):
                                                                                        if APCTireFinishV23.apply(model):
                                                                                            if APCRubberArchV24.apply(model):
                                                                                                APCClosedTiresV25.apply(model)
    if role == "tank":
        # Physical finish is authored on the neutral geometry BEFORE PBR and
        # strictly independent of the fourteen faction-color mesh panels.
        if finish_enabled:
            TankFinish.apply(model)
            TankProduction.apply(model)
            # Shape overhaul: truly sealed armored hull and turret from all
            # angles, not accessory detail layered over the first blockout.
            TankSilhouette.apply(model)
            TankArt.apply(model)
            if art_level >= 7:
                TankHero.apply(model)
                if art_level >= 9:
                    TankProductionV9.apply(model)
                    if art_level >= 10:
                        TankArmorV10.apply(model)
                        if art_level >= 11:
                            TankSilhouetteV11.apply(model)
                            if art_level >= 12:
                                TankArtV12.apply(model)
                                if art_level >= 13:
                                    TankDetailV13.apply(model)
                                    if art_level >= 14:
                                        TankDetailV14.apply(model)
                                        if art_level >= 15:
                                            TankArmorV15.apply(model)
        apply_faction_palette(model,faction)
        TankSurface.apply_finish(model)
        if finish_enabled and art_level >= 7:
            # Reapply the authored high-resolution military UV armor coat after
            # the generic five-family PBR pass; battle/Android/Web share it.
            TankHero.apply_final_materials(model)
            if art_level >= 9:
                TankProductionV9.restore_materials(model)
                if art_level >= 10:
                    TankArmorV10.finish_materials(model)
                    if art_level >= 11:
                        TankSilhouetteV11.finish_materials(model)
                        if art_level >= 12:
                            TankArtV12.finish_materials(model)
                            if art_level >= 13:
                                TankDetailV13.finish_materials(model)
                                if art_level >= 14:
                                    TankDetailV14.finish_materials(model)
                                    if art_level >= 15:
                                        TankArmorV15.finish_materials(model)
        TankDamage.prepare(model)
        if art_level >= 16 and model.get_meta("tarvoka_mbt_integrated_v15",false):
            TankFinishV16.apply(model,faction_paint_color(faction))
            if art_level >= 17:
                TankFXV17.apply(model)
                if art_level >= 18:
                    TankSculptV18.apply(model)
                    if art_level >= 19:
                        TankSculptV19.apply(model)
                        if art_level >= 20:
                            TankIntegrationV20.apply(model)
                            if art_level >= 21:
                                TankFinishV21.apply(model)
                                if art_level >= 22:
                                    TankGunV22.apply(model)
                                    if art_level >= 23:
                                        TankFactionV23.apply(model,faction_paint_color(faction))
                                        if art_level >= 24:
                                            TankTacticalV24.apply(model,faction_paint_color(faction))
                                            if art_level >= 25:
                                                TankWearV25.apply(model)
                                                TankFinalTracksV29.apply(model)
                                                if art_level >= 30:
                                                    TankDamagePolishV30.apply(model)
                                                    TankHitReactionV30.apply(model)
                                                    if art_level >= 31:
                                                        TankTrackAlignmentV31.apply(model)
    elif role == "apc":
        apply_faction_palette(model,faction)
        # Sculpted V5 owns its physical damage rig. Only the fallback P06
        # prototype uses the original procedural 5-stage damage subsystem.
        if not model.get_meta("tarvoka_apc_finish_v3",false) and not APCTacticalV8.has_model(model):
            BastionDamage.prepare(model)
    return model

# Review the native, validated medical V74 mesh in the same shared Studio.
# Never selected by build(), and never by the tactical map or gameplay.
static func build_studio_infantry(role: String,faction: int,lod: int)->Node3D:
    if role=="infantry_sniper" and lod==13:
        var sniper:=Node3D.new()
        sniper.name="Modelo3D_infantry_sniper"
        var sniper_paint: Color=faction_paint_color(faction)
        if not InfantryFamily.build(sniper,role,sniper_paint,true) or not SniperStudioSculpt.apply(sniper,sniper_paint,true) or not SniperStudioKit.apply(sniper,role,sniper_paint,true):
            sniper.free()
            return null
        sniper.set_meta(SNIPER_STUDIO_PREVIEW,true)
        return sniper
    if role not in ["infantry_medic","infantry_logistic"]:
        return build(role,faction,true,lod)
    if lod not in [8,13]:
        return null
    if role=="infantry_logistic" and lod==8:
        return build(role,faction,true,lod)
    var model:=Node3D.new()
    model.name="Modelo3D_"+role
    var paint: Color=faction_paint_color(faction)
    if not InfantryFamily.build(model,role,paint,lod>=13) or not MedicStudioSculpt.apply(model,paint,lod>=13) or not MedicStudioKit.apply(model,role,paint,lod>=13):
        model.free()
        return null
    if role=="infantry_medic":
        model.set_meta(MEDIC_STUDIO_PREVIEW,true)
    else:
        if not LogisticStudioPack.refine_logistic_pack_v94(model,role,lod>=13) or not LogisticStudioPack.seal_logistic_pack_v94(model) or not LogisticStudioPack.logistic_pack_visible_v94(model):
            model.free()
            return null
        model.scale=Vector3.ONE*0.83
        model.set_meta(LOGISTIC_STUDIO_PREVIEW,true)
    return model

# Single entrypoint for battle/studio visual poses. No gameplay state is changed.
# Old unit roles keep their existing renderer and pose behavior.
static func pose_model(role: String, model: Node3D, kind: String,
        progress: float, target_heading: Vector2i = Vector2i(0,-1)) -> bool:
    if role=="transport_heli":
        if not is_instance_valid(model):return false
        return A06Transport.pose(model,kind,progress,int(model.get_meta("a06_damage",0)))
    if InfantryFamily.supports(role) and InfantryFamily.has_model(model):
        if role=="infantry_medic" and bool(model.get_meta(MEDIC_STUDIO_PREVIEW,false)):
            var base_kind: String="move" if kind=="run" else kind
            return InfantryFamily.pose(model,base_kind,progress,target_heading) and MedicStudioSculpt.pose(model,kind,progress)
        if role=="infantry_logistic" and bool(model.get_meta(LOGISTIC_STUDIO_PREVIEW,false)):
            return InfantryFamily.pose(model,"move" if kind=="run" else kind,progress,target_heading) and MedicStudioSculpt.pose(model,kind,progress)
        if role=="infantry_sniper" and bool(model.get_meta(SNIPER_STUDIO_PREVIEW,false)):
            var sniper_kind: String="move" if kind=="run" else kind
            return InfantryFamily.pose(model,sniper_kind,progress,target_heading) and SniperStudioSculpt.pose(model,kind,progress)
        if role=="line" and bool(model.get_meta(GuardGripReview.FLAG,false)):
            return GuardGripReview.pose(model,kind,progress,target_heading)
        var posed: bool=InfantryFamily.pose(model,kind,progress,target_heading)
        if posed and InfantryFinishV2.has_model(model):
            InfantryFinishV2.pose(model,kind,progress)
        if posed and role=="infantry_engineer" and InfantryEngineerV6.has_model(model):
            var engineer_v17: bool=InfantryEngineerV17.has_model(model) and bool(
                model.get_meta("tarvoka_engineer_v17_visible",true))
            var destroyed: bool=engineer_v17 and InfantryFamily.damage_stage(model)>=4
            var visual_kind: String="idle" if destroyed else kind
            if destroyed and InfantryFinishV2.has_model(model):
                InfantryFinishV2.pose(model,"idle",0.0)
            InfantryEngineerV6.pose(model,visual_kind,0.0 if destroyed else progress)
            # Finish the visual pose before solving physical hand contacts.
            if engineer_v17:
                InfantryEngineerV17.polish_pose(model,kind,progress)
                InfantryEngineerV17.sync_damage_visuals(model,visual_kind,progress)
            if InfantryEngineerV9.has_model(model):
                InfantryEngineerV9.sync(model,visual_kind)
        return posed
    match role:
        "tank":
            return TankRig.pose(model,kind,progress,target_heading)
        "apc":
            if APCTacticalV8.has_model(model):
                return APCTacticalV8.pose(model,kind,progress,target_heading)
            if model.get_meta("tarvoka_apc_sculpt_v1",false):
                return APCFullRigV1.pose(
                    model,kind,progress,wrapf(rad_to_deg(atan2(
                        -float(target_heading.x),-float(target_heading.y)))
                        -model.rotation_degrees.y,-180.0,180.0))
            return BastionRig.pose(model,kind,progress,target_heading)
        "mlrs":
            if G11Mobile.has_model(model):
                return G11Mobile.pose(model,kind,progress,target_heading)
            return G11Rig.pose(model,kind,progress,target_heading)
        "attack_heli":
            return AttackHelicopterV1.pose(model,kind,progress,target_heading)
        "patrol":
            if kind in ["sink","destroy"]:
                return set_patrol_damage(model,4,progress)
            return pose_patrol(model,kind,progress,target_heading)
        "destroyer":
            if kind in ["damage","damaged","hit"]:
                return pose_destroyer(model,"hit",progress,target_heading)
            if kind == "sink" or kind == "destroy":
                return set_destroyer_damage(model,4,progress)
            return pose_destroyer(model,kind,progress,target_heading)
        "missile_boat":
            if not M02Art.has_model(model):
                return false
            var action: String = "impact" if kind in ["hit","hit_bullet","hit_explosive","damage","damaged"] else ("sink" if kind=="destroy" else ("attack" if kind in ["attack_ground","attack_air","attack_naval"] else kind))
            return M02Art.pose(model,action,progress,4 if action=="sink" else int(model.get_meta("m02_damage",0)))
        "loitering":
            if not A03Art.has_model(model):
                return false
            var action:String="impact" if kind in ["hit","hit_bullet","hit_explosive","damage","damaged"] else kind
            # Explicit visual destruction only. Generic attack aliases must
            # not consume an actor before the caller confirms the action.
            return A03Art.pose(model,action,progress,4 if action=="destroy" else int(model.get_meta("a03_stage",0)))
        "ucav":
            if not A04Art.has_model(model):
                return false
            var action:String="impact" if kind in ["hit","hit_bullet","hit_explosive","damage","damaged"] else ("attack" if kind in ["attack_ground","attack_air","attack_naval"] else ("wreck" if kind=="destroy" else kind))
            return A04Art.pose(model,action,progress,4 if action=="wreck" else int(model.get_meta("a04_damage",0)))
        "submarine":
            if not M06Art.has_model(model):
                return false
            var action: String = "impact" if kind in ["hit","hit_bullet","hit_explosive","damage","damaged"] else ("sink" if kind=="destroy" else ("attack" if kind in ["attack_ground","attack_air","attack_naval"] else kind))
            return M06Art.pose(model,action,progress,4 if action=="sink" else int(model.get_meta("m06_damage",0)))
        "bomber":
            var action: String="impact" if kind in ["hit","hit_bullet","hit_explosive","damage"] else ("attack" if kind in ["attack_ground","attack_air"] else kind)
            return A08Art.pose(model,action,progress,A08Art.stage(model))
        "fighter":
            return pose_fighter(model,kind,progress)
        "uav_recon":
            return A01Recon.pose(model,kind,progress)
        "fpv":
            return A02Art.pose(model,kind,progress)
        "logistics_mobile":
            var g16_posed:bool=G16LogisticsV1.pose(model,kind,progress,target_heading)
            if g16_posed and G16ExteriorV2.has_model(model):
                G16ExteriorV2.sync(model)
            if g16_posed and G16MechanicsV3.has_model(model):
                G16MechanicsV3.sync(model,kind,progress)
            if g16_posed and G16SculptV4.has_model(model):
                G16SculptV4.sync(model)
            if g16_posed and G16MaterialsV5.has_model(model):
                G16MaterialsV5.sync(model)
            if g16_posed and G16ServiceV6.has_model(model):
                G16ServiceV6.sync(model,kind,progress)
            return g16_posed
        "aa_mobile", "mobile_aa":
            return G13AA.pose(model,kind,progress,target_heading)
        "ew_mobile":
            var posed:bool=G15EW.pose(model,kind,progress,target_heading)
            if posed and bool(model.get_meta(G15AntennaV4.FLAG,false)):
                G15AntennaV4.sync(model)
            if posed and kind=="damage" and bool(model.get_meta(G15FinishDamageV5.FLAG,false)):
                G15FinishDamageV5.set_damage(model,clampi(int(ceilf(progress*4.0)),0,4))
            return posed
    return false

static func restore_model_pose(role: String, model: Node3D) -> void:
    if role=="transport_heli":
        if is_instance_valid(model):A06Transport.pose(model,"idle",0.0,int(model.get_meta("a06_damage",0)))
        return
    if InfantryFamily.supports(role) and InfantryFamily.has_model(model):
        if role=="line" and bool(model.get_meta(GuardGripReview.FLAG,false)):
            GuardGripReview.restore(model)
            return
        InfantryFamily.restore(model)
        if role=="infantry_medic" and bool(model.get_meta(MEDIC_STUDIO_PREVIEW,false)):
            MedicStudioSculpt.restore(model)
            return
        if role=="infantry_logistic" and bool(model.get_meta(LOGISTIC_STUDIO_PREVIEW,false)):
            MedicStudioSculpt.restore(model)
            return
        if role=="infantry_sniper" and bool(model.get_meta(SNIPER_STUDIO_PREVIEW,false)):
            SniperStudioSculpt.restore(model)
            return
        if InfantryFinishV2.has_model(model):
            InfantryFinishV2.restore(model)
        if role=="infantry_engineer" and InfantryEngineerV6.has_model(model):
            InfantryEngineerV6.reset(model)
            if InfantryEngineerV17.has_model(model):
                InfantryEngineerV17.sync_damage_visuals(model,"idle",0.0,true)
            if InfantryEngineerV9.has_model(model):
                InfantryEngineerV9.sync(model,"idle")
        return
    match role:
        "tank":
            TankRig.restore(model)
        "apc":
            if APCTacticalV8.has_model(model):
                APCTacticalV8.restore(model)
            elif model.get_meta("tarvoka_apc_sculpt_v1",false):
                APCFullRigV1.restore(model)
            else:
                BastionRig.restore(model)
        "mlrs":
            if G11Mobile.has_model(model):
                G11Mobile.restore(model)
            else:
                G11Rig.restore(model)
        "attack_heli":
            AttackHelicopterV1.restore(model)
        "patrol":
            pose_patrol(model,"idle",0.0)
        "destroyer":
            restore_destroyer_pose(model)
        "missile_boat":
            if M02Art.has_model(model):
                M02Art.pose(model,"idle",0.0,int(model.get_meta("m02_damage",0)))
        "loitering":
            if A03Art.has_model(model):
                A03Art.pose(model,"idle",0.0,int(model.get_meta("a03_stage",0)))
        "ucav":
            if A04Art.has_model(model):
                var stage:int=int(model.get_meta("a04_damage",0))
                A04Art.pose(model,"wreck" if stage==4 else "idle",0.0,stage)
        "submarine":
            if M06Art.has_model(model):
                M06Art.pose(model,"idle",0.0,int(model.get_meta("m06_damage",0)))
        "bomber":
            A08Art.pose(model,"idle",0.0,A08Art.stage(model))
        "fighter":
            pose_fighter(model,"idle",0.0)
        "uav_recon":
            A01Recon.restore(model)
        "fpv":
            A02Art.restore(model)
        "logistics_mobile":
            G16LogisticsV1.restore(model)
            if G16ExteriorV2.has_model(model):
                G16ExteriorV2.sync(model)
            if G16MechanicsV3.has_model(model):
                G16MechanicsV3.restore(model)
            if G16SculptV4.has_model(model):
                G16SculptV4.restore(model)
            if G16MaterialsV5.has_model(model):
                G16MaterialsV5.restore(model)
            if G16ServiceV6.has_model(model):
                G16ServiceV6.restore(model)
        "aa_mobile", "mobile_aa":
            G13AA.restore(model)
        "ew_mobile":
            G15EW.restore(model)
            if bool(model.get_meta(G15FinishDamageV5.FLAG,false)):
                G15FinishDamageV5.reset_damage(model)
            if bool(model.get_meta(G15AntennaV4.FLAG,false)):
                G15AntennaV4.sync(model)

static func inspect_meshes(model: Node) -> int:
    if model == null:
        return 0
    var count := 1 if model is MeshInstance3D else 0
    for child in model.get_children():
        count += inspect_meshes(child)
    return count
