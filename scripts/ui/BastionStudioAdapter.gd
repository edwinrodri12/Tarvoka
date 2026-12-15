extends "res://scripts/ui/CombinedArtStudioWeb.gd"
class_name TarvokaBastionStudioAdapter

# Published P06 presentation uses the sculpted V5 art, not the initial native
# prototype. Other HQ / Airbase / G09 studio categories remain unchanged.
const P06Models = preload("res://scripts/ui/UnitModels3D.gd")
const M02PreviewArt = preload("res://scripts/ui/M02MissileBoatV1.gd")
const M06PreviewArt = preload("res://scripts/ui/M06SubmarineV1.gd")
const A03PreviewArt = preload("res://scripts/ui/A03LoiteringArtV1.gd")
const A03Playback = preload("res://scripts/ui/A03InspectionPlaybackV1.gd")
var _a03_control=A03Playback.new()
var _a03_lod:int=13
const A03_DEFAULT_YAW:float=200.0
var _a03_web_active:bool=false
var _a03_web_elapsed:float=0.0
var _a03_web_inventory_actor:String=""
var _a03_web_parts:int=0
var _a03_web_triangles:int=0
const A04PreviewArt = preload("res://scripts/ui/A04CombatDroneV1.gd")
const A04Playback = preload("res://scripts/ui/A04InspectionPlaybackV1.gd")
# Show the broad forward quarter instead of the tank-oriented oblique angle.
const A04_DEFAULT_YAW:float=200.0
var _a04_control = A04Playback.new()
var _a04_lod:int=13
var _a04_ambient:float=0.0
var _a04_web_active:bool=false
var _a04_web_elapsed:float=0.0
var _m06_tween: Tween
var _m06_lod: int = 13
var _m06_clock: float = 0.0
var _m06_web_elapsed: float = 0.0
var _m06_web_active: bool = false
var _m06_serial: int = 0
var _m06_last: String = ""
var _m06_kind: String = "idle"
var _m06_phase: float = 0.0
var _m06_playback_id: int = 0
var _m06_completed_id: int = 0
var _m06_resumes: int = 0
var _m02_tween: Tween
var _m02_lod: int = 13
var _m02_web_elapsed: float = 0.0
var _m02_web_active: bool = false
var _m02_ambient_clock: float = 0.0
var _m02_action_serial: int = 0
var _m02_last_action: String = ""
var _m02_kind: String = "idle"
var _m02_phase: float = 0.0
var _m02_playback_id: int = 0
var _m02_completed_id: int = 0
var _m02_resumes: int = 0
const A02PreviewArt = preload("res://scripts/ui/A02FpvArtV1.gd")
const A06PreviewArt = preload("res://scripts/ui/A06TransportHelicopterV1.gd")
var _a06_lod:int=13
var _a06_tween:Tween
var _a06_camera_owned:bool=false
var _a06_camera_saved:Dictionary={}
var _a06_control_clock:float=0.0
var _a06_entry_pending:bool=false
var _a06_control_last:String=""
var _a06_action_serial:int=0
var _a06_last_action:String=""
var _a06_peak_ramp:float=0.0
var _a06_peak_rotor:float=0.0
var _a06_peak_impact:bool=false
var _a06_pose_phase:float=0.0
var _a06_pose_kind:String=""
var _a06_audio_cues:Array[String]=[]
const InfantryV1 = preload("res://scripts/ui/InfantryFamilyV1.gd")
const GuardGripReview = preload("res://scripts/ui/InfantryGuardGripReview.gd")
const GuardIntegralRecovery = preload("res://scripts/ui/InfantryGuardIntegralReview.gd")
const GuardShoulderReview = preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const GuardBootFinish = preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const GuardHelmetTrim = preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const GuardArmorFinish = preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const GuardPackFinish = preload("res://scripts/ui/InfantryGuardPackFinish.gd")
const GuardFaceFinish = preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const GuardJawReview = preload("res://scripts/ui/InfantryGuardJawReview.gd")
const GuardMaskReview = preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const GuardLod8Review = preload("res://scripts/ui/InfantryGuardLod8Review.gd")
const MedicFaceReview = preload("res://scripts/ui/MedicStudioSculptReview.gd")
const LogisticPackReview = preload("res://scripts/ui/LogisticStudioPackReview.gd")
const LogisticCanteenReview = preload("res://scripts/ui/LogisticStudioCanteenReview.gd")
const EngineerFinishV6 = preload("res://scripts/ui/InfantryEngineerFinishV6.gd")
const EngineerFinishV9 = preload("res://scripts/ui/InfantryEngineerFinishV9.gd")
const EngineerMechanicsV11 = preload("res://scripts/ui/InfantryEngineerMechanicsV11.gd")
const EngineerDorsalV12 = preload("res://scripts/ui/InfantryEngineerDorsalV12.gd")
const EngineerSmoothV13 = preload("res://scripts/ui/InfantryEngineerSmoothV13.gd")
const EngineerContourV14 = preload("res://scripts/ui/InfantryEngineerContourV14.gd")
const EngineerGearV15 = preload("res://scripts/ui/InfantryEngineerGearV15.gd")
const EngineerSilhouetteV16 = preload("res://scripts/ui/InfantryEngineerSilhouetteV16.gd")
const EngineerOuterV17 = preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")
const InfantryRoster = preload("res://scripts/ui/InfantryCampRosterV1.gd")
const P06Visual = preload("res://scripts/ui/APCVisualRigV1.gd")
const P06Finish = preload("res://scripts/ui/APCFinishV3.gd")
const P06Details = preload("res://scripts/ui/APCDetailV5.gd")
const P06V6 = preload("res://scripts/ui/APCFinishV6.gd")
const P06Burst = preload("res://scripts/ui/APCMachineGunV7.gd")
const P06Wreck = preload("res://scripts/ui/APCDamageV7.gd")
const P06RearV10 = preload("res://scripts/ui/APCRearDesignV10.gd")
const P06ExteriorV11 = preload("res://scripts/ui/APCExteriorV11.gd")
const P06TurretV12 = preload("res://scripts/ui/APCTurretV12.gd")
const P06SurfaceV13 = preload("res://scripts/ui/APCSurfaceV13.gd")
const P06WheelsV14 = preload("res://scripts/ui/APCWheelV14.gd")
const P06UnderV15 = preload("res://scripts/ui/APCUndercarriageV15.gd")
const P06JointV16 = preload("res://scripts/ui/APCJointFinishV16.gd")
const P06ContourV17 = preload("res://scripts/ui/APCContourV17.gd")
const P06WheelwellV18 = preload("res://scripts/ui/APCWheelwellV18.gd")
const P06FlankV19 = preload("res://scripts/ui/APCUnifiedFlankV19.gd")
const P06MicroV20 = preload("res://scripts/ui/APCMicrodetailV20.gd")
const P06MaterialV21 = preload("res://scripts/ui/APCMaterialFinishV21.gd")
const P06WeatherV22 = preload("res://scripts/ui/APCWeatherFinishV22.gd")
const P06TireV23 = preload("res://scripts/ui/APCTireFinishV23.gd")
const P06RubberV24 = preload("res://scripts/ui/APCRubberArchV24.gd")
const P06ClosedV25 = preload("res://scripts/ui/APCClosedTiresV25.gd")
const P06Audio = preload("res://scripts/ui/APCWeaponAudioV8.gd")
const P06Tactical = preload("res://scripts/ui/APCTacticalLOD8.gd")
const G11Art = preload("res://scripts/ui/G11Art3D.gd")
const G11Rig = preload("res://scripts/ui/G11VisualRig3D.gd")
const G11Weather = preload("res://scripts/ui/G11SurfaceWeatherV17.gd")
const G11Atmos = preload("res://scripts/ui/G11DamageAtmosphereV7.gd")
const G11JointsV22 = preload("res://scripts/ui/G11SuspensionJointsV22.gd")
const G11JointsV23 = preload("res://scripts/ui/G11JointFinishV23.gd")
const G11TacticalV24 = preload("res://scripts/ui/G11TacticalReadabilityV24.gd")
const G11Mobile = preload("res://scripts/ui/G11MobileLOD.gd")
const HeliV1 = preload("res://scripts/ui/AttackHelicopterV1.gd")
const HeliV2 = preload("res://scripts/ui/AttackHelicopterCabinV2.gd")
const HeliV3 = preload("res://scripts/ui/AttackHelicopterRotorV3.gd")
const HeliV4 = preload("res://scripts/ui/AttackHelicopterEnginesV4.gd")
const HeliV5 = preload("res://scripts/ui/AttackHelicopterLandingV5.gd")
const HeliV6 = preload("res://scripts/ui/AttackHelicopterLandingFinishV6.gd")
const HeliV7 = preload("res://scripts/ui/AttackHelicopterReadabilityV7.gd")
const HeliV8 = preload("res://scripts/ui/AttackHelicopterSilhouetteV8.gd")
const HeliV10 = preload("res://scripts/ui/AttackHelicopterFinishV10.gd")
const HeliV11 = preload("res://scripts/ui/AttackHelicopterTailV11.gd")
const HeliV12 = preload("res://scripts/ui/AttackHelicopterNoseV12.gd")
const HeliV13 = preload("res://scripts/ui/AttackHelicopterDamageV13.gd")
const HeliCombatV14 = preload("res://scripts/ui/AttackHelicopterCombatFXV14.gd")
const HeliRotorContactV1410 = preload("res://scripts/ui/AttackHelicopterRotorContactV1410.gd")
const HeliBladeRootsV1411 = preload("res://scripts/ui/AttackHelicopterBladeRootsV1411.gd")
const HeliBladeSeamV1412 = preload("res://scripts/ui/AttackHelicopterBladeSeamV1412.gd")
const HeliHubCrownV1413 = preload("res://scripts/ui/AttackHelicopterHubCrownV1413.gd")
const HeliHubWreckV1414 = preload("res://scripts/ui/AttackHelicopterHubWreckV1414.gd")
const HeliHubCutFinishV1415 = preload("res://scripts/ui/AttackHelicopterHubCutFinishV1415.gd")
const HeliNightV144 = preload("res://scripts/ui/AttackHelicopterNightStudioV144.gd")
const G11ContextV25 = preload("res://scripts/ui/G11BattleContextV25.gd")
const G11LODDriverV25 = preload("res://scripts/ui/G11BattleLODControllerV25.gd")
const G11ActionsV29 = preload("res://scripts/ui/G11BattleActionsV29.gd")
const G11AuditV33 = preload("res://scripts/ui/G11FinalAuditV33.gd")
const G15EW=preload("res://scripts/ui/G15ElectronicWarfareV1.gd")
const G16Logistics=preload("res://scripts/ui/G16ArmoredLogisticsV1.gd")
const G16ExteriorV2=preload("res://scripts/ui/G16LogisticsExteriorV2.gd")
const G16MechanicsV3=preload("res://scripts/ui/G16LogisticsMechanicsDamageV3.gd")
const G16SculptV4=preload("res://scripts/ui/G16LogisticsSculptDamageV4.gd")
const G16MaterialsV5=preload("res://scripts/ui/G16PremiumMaterialsDamageV5.gd")
const G16ServiceV6=preload("res://scripts/ui/G16DeployableSupplyHardwareV6.gd")
const A01Recon=preload("res://scripts/ui/A01ReconDroneV1.gd")
const A01Finish=preload("res://scripts/ui/A01ReconFinishV2.gd")
const A01HardwareV3=preload("res://scripts/ui/A01ReconFinishV3.gd")
const A01SculptV4=preload("res://scripts/ui/A01ReconAirfoilV4.gd")
const A01TailV5=preload("res://scripts/ui/A01ReconTailV5.gd")
const A01DamageV6=preload("res://scripts/ui/A01ReconDamageV6.gd")
const A01WingletV8=preload("res://scripts/ui/A01ReconWingletV8.gd")
const A01WingletV9=preload("res://scripts/ui/A01ReconWingletV9.gd")
const A01NoseOpticsV10=preload("res://scripts/ui/A01ReconNoseOpticsV10.gd")
const A01AirframeV11=preload("res://scripts/ui/A01ReconAirframeV11.gd")
const A01WingRootV12=preload("res://scripts/ui/A01ReconWingRootV12.gd")
const A01TailOpticsV13=preload("res://scripts/ui/A01ReconTailOpticsV13.gd")
const A01DamageFinishV14=preload("res://scripts/ui/A01ReconDamageFinishV14.gd")
const A01AtmosphereV15=preload("res://scripts/ui/A01ReconAtmosphereV15.gd")
const G15SculptV2=preload("res://scripts/ui/G15ChassisAndMastFinishV2.gd")
const G15FinishV3=preload("res://scripts/ui/G15ShelterCabFinishV3.gd")
const G15AntennaV4=preload("res://scripts/ui/G15AntennaMechanicsV4.gd")
const G15FinishV5=preload("res://scripts/ui/G15AntennaFinishDamageV5.gd")
const G15ExteriorV6=preload("res://scripts/ui/G15ArmoredExteriorV6.gd")
const G15MechanicalV7=preload("res://scripts/ui/G15MechanicalExteriorV7.gd")
const G15ContinuityV8=preload("res://scripts/ui/G15ContinuitySuspensionV8.gd")
const G15SurfaceV9=preload("res://scripts/ui/G15ProductionSurfaceV9.gd")
const G15OpticalV10=preload("res://scripts/ui/G15OpticalGlazingV10.gd")
const G15DetailV11=preload("res://scripts/ui/G15Detail360V11.gd")
const G13TacticalV25=preload("res://scripts/ui/G13TacticalSilhouetteV25.gd")
const G13ArmorV26=preload("res://scripts/ui/G13TacticalArmorV26.gd")
const G13RadarV27=preload("res://scripts/ui/G13ElevatedRadarV27.gd")
const G13DeckV28=preload("res://scripts/ui/G13RadarDeckMountV28.gd")
const G13FoldV29=preload("res://scripts/ui/G13FoldingRadarV29.gd")
const G13GunMountV31=preload("res://scripts/ui/G13GunMountFinishV31.gd")
const G13FinishV32=preload("res://scripts/ui/G13FactionMountFinishV32.gd")
const G13ChassisV33=preload("res://scripts/ui/G13ChassisFinishV33.gd")
const G13ClosureV34=preload("res://scripts/ui/G13BodyClosureV34.gd")
const G13RearV35=preload("res://scripts/ui/G13RearServiceFinishV35.gd")
const G13FinishV36=preload("res://scripts/ui/G13ProportionFinishV36.gd")
const G13FinishV37=preload("res://scripts/ui/G13RoofRadarFinishV37.gd")
const G13FinishV38=preload("res://scripts/ui/G13BodyJoineryV38.gd")
const G13FinishV39=preload("res://scripts/ui/G13UndersealFinishV39.gd")
const G13FinishV40=preload("res://scripts/ui/G13SilhouetteFinishV40.gd")
const G13ContourV41=preload("res://scripts/ui/G13ContourPolishV41.gd")
const G13ArcEndsV42=preload("res://scripts/ui/G13ArcTerminationV42.gd")
const G13ExteriorV44=preload("res://scripts/ui/G13ExteriorFinishV44.gd")
const G13CabV45=preload("res://scripts/ui/G13CabServiceFinishV45.gd")
const G13WheelV46=preload("res://scripts/ui/G13WheelMachiningV46.gd")
const G13SurfaceV47=preload("res://scripts/ui/G13MaterialFinishV47.gd")
const G13SculptV48=preload("res://scripts/ui/G13SculptFinishV48.gd")
const G13SeamsV49=preload("res://scripts/ui/G13SeamlessSilhouetteV49.gd")
const G13GlazingV50=preload("res://scripts/ui/G13GlazingFitV50.gd")
const G13RoofV51=preload("res://scripts/ui/G13CabRoofIntegrationV51.gd")
const G13RoofRailsV52=preload("res://scripts/ui/G13RoofShoulderFitV52.gd")
const G13RealismV53=preload("res://scripts/ui/G13MaterialRealismV53.gd")
const G13RubberV54=preload("res://scripts/ui/G13RubberSculptV54.gd")
const G13MicroV55=preload("res://scripts/ui/G13ExteriorMicrofinishV55.gd")
const G13JointV56=preload("res://scripts/ui/G13MechanicalJointFinishV56.gd")
const G13VisibleV57=preload("res://scripts/ui/G13TacticalMountReadabilityV57.gd")
const G13IsoV58=preload("res://scripts/ui/G13IsometricMechanicalFinishV58.gd")
const G13PremiumV59=preload("res://scripts/ui/G13PremiumSurfaceV59.gd")
const G13TreadV60=preload("res://scripts/ui/G13ContinuousTreadV60.gd")
const G13WheelArmorV61=preload("res://scripts/ui/G13ProductionWheelArmorV61.gd")
const G13GlassV62=preload("res://scripts/ui/G13OpticalGlazingV62.gd")
const G13FactionV63=preload("res://scripts/ui/G13FactionReadabilityV63.gd")
const G13EdgesV64=preload("res://scripts/ui/G13ArmorEdgeFinishV64.gd")
const G13RingV65=preload("res://scripts/ui/G13TurretRingFinishV65.gd")
const G13MountV66=preload("res://scripts/ui/G13CannonMountFinishV66.gd")
const G13FeedV67=preload("res://scripts/ui/G13BreechFeedFinishV67.gd")
const G13EjectorV68=preload("res://scripts/ui/G13EjectionMechanicsV68.gd")
const G13MuzzleV69=preload("res://scripts/ui/G13MuzzleMountFinishV69.gd")
const P06Stages := [
    "Intacto","Impactos leves","Daño moderado","Daño crítico","Destruido"
]

var p06_controls: VBoxContainer
var p06_hint: Label
var p06_version_button: Button
var p06_ramp_button: Button
var _p06_show_v5: bool = true
var _p06_weather_v22: String = "clear"
var _p06_light_v22: int = 0
var _p06_night_fill_v22: OmniLight3D
var _p06_quality_verified: bool = false
var _p06_fleet: Node3D
var _p06_fleet_count: int = 0
var _p06_fleet_surfaces: int = 0
var _p06_fleet_build_ms: float = 0.0
var _p06_fleet_quality: int = -1 # -1 = camera auto, 0/1/2 = forced
var _p06_fleet_active_surfaces: int = 0
var _p06_fleet_animation: String = ""
var _p06_fleet_animation_time: float = 0.0
var _p06_fleet_update_clock: float = 0.0
var _p06_fleet_fps_sample: int = -1
var _p06_fleet_fps_clock: float = 0.0
var heli_controls: VBoxContainer
var _heli_v2_enabled: bool=true
var _heli_v7_enabled: bool=true
var _heli_v7_button: Button
var _heli_v8_enabled: bool=true
var _heli_v8_button: Button
var _heli_v10_enabled: bool=true
var _heli_v10_button: Button
var _heli_v11_enabled: bool=true
var _heli_v11_button: Button
var _heli_v12_enabled: bool=true
var _heli_v12_button: Button
var _heli_v10_rim_light: DirectionalLight3D
var _heli_night_fill_v143: OmniLight3D
var _heli_night_enabled_v143: bool=false
var _heli_night_snapshot_v143: Dictionary={}
var _heli_night_button_v143: Button
var _heli_camera_base: Vector3=Vector3.ZERO
var _heli_focus_local: Vector3=Vector3.ZERO
# True inspection camera beneath the native A01, not a tilted top view.
# Plane meshes hidden for the inspection are restored on every exit path.
var _heli_underbody_view_active: bool=false
# Side-on mechanical microscope for the fixed transmission below the blades.
var _heli_mast_view_active_v145: bool=false
var _heli_hidden_floor_meshes: Array[MeshInstance3D]=[]
var _heli_compare_button: Button
var _heli_animation: String=""
var _heli_playback_speed: float=1.0
var _heli_damage_stage: int=0
var _heli_wreck_frozen: bool=false
var _heli_damage_clock: float=0.0
var _heli_time: float=0.0
# A01 V9 — mobile landscape: quick actions near the model picker, not below
# the full technical catalogue. Other units keep their existing controls.
var heli_mobile_bar: VBoxContainer
var _heli_mobile_expand_button: Button
var _heli_mobile_hint: Label
var _heli_compact_landscape: bool=false
var _heli_mobile_expanded: bool=false
var _heli_frame_reflows: int=0
var g11_controls: VBoxContainer
var g13_controls: VBoxContainer
var _g13_preview_lod:int=13
var _g13_reflection_saved_v53: Dictionary = {}
var _g13_rim_light_v53: DirectionalLight3D = null
var _g13_v25_show_original:bool=false
var _g13_v26_show_previous:bool=false
var _g13_v27_show_previous:bool=false
var _g13_v28_show_previous:bool=false
var g13_android_probe: Node = null
var _g13_v4_tween: Tween
var _g15_tween: Tween
var _g16_tween: Tween
const A08PreviewArt=preload("res://scripts/ui/A08BomberV1.gd")
const A08ReviewFinish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const A08ExhaustReview=preload("res://scripts/ui/A08ExhaustInspectionReview.gd")
const A08NeutralReview=preload("res://scripts/ui/A08NeutralPanelFinishReview.gd")
const A08SeatedWingReview=preload("res://scripts/ui/A08SeatedWingJoinReview.gd")
const A08WingReview=preload("res://scripts/ui/A08WingJoinFinishReview.gd")
const A08VentralReview=preload("res://scripts/ui/A08VentralServiceReview.gd")
const A08VentralStack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const A08ReliefReview=preload("res://scripts/ui/A08VentralReliefReview.gd")
const A08AftReview=preload("res://scripts/ui/A08AftVentralRailsReview.gd")
const A08SkinReview=preload("res://scripts/ui/A08VentralSkinDetailReview.gd")
const A08DorsalReview=preload("res://scripts/ui/A08DorsalControlFairingsReview.gd")
const A08SatinReview=preload("res://scripts/ui/A08ControlSurfaceSatinReview.gd")
const A08RoundedProfile=preload("res://scripts/ui/A08ForwardProfilePrototype.gd")
const A08CombinedSculpt=preload("res://scripts/ui/A08CombinedAirframeSculpt.gd")
const A08MachinedAirframe=preload("res://scripts/ui/A08MachinedAirframeReview.gd")
const A08IntegralAirframe=preload("res://scripts/ui/A08IntegralAirframeReview.gd")
const A08IntegralDorsal=preload("res://scripts/ui/A08IntegralDorsalReview.gd")
const A08IntegralLatches=preload("res://scripts/ui/A08IntegralLatchesReview.gd")
const A08CoatedAirframe=preload("res://scripts/ui/A08CoatedAirframeReview.gd")
const A08Production=preload("res://scripts/ui/A08ProductionArt.gd")
var _a08_review_requested:bool=false
var _a08_cockpit_requested:bool=false
var _a08_exhaust_requested:bool=false
var _a08_neutral_requested:bool=false
var _a08_wing_requested:bool=false
var _a08_ventral_requested:bool=false
var _a08_ventral_level_requested:int=0
# Separate explicit opt-in: never changes the twelve original finish keys.
var _a08_profile_requested:bool=false
var _a08_sculpt_requested:bool=false
var _a08_machined_requested:bool=false
var _a08_integral_requested:bool=false
var _a08_integral_dorsal_requested:bool=false
var _a08_integral_latches_requested:bool=false
var _a08_coated_requested:bool=false
var _a08_production_requested:bool=true
var _a08_tween: Tween
var _a08_lod: int=13
var _a08_camera_owned: bool=false
var _a08_saved_camera: Transform3D=Transform3D.IDENTITY
var _a08_saved_clip: Vector2=Vector2.ZERO
const A08_REVIEW_NEAR: float=0.5
const A08_REVIEW_FAR: float=24.0
var _a08_focus: String="general"
var _a08_spin: Tween
var _a08_fill: DirectionalLight3D
var a08_360_panel: VBoxContainer
var _fighter_preview_tween: Tween = null
var _fighter_review_lod: int = 13
var _fighter_review_focus: String = "general"
var _fighter_camera_saved: Transform3D = Transform3D.IDENTITY
var _fighter_camera_owned: bool = false
var _fighter_spin_tween: Tween
var _fighter_report_pending: bool=false
var _fighter_inspection_fill: DirectionalLight3D
var fighter_360_panel: VBoxContainer
var fighter_lod_readout: Label
var _a01_tween: Tween = null
var _a02_preview_tween: Tween = null
var a02_360_panel:VBoxContainer
var _a02_review_tween:Tween=null
var _a02_review_focus:String="general"
var _a02_inspection_fill:DirectionalLight3D=null
var a01_360_panel:VBoxContainer
var a01_lod_readout:Label=null
var _a01_review_tween:Tween = null
var _a01_review_focus:String="general"
var _a01_review_lod:int=13
# G16 in the SAME native online Godot viewer: camera presets and persistent
# resupply inspection never affect gameplay or production stats.
var g16_360_panel: VBoxContainer
var _g16_review_tween: Tween = null
var _g16_review_focus: String = "general"
var _infantry_tween: Tween
var _medic_motion_receipt_key: Vector3i=Vector3i(-1,-1,-1)
var _engineer_v6_tween: Tween = null
var _g11_animation: String = ""
var _g11_turn_tween: Tween
var _g11_time: float = 0.0
var _g11_playback_speed: float = 1.0
var _g11_fx_clock: float = 0.0
var _g11_light_v23: int = 0
var _g11_lamps_v23: Array[OmniLight3D] = []
var _g11_preview_lod_v24: int = 13
var _g11_context_v25: Node3D = null
var _g11_context_biome_v25: String = ""
# Shared inspector UI: the actual Godot scene, not a second WebGL viewer.
var studio_quick_panel: VBoxContainer
var studio_quick_title: Label
var studio_versions_fold: VBoxContainer
var studio_versions_button: Button
var studio_versions_content: VBoxContainer
var studio_versions_expanded: bool = false
var studio_overview_label: Label
var studio_advanced_group: VBoxContainer
var studio_advanced_content: VBoxContainer
var studio_advanced_button: Button
var studio_advanced_expanded: bool = false
var studio_selector_panel: VBoxContainer
var studio_animation_panel: VBoxContainer
var studio_camera_panel: VBoxContainer
var studio_tab_animations: Button
var studio_tab_camera: Button
var studio_tab_technical: Button
var studio_active_tab: int = 0
var studio_legacy_controls: VBoxContainer
var studio_attack_button: Button
var studio_impact_button: Button
var studio_g13_ground_button: Button
var studio_animation_inventory: VBoxContainer
var studio_animation_message: Label
var _studio_sfx_readout: Label
var studio_animation_role: String = ""
var studio_animation_rebuild_count: int = 0
# Shared-viewport V1/V2 comparison and orbit: no second viewer or scene.
var infantry_360_panel: VBoxContainer
var infantry_six_panel: VBoxContainer
var infantry_360_tween: Tween = null
var infantry_review_v2: bool = true
var infantry_review_lod: int = 13
var _infantry_helmet_focus: bool = false
var _medic_camera_owned: bool = false
var _medic_camera_saved: Transform3D = Transform3D.IDENTITY
var _guard_grip_requested: bool = false
var _guard_finish_requested: bool = false
var _guard_detail_requested: bool = false
var _guard_trim_requested: bool = false
var _guard_armor_requested: bool = false
var _guard_face_requested: bool = false
var _guard_lower_face_review: int = 0
var _guard_face_click_serial: int = 0
var _guard_face_click_receipt: Dictionary = {}
# One live actor, at most three variants; no global resource pool.
var _guard_face_cache_owner_id: int = 0
var _guard_face_cache: Dictionary = {}
var _guard_face_cache_builds: int = 0
var _guard_face_cache_hits: int = 0
var _guard_control_clock: float = 0.0
var _guard_control_last: String = ""
# Read-only A08 native-control audit, bounded to the active web inspection.
var _a08_control_clock:float=0.0
var _a08_control_last:String=""
var _a08_action_serial:int=0
var _a08_last_action:String=""
var _a08_action_peak:float=0.0
var _guard_inspection_frame: bool = false
var _guard_grip_panel: VBoxContainer
var _guard_integral_recovery_button: Button
var _logistic_v95_requested: bool = false
var _logistic_v95_panel: VBoxContainer
var _engineer_history_panel: VBoxContainer
var _logistic_camera_owned: bool = false
var _logistic_camera_saved: Transform3D = Transform3D.IDENTITY
var _sniper_camera_owned: bool = false
var _sniper_camera_saved: Transform3D = Transform3D.IDENTITY


func _ready() -> void:
    super._ready()
    _heli_camera_base=camera.position if camera!=null else Vector3(5.3,4.2,6.3)
    _install_p06_controls()
    _install_g11_controls()
    _install_g13_controls()
    _install_heli_controls()
    _install_heli_mobile_bar()
    _install_unified_studio_navigation()
    get_viewport().size_changed.connect(_heli_on_viewport_resize)
    if preview!=null:
        preview.size_changed.connect(_fighter_viewport_resized)
    _install_p06_lighting_v22()
    _install_g11_lighting_v23()
    _install_heli_lighting_v10()
    var g11_index: int = P06Models.ROLES.find("mlrs")
    if g11_index >= 0:
        role_picker.set_item_text(g11_index,"G11 Lanzador · V33")
    var aa_index: int=P06Models.ROLES.find("aa_mobile")
    if aa_index>=0:
        role_picker.set_item_text(aa_index,"G13 · AA V69 · bocachas y anclajes mecanizados")
    var playable_aa_index:int=P06Models.ROLES.find("mobile_aa")
    if playable_aa_index>=0:
        role_picker.set_item_text(playable_aa_index,"G13 · AA V69 · rol táctico (mismo modelo)")
    var logistics_index:int=P06Models.ROLES.find("logistics_mobile")
    if logistics_index>=0:
        role_picker.set_item_text(logistics_index,"G16 · Logística blindada 6×6 · V6 FINAL")
    var recon_index:int=P06Models.ROLES.find("uav_recon")
    if recon_index>=0 and role_picker!=null:
        # Appended role only; preserve all old picker indices and models.
        while role_picker.item_count<=recon_index:
            role_picker.add_item(P06Models.ROLES[role_picker.item_count])
        role_picker.set_item_text(recon_index,
            "A01 · Dron de reconocimiento · V30 FINAL")
    var transport_index:int=P06Models.ROLES.find("transport_heli")
    if transport_index>=0 and role_picker!=null:
        while role_picker.item_count<=transport_index:
            role_picker.add_item(P06Models.ROLES[role_picker.item_count])
        role_picker.set_item_text(transport_index,"A06 · Helicóptero de transporte · V1.2 EN REVISIÓN")
    var m02_index: int=P06Models.ROLES.find("missile_boat")
    if m02_index>=0 and role_picker!=null:
        while role_picker.item_count<=m02_index:
            role_picker.add_item(P06Models.ROLES[role_picker.item_count])
        role_picker.set_item_text(m02_index,"M02 · Lancha misilera · V%s EN REVISIÓN"%M02PreviewArt.REVISION)
    var m06_index: int=P06Models.ROLES.find("submarine")
    if m06_index>=0 and role_picker!=null:
        while role_picker.item_count<=m06_index:
            role_picker.add_item(P06Models.ROLES[role_picker.item_count])
        role_picker.set_item_text(m06_index,"M06 · Submarino · V%s EN REVISIÓN"%M06PreviewArt.REVISION)
    var a03_index:int=P06Models.ROLES.find("loitering")
    if a03_index>=0 and role_picker!=null:
        while role_picker.item_count<=a03_index:
            role_picker.add_item(P06Models.ROLES[role_picker.item_count])
        role_picker.set_item_text(a03_index,"A03 · Munición merodeadora · V%s EN REVISIÓN"%A03PreviewArt.REVISION)
    var a04_index:int=P06Models.ROLES.find("ucav")
    if a04_index>=0 and role_picker!=null:
        while role_picker.item_count<=a04_index:
            role_picker.add_item(P06Models.ROLES[role_picker.item_count])
        role_picker.set_item_text(a04_index,"A04 · Dron de combate · V%s EN REVISIÓN"%A04PreviewArt.REVISION)
    var bomber_index: int=P06Models.ROLES.find("bomber")
    if bomber_index>=0 and role_picker!=null:
        role_picker.set_item_text(bomber_index,"A08 · Bombardero táctico · V%s"%A08Production.RELEASE)
    var fighter_index: int=P06Models.ROLES.find("fighter")
    if fighter_index>=0 and role_picker!=null:
        role_picker.set_item_text(fighter_index,("A07 · Caza multifunción · V%s EN REVISIÓN"%P06Models.FIGHTER_CANDIDATE_REVISION))
    var fpv_index:int=P06Models.ROLES.find("fpv")
    if fpv_index>=0 and role_picker!=null:
        while role_picker.item_count<=fpv_index:
            role_picker.add_item(P06Models.ROLES[role_picker.item_count])
        role_picker.set_item_text(fpv_index,"A02 · Dron FPV · V31 EN REVISIÓN")
    # Preserve existing roles/indices; these are additional native 3D variants.
    for entry in [
        ["line","★ INFANTERÍA BÁSICA · Guardia"],
        ["infantry_urban","Boceto anterior · Guardia urbana"],
        ["infantry_defense","Boceto anterior · Guardia defensiva"],
        ["scout","Boceto anterior · Rastreador"],
        ["infantry_antitank","Boceto anterior · Rompedor"],
        ["infantry_engineer","★ CAMPAMENTO DEFENSIVO · Ingeniero"],
        ["infantry_sniper","★ CAMPAMENTO RECONOCIMIENTO · Francotirador"],
        ["infantry_logistic","★ CAMPAMENTO SUMINISTROS · Logístico a pie"],
        ["infantry_medic","MÉDICO · V93 EN REVISIÓN"],
        ["infantry_commando","★ UNIDAD ESPECIAL · Comando FS-24"]
    ]:
        var index:int=P06Models.ROLES.find(str(entry[0]))
        if index>=0:
            role_picker.set_item_text(index,str(entry[1]))
    var ew_index:int=P06Models.ROLES.find("ew_mobile")
    if ew_index>=0:
        role_picker.set_item_text(ew_index,"G15 · Guerra electrónica · V11C FINAL")
    var heli_index: int=P06Models.ROLES.find("attack_heli")
    if heli_index >= 0:
        role_picker.set_item_text(heli_index,"A05 · Helicóptero HAT-29 · V14.15")
    var idx: int = P06Models.ROLES.find("apc")
    if idx >= 0:
        role_picker.set_item_text(idx,"Bastión P06 · V25")
    var tank_index: int = P06Models.ROLES.find("tank")
    if tank_index >= 0:
        role_picker.set_item_text(tank_index,"Tanque G09 · V32 FINAL")
    _native_naval_install()
    # A review link targets the SAME native Godot Web Studio and selector.
    # Other navigation and all Android/non-Web launches keep P06 as default.
    var launch_role: String=_studio_web_entry_role()
    if OS.has_feature("web") and launch_role=="infantry_logistic":
        var art: Variant=JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('arte') || ''",true)
        _logistic_v95_requested=str(art).strip_edges().to_lower()=="v95"
    if OS.has_feature("web") and launch_role=="bomber":
        var a08_art:Variant=JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('arte') || ''",true)
        _a08_review_requested=_a08_review_key(str(a08_art))
        _a08_cockpit_requested=str(a08_art).strip_edges().to_lower() in ["revision-cabina","revision-motores","revision-paneles","revision-alas","revision-ventral","revision-rejillas","revision-refuerzos","revision-piel","revision-dorsal","revision-satinado"]
        _a08_exhaust_requested=str(a08_art).strip_edges().to_lower() in ["revision-motores","revision-paneles","revision-alas","revision-ventral","revision-rejillas","revision-refuerzos","revision-piel","revision-dorsal","revision-satinado"]
        _a08_neutral_requested=str(a08_art).strip_edges().to_lower() in ["revision-paneles","revision-alas","revision-ventral","revision-rejillas","revision-refuerzos","revision-piel","revision-dorsal","revision-satinado"]
        _a08_wing_requested=str(a08_art).strip_edges().to_lower() in ["revision-alas","revision-ventral","revision-rejillas","revision-refuerzos","revision-piel","revision-dorsal","revision-satinado"]
        _a08_ventral_level_requested=["revision-ventral","revision-rejillas","revision-refuerzos","revision-piel","revision-dorsal","revision-satinado"].find(str(a08_art).strip_edges().to_lower())+1
        _a08_ventral_requested=_a08_ventral_level_requested>0
        var profile_key:Variant=JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('morro') || ''",true)
        _a08_production_requested=str(a08_art).strip_edges().to_lower() in ["","final"] and str(profile_key).strip_edges().is_empty()
        _a08_profile_requested=_a08_ventral_level_requested==6 and _a08_profile_key(str(profile_key))
        _a08_sculpt_requested=_a08_ventral_level_requested==6 and _a08_sculpt_key(str(profile_key))
        _a08_machined_requested=_a08_ventral_level_requested==6 and _a08_machined_key(str(profile_key))
        _a08_integral_requested=_a08_ventral_level_requested==6 and _a08_integral_key(str(profile_key))
        _a08_integral_dorsal_requested=_a08_ventral_level_requested==6 and _a08_integral_dorsal_key(str(profile_key))
        _a08_integral_latches_requested=_a08_ventral_level_requested==6 and _a08_integral_latches_key(str(profile_key))
        _a08_coated_requested=_a08_ventral_level_requested==6 and _a08_coated_key(str(profile_key))
    var launch_index: int=P06Models.ROLES.find(launch_role)
    if launch_index>=0:
        role_picker.select(launch_index)
    _display_role(launch_role)
    if OS.has_feature("web") and launch_role=="line":
        var guard_art: Variant=JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('arte') || ''",true)
        _studio_apply_guard_entry(str(guard_art))
        _guard_web_entry_report.call_deferred()
    if OS.has_feature("web") and launch_role=="infantry_medic":
        var medical_view: Variant=JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('vista') || ''",true)
        _studio_apply_medical_entry_view(str(medical_view))
    _refresh_unified_studio_navigation()
    if OS.has_feature("web") and launch_role=="infantry_logistic":
        _logistic_entry_rear()
    if OS.has_feature("web") and launch_role=="infantry_engineer":
        var engineer_lod: Variant=JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('lod') || ''",true)
        if str(engineer_lod)=="8":
            _infantry_review_lod(8)
        else:
            _engineer_web_entry_report.call_deferred()
    if OS.has_feature("web") and launch_role=="fpv":
        _a02_web_entry_report.call_deferred()
    if launch_role=="fighter":
        _fighter_queue_web_report()
    if launch_role=="bomber":
        if OS.has_feature("web"):
            var a08_view:Variant=JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('vista') || ''",true)
            var requested_view:String=str(a08_view).strip_edges().to_lower()
            if _a08_production_requested and requested_view in ["superior","inferior"]:
                _a08_look("top" if requested_view=="superior" else "bottom")
            elif _a08_ventral_level_requested>=5 and model_root.has_meta(A08DorsalReview.FLAG):
                _a08_look("bottom" if requested_view=="inferior" else "top")
            elif requested_view=="superior" and _a08_wing_requested and model_root.has_meta(A08WingReview.FLAG):
                _a08_look("top")
            elif _a08_ventral_requested and model_root.has_meta(A08VentralReview.FLAG):
                _a08_look("bottom")
            elif requested_view=="inferior" and _a08_wing_requested and model_root.has_meta(A08WingReview.FLAG):
                _a08_look("bottom")
            elif requested_view=="motores" and _a08_exhaust_requested and not _a08_neutral_requested:
                _a08_look("engines")
        _a08_web_entry_report.call_deferred()

# A07 publication evidence comes from the loaded native model, never the
# HTML link label. The same read-only report can be checked in native QA.
func _fighter_entry_evidence() -> Dictionary:
    if _role!="fighter" or not is_instance_valid(model_root) or not model_root.has_meta("fighter_art_revision") or (category_picker!=null and category_picker.selected!=0):
        return {}
    var visible_meshes: int=0
    var triangles: int=0
    var transparent: Array[String]=[]
    for node in model_root.find_children("*","MeshInstance3D",true,false):
        var mesh:=node as MeshInstance3D
        if not mesh.is_visible_in_tree() or mesh.mesh==null:
            continue
        visible_meshes+=1
        triangles+=int(mesh.mesh.get_faces().size()/3.0)
        for surface in range(mesh.mesh.get_surface_count()):
            var mat:=mesh.get_active_material(surface) as StandardMaterial3D
            if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<0.999:
                transparent.append(str(mesh.name))
    var actions: Array[String]=[]
    for spec in _studio_animation_specs(_role):
        if spec.has("action"):
            actions.append(str(spec["action"]))
    var framing: Dictionary=_fighter_framing_evidence()
    var ventral_count: int=0
    var dorsal_count: int=0
    var enamel_areas: Dictionary={}
    var enamel_colors: Dictionary={}
    var structural_colors: Dictionary={}
    var secondary_livery: Dictionary={}
    var engine_access: Dictionary={}
    var shoulder_access: Dictionary={}
    var bodywork: Dictionary={}
    var exhaust_finish: Dictionary={}
    var wing_profile: Dictionary={}
    var smoke_profile: Dictionary={}
    var fire_profile: Dictionary={}
    var fracture_profile: Dictionary={}
    for label in ["FighterDamageSmoke","FighterSmokeLobe","FighterSmokeCrown"]:
        var puff:=model_root.find_child(label,true,false) as MeshInstance3D
        if puff==null or not puff.mesh is ArrayMesh:
            continue
        var mat:=puff.get_active_material(0) as StandardMaterial3D
        var arrays: Array=puff.mesh.surface_get_arrays(0)
        var colors: PackedColorArray=PackedColorArray()
        if arrays[Mesh.ARRAY_COLOR]!=null:
            colors=arrays[Mesh.ARRAY_COLOR]
        var low: float=1.0
        var high: float=0.0
        for shade in colors:
            low=minf(low,shade.r)
            high=maxf(high,shade.r)
        smoke_profile[label]={"triangles":int(puff.mesh.get_faces().size()/3.0),
            "visible":puff.is_visible_in_tree(),"pigment_vertices":colors.size(),
            "pigment_range":high-low if not colors.is_empty() else 0.0,
            "graded":mat!=null and mat.vertex_color_use_as_albedo}
    for label in ["FighterDamageFlame","FighterFlameTongue"]:
        var fire:=model_root.find_child(label,true,false) as MeshInstance3D
        if fire==null or not fire.mesh is ArrayMesh:
            continue
        var mat:=fire.get_active_material(0) as StandardMaterial3D
        var arrays: Array=fire.mesh.surface_get_arrays(0)
        var colors:=PackedColorArray()
        if arrays[Mesh.ARRAY_COLOR]!=null:
            colors=arrays[Mesh.ARRAY_COLOR]
        var low: float=1.0
        var high: float=0.0
        for pigment in colors:
            low=minf(low,pigment.g)
            high=maxf(high,pigment.g)
        fire_profile[label]={"triangles":int(fire.mesh.get_faces().size()/3.0),
            "visible":fire.is_visible_in_tree(),"pigment_vertices":colors.size(),
            "pigment_range":high-low if not colors.is_empty() else 0.0,
            "graded":mat!=null and mat.vertex_color_use_as_albedo}
    var fracture:=model_root.find_child("FighterWreckWing",true,false) as MeshInstance3D
    if fracture!=null and fracture.mesh is ArrayMesh:
        fracture_profile={"triangles":int(fracture.mesh.get_faces().size()/3.0),
            "visible":fracture.is_visible_in_tree()}
    for side in [-1,1]:
        var wing:=model_root.find_child("FighterV1_Ala%s"%side,true,false) as MeshInstance3D
        if wing==null or not wing.is_visible_in_tree() or not wing.mesh is ArrayMesh:
            continue
        var vertices: PackedVector3Array=wing.mesh.get_faces()
        var leading:=Vector3(0,0,INF)
        var tip:=Vector3.ZERO
        for vertex in vertices:
            if vertex.z<leading.z:
                leading=vertex
            if absf(vertex.x)>absf(tip.x):
                tip=vertex
        wing_profile[str(side)]={"triangles":int(vertices.size()/3.0),"front":leading.z,
            "root_lip_y":leading.y,"outer":absf(tip.x),"tip_lip_y":tip.y}
    for side in [-1,1]:
        var liner:=model_root.find_child("FighterExhaustLiner%s"%side,true,false) as MeshInstance3D
        if liner==null or not liner.is_visible_in_tree() or not liner.mesh is ArrayMesh:
            continue
        var liner_mat:=liner.get_active_material(0) as StandardMaterial3D
        if liner_mat==null:
            continue
        var vertices: PackedVector3Array=liner.mesh.get_faces()
        var xy_area: float=0.0
        for k in range(0,vertices.size(),3):
            var ab: Vector3=vertices[k+1]-vertices[k]
            var ac: Vector3=vertices[k+2]-vertices[k]
            xy_area+=absf(ab.x*ac.y-ab.y*ac.x)*0.25
        var bounds: AABB=liner.mesh.get_aabb()
        exhaust_finish[str(side)]={"color":liner_mat.albedo_color.to_html(false),
            "triangles":int(vertices.size()/3.0),"area":xy_area,"front":bounds.position.z,"rear":bounds.end.z,
            "emission_enabled":liner_mat.emission_enabled,"energy":liner_mat.emission_energy_multiplier}
    for label in ["FaccionFighterProa","FaccionFighterLomo","FighterCanopySill-1","FighterCanopySill1","FighterNozzlePetals-1","FighterNozzlePetals1","FighterV35_WingAccess-1","FighterV35_WingAccess1","FighterWingAccessLid-1","FighterWingAccessLid1","FighterWingAccessLatch-1","FighterWingAccessLatch1","FighterWingSeam-1","FighterWingSeam1","FighterRadome","FighterFinLeading-1","FighterFinLeading1","FighterFinTrailing-1","FighterFinTrailing1","FighterAftSpineSeal","FighterAftSpineLid","FighterFlapInner-1","FighterFlapInner1","FighterFlapOuter-1","FighterFlapOuter1","FighterWindshield","FighterCanopyFairing"]:
        var piece:=model_root.find_child(label,true,false) as MeshInstance3D
        if piece==null or not piece.is_visible_in_tree() or not piece.mesh is ArrayMesh:
            continue
        var finish:=piece.get_active_material(0) as StandardMaterial3D
        if finish==null:
            continue
        var vertices: PackedVector3Array=piece.mesh.get_faces()
        var projected_area: float=0.0
        for k in range(0,vertices.size(),3):
            var ab: Vector3=vertices[k+1]-vertices[k]
            var ac: Vector3=vertices[k+2]-vertices[k]
            projected_area+=absf(ab.x*ac.z-ab.z*ac.x)*0.25
        bodywork[label]={"color":finish.albedo_color.to_html(false),"triangles":int(vertices.size()/3.0),
            "area":projected_area,"roughness":finish.roughness,"metallic":finish.metallic}
    # Inspect the actual visible meshes and active material properties, not revision labels.
    for label in ["FaccionFighterDerivaInterior-1","FaccionFighterDerivaInterior1","FaccionFighterEspina-1","FaccionFighterEspina1","FighterNacelleSeal-1","FighterNacelleSeal1","FighterNacelleCover-1","FighterNacelleCover1","FighterShoulderSeal-1","FighterShoulderSeal1","FighterShoulderCover-1","FighterShoulderCover1"]:
        var detail:=model_root.find_child(label,true,false) as MeshInstance3D
        if detail==null or not detail.is_visible_in_tree() or not detail.mesh is ArrayMesh:
            continue
        var finish:=detail.get_active_material(0) as StandardMaterial3D
        if finish==null:
            continue
        var entry: Dictionary={"color":finish.albedo_color.to_html(false),"triangles":int(detail.mesh.get_faces().size()/3.0),
            "metallic":finish.metallic,"roughness":finish.roughness,"specular":finish.metallic_specular,
            "textured":finish.albedo_texture!=null}
        if str(label).begins_with("Faccion"):
            secondary_livery[label]=entry
        elif str(label).begins_with("FighterShoulder"):
            shoulder_access[label]=entry
        else:
            engine_access[label]=entry
    for label in ["FighterV1_Ala-1","FighterV1_Ala1","FaccionFighterMorro-1","FaccionFighterMorro1","FaccionFighterDeriva-1","FaccionFighterDeriva1"]:
        var piece:=model_root.find_child(label,true,false) as MeshInstance3D
        if piece!=null and piece.is_visible_in_tree() and piece.material_override is StandardMaterial3D:
            structural_colors[label]=(piece.material_override as StandardMaterial3D).albedo_color.to_html(false)
    for label in ["FaccionFighterFranja-1","FaccionFighterFranja1","FaccionFighterVentral-1","FaccionFighterVentral1"]:
        var mark:=model_root.find_child(label,true,false) as MeshInstance3D
        if mark==null or not mark.is_visible_in_tree() or not mark.mesh is ArrayMesh:
            continue
        var points: PackedVector3Array=mark.mesh.get_faces()
        var area: float=0.0
        for k in range(0,points.size(),3):
            var ab: Vector3=points[k+1]-points[k]
            var ac: Vector3=points[k+2]-points[k]
            area+=absf(ab.x*ac.z-ab.z*ac.x)*0.25
        enamel_areas[label]=area
        var paint:=mark.material_override as StandardMaterial3D
        if paint!=null:
            enamel_colors[label]=paint.albedo_color.to_html(false)
    for side in [-1,1]:
        var ventral:=model_root.find_child("FaccionFighterVentral%s"%side,true,false) as MeshInstance3D
        var dorsal:=model_root.find_child("FighterV1_PanelServicio%s"%side,true,false) as MeshInstance3D
        if ventral!=null and ventral.is_visible_in_tree() and ventral.mesh is ArrayMesh:
            ventral_count+=1
        if dorsal!=null and dorsal.is_visible_in_tree() and dorsal.mesh is ArrayMesh:
            dorsal_count+=1
    return {"role":_role,"edition":str(model_root.get_meta("fighter_candidate_revision","")),
        "ventral_panels":ventral_count,"dorsal_covers":dorsal_count,
        "wing_enamel_areas":enamel_areas,"wing_enamel_colors":enamel_colors,"faction":_faction,
        "structural_livery_colors":structural_colors,
        "secondary_livery":secondary_livery,"engine_access":engine_access,"shoulder_access":shoulder_access,"bodywork":bodywork,"exhaust_finish":exhaust_finish,"wing_profile":wing_profile,"smoke_profile":smoke_profile,"fire_profile":fire_profile,"fracture_profile":fracture_profile,
        "framing":framing,
        "native_model":model_root.has_meta("fighter_art_revision"),
        "lod":int(model_root.get_meta("fighter_art_lod",0)),
        "stage":P06Models.fighter_damage_stage(model_root),
        "visible_meshes":visible_meshes,"triangles":triangles,
        "transparent_meshes":transparent,"actions":actions,
        "factions":faction_picker.item_count,"faction_selector":faction_picker.visible,
        "damage_states":damage_picker.item_count,"same_selector":role_picker.selected==P06Models.ROLES.find("fighter"),
        "intakes":model_root.find_child("FighterV35_Intake1",true,false)!=null,
        "wing_panels":model_root.find_child("FighterV35_WingAccess1",true,false)!=null}

func _fighter_queue_web_report() -> void:
    if not OS.has_feature("web") or _fighter_report_pending:
        return
    _fighter_report_pending=true
    _fighter_web_entry_report.call_deferred()

func _fighter_web_entry_report() -> void:
    # Coalesce UI changes and read the current model only after layout.
    await get_tree().process_frame
    await get_tree().process_frame
    _fighter_report_pending=false
    if OS.has_feature("web"):
        var report: Dictionary=_fighter_entry_evidence()
        JavaScriptBridge.eval("window.__tarvokaA07Entry="+JSON.stringify(report),true)


# Read-only evidence from the shared viewport; no alternate art or simulation.
func _a02_web_entry_report()->void:
    await get_tree().process_frame
    if _role!="fpv" or not is_instance_valid(model_root):
        return
    var visible_meshes:int=0
    var triangles:int=0
    var transparent:Array[String]=[]
    for node in model_root.find_children("*","MeshInstance3D",true,false):
        var piece:=node as MeshInstance3D
        if not piece.is_visible_in_tree() or piece.mesh==null:
            continue
        visible_meshes+=1
        triangles+=int(piece.mesh.get_faces().size()/3)
        for surface in range(piece.mesh.get_surface_count()):
            var material:Material=piece.get_active_material(surface)
            if material is StandardMaterial3D:
                var pbr:=material as StandardMaterial3D
                if pbr.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or pbr.albedo_color.a<0.999:
                    transparent.append(str(piece.name))
            else:
                transparent.append(str(piece.name))
    var actions:Array[String]=[]
    for entry in _studio_animation_specs(_role):
        if entry.has("action"):
            actions.append(str(entry["action"]))
    var report:Dictionary={"role":_role,"edition":"V31","lod":int(model_root.get_meta("tarvoka_a02_lod",0)),
        "stage":A02PreviewArt.stage(model_root),"native_model":bool(model_root.get_meta(A02PreviewArt.FLAG,false)),
        "surface_finish":bool(model_root.get_meta("tarvoka_a02_v17_surface_finish",false)),
        "undershell_finish":bool(model_root.get_meta("tarvoka_a02_v18_undershell_finish",false)),
        "graphic_livery":bool(model_root.get_meta("tarvoka_a02_v19_graphic_livery",false)),
        "surface_atlas":bool(model_root.get_meta("tarvoka_a02_v20_surface_atlas",false)),
        "material_relief":bool(model_root.get_meta("tarvoka_a02_v20_material_relief",false)),
        "distinct_end_art":bool(model_root.get_meta("tarvoka_a02_v21_distinct_end_art",false)),
        "outer_surface_finish":bool(model_root.get_meta("tarvoka_a02_v22_outer_surface_finish",false)),
        "palette_coherence":bool(model_root.get_meta("tarvoka_a02_v23_palette_coherence",false)),
        "matte_art_finish":bool(model_root.get_meta("tarvoka_a02_v24_matte_art_finish",false)),
        "graphic_hierarchy":bool(model_root.get_meta("tarvoka_a02_v25_graphic_hierarchy",false)),
        "tonal_surface_depth":bool(model_root.get_meta("tarvoka_a02_v27_tonal_surface_depth",false)),
        "ornamental_fields":bool(model_root.get_meta("tarvoka_a02_v28_ornamental_fields",false)),
        "ring_pigment_finish":bool(model_root.get_meta("tarvoka_a02_v29_ring_pigment_finish",false)),
        "neutral_coherence":bool(model_root.get_meta("tarvoka_a02_v30_neutral_coherence",false)),
        "graphic_contrast":bool(model_root.get_meta("tarvoka_a02_v31_graphic_contrast",false)),
        "central_graphic_identity":bool(model_root.get_meta("tarvoka_a02_v26_central_graphic_identity",false)),
        "visible_meshes":visible_meshes,"triangles":triangles,"transparent_meshes":transparent,
        "actions":actions,"faction_selector":faction_picker.visible}
    JavaScriptBridge.eval("window.__tarvokaA02Entry="+JSON.stringify(report),true)

# Read-only evidence from the actual loaded Godot Web model. No external
# input, remote callbacks, alternate geometry or scene manipulation.
# Runtime evidence reads the actual rendered model, not the requested URL.
func _guard_entry_evidence()->Dictionary:
    if _role!="line" or not is_instance_valid(model_root):
        return {}
    var physical: bool=bool(model_root.get_meta(GuardGripReview.FLAG,false))
    var visible_meshes: int=0
    var triangles: int=0
    var transparent: int=0
    for item in model_root.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        visible_meshes+=1
        triangles+=int(part.mesh.get_faces().size()/3)
        for surface in range(part.mesh.get_surface_count()):
            var material: StandardMaterial3D=part.get_active_material(surface) as StandardMaterial3D
            if material!=null and (material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or material.albedo_color.a<0.999):
                transparent+=1
    var contacts: Array[Dictionary]=[]
    if physical:
        var parts: Dictionary=GuardGripReview._parts(model_root)
        if not parts.is_empty():
            var gun: Node3D=parts["gun"] as Node3D
            for row in parts["rows"]:
                var arm: Node3D=row["arm"] as Node3D
                var palm: MeshInstance3D=row["palm"] as MeshInstance3D
                var forearm: MeshInstance3D=row["forearm"] as MeshInstance3D
                var grip: MeshInstance3D=row["grip"] as MeshInstance3D
                var bounds: AABB=row["bounds"]
                var center: Vector3=bounds.get_center()
                var wrist: Vector3=gun.to_global(GuardGripReview._target(row))
                contacts.append({"side":row["side"],
                    "palm_error":palm.global_position.distance_to(wrist),
                    "wrist_error":forearm.to_global(Vector3(center.x,bounds.position.y,center.z)).distance_to(wrist),
                    "elbow_error":forearm.to_global(Vector3(center.x,bounds.end.y,center.z)).distance_to(arm.to_global(GuardGripReview.ELBOW)),
                    "inside_grip":grip.mesh.get_aabb().has_point(grip.to_local(wrist)),
                    "visible":palm.is_visible_in_tree() and forearm.is_visible_in_tree() and grip.is_visible_in_tree()})
    return {"role":_role,"lod":infantry_review_lod,"edition":_infantry_review_edition(),
        "physical":physical,"faction":_faction,"damage_stage":InfantryV1.damage_stage(model_root),
        "visible_meshes":visible_meshes,"visible_triangles":triangles,"transparent_surfaces":transparent,
        "contacts":contacts,"curved_shoulders":bool(model_root.get_meta(GuardShoulderReview.FLAG,false)),
        "seated_damage":bool(model_root.get_meta("tarvoka_guard_damage_seated",false)),
        "framing":_guard_framing_evidence(),"boot_finish":_guard_boot_evidence(),"helmet_trim":_guard_trim_evidence(),"armor_finish":_guard_armor_evidence(),"pack_finish":_guard_pack_evidence(),"face_finish":_guard_face_evidence(),"lower_face_review":_guard_lower_face_evidence()}

func _guard_boot_evidence()->Dictionary:
    if not is_instance_valid(model_root) or not bool(model_root.get_meta(GuardBootFinish.FLAG,false)):
        return {}
    var helmet: MeshInstance3D=model_root.find_child(GuardBootFinish.HELMET,true,false) as MeshInstance3D
    if helmet==null or not helmet.material_override is StandardMaterial3D:
        return {}
    var material: StandardMaterial3D=helmet.material_override as StandardMaterial3D
    var soles: Array[Dictionary]=[]
    for side in [-1,1]:
        var sole: MeshInstance3D=model_root.find_child("V2_Suela_%d"%side,true,false) as MeshInstance3D
        if sole==null or not sole.mesh is ArrayMesh:
            return {}
        var bounds: AABB=sole.mesh.get_aabb()
        soles.append({"side":side,"triangles":int(sole.mesh.get_faces().size()/3),"bottom":bounds.position.y,"visible":sole.is_visible_in_tree()})
    return {"helmet_roughness":material.roughness,"helmet_metallic":material.metallic,
        "helmet_specular":material.metallic_specular,"soles":soles}

func _guard_trim_evidence()->Dictionary:
    if not is_instance_valid(model_root) or not bool(model_root.get_meta(GuardHelmetTrim.FLAG,false)):
        return {}
    var strip: MeshInstance3D=model_root.find_child("V3_IdentidadFrenteCascoMapa",true,false) as MeshInstance3D
    var legacy: MeshInstance3D=model_root.find_child("V2_FaccionCasco",true,false) as MeshInstance3D
    if strip==null or legacy==null or not strip.mesh is ArrayMesh:
        return {}
    return {"triangles":int(strip.mesh.get_faces().size()/3),"visible":strip.is_visible_in_tree(),
        "legacy_hidden":not legacy.visible,"same_material":strip.material_override==legacy.material_override,
        "opaque":strip.material_override is StandardMaterial3D and (strip.material_override as StandardMaterial3D).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED}

func _guard_armor_evidence()->Dictionary:
    if not is_instance_valid(model_root) or not bool(model_root.get_meta(GuardArmorFinish.FLAG,false)):
        return {}
    var parts: Array[Dictionary]=[]
    for side in [-1,1]:
        for key in ["Hombrera","V3_IdentidadRodillaMapa"]:
            var part: MeshInstance3D=model_root.find_child("%s_%d"%[key,side],true,false) as MeshInstance3D
            if part==null or not part.mesh is ArrayMesh or not part.material_override is StandardMaterial3D:
                return {}
            var material: StandardMaterial3D=part.material_override as StandardMaterial3D
            parts.append({"name":str(part.name),"triangles":int(part.mesh.get_faces().size()/3),"visible":part.is_visible_in_tree(),
                "opaque":material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and material.albedo_color.a>=0.999})
    return {"parts":parts}

func _guard_pack_evidence()->Dictionary:
    if not is_instance_valid(model_root) or not bool(model_root.get_meta(GuardPackFinish.FLAG,false)):
        return {}
    var panel: MeshInstance3D=model_root.find_child(GuardPackFinish.PANEL,true,false) as MeshInstance3D
    var clasp: MeshInstance3D=model_root.find_child(GuardPackFinish.CLASP,true,false) as MeshInstance3D
    var legacy: MeshInstance3D=model_root.find_child(GuardPackFinish.LEGACY,true,false) as MeshInstance3D
    if panel==null or clasp==null or legacy==null or not panel.mesh is ArrayMesh or not clasp.mesh is ArrayMesh:
        return {}
    return {"panel_triangles":int(panel.mesh.get_faces().size()/3),"clasp_triangles":int(clasp.mesh.get_faces().size()/3),
        "panel_visible":panel.is_visible_in_tree(),"clasp_visible":clasp.is_visible_in_tree(),
        "legacy_hidden":not legacy.visible,"same_material":panel.material_override==legacy.material_override,
        "opaque":GuardPackFinish._opaque(panel) and GuardPackFinish._opaque(clasp)}

func _guard_face_evidence()->Dictionary:
    if not is_instance_valid(model_root) or not bool(model_root.get_meta(GuardFaceFinish.FLAG,false)):
        return {}
    var parts: Array[Dictionary]=[]
    for label in [GuardFaceFinish.BROW,GuardFaceFinish.VISOR,GuardFaceFinish.EAR%-1,GuardFaceFinish.EAR%1]:
        var part: MeshInstance3D=model_root.find_child(label,true,false) as MeshInstance3D
        if part==null or not part.mesh is ArrayMesh or not part.material_override is StandardMaterial3D:
            return {}
        var material: StandardMaterial3D=part.material_override as StandardMaterial3D
        parts.append({"name":label,"triangles":int(part.mesh.get_faces().size()/3),"visible":part.is_visible_in_tree(),
            "opaque":material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and material.albedo_color.a>=0.999})
    return {"parts":parts}

func _guard_lower_face_evidence()->Dictionary:
    if _role!="line" or not is_instance_valid(model_root) or not model_root.has_meta(GuardJawReview.FLAG):
        return {}
    var parts: Array[Dictionary]=[]
    for label in [GuardJawReview.CHEEK%-1,GuardJawReview.CHEEK%1,GuardJawReview.CHIN]:
        var part: MeshInstance3D=model_root.find_child(label,true,false) as MeshInstance3D
        if part==null or not part.mesh is ArrayMesh or not part.material_override is StandardMaterial3D:
            return {}
        var material: StandardMaterial3D=part.material_override as StandardMaterial3D
        parts.append({"name":label,"triangles":int(part.mesh.get_faces().size()/3),"visible":part.is_visible_in_tree(),"opaque":material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and material.albedo_color.a>=0.999})
    return {"variant":"mask" if model_root.has_meta(GuardMaskReview.FLAG) else "jaw","parts":parts}

# Read-only browser pointer evidence, using real clipped native controls.
# Report only changes, at a bounded rate; never expose callable game actions.
func _guard_control_full_rect(control: Control)->Array[float]:
    if not is_instance_valid(control) or not control.is_visible_in_tree():
        return []
    var area: Rect2=get_viewport().get_visible_rect()
    if area.size.x<=0.0 or area.size.y<=0.0:
        return []
    var xform: Transform2D=control.get_global_transform_with_canvas()
    var box: Rect2=Rect2(xform*Vector2.ZERO,xform*control.size-xform*Vector2.ZERO).abs()
    var a: Vector2=(box.position-area.position)/area.size
    var b: Vector2=(box.end-area.position)/area.size
    return [a.x,a.y,b.x,b.y]

func _guard_web_controls_snapshot()->Dictionary:
    if _role!="line" or (category_picker!=null and category_picker.selected!=0) or not is_instance_valid(_guard_grip_panel):
        return {}
    var result: Dictionary={"role":"line","tab":studio_active_tab,"camera":_logistic_control_rect(studio_tab_camera),"buttons":{},"scroll":[],"scrollbar":{},"last_face_selection":_guard_face_click_receipt}
    var ancestor: Node=_guard_grip_panel.get_parent()
    while ancestor!=null:
        if ancestor is ScrollContainer:
            var scroll: ScrollContainer=ancestor as ScrollContainer
            result["scroll"]=_guard_control_full_rect(scroll)
            var bar: VScrollBar=scroll.get_v_scroll_bar()
            if is_instance_valid(bar) and bar.is_visible_in_tree():
                result["scrollbar"]={"rect":_guard_control_full_rect(bar),
                    "value":bar.value,"min":bar.min_value,"max":bar.max_value,"page":bar.page}
            break
        ancestor=ancestor.get_parent()
    for item in _guard_grip_panel.find_children("*","Button",true,false):
        var button: Button=item as Button
        var key: String=""
        match button.text:
            "Protección facial · revisión": key="protection"
            "Mandíbula · prueba": key="jaw"
            "Máscara · prueba": key="mask"
        if not key.is_empty():
            var font: Font=button.get_theme_font("font")
            var text_width: float=font.get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
            var padding: float=button.get_theme_stylebox("normal").get_minimum_size().x
            result["buttons"][key]={"visible":_logistic_control_rect(button),"full":_guard_control_full_rect(button),
                "label_fits":button.size.x>=text_width+padding}
    return result

func _guard_web_control_tick(delta: float)->void:
    if not OS.has_feature("web"):
        return
    if _role!="line" and _guard_control_last.is_empty():
        return
    _guard_control_clock+=maxf(0.0,delta)
    if _guard_control_clock<0.20:
        return
    _guard_control_clock=0.0
    var snapshot: Dictionary=_guard_web_controls_snapshot()
    var encoded: String=JSON.stringify(snapshot)
    if encoded!=_guard_control_last:
        JavaScriptBridge.eval("window.__tarvokaGuardControls="+encoded,true)
        _guard_control_last=encoded
    if snapshot.is_empty():
        _guard_control_last=""

func _guard_web_entry_report()->void:
    if not OS.has_feature("web"):
        return
    await get_tree().process_frame
    var evidence: Dictionary=_guard_entry_evidence()
    JavaScriptBridge.eval("window.__tarvokaGuardEntry="+JSON.stringify(evidence),true)

func _engineer_web_entry_report() -> void:
    await get_tree().process_frame
    if _role!="infantry_engineer" or model_root==null:
        return
    var visible_meshes: int=0
    var visible_triangles: int=0
    var transparent_meshes: Array[String]=[]
    for item in model_root.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        visible_meshes+=1
        visible_triangles+=int(part.mesh.get_faces().size()/3)
        for surface in range(part.mesh.get_surface_count()):
            var mat: Material=part.get_active_material(surface)
            if mat is StandardMaterial3D:
                var pbr: StandardMaterial3D=mat as StandardMaterial3D
                if pbr.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or pbr.albedo_color.a<0.999:
                    transparent_meshes.append(str(part.name))
    var evidence: Dictionary={"role":_role,"edition":_infantry_review_edition(),
        "visible_meshes":visible_meshes,"visible_triangles":visible_triangles,
        "transparent_meshes":transparent_meshes,"lod":infantry_review_lod,
        "faction":_faction,"damage_stage":InfantryV1.damage_stage(model_root),
        "optimized_accessory_saving":int(model_root.get_meta("tarvoka_engineer_lod8_accessory_optimized",0))}
    var accessory_faces: Dictionary={}
    for label in ["V2_OrejeraMoldeada","V7_PunteraBotaReforzada",
            "V7_ProteccionOido","V9_CubiertaAuricularPerfil"]:
        for side in [-1,1]:
            var name_key: String="%s_%d"%[label,side]
            var part: MeshInstance3D=model_root.find_child(name_key,true,false) as MeshInstance3D
            if part!=null and part.mesh!=null and part.is_visible_in_tree():
                accessory_faces[name_key]=int(part.mesh.get_faces().size()/3)
    evidence["accessory_triangles"]=accessory_faces
    # Certify the applied rig pass without changing the legacy A/B edition.
    var compact_hands: bool=bool(model_root.get_meta("tarvoka_engineer_compact_hands_v18",false))
    var compact_arms: bool=bool(model_root.get_meta("tarvoka_engineer_compact_arms_v19",false))
    evidence["engineer_compact_hands"]=compact_hands
    evidence["engineer_compact_arms"]=compact_arms
    evidence["engineer_art_revision"]="V19" if compact_arms and compact_hands else ("V18" if compact_hands else str(evidence["edition"]))
    JavaScriptBridge.eval("window.__tarvokaEngineerEntry="+JSON.stringify(evidence),true)

func _medic_service_motion()->Dictionary:
    if not is_instance_valid(model_root) or _role!="infantry_medic":
        return {"service_stance":false,"service_active":false,"service_lowered":false,"service_attention":false,"service_focused":false}
    var service_rig: Node3D=model_root.find_child("V6_EquipoServicioRig",true,false) as Node3D
    var service_gun: Node3D=model_root.find_child("ArmamentoRig",true,false) as Node3D
    var service_left: Node3D=model_root.find_child("V2_PalmaGuante_-1",true,false) as Node3D
    var service_right: Node3D=model_root.find_child("V2_PalmaGuante_1",true,false) as Node3D
    var service_stance: bool=bool(model_root.get_meta("tarvoka_medic_service_stance_v87",false)) and service_rig!=null and service_gun!=null and service_left!=null and service_right!=null and service_rig.get_parent()==service_gun.get_parent() and service_left.get_parent()==service_gun
    var service_lowered: bool=service_stance and service_rig.visible and service_right.get_parent()==service_rig and bool(model_root.get_meta("tarvoka_infantry_service_pose_v6",false)) and service_gun.basis.x.normalized().y< -0.63
    var medical_torso: Node3D=model_root.find_child("TorsoRig",true,false) as Node3D
    var medical_head: Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
    var medical_pouch: MeshInstance3D=model_root.find_child("V6_MedicalPouch",true,false) as MeshInstance3D
    var service_attention: bool=service_stance and bool(model_root.get_meta("tarvoka_medic_service_attention_v88",false)) and medical_torso!=null and medical_head!=null and medical_head.get_parent()==medical_torso and service_rig.get_parent()==medical_torso and medical_pouch!=null and medical_pouch.mesh!=null and medical_pouch.get_parent()==service_rig
    var service_focused: bool=false
    if service_attention and service_lowered and medical_pouch.is_visible_in_tree():
        var gaze_target: Vector3=(service_rig.transform*medical_pouch.position-medical_head.position).normalized()
        var previous_gaze: Vector3=-Basis.from_euler(Vector3(deg_to_rad(8.0),0,0)).z.normalized()
        var actual_gaze: Vector3=-medical_head.basis.z.normalized()
        service_focused=medical_torso.rotation_degrees.x< -5.0 and medical_head.rotation_degrees.x< -9.0 and medical_head.rotation_degrees.y< -5.0 and actual_gaze.dot(gaze_target)>previous_gaze.dot(gaze_target)+0.15
    var service_active: bool=service_stance and service_rig.visible and service_right.get_parent()==service_rig
    return {"service_stance":service_stance,"service_active":service_active,"service_lowered":service_lowered,"service_attention":service_attention,"service_focused":service_focused}

# Same exact ray test as the art fitter, but reuse one extracted triangle
# array per support and per report. Never retain a cache across reports:
# a detached, replaced or damaged mesh must still be detected immediately.
func _medic_probe_surface(faces: PackedVector3Array,origin: Vector3,direction: Vector3,axis: int,side: float)->float:
    var nearest: float=-INF
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.ray_intersects_triangle(origin,direction,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            nearest=maxf(nearest,side*(hit as Vector3)[axis])
    return nearest*side

# A real receipt for the new face: check geometry, support, seating and
# material on each actual part; metadata alone cannot promote the edition.
func _medic_face_report_v91()->Dictionary:
    var count: int=0
    var triangles: int=0
    var optics: int=0
    var head: Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
    var support_faces: Dictionary={}
    var support_bounds: Dictionary={}
    for label in MedicFaceReview.MEDIC_FACE_PARTS_V91:
        var part: MeshInstance3D=model_root.find_child(label,true,false) as MeshInstance3D
        if part==null or not part.mesh is ArrayMesh or part.get_parent()!=head or not part.is_visible_in_tree():
            continue
        var expected_support: String="V2_ProteccionBarbilla"
        if label.begins_with("V91_MedicEye_"):
            expected_support="V2_VisorOpacoPBR"
        elif label.begins_with("V91_MedicVent_"):
            expected_support="V91_MedicRespirator"
        elif label=="V91_MedicForeheadCross":
            expected_support="V2_CascoEsferoideCerrado"
        var support: MeshInstance3D=model_root.find_child(expected_support,true,false) as MeshInstance3D
        var vertices: PackedVector3Array=part.mesh.get_faces()
        if support==null or support.mesh==null or support.get_parent()!=head or not support.is_visible_in_tree() or str(part.get_meta("tarvoka_v91_support",""))!=expected_support or vertices.size()!=(144 if label=="V91_MedicForeheadCross" else 288):
            continue
        var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
        if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<0.999 or not part.has_meta(MedicFaceReview.STAGE_MATS):
            continue
        if not support_faces.has(expected_support):
            support_faces[expected_support]=support.mesh.get_faces()
            support_bounds[expected_support]=support.mesh.get_aabb()
        var faces: PackedVector3Array=support_faces[expected_support]
        var bounds: AABB=support_bounds[expected_support]
        var relative: Transform3D=support.transform.affine_inverse()*part.transform
        var samples: Dictionary={}
        var fit: bool=true
        var inward: bool=false
        var outward: bool=false
        var limit: float=float(part.get_meta("tarvoka_v91_depth_limit",0.0))+0.0003
        for vertex in vertices:
            var p: Vector3=relative*vertex
            var xy:=Vector2(p.x,p.y)
            if not samples.has(xy):
                samples[xy]=_medic_probe_surface(faces,Vector3(p.x,p.y,bounds.position.z-1.0),Vector3(0,0,1),2,-1.0)
            var delta: float=float(samples[xy])-p.z
            if not is_finite(delta) or absf(delta)>limit:
                fit=false
                break
            inward=inward or delta< -0.0008
            outward=outward or delta>0.0008
        if not fit or not inward or not outward:
            continue
        count+=1
        triangles+=vertices.size()/3
        if label.begins_with("V91_MedicEye_") or label.begins_with("V91_MedicVent_"):
            var stage: int=InfantryV1.damage_stage(model_root)
            if mat.emission_enabled==(stage<4) and mat.emission_energy_multiplier<=0.5:
                optics+=1
    return {"parts":count,"triangles":triangles,"optics":optics}

func _medic_ear_report_v92()->int:
    var count: int=0
    var head: Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
    for side in [-1,1]:
        var ring: MeshInstance3D=model_root.find_child("V92_MedicEarRing_%d"%side,true,false) as MeshInstance3D
        var ear: MeshInstance3D=model_root.find_child("V2_OrejeraMoldeada_%d"%side,true,false) as MeshInstance3D
        if ring==null or ear==null or ring.get_parent()!=head or ear.get_parent()!=head or not ring.is_visible_in_tree() or not ear.is_visible_in_tree() or not ring.mesh is ArrayMesh or ear.mesh==null:
            continue
        if str(ring.get_meta("tarvoka_v92_ear_support",""))!=str(ear.name) or int(ring.get_meta("tarvoka_v92_side",0))!=side:
            continue
        var vertices: PackedVector3Array=ring.mesh.get_faces()
        if vertices.size()!=576:
            continue
        var mat: StandardMaterial3D=ring.material_override as StandardMaterial3D
        if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<0.999 or not ring.has_meta(MedicFaceReview.STAGE_MATS) or mat.emission_enabled!=(InfantryV1.damage_stage(model_root)<4):
            continue
        var faces: PackedVector3Array=ear.mesh.get_faces()
        var bounds: AABB=ear.mesh.get_aabb()
        var outside: float=bounds.end.x+1.0 if side>0 else bounds.position.x-1.0
        var relative: Transform3D=ear.transform.affine_inverse()*ring.transform
        var samples: Dictionary={}
        var fit: bool=true
        var inner: bool=false
        var outer: bool=false
        for vertex in vertices:
            var p: Vector3=relative*vertex
            var yz:=Vector2(p.y,p.z)
            if not samples.has(yz):
                samples[yz]=_medic_probe_surface(faces,Vector3(outside,p.y,p.z),Vector3(-side,0,0),0,float(side))
            var delta: float=float(side)*(p.x-float(samples[yz]))
            if not is_finite(delta) or delta< -0.0033 or delta>0.0073:
                fit=false
                break
            inner=inner or delta< -0.001
            outer=outer or delta>0.001
        if fit and inner and outer:
            count+=1
    return count

func _medic_preview_report()->Dictionary:
    if _role!="infantry_medic" or not is_instance_valid(model_root) or (category_picker!=null and category_picker.selected!=0):
        return {}
    var visible: int=0
    var transparent: Array[String]=[]
    var pieces: int=0
    var curved: int=0
    var parts: Array[String]=["V64_MedicalCaseSeam_-1","V64_MedicalCaseSeam_1","V64_MedicalRollBand_-1","V64_MedicalRollBand_1","V6_MedicalBandage","V65_MedicalPouchClosure","V66_MedicHipFlap","V66_MedicHipLatch","V67_MedicHelmetPlus_-1","V67_MedicHelmetPlus_1"]
    for item in model_root.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh==null:
            continue
        if str(part.name) in parts and part.mesh is ArrayMesh:
            pieces+=1
            if str(part.name).begins_with("V67_MedicHelmetPlus_") and part.mesh.get_faces().size()==1440 and int(part.get_meta("tarvoka_v68_samples",0))>90:
                curved+=1
        if not part.is_visible_in_tree():
            continue
        visible+=1
        for surface in range(part.mesh.get_surface_count()):
            var material: Material=part.get_active_material(surface)
            if material is StandardMaterial3D:
                var pbr: StandardMaterial3D=material as StandardMaterial3D
                if pbr.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or pbr.albedo_color.a<0.999:
                    transparent.append(str(part.name))
    var guards: int=0
    var hardware: int=0
    for side in [-1,1]:
        var guard: MeshInstance3D=model_root.find_child("V69_ArmorForearm_%d"%side,true,false) as MeshInstance3D
        var arm: MeshInstance3D=model_root.find_child("V2_AntebrazoCerrado_%d"%side,true,false) as MeshInstance3D
        if guard!=null and arm!=null and guard.get_parent()==arm and guard.mesh is ArrayMesh:
            guards+=1
        var latch: MeshInstance3D=model_root.find_child("V70_MedicCaseLatch_%d"%side,true,false) as MeshInstance3D
        if latch!=null and latch.mesh is ArrayMesh and str(latch.get_meta("tarvoka_v42_surface",""))=="V4_KitMedicoVerde":
            hardware+=1
    var collar: MeshInstance3D=model_root.find_child("CuelloProtegido",true,false) as MeshInstance3D
    var protected: bool=collar!=null and collar.mesh is ArrayMesh and bool(collar.get_meta("tarvoka_v70_collar",false)) and collar.mesh.get_aabb().size.x>=0.40
    var lens: MeshInstance3D=model_root.find_child("V2_VisorOpacoPBR",true,false) as MeshInstance3D
    var panoramic: bool=false
    if lens!=null and lens.mesh!=null:
        var dimensions: Vector3=lens.mesh.get_aabb().size
        panoramic=dimensions.y>0.0 and dimensions.x/dimensions.y>3.5
    var isolated: bool=bool(model_root.get_meta(P06Models.MEDIC_STUDIO_PREVIEW,false))
    var actual_lod: int=int(model_root.get_meta("tarvoka_infantry_lod",0))
    var actual_finish: bool=bool(model_root.get_meta("tarvoka_infantry_sculpt_finish_v2",false))
    var valid: bool=pieces==10 and curved==2 and guards==2 and hardware==2 and protected and panoramic and isolated and actual_lod==13 and actual_finish
    var frame: MeshInstance3D=model_root.find_child("V71_MedicOpticsFrame",true,false) as MeshInstance3D
    var shell: MeshInstance3D=model_root.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
    var fitted: bool=frame!=null and lens!=null and shell!=null and frame.mesh is ArrayMesh and lens.mesh is ArrayMesh and frame.get_parent()==shell.get_parent() and lens.get_parent()==shell.get_parent() and bool(lens.get_meta("tarvoka_v71_conformal_optics",false))
    var sculpted_armor: int=0
    var chest: MeshInstance3D=model_root.find_child("V2_CorazaPectoralHermetica",true,false) as MeshInstance3D
    if chest!=null and chest.mesh is ArrayMesh and chest.has_meta("tarvoka_v72_original_bounds") and chest.mesh.get_faces().size()==1080:
        sculpted_armor+=1
    for side in [-1,1]:
        var shoulder: MeshInstance3D=model_root.find_child("Hombrera_%d"%side,true,false) as MeshInstance3D
        if shoulder!=null and shoulder.mesh is ArrayMesh and bool(shoulder.get_meta("tarvoka_v72_shoulder",false)) and shoulder.mesh.get_aabb().size.x>=0.319:
            sculpted_armor+=1
    var lower_armor: int=0
    for side in [-1,1]:
        for prefix in ["Rodillera","V16_ArmorShin","V2_BotaMoldeada"]:
            var piece: MeshInstance3D=model_root.find_child(prefix+"_%d"%side,true,false) as MeshInstance3D
            if piece!=null and piece.mesh is ArrayMesh and bool(piece.get_meta("tarvoka_v73_leg_finish",false)):
                lower_armor+=1
    var knee_caps: int=0
    for side in [-1,1]:
        var cap: MeshInstance3D=model_root.find_child("V74_MedicKneeCap_%d"%side,true,false) as MeshInstance3D
        var pad: MeshInstance3D=model_root.find_child("Rodillera_%d"%side,true,false) as MeshInstance3D
        if cap!=null and pad!=null and cap.mesh is ArrayMesh and cap.mesh.get_faces().size()==576 and cap.get_parent()==pad.get_parent() and bool(cap.get_meta("tarvoka_v74_knee_cap",false)):
            knee_caps+=1
    # Certify the actual studio-only physical meshes; never trust a
    # revision label or the tactical factory's unrelated source version.
    var harness: int=0
    var case_protection: int=0
    var shoulder_plates: int=0
    var shoulder_rims: int=0
    var sleeve_clearance: int=0
    var bag: MeshInstance3D=model_root.find_child("V4_KitMedicoVerde",true,false) as MeshInstance3D
    for side in [-1,1]:
        var strap: MeshInstance3D=model_root.find_child("V9_MedicalHarness" if side<0 else "V75_MedicHarnessRight",true,false) as MeshInstance3D
        var buckle: MeshInstance3D=model_root.find_child("V75_MedicHarnessBuckle_%d"%side,true,false) as MeshInstance3D
        if strap!=null and strap.mesh is ArrayMesh and str(strap.get_meta("tarvoka_v75_surface",""))=="V2_CorazaPectoralHermetica":
            harness+=1
            if buckle!=null and buckle.mesh is ArrayMesh and str(buckle.get_meta("tarvoka_v42_surface",""))==str(strap.name):
                harness+=1
        var rail: MeshInstance3D=model_root.find_child("V76_MedicCaseRail_%d"%side,true,false) as MeshInstance3D
        var seam: MeshInstance3D=model_root.find_child("V64_MedicalCaseSeam_%d"%side,true,false) as MeshInstance3D
        if bag!=null and rail!=null and rail.mesh is ArrayMesh and rail.get_parent()==bag and rail.mesh.get_faces().size()==384:
            case_protection+=1
        if bag!=null and seam!=null and seam.get_parent()==bag and bool(seam.get_meta("tarvoka_v76_contrast_seam",false)):
            case_protection+=1
        var shoulder: MeshInstance3D=model_root.find_child("Hombrera_%d"%side,true,false) as MeshInstance3D
        for face in [-1,1]:
            var plate: MeshInstance3D=model_root.find_child("V77_ArmorShoulder_%d_%d"%[side,face],true,false) as MeshInstance3D
            if shoulder!=null and plate!=null and plate.mesh is ArrayMesh and plate.get_parent()==shoulder and plate.mesh.get_faces().size()==576 and int(plate.get_meta("tarvoka_v77_samples",0))>30:
                shoulder_plates+=1
                if bool(plate.get_meta("tarvoka_v78_rim",false)) and int(plate.get_meta("tarvoka_v77_samples",0))==49:
                    shoulder_rims+=1
                    if bool(plate.get_meta("tarvoka_v79_envelope",false)) and (int(plate.get_meta("tarvoka_v79_sleeve_samples",0))>0)==(face>0):
                        sleeve_clearance+=1
    var tucked_sleeves: int=0
    for side in [-1,1]:
        var sleeve: MeshInstance3D=model_root.find_child("V2_MangaCerrada_%d"%side,true,false) as MeshInstance3D
        var sleeve_shoulder: MeshInstance3D=model_root.find_child("Hombrera_%d"%side,true,false) as MeshInstance3D
        if sleeve!=null and sleeve_shoulder!=null and sleeve.mesh is ArrayMesh and sleeve.mesh.get_faces().size()==960 and sleeve.get_parent()==sleeve_shoulder.get_parent() and bool(sleeve.get_meta("tarvoka_v80_tucked_sleeve",false)):
            tucked_sleeves+=1
    var continuous_seams: int=0
    for side in [-1,1]:
        var medical_seam: MeshInstance3D=model_root.find_child("V64_MedicalCaseSeam_%d"%side,true,false) as MeshInstance3D
        if bag!=null and medical_seam!=null and medical_seam.get_parent()==bag and medical_seam.is_visible_in_tree() and medical_seam.mesh is ArrayMesh and medical_seam.mesh.get_faces().size()==288 and int(medical_seam.get_meta("tarvoka_v64_surface_samples",0))==34 and bool(medical_seam.get_meta("tarvoka_v81_continuous_seam",false)):
            continuous_seams+=1
    var dorsal_badge: int=0
    var dorsal: MeshInstance3D=model_root.find_child("V2_FaccionMochilaDorsal",true,false) as MeshInstance3D
    var backpack: MeshInstance3D=model_root.find_child("V2_MochilaOrganica",true,false) as MeshInstance3D
    if dorsal!=null and backpack!=null and dorsal.get_parent()==backpack.get_parent() and dorsal.is_visible_in_tree() and dorsal.mesh is ArrayMesh and dorsal.mesh.get_faces().size()==144 and int(dorsal.get_meta("tarvoka_v82_dorsal_samples",0))==25 and bool(dorsal.get_meta("tarvoka_medic_dorsal_badge_v82",false)):
        dorsal_badge=1
    var pack_closure: int=0
    var medical_closure: MeshInstance3D=model_root.find_child("V2_CierreMochila",true,false) as MeshInstance3D
    if medical_closure!=null and backpack!=null and medical_closure.get_parent()==backpack.get_parent() and medical_closure.is_visible_in_tree() and medical_closure.mesh is ArrayMesh and medical_closure.mesh.get_faces().size()==576 and int(medical_closure.get_meta("tarvoka_v83_closure_samples",0))>=48 and bool(medical_closure.get_meta("tarvoka_medic_pack_closure_v83",false)):
        pack_closure=1
    var waist_bevel: int=0
    var medical_waist: MeshInstance3D=model_root.find_child("V4_BotiquinCintura",true,false) as MeshInstance3D
    for relief_name in ["V66_MedicHipFlap","V66_MedicHipLatch"]:
        var waist_relief: MeshInstance3D=model_root.find_child(relief_name,true,false) as MeshInstance3D
        if medical_waist!=null and waist_relief!=null and waist_relief.get_parent()==medical_waist and waist_relief.is_visible_in_tree() and waist_relief.mesh is ArrayMesh and waist_relief.mesh.get_faces().size()==288 and int(waist_relief.get_meta("tarvoka_v66_samples",0))==34 and bool(waist_relief.get_meta("tarvoka_v84_waist_bevel",false)):
            waist_bevel+=1
    var strap_identifiers: int=0
    for side in [-1,1]:
        var tag: MeshInstance3D=model_root.find_child("V2_FaccionCincha_%d"%side,true,false) as MeshInstance3D
        var strap: MeshInstance3D=model_root.find_child("V2_CinchaPortaequipo_%d"%side,true,false) as MeshInstance3D
        if tag!=null and strap!=null and tag.get_parent()==strap.get_parent() and tag.is_visible_in_tree() and tag.mesh is ArrayMesh and tag.mesh.get_faces().size()==36 and str(tag.get_meta("tarvoka_v85_strap_surface",""))==str(strap.name) and bool(tag.get_meta("tarvoka_medic_strap_identifiers_v85",false)):
            strap_identifiers+=1
    var front_plates: int=0
    var front_specs: Array[Dictionary]=[
        {"part":"V2_FaccionPechoArticulada","shell":"V2_CorazaPectoralHermetica","vertices":144},
        {"part":"V4_InsigniaMedicaFaccion","shell":"V2_FaccionPechoArticulada","vertices":36},
        {"part":"V44_MedicalBacking","shell":"V4_InsigniaMedicaFaccion","vertices":384}]
    for spec in front_specs:
        var front_part: MeshInstance3D=model_root.find_child(str(spec["part"]),true,false) as MeshInstance3D
        var front_shell: MeshInstance3D=model_root.find_child(str(spec["shell"]),true,false) as MeshInstance3D
        if front_part!=null and front_shell!=null and front_part.get_parent()==front_shell.get_parent() and front_part.is_visible_in_tree() and front_part.mesh is ArrayMesh and front_part.mesh.get_faces().size()==int(spec["vertices"]) and bool(front_part.get_meta("tarvoka_medic_front_plates_v86",false)) and str(front_part.get_meta("tarvoka_v86_front_surface",""))==str(front_shell.name):
            front_plates+=1
    var motion: Dictionary=_medic_service_motion()
    var service_stance: bool=bool(motion["service_stance"])
    var service_lowered: bool=bool(motion["service_lowered"])
    var service_attention: bool=bool(motion["service_attention"])
    var service_focused: bool=bool(motion["service_focused"])
    var face: Dictionary=_medic_face_report_v91()
    var face_parts: int=int(face["parts"])
    var face_triangles: int=int(face["triangles"])
    var face_optics: int=int(face["optics"])
    var ear_rings: int=_medic_ear_report_v92()
    var legacy_clearance: int=0
    var medical_head: Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
    for label in MedicFaceReview.MEDIC_LEGACY_HEAD_V93:
        var old_part: MeshInstance3D=model_root.find_child(label,true,false) as MeshInstance3D
        if old_part!=null and old_part.mesh!=null and old_part.get_parent()==medical_head and not old_part.visible and bool(old_part.get_meta("tarvoka_medic_legacy_head_hidden_v93",false)):
            legacy_clearance+=1
    var jaw: MeshInstance3D=model_root.find_child("V2_ProteccionBarbilla",true,false) as MeshInstance3D
    var jaw_integrated: bool=jaw!=null and jaw.mesh is ArrayMesh and jaw.is_visible_in_tree() and bool(jaw.get_meta("tarvoka_medic_jaw_v92",false)) and is_equal_approx(jaw.mesh.get_aabb().end.y,0.222)
    var smooth_helmet: bool=shell!=null and shell.mesh is ArrayMesh and shell.is_visible_in_tree() and shell.mesh.get_faces().size()==1344
    var revision: String="unverified"
    if valid and fitted and sculpted_armor==3 and lower_armor==6 and knee_caps==2:
        revision="V74"
        if harness==4 and int(model_root.get_meta("tarvoka_medic_harness_v75",0))==4:
            revision="V75"
        if revision=="V75" and case_protection==4 and int(model_root.get_meta("tarvoka_medic_case_protection_v76",0))==4:
            revision="V76"
        if revision=="V76" and shoulder_plates==4 and int(model_root.get_meta("tarvoka_medic_shoulders_v77",0))==4:
            revision="V77"
        if revision=="V77" and shoulder_rims==4 and int(model_root.get_meta("tarvoka_medic_shoulders_v78",0))==4:
            revision="V78"
        if revision=="V78" and sleeve_clearance==4 and int(model_root.get_meta("tarvoka_medic_shoulders_v79",0))==4:
            revision="V79"
        if revision=="V79" and tucked_sleeves==2 and int(model_root.get_meta("tarvoka_medic_tucked_sleeves_v80",0))==2:
            revision="V80"
        if revision=="V80" and continuous_seams==2 and int(model_root.get_meta("tarvoka_medic_continuous_seams_v81",0))==2:
            revision="V81"
        if revision=="V81" and dorsal_badge==1 and int(model_root.get_meta("tarvoka_medic_dorsal_badge_v82",0))==1:
            revision="V82"
        if revision=="V82" and pack_closure==1 and int(model_root.get_meta("tarvoka_medic_pack_closure_v83",0))==1:
            revision="V83"
        if revision=="V83" and waist_bevel==2 and int(model_root.get_meta("tarvoka_medic_waist_bevel_v84",0))==2:
            revision="V84"
        if revision=="V84" and strap_identifiers==2 and int(model_root.get_meta("tarvoka_medic_strap_identifiers_v85",0))==2:
            revision="V85"
        if revision=="V85" and front_plates==3 and int(model_root.get_meta("tarvoka_medic_front_plates_v86",0))==3:
            revision="V86"
        if revision=="V86" and service_stance:
            revision="V87"
        if revision=="V87" and service_attention:
            revision="V88"
        if revision=="V88" and collar!=null and collar.mesh!=null and bool(collar.get_meta("tarvoka_medic_collar_seated_v89",false)) and absf(collar.mesh.get_aabb().position.y+0.16)<0.0001 and bool(model_root.get_meta(MedicFaceReview.MEDIC_WAIST_PIVOT_V90,false)) and int(model_root.get_meta(MedicFaceReview.MEDIC_FACE_V91,0))==8 and face_parts==8 and face_triangles==720 and face_optics==4:
            revision="V91"
        if revision=="V91" and jaw_integrated and smooth_helmet and ear_rings==2 and int(model_root.get_meta(MedicFaceReview.MEDIC_FACE_V92,0))==2:
            revision="V92"
        if revision=="V92" and legacy_clearance==3 and int(model_root.get_meta(MedicFaceReview.MEDIC_LEGACY_CLEARANCE_V93,0))==3:
            revision="V93"
    elif actual_lod in [8,13] and not actual_finish and not isolated and InfantryV1.has_model(model_root):
        revision="V1"
    elif isolated and actual_finish and actual_lod==8 and pieces==0 and guards==0 and hardware==0 and harness==0 and case_protection==0 and shoulder_plates==0 and shoulder_rims==0 and sleeve_clearance==0 and tucked_sleeves==0 and continuous_seams==0 and dorsal_badge==0 and pack_closure==0 and waist_bevel==0 and strap_identifiers==0 and front_plates==0 and not service_stance and not service_lowered and not service_attention and not service_focused and face_parts==0 and ear_rings==0 and legacy_clearance==0 and not jaw_integrated and not smooth_helmet:
        revision="V2-LOD8"
    return {"role":_role,"revision":revision,"face_parts":face_parts,"face_triangles":face_triangles,"face_optics":face_optics,"ear_rings":ear_rings,"legacy_clearance":legacy_clearance,"jaw_integrated":jaw_integrated,"smooth_helmet":smooth_helmet,
        "forearm_parts":guards,"case_hardware":hardware,"protected_collar":protected,"panoramic_lens":panoramic,"fitted_optics":fitted,"sculpted_armor":sculpted_armor,"lower_armor":lower_armor,"knee_caps":knee_caps,"load_harness":harness,"case_protection":case_protection,"shoulder_plates":shoulder_plates,"shoulder_rims":shoulder_rims,"sleeve_clearance":sleeve_clearance,"tucked_sleeves":tucked_sleeves,"continuous_seams":continuous_seams,"dorsal_badge":dorsal_badge,"pack_closure":pack_closure,"waist_bevel":waist_bevel,"strap_identifiers":strap_identifiers,"front_plates":front_plates,"service_stance":service_stance,"service_active":bool(motion["service_active"]),"service_lowered":service_lowered,"service_attention":service_attention,"service_focused":service_focused,"framing":_medic_framing_evidence(),
        "review_only":isolated,"pieces":pieces,"curved_helmet_parts":curved,"visible_meshes":visible,"transparent_meshes":transparent,
        "native_viewport":model_root.get_parent()==preview,"lod":actual_lod,"faction":_faction,"damage":InfantryV1.damage_stage(model_root)}

# Read-only evidence from the real sniper mesh tree, not a URL or label.
# Read-only evidence from the live native viewport. No second viewer or
# metadata-only screenshot certification. A non-logistic role clears it.
# Read-only QA geometry: browser input must click the actual Godot controls,
# never call a model-changing command through JavaScript.
func _logistic_control_rect(button: Button)->Array[float]:
    if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
        return []
    var viewport_rect: Rect2=get_viewport().get_visible_rect()
    if viewport_rect.size.x<=0.0 or viewport_rect.size.y<=0.0:
        return []
    var transform: Transform2D=button.get_global_transform_with_canvas()
    var visible_rect: Rect2=Rect2(transform*Vector2.ZERO,transform*button.size-transform*Vector2.ZERO).abs()
    visible_rect=visible_rect.intersection(viewport_rect)
    var ancestor: Node=button.get_parent()
    while ancestor!=null:
        if ancestor is Control:
            var control: Control=ancestor as Control
            if control.clip_contents or control is ScrollContainer:
                var clipping_transform: Transform2D=control.get_global_transform_with_canvas()
                var clip: Rect2=Rect2(clipping_transform*Vector2.ZERO,clipping_transform*control.size-clipping_transform*Vector2.ZERO).abs()
                visible_rect=visible_rect.intersection(clip)
        ancestor=ancestor.get_parent()
    if not visible_rect.has_area():
        return []
    var start: Vector2=(visible_rect.position-viewport_rect.position)/viewport_rect.size
    var end: Vector2=(visible_rect.end-viewport_rect.position)/viewport_rect.size
    return [start.x,start.y,end.x,end.y]

func _logistic_review_controls()->Dictionary:
    var result: Dictionary={"tab":studio_active_tab,"camera":_logistic_control_rect(studio_tab_camera),"baseline":[],"candidate":[]}
    if is_instance_valid(_logistic_v95_panel):
        for item in _logistic_v95_panel.find_children("*","Button",true,false):
            var button: Button=item as Button
            if button.text=="V94.5 · actual":
                result["baseline"]=_logistic_control_rect(button)
            elif button.text=="V95 · revisión":
                result["candidate"]=_logistic_control_rect(button)
    return result

func _logistic_preview_report()->Dictionary:
    if _role!="infantry_logistic" or not is_instance_valid(model_root) or not is_instance_valid(preview) or not is_instance_valid(camera) or (category_picker!=null and category_picker.selected!=0):
        return {}
    var lod: int=int(model_root.get_meta("tarvoka_infantry_lod",0))
    var fitted: bool=LogisticPackReview.logistic_pack_visible_v94(model_root)
    var badge: MeshInstance3D=model_root.find_child("V4_EtiquetaLogistica",true,false) as MeshInstance3D
    var badge_mat: StandardMaterial3D=badge.material_override as StandardMaterial3D if badge!=null else null
    var exact_paint: bool=fitted and badge_mat!=null and badge_mat.albedo_color.is_equal_approx(P06Models.faction_paint_color(_faction))
    var count: int=0
    var triangles: int=0
    var transparent: Array[String]=[]
    var visible: int=0
    var pack: MeshInstance3D=model_root.find_child("V4_BolsaSuministros",true,false) as MeshInstance3D
    for node in model_root.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        visible+=1
        for surface in range(part.mesh.get_surface_count()):
            var mat: StandardMaterial3D=part.get_active_material(surface) as StandardMaterial3D
            if mat!=null and (mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<0.999):
                transparent.append(str(part.name))
        if fitted and str(part.name) in LogisticPackReview.LOGISTIC_PACK_NAMES_V94:
            count+=1
            triangles+=int(part.mesh.surface_get_array_len(0)/3)
    var holder: Array[float]=[]
    if is_instance_valid(model_holder):
        var root_rect: Rect2=get_viewport().get_visible_rect()
        if root_rect.size.x>0 and root_rect.size.y>0:
            var xf: Transform2D=model_holder.get_global_transform_with_canvas()
            var first: Vector2=(xf*Vector2.ZERO-root_rect.position)/root_rect.size
            var last: Vector2=(xf*model_holder.size-root_rect.position)/root_rect.size
            holder=[first.x,first.y,last.x,last.y]
    var rear: float=0.0
    var box: Array[float]=[]
    if is_instance_valid(pack) and preview.size.x>0 and preview.size.y>0:
        rear=pack.global_transform.basis.z.normalized().dot(camera.global_transform.basis.z.normalized())
        var low:=Vector2(INF,INF)
        var high:=Vector2(-INF,-INF)
        for i in range(8):
            var p: Vector2=camera.unproject_position(pack.global_transform*pack.get_aabb().get_endpoint(i))/Vector2(preview.size)
            low=low.min(p)
            high=high.max(p)
        box=[low.x,low.y,high.x,high.y]
    var report: Dictionary={"role":_role,"revision":_infantry_review_edition(),"lod":lod,"faction":_faction,
        "review_only":bool(model_root.get_meta(P06Models.LOGISTIC_STUDIO_PREVIEW,false)),
        "native_viewport":model_root.get_parent()==preview,"physical_pack":fitted,"faction_paint_valid":exact_paint,
        "pack_parts":count,"pack_triangles":triangles,"visible_meshes":visible,"transparent_meshes":transparent,
        "rear_alignment":rear,"pack_rect":box,"holder_normalized":holder,
        "viewport_width":preview.size.x,"viewport_height":preview.size.y,"framing":_logistic_framing_evidence(),
        "review_controls":_logistic_review_controls(),
        "model_instance_id":str(model_root.get_instance_id())}
    if model_root.has_meta(LogisticCanteenReview.LOGISTIC_CANTEEN_V95):
        var bottles: Array[Dictionary]=[]
        for side in [-1,1]:
            var part: MeshInstance3D=model_root.find_child("V4_CantimploraSuministro_%d"%side,true,false) as MeshInstance3D
            if part==null or not part.mesh is ArrayMesh or not part.is_visible_in_tree():
                continue
            var low:=Vector2(INF,INF)
            var high:=Vector2(-INF,-INF)
            for i in range(8):
                var p: Vector2=camera.unproject_position(part.global_transform*part.get_aabb().get_endpoint(i))/Vector2(preview.size)
                low=low.min(p)
                high=high.max(p)
            bottles.append({"side":side,"triangles":int(part.mesh.surface_get_array_len(0)/3),"rect":[low.x,low.y,high.x,high.y]})
        report["physical_canteens"]=LogisticCanteenReview.candidate_visible(model_root)
        report["canteens"]=bottles
        report["damage_stage"]=InfantryV1.damage_stage(model_root)
    return report

# Bind logistic inspection callbacks to the model that started them.
# Paused tweens are valid even when is_running() is false.
func _logistic_cancel_motion()->void:
    _medic_cancel_spin()
    if _infantry_tween!=null and _infantry_tween.is_valid():
        _infantry_tween.kill()
    _infantry_tween=null

func _logistic_motion_owned(art: Node3D)->bool:
    return _role=="infantry_logistic" and is_instance_valid(art) and art==model_root and category_picker!=null and category_picker.selected==0

func _logistic_spin_tick(angle: float,art: Node3D)->void:
    if _logistic_motion_owned(art):
        _infantry_review_spin_tick(angle)

func _logistic_spin_done(art: Node3D)->void:
    if _logistic_motion_owned(art):
        infantry_360_tween=null
        _update_camera()
        _medic_web_entry_report.call_deferred()

func _logistic_pose_tick(t: float,kind: String,art: Node3D)->void:
    if _logistic_motion_owned(art):
        P06Models.pose_model("infantry_logistic",art,kind,t,Vector2i(0,-1))
        _sfx_preview_tick(t)

func _logistic_motion_done(art: Node3D)->void:
    if _logistic_motion_owned(art):
        _infantry_tween=null
        P06Models.pose_model("infantry_logistic",art,"idle",0.0,Vector2i(0,-1))
        _update_camera()
        _medic_web_entry_report.call_deferred()

func _logistic_entry_rear()->bool:
    if _role!="infantry_logistic" or not is_instance_valid(model_root) or not is_instance_valid(camera):
        return false
    var eye: Vector3=camera.global_position-model_root.global_position
    _infantry_review_look(rad_to_deg(atan2(eye.x,eye.z)),"espalda")
    return true

func _sniper_preview_report()->Dictionary:
    if _role!="infantry_sniper" or not is_instance_valid(model_root) or (category_picker!=null and category_picker.selected!=0):
        return {}
    var crown: MeshInstance3D=model_root.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
    var lens: MeshInstance3D=model_root.find_child("V2_VisorOpacoPBR",true,false) as MeshInstance3D
    var frame: MeshInstance3D=model_root.find_child("V95_SniperOpticsFrame",true,false) as MeshInstance3D
    var crown_vertices: int=0
    if crown!=null and crown.mesh is ArrayMesh and crown.is_visible_in_tree():
        crown_vertices=crown.mesh.get_faces().size()
    var optics: bool=lens!=null and lens.mesh!=null and lens.is_visible_in_tree() and frame!=null and frame.mesh is ArrayMesh and frame.is_visible_in_tree()
    var lod: int=int(model_root.get_meta("tarvoka_infantry_lod",0))
    var isolated: bool=bool(model_root.get_meta("tarvoka_sniper_studio_preview_v97",false))
    var rounded: bool=bool(model_root.get_meta("tarvoka_sniper_rounded_crown_v97",false))
    var visible: int=0
    var transparent: Array[String]=[]
    for item in model_root.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        visible+=1
        for surface in range(part.mesh.get_surface_count()):
            var mat: Material=part.get_active_material(surface)
            if mat is StandardMaterial3D:
                var pbr: StandardMaterial3D=mat as StandardMaterial3D
                if pbr.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or pbr.albedo_color.a<0.999:
                    transparent.append(str(part.name))
    var holder: Array[float]=[]
    if is_instance_valid(model_holder):
        var rect: Rect2=get_viewport().get_visible_rect()
        if rect.size.x>0.0 and rect.size.y>0.0:
            var transform_2d: Transform2D=model_holder.get_global_transform_with_canvas()
            var first: Vector2=(transform_2d*Vector2.ZERO-rect.position)/rect.size
            var last: Vector2=(transform_2d*model_holder.size-rect.position)/rect.size
            holder=[first.x,first.y,last.x,last.y]
    var verified: bool=isolated and rounded and lod==13 and crown_vertices==2112 and optics
    return {"role":_role,"revision":"V97-review" if verified else "unverified","review_only":isolated,
        "lod":lod,"crown_vertices":crown_vertices,"optics":optics,"visible_meshes":visible,
        "transparent_meshes":transparent,"native_viewport":model_root.get_parent()==preview,
        "holder_normalized":holder,"framing":_sniper_framing_evidence()}

func _medic_web_entry_report()->void:
    if not OS.has_feature("web"):
        return
    await get_tree().process_frame
    var report: Dictionary=_medic_preview_report()
    # A stale medical receipt must never survive selecting a different model,
    # a building, the historical V1, or the tactical LOD8.
    JavaScriptBridge.eval("window.__tarvokaMedicEntry="+JSON.stringify(report),true)
    JavaScriptBridge.eval("window.__tarvokaLogisticEntry="+JSON.stringify(_logistic_preview_report()),true)
    JavaScriptBridge.eval("window.__tarvokaSniperEntry="+JSON.stringify(_sniper_preview_report()),true)

func _studio_role_from_link_key(value:String) -> String:
    # Fixed allowlist: URL text never controls a scene or resource path.
    match value.strip_edges().to_lower():
        "g16", "logistics_mobile", "logistica", "logistica_6x6":
            return "logistics_mobile"
        "a01", "uav_recon", "dron_recon":
            return "uav_recon"
        "a02", "fpv":
            return "fpv"
        "a06", "transport_heli", "helicoptero_transporte":
            return "transport_heli"
        "a07", "fighter", "caza":
            return "fighter"
        "a08", "bomber", "bombardero":
            return "bomber"
        "m02", "missile_boat", "lancha_misilera":
            return "missile_boat"
        "a03","loitering","municion_merodeadora":
            return "loitering"
        "a04","ucav","dron_combate":
            return "ucav"
        "m06", "submarine", "submarino":
            return "submarine"
        "g01", "guardia", "line", "infanteria", "infantería":
            return "line"
        "comando", "fs24", "fs-24", "infantry_commando":
            return "infantry_commando"
        "francotirador", "sniper", "infantry_sniper":
            return "infantry_sniper"
        "g05", "ingeniero", "infantry_engineer":
            return "infantry_engineer"
        # Preserve the existing 'logistica' link for the G16 vehicle.
        "logistico", "logístico", "infantry_logistic":
            return "infantry_logistic"
        "medico", "médico", "infantry_medic":
            return "infantry_medic"
        _:
            return "apc"

func _studio_web_entry_role() -> String:
    if not OS.has_feature("web"):
        return "apc"
    # Only a static expression runs in the browser: no untrusted JS eval.
    var link_key:Variant=JavaScriptBridge.eval(
        "new URLSearchParams(window.location.search).get('unidad') || ''",
        true)
    return _studio_role_from_link_key(str(link_key))

# The optional view key is a fixed allowlist, never a path or code.
# It reuses the active native camera and the normal inspection controls.
func _studio_apply_guard_entry(value: String)->bool:
    match value.strip_edges().to_lower():
        "agarre":
            return _guard_grip_compare(true)
        "acabado":
            return _guard_grip_compare(true,true)
        "detalle":
            return _guard_grip_compare(true,true,true)
        "insignia":
            return _guard_grip_compare(true,true,true,true)
        "armadura":
            return _guard_grip_compare(true,true,true,true,true)
        "proteccion":
            return _guard_grip_compare(true,true,true,true,true,true)
        _:
            return false

func _studio_apply_medical_entry_view(value: String)->bool:
    if _role!="infantry_medic" or not is_instance_valid(model_root) or (category_picker!=null and category_picker.selected!=0):
        return false
    if value.strip_edges().to_lower() not in ["casco","cara","helmet"]:
        return false
    _zoom=1.0
    _studio_select_tab(1)
    _infantry_review_focus(true)
    _infantry_review_look(180.0,"casco frontal")
    _medic_web_entry_report.call_deferred()
    return true

func _install_unified_studio_navigation() -> void:
    var column: VBoxContainer=role_picker.get_parent() as VBoxContainer
    if column==null:
        return
    # One real selector: move existing connected controls, never create
    # parallel selectors that can disagree about the active native model.
    studio_selector_panel=VBoxContainer.new()
    studio_selector_panel.name="Estudio3D_SelectorPrincipal"
    studio_selector_panel.add_theme_constant_override("separation",7)
    column.add_child(studio_selector_panel)
    column.move_child(studio_selector_panel,0)
    studio_quick_title=_title(studio_selector_panel,"TARVOKA · ESTUDIO 3D",18)
    studio_quick_title.add_theme_color_override("font_color",Color("#E7BE70"))
    studio_overview_label=_title(studio_selector_panel,"Selecciona un modelo para inspeccionar.",12)
    studio_overview_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    # Keep the actual role picker parent unchanged. Existing camera,
    # responsive and animation functions depend on its original VBox.
    if category_picker!=null:
        column.move_child(category_picker,1)
    column.move_child(role_picker,2)
    column.move_child(faction_picker,3)
    role_picker.clip_text=true
    role_picker.custom_minimum_size.x=0
    if building_picker!=null:
        building_picker.clip_text=true
    # Compact, predictable sidebar width in Android landscape as well as PC.
    var frame: BoxContainer=model_holder.get_parent() as BoxContainer
    if frame!=null and frame.get_child_count()>1:
        var sidebar: Control=frame.get_child(1) as Control
        if sidebar!=null:
            sidebar.custom_minimum_size.x=306.0

    studio_quick_panel=VBoxContainer.new()
    studio_quick_panel.name="Estudio3D_MenuUnificado"
    studio_quick_panel.add_theme_constant_override("separation",7)
    column.add_child(studio_quick_panel)
    column.move_child(studio_quick_panel,4)
    var tabs:=HBoxContainer.new()
    tabs.add_theme_constant_override("separation",5)
    studio_quick_panel.add_child(tabs)
    studio_tab_animations=_button(tabs,"Animar",func(): _studio_select_tab(0))
    studio_tab_camera=_button(tabs,"Cámara",func(): _studio_select_tab(1))
    studio_tab_technical=_button(tabs,"Detalles",func(): _studio_select_tab(2))
    for button in [studio_tab_animations,studio_tab_camera,studio_tab_technical]:
        button.custom_minimum_size.x=0
        button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        button.clip_text=true

    studio_animation_panel=VBoxContainer.new()
    studio_animation_panel.name="Estudio3D_TodasLasAnimaciones"
    studio_animation_panel.add_theme_constant_override("separation",6)
    studio_quick_panel.add_child(studio_animation_panel)
    studio_animation_message=_title(studio_animation_panel,
        "Animaciones disponibles del modelo seleccionado",12)
    studio_animation_message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _studio_sfx_readout=_title(studio_animation_panel,"SFX · sin reproducción del banco",11)
    _studio_sfx_readout.name="Estudio3D_SFX_Actividad"
    _studio_sfx_readout.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    if is_instance_valid(_studio_sfx_player):
        _studio_sfx_player.connect("cue_started",_studio_sfx_on_started)
    visibility_changed.connect(_studio_sfx_visibility_changed)
    studio_animation_inventory=VBoxContainer.new()
    studio_animation_inventory.name="CatalogoCompletoDeAnimaciones"
    studio_animation_inventory.add_theme_constant_override("separation",5)
    studio_animation_panel.add_child(studio_animation_inventory)
    studio_camera_panel=VBoxContainer.new()
    studio_camera_panel.add_theme_constant_override("separation",6)
    studio_quick_panel.add_child(studio_camera_panel)
    # Use compact words rather than unsupported curved-arrow glyphs in WebGL.
    _add_paired(studio_camera_panel,"Izq. 45°",func(): _rotate(-45.0),
        "Der. 45°",func(): _rotate(45.0))
    _add_paired(studio_camera_panel,"Alejar",func(): _change_zoom(-1),
        "Acercar",func(): _change_zoom(1))
    _button(studio_camera_panel,"Restablecer cámara",_studio_review_reset_camera)
    fighter_360_panel=VBoxContainer.new()
    fighter_360_panel.name="A07_InspeccionNativa360"
    fighter_360_panel.add_theme_constant_override("separation",6)
    studio_camera_panel.add_child(fighter_360_panel)
    _title(fighter_360_panel,"A07 · INSPECCIÓN FÍSICA",13)
    _add_paired(fighter_360_panel,"LOD13 · detalle",func(): _fighter_preview_lod(13),
        "LOD8 · Android",func(): _fighter_preview_lod(8))
    _button(fighter_360_panel,"LOD6 · flota móvil",func(): _fighter_preview_lod(6))
    fighter_lod_readout=Label.new()
    fighter_lod_readout.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    fighter_360_panel.add_child(fighter_lod_readout)
    _add_paired(fighter_360_panel,"Frente",func(): _fighter_review_look("front"),
        "Trasera",func(): _fighter_review_look("rear"))
    _add_paired(fighter_360_panel,"Lateral izquierdo",func(): _fighter_review_look("left"),
        "Lateral derecho",func(): _fighter_review_look("right"))
    _add_paired(fighter_360_panel,"Superior",func(): _fighter_review_look("top"),
        "Inferior",func(): _fighter_review_look("bottom"))
    _add_paired(fighter_360_panel,"Cabina",func(): _fighter_review_look("cockpit"),
        "Motores",func(): _fighter_review_look("engines"))
    _add_paired(fighter_360_panel,"Tomas de aire",func(): _fighter_review_look("intakes"),
        "Paneles alares",func(): _fighter_review_look("wings"))
    _add_paired(fighter_360_panel,"Giro 360°",_fighter_review_spin,
        "Vista completa",func(): _fighter_review_look("general"))
    fighter_360_panel.hide()
    a08_360_panel=VBoxContainer.new()
    a08_360_panel.name="A08_InspeccionNativa360"
    studio_camera_panel.add_child(a08_360_panel)
    _title(a08_360_panel,"A08 · INSPECCIÓN FÍSICA",13)
    _add_paired(a08_360_panel,"Frente",func(): _a08_look("front"),"Trasera",func(): _a08_look("rear"))
    _add_paired(a08_360_panel,"Izquierda",func(): _a08_look("left"),"Derecha",func(): _a08_look("right"))
    _add_paired(a08_360_panel,"Superior",func(): _a08_look("top"),"Inferior",func(): _a08_look("bottom"))
    _add_paired(a08_360_panel,"Giro 360°",_a08_spin_start,"Vista completa",func(): _a08_look("general"))
    a08_360_panel.hide()
    a02_360_panel=VBoxContainer.new()
    a02_360_panel.name="A02_InspeccionV16_3"
    a02_360_panel.add_theme_constant_override("separation",6)
    studio_camera_panel.add_child(a02_360_panel)
    _title(a02_360_panel,"A02 · INSPECCIÓN DEL MODELO",13)
    _add_paired(a02_360_panel,"Frente",func(): _a02_review_look(180.0,"general"),
        "Trasera",func(): _a02_review_look(0.0,"general"))
    _add_paired(a02_360_panel,"Lateral izquierdo",func(): _a02_review_look(90.0,"general"),
        "Lateral derecho",func(): _a02_review_look(270.0,"general"))
    _add_paired(a02_360_panel,"Superior",func(): _a02_review_look(0.0,"superior"),
        "Inferior",func(): _a02_review_look(0.0,"inferior"))
    _add_paired(a02_360_panel,"Giro 360°",_a02_review_spin,
        "Vista completa",func(): _a02_review_look(35.0,"general"))
    a02_360_panel.visible=false
    g16_360_panel=VBoxContainer.new()
    g16_360_panel.name="G16V6_InspeccionReal360MismoVisor"
    g16_360_panel.add_theme_constant_override("separation",6)
    studio_camera_panel.add_child(g16_360_panel)
    _title(g16_360_panel,"G16 V6 · INSPECCIÓN DE BLINDAJE Y SUMINISTROS",13)
    _add_paired(g16_360_panel,
        "Frente",func(): _g16_review_look(180.0,"general"),
        "Trasera",func(): _g16_review_look(0.0,"general"))
    _add_paired(g16_360_panel,
        "Lateral izquierdo",func(): _g16_review_look(90.0,"general"),
        "Lateral derecho",func(): _g16_review_look(270.0,"general"))
    _add_paired(g16_360_panel,
        "Manguera V6 abierta",func(): _g16_review_look(0.0,"suministros"),
        "Ruedas y bajos",func(): _g16_review_look(0.0,"bajos"))
    _add_paired(g16_360_panel,
        "Giro 360°",_g16_review_spin,
        "Vista completa",func(): _g16_review_look(35.0,"general"))
    g16_360_panel.visible=false
    infantry_six_panel=VBoxContainer.new()
    infantry_six_panel.name="InfanteriaSeisUnidadesAcordadas"
    infantry_six_panel.add_theme_constant_override("separation",6)
    studio_camera_panel.add_child(infantry_six_panel)
    _title(infantry_six_panel,"INFANTERÍA · SEIS UNIDADES DEFINIDAS",13)
    # Keep the six approved identities readable in the compact sidebar.
    # Full role/camp names remain available in tooltips and the active readout.
    _add_paired(infantry_six_panel,"Guardia",
        func(): _display_role("line"),
        "Comando",func(): _display_role("infantry_commando"))
    _add_paired(infantry_six_panel,"Francotirador",
        func(): _display_role("infantry_sniper"),
        "Ingeniero",func(): _display_role("infantry_engineer"))
    _add_paired(infantry_six_panel,"Logístico",
        func(): _display_role("infantry_logistic"),
        "Médico",func(): _display_role("infantry_medic"))
    var infantry_tooltips: Dictionary={
        "Guardia":"Guardia básica",
        "Comando":"Comando de Operaciones Especiales (FS-24)",
        "Francotirador":"Francotirador · Campamento de reconocimiento",
        "Ingeniero":"Ingeniero · Campamento defensivo",
        "Logístico":"Logístico de infantería · Campamento de suministros",
        "Médico":"Médico de combate · Campamento médico"}
    for item in infantry_six_panel.find_children("*","Button",true,false):
        var infantry_button: Button=item as Button
        infantry_button.tooltip_text=str(infantry_tooltips.get(infantry_button.text,""))
        infantry_button.clip_text=true
    infantry_six_panel.visible=false
    a01_360_panel=VBoxContainer.new()
    a01_360_panel.name="A01V10_InspeccionFisicaMismoVisor"
    a01_360_panel.add_theme_constant_override("separation",6)
    studio_camera_panel.add_child(a01_360_panel)
    _title(a01_360_panel,"A01 V30 · NARIZ, SENSOR EO/IR Y DAÑO 3D",13)
    # Keep quality controls ABOVE camera presets: 1152x648 landscape
    # screenshots previously clipped both buttons below the visible fold.
    _add_paired(a01_360_panel,"LOD13 · detalle",
        func(): _a01_review_set_lod(13),
        "LOD8 · Android",func(): _a01_review_set_lod(8))
    a01_lod_readout=Label.new()
    a01_lod_readout.name="A01_LodActivo"
    a01_lod_readout.text="Calidad activa: LOD13 · detalle"
    a01_lod_readout.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    a01_lod_readout.add_theme_font_size_override("font_size",12)
    a01_360_panel.add_child(a01_lod_readout)
    _add_paired(a01_360_panel,
        "Frente",func(): _a01_review_look(180.0,"general"),
        "Trasera",func(): _a01_review_look(0.0,"general"))
    _add_paired(a01_360_panel,
        "Lateral",func(): _a01_review_look(90.0,"general"),
        "Superior",func(): _a01_review_look(0.0,"superior"))
    _add_paired(a01_360_panel,
        "Sensor EO/IR · detalle",func(): _a01_review_look(35.0,"optica"),
        "Hélice y cola",func(): _a01_review_look(0.0,"cola"))
    _add_paired(a01_360_panel,"Giro 360°",_a01_review_spin,
        "Vista completa",func(): _a01_review_look(35.0,"general"))
    a01_360_panel.visible=false
    infantry_360_panel=VBoxContainer.new()
    infantry_360_panel.name="InfanteriaV2_InspeccionEnMismoVisor"
    infantry_360_panel.add_theme_constant_override("separation",6)
    studio_camera_panel.add_child(infantry_360_panel)
    _title(infantry_360_panel,"INFANTERÍA · REVISIÓN 360° Y DISTANCIA TÁCTICA",13)
    _add_paired(infantry_360_panel,"Frente",func(): _infantry_review_look(180.0,"frente"),
        "Perfil",func(): _infantry_review_look(90.0,"perfil"))
    _add_paired(infantry_360_panel,"Espalda",func(): _infantry_review_look(0.0,"espalda"),
        "Giro 360°",_infantry_review_spin)
    _add_paired(infantry_360_panel,"Comparar V1",func(): _infantry_review_version(false),
        "Ver última",func(): _infantry_review_version(true))
    _guard_grip_panel=VBoxContainer.new()
    _guard_grip_panel.name="GuardiaAgarreFisicoLOD8"
    infantry_360_panel.add_child(_guard_grip_panel)
    _add_paired(_guard_grip_panel,"Agarre original",func(): _guard_grip_compare(false),
        "Agarre físico",func(): _guard_grip_compare(true))
    _button(_guard_grip_panel,"Acabado curvo",func(): _guard_grip_compare(true,true))
    _button(_guard_grip_panel,"Casco y botas · revisión",func(): _guard_grip_compare(true,true,true))
    _button(_guard_grip_panel,"Insignia curva · revisión",func(): _guard_grip_compare(true,true,true,true))
    _button(_guard_grip_panel,"Blindaje y mochila · revisión",func(): _guard_grip_compare(true,true,true,true,true))
    _button(_guard_grip_panel,"Protección facial · revisión",func(): _guard_face_button(0))
    # Full-width controls preserve the explicit experimental label in narrow landscape panels.
    _button(_guard_grip_panel,"Mandíbula · prueba",func(): _guard_face_button(1))
    _button(_guard_grip_panel,"Máscara · prueba",func(): _guard_face_button(2))
    _guard_integral_recovery_button=_button(_guard_grip_panel,"Acabado integral · aplicar",_guard_toggle_integral_recovery)
    _guard_integral_recovery_button.tooltip_text="Candidato recuperado: protección, materiales PBR y casco. Pulsar de nuevo restaura el acabado de la protección base."
    _button(_guard_grip_panel,"Encuadrar acabado integral",func():_guard_integral_view_set("body"))
    _guard_grip_panel.hide()
    _engineer_history_panel=VBoxContainer.new()
    _engineer_history_panel.name="IngenieroHistorialInspeccion"
    _engineer_history_panel.add_theme_constant_override("separation",6)
    infantry_360_panel.add_child(_engineer_history_panel)
    _add_paired(_engineer_history_panel,"Ingeniero V11",func(): _engineer_v12_compare(false),
        "Ingeniero V12",func(): _engineer_v12_compare(true))
    _add_paired(_engineer_history_panel,"V12.2 · ver antes",
        func(): _engineer_v123_compare(false),
        "V12.3 · modelo sellado",func(): _engineer_v123_compare(true))
    _add_paired(_engineer_history_panel,"V12.3 · poligonal",
        func(): _engineer_v13_compare(false),
        "V13 · curvas suaves",func(): _engineer_v13_compare(true))
    _add_paired(_engineer_history_panel,"V13 · proporciones previas",
        func(): _engineer_v14_compare(false),
        "V14 · anatomía refinada",func(): _engineer_v14_compare(true))
    _add_paired(_engineer_history_panel,"V14 · equipo previo",
        func(): _engineer_v15_compare(false),
        "V15 · equipo redondeado",func(): _engineer_v15_compare(true))
    _add_paired(_engineer_history_panel,"V15 · silueta previa",
        func(): _engineer_v16_compare(false),
        "V16 · anatomía integral",func(): _engineer_v16_compare(true))
    _add_paired(_engineer_history_panel,"V16 · coraza anterior",
        func(): _engineer_v17_compare(false),
        "V17 · blindaje anatómico",func(): _engineer_v17_compare(true))
    _engineer_history_panel.hide()
    _logistic_v95_panel=VBoxContainer.new()
    _logistic_v95_panel.name="LogisticoComparacionV95"
    studio_camera_panel.add_child(_logistic_v95_panel)
    studio_camera_panel.move_child(_logistic_v95_panel,0)
    _logistic_v95_panel.add_theme_constant_override("separation",6)
    _add_paired(_logistic_v95_panel,"V94.5 · actual",func(): _logistic_compare_v95(false),
        "V95 · revisión",func(): _logistic_compare_v95(true))
    _logistic_v95_panel.visible=false
    _add_paired(infantry_360_panel,"LOD13 · detalle",func(): _infantry_review_lod(13),
        "LOD8 · vista táctica",func(): _infantry_review_lod(8))
    _add_paired(infantry_360_panel,"Cuerpo completo",func(): _infantry_review_focus(false),
        "Acercar casco",func(): _infantry_review_focus(true))
    infantry_360_panel.visible=false

    # Revision comparisons are kept for QA but not shown on the front page.
    studio_versions_fold=VBoxContainer.new()
    studio_versions_fold.name="G09_HistorialComparaciones"
    studio_versions_fold.add_theme_constant_override("separation",5)
    column.add_child(studio_versions_fold)
    studio_versions_button=_button(studio_versions_fold,
        "Historial de versiones G09",_studio_toggle_versions)
    studio_versions_content=VBoxContainer.new()
    studio_versions_content.name="G09_ComparacionAvanzada"
    studio_versions_fold.add_child(studio_versions_content)
    studio_versions_content.visible=false
    # OptionButton extends Button in Godot. NEVER move selectors to this
    # hidden comparison panel: doing so breaks selection and role_picker's
    # parent, which the other studio modules depend on.
    for item in column.get_children():
        if item is Button and not item is OptionButton:
            var caption: String=(item as Button).text
            if caption.begins_with("V") or caption.begins_with("NUEVO") or (
                    caption.begins_with("COMPARAR")) or caption.begins_with(
                    "MODO ARCILLA"):
                (item as Control).reparent(studio_versions_content)
    assert(role_picker.get_parent()==column)
    assert(category_picker.get_parent()==column)
    assert(faction_picker.get_parent()==column)

    studio_advanced_group=VBoxContainer.new()
    studio_advanced_group.name="Estudio3D_DetallesPorUnidad"
    studio_advanced_group.add_theme_constant_override("separation",7)
    column.add_child(studio_advanced_group)
    studio_advanced_button=_button(studio_advanced_group,
        "Inspecciones y pruebas del modelo",_studio_toggle_advanced)
    studio_advanced_content=VBoxContainer.new()
    studio_advanced_content.add_theme_constant_override("separation",7)
    studio_advanced_group.add_child(studio_advanced_content)
    # All specialized unit inspectors now live under the SAME Details tab.
    # This eliminates controls stranded below buildings or base camera tools.
    for section in [p06_controls,g11_controls,g13_controls,heli_controls]:
        if section!=null:
            section.reparent(studio_advanced_content)

    # Original inspector actions remain connected but are available only
    # under Advanced, avoiding duplicate Move/Attack/Camera toolbars.
    studio_legacy_controls=VBoxContainer.new()
    studio_legacy_controls.name="ControlesOriginalesDeInspeccion"
    studio_legacy_controls.add_theme_constant_override("separation",6)
    studio_advanced_content.add_child(studio_legacy_controls)
    var moving: bool=false
    var legacy_to_move: Array[Control]=[]
    for item in column.get_children():
        # Never sweep the category/building tools or model-specific panels.
        if item==detail_label:
            break
        if item is Label:
            var heading: String=str((item as Label).text)
            if heading in ["ROTAR Y ACERCAR","ANIMACION REAL",
                    "V30 · DOS TIPOS DE IMPACTO","CONDICION DEL TANQUE"]:
                moving=true
            elif heading in ["FACCION","MODELO"]:
                moving=false
        if moving and item is Control:
            legacy_to_move.append(item)
    for item in legacy_to_move:
        item.reparent(studio_legacy_controls)
    # Model metadata and faction emblems are optional inspection tools,
    # not permanent chrome below the main animation bar.
    if revision_label!=null:
        revision_label.reparent(studio_advanced_content)
    if detail_label!=null:
        detail_label.reparent(studio_advanced_content)
    if status_label!=null:
        status_label.reparent(studio_quick_panel)
    for item in column.get_children():
        if item is Label and str((item as Label).text)==(
                "VISTAS POR FACCIÓN · 8 ESCUDOS OFICIALES"):
            (item as Label).reparent(studio_advanced_content)
            break
    if faction_view_label!=null:
        faction_view_label.reparent(studio_advanced_content)
    if faction_view_grid!=null:
        faction_view_grid.reparent(studio_advanced_content)
    # Hide repeated introductory text; retain version/status diagnostics.
    for item in column.get_children():
        if item is Label:
            var label_text: String=str((item as Label).text)
            if label_text=="MODELO" or label_text=="FACCION" or label_text.begins_with(
                    "Visor 3D del motor Godot:") or label_text.begins_with(
                    "El mismo modelo de Godot") or label_text=="TARVOKA · ESTUDIO 3D":
                (item as Label).visible=false

    # Keep exactly one Reset Camera command in the Camera tab. The base
    # inspector's second reset button used to appear under Animar.
    for item in column.get_children():
        if item is Button and not item is OptionButton and (
                (item as Button).text=="Restablecer cámara"):
            (item as Button).visible=false
    # Put the original advanced building tools below the compact navigation.
    # They remain fully functional; the selector itself is now at the top.
    column.move_child(studio_versions_fold,5)
    column.move_child(studio_advanced_group,6)
    if building_controls!=null:
        column.move_child(building_controls,7)
    studio_advanced_expanded=false
    _studio_select_tab(0)

func _studio_select_tab(index: int) -> void:
    studio_active_tab=clampi(index,0,2)
    if studio_animation_panel!=null:
        studio_animation_panel.visible=studio_active_tab==0
    if studio_camera_panel!=null:
        studio_camera_panel.visible=studio_active_tab==1
    if studio_advanced_group!=null:
        studio_advanced_group.visible=studio_active_tab==2
    # Open the selected tools directly: the previous extra expansion step
    # made the Details tab appear empty on first use.
    if studio_active_tab==2:
        studio_advanced_expanded=true
        if studio_advanced_button!=null:
            studio_advanced_button.text="Ocultar inspecciones"
    _refresh_unified_studio_navigation()
    for entry in [[studio_tab_animations,0],[studio_tab_camera,1],
            [studio_tab_technical,2]]:
        var button: Button=entry[0] as Button
        if button!=null:
            button.disabled=int(entry[1])==studio_active_tab
    if _role=="infantry_logistic" and OS.has_feature("web"):
        _medic_web_entry_report.call_deferred()

func _studio_toggle_advanced() -> void:
    studio_advanced_expanded=not studio_advanced_expanded
    studio_advanced_content.visible=studio_advanced_expanded
    studio_advanced_button.text=("Ocultar inspecciones" if studio_advanced_expanded
        else "Inspecciones y pruebas del modelo")
    _refresh_unified_studio_navigation()

func _studio_toggle_versions() -> void:
    studio_versions_expanded=not studio_versions_expanded
    studio_versions_content.visible=studio_versions_expanded
    studio_versions_button.text=("Ocultar versiones anteriores" if studio_versions_expanded
        else "Mostrar versiones anteriores del tanque")

func _studio_jump_category(index: int) -> void:
    if category_picker==null:
        return
    _switch_category(index)
    _refresh_unified_studio_navigation()

func _studio_jump_details() -> void:
    if detail_label==null:
        return
    var column: VBoxContainer=studio_quick_panel.get_parent() as VBoxContainer
    if column==null:
        return
    var scroll: ScrollContainer=column.get_parent() as ScrollContainer
    if scroll!=null:
        scroll.ensure_control_visible(detail_label)

# Complete role-specific previews: only animations and conditions actually
# supported by the current native rig. Camera angles, LOD, material audits
# and former revision buttons stay available on the separate Details tab.
func _studio_animation_specs(role: String) -> Array[Dictionary]:
    if _legacy_naval_enabled() and role in ["patrol","destroyer"]:
        return [{"group":"NAVEGACIÓN NAVAL · INSPECCIÓN"},{"title":"Navegar","action":"native_ship_move"},{"title":"Radar y sensores","action":"native_ship_scan"},{"title":"Ataque","action":"native_ship_attack"},{"title":"Impacto ligero","action":"native_ship_hit_bullet"},{"title":"Impacto explosivo","action":"native_ship_hit_blast"},{"title":"Hundimiento","action":"native_ship_sink"},{"title":"Detener","action":"native_ship_stop"},{"group":"CALIDAD Y DAÑO VISUAL"},{"title":"LOD8 · Táctico","action":"native_ship_lod8"},{"title":"LOD13 · Inspección","action":"native_ship_lod13"},{"title":"D0 · Reparar","action":"native_ship_d0"},{"title":"D1 · Impactos","action":"native_ship_d1"},{"title":"D2 · Humo","action":"native_ship_d2"},{"title":"D3 · Incendio","action":"native_ship_d3"},{"title":"D4 · Hundido","action":"native_ship_d4"}]
    if role=="transport_heli":
        return [
            {"group":"A06 · TRANSPORTE AÉREO · ARTE EN REVISIÓN"},
            {"title":"Vuelo y rotores","action":"a06_move"},
            {"title":"Vuelo estacionario","action":"a06_hover"},
            {"title":"Aterrizaje","action":"a06_land"},
            {"title":"Carga · abrir rampa","action":"a06_load"},
            {"title":"Descarga · abrir rampa","action":"a06_unload"},
            {"title":"Reacción a impacto","action":"a06_impact"},
            {"title":"LOD6 · flota","action":"a06_lod6"},
            {"title":"LOD8 · Android","action":"a06_lod8"},
            {"title":"LOD13 · detalle","action":"a06_lod13"},
            {"title":"D0 · reparar","action":"damage_0"},
            {"title":"D1 · marcas","action":"damage_1"},
            {"title":"D2 · humo","action":"damage_2"},
            {"title":"D3 · fuego","action":"damage_3"},
            {"title":"D4 · destrucción","action":"damage_4"},
            {"title":"Detener","action":"stop"}]
    if InfantryV1.supports(role):
        var actions: Array[Dictionary] = [
            {"group":"INFANTERÍA V2 · MOVIMIENTO Y POSTURAS"},
            {"title":"Marcha con equipo","action":"move"},
            {"title":"Orientar y apuntar","action":"aim"}
        ]
        if role in ["infantry_engineer","infantry_logistic","infantry_medic"]:
            var task_name:String="Trabajo y herramientas"
            if role=="infantry_logistic":
                task_name="Organizar suministros (animación)"
            elif role=="infantry_medic":
                task_name="Asistencia médica (animación)"
            actions.append({"title":task_name,"action":"work"})
            if role=="infantry_engineer":
                actions.append_array([
                    {"group":"INGENIERO V6 · HERRAJES Y 360° · SOLO ARTE"},
                    {"title":"V6 · Girar bisagra y abrir barrera plegada (inspección)","action":"engineer_v6_inspect"},
                    {"title":"V6 · Plegar barrera y guardar equipo","action":"engineer_v6_pack"}
                ])
        else:
            actions.append({"title":"Ataque · retroceso de arma","action":"attack"})
        actions.append_array([
            {"title":"Captura · postura","action":"capture"},
            {"group":"DAÑOS VISUALES · NO ALTERAN HP"},
            {"title":"Reaccionar a un impacto","action":"hit_bullet"},
            {"title":"Daño ligero D1","action":"damage_1"},
            {"title":"Daño medio D2","action":"damage_2"},
            {"title":"Daño grave D3","action":"damage_3"},
            {"title":"Caída / destrucción D4","action":"damage_4"},
            {"title":"Restaurar D0","action":"damage_0"},
            {"title":"Detener y restablecer pose","action":"stop"}
        ])
        return actions
    match role:
        "loitering":
            return [
                {"group":"A03 · ACCIONES · REPITE PARA PAUSAR"},
                {"title":"Vuelo","action":"a03_move"},
                {"title":"Impacto recibido","action":"a03_impact"},
                {"title":"Destrucción visual","action":"a03_destroy"},
                {"title":"LOD6 · bajo","action":"a03_lod6"},
                {"title":"LOD8 · táctico","action":"a03_lod8"},
                {"title":"LOD13 · detalle","action":"a03_lod13"},
                {"title":"D0 · intacto","action":"damage_0"},
                {"title":"D1 · desgaste","action":"damage_1"},
                {"title":"D2 · humo","action":"damage_2"},
                {"title":"D3 · grave","action":"damage_3"},
                {"title":"D4 · consumido","action":"damage_4"},
                {"title":"Detener","action":"stop"}]
        "ucav":
            return [
                {"group":"A04 · ACCIONES · REPITE PARA PAUSAR"},
                {"title":"Vuelo","action":"a04_move"},
                {"title":"Ataque visual","action":"a04_attack"},
                {"title":"Impacto","action":"a04_impact"},
                {"title":"LOD6 · flota","action":"a04_lod6"},
                {"title":"LOD8 · Android","action":"a04_lod8"},
                {"title":"LOD13 · detalle","action":"a04_lod13"},
                {"title":"D0 · intacto","action":"damage_0"},
                {"title":"D1 · marcas","action":"damage_1"},
                {"title":"D2 · humo","action":"damage_2"},
                {"title":"D3 · incendio","action":"damage_3"},
                {"title":"D4 · destrucción","action":"damage_4"},
                {"title":"Reproducir caída","action":"a04_wreck"},
                {"title":"Detener","action":"stop"}]
        "submarine":
            return [
                {"group":"M06 · ACCIONES · REPITE PARA PAUSAR"},
                {"title":"Navegar","action":"m06_move"},
                {"title":"Inmersión","action":"m06_dive"},
                {"title":"Emerger","action":"m06_surface"},
                {"title":"Ataque visual","action":"m06_attack"},
                {"title":"Impacto","action":"m06_impact"},
                {"title":"Hundimiento","action":"m06_sink"},
                {"title":"LOD6 · flota","action":"m06_lod6"},
                {"title":"LOD8 · Android","action":"m06_lod8"},
                {"title":"LOD13 · detalle","action":"m06_lod13"},
                {"title":"D0 · intacto","action":"damage_0"},
                {"title":"D1 · marcas","action":"damage_1"},
                {"title":"D2 · humo","action":"damage_2"},
                {"title":"D3 · incendio","action":"damage_3"},
                {"title":"D4 · destrucción","action":"damage_4"},
                {"title":"Detener","action":"stop"}]
        "missile_boat":
            return [
                {"group":"M02 · ACCIONES · REPITE PARA PAUSAR"},
                {"title":"Navegar","action":"m02_move"},
                {"title":"Ataque visual","action":"m02_attack"},
                {"title":"Impacto","action":"m02_impact"},
                {"title":"Hundimiento","action":"m02_sink"},
                {"title":"LOD6 · flota","action":"m02_lod6"},
                {"title":"LOD8 · Android","action":"m02_lod8"},
                {"title":"LOD13 · detalle","action":"m02_lod13"},
                {"title":"D0 · intacta","action":"damage_0"},
                {"title":"D1 · marcas","action":"damage_1"},
                {"title":"D2 · humo","action":"damage_2"},
                {"title":"D3 · incendio","action":"damage_3"},
                {"title":"D4 · destrucción","action":"damage_4"},
                {"title":"Detener","action":"stop"}]
        "bomber":
            return [
                {"group":"A08 · MODELO NATIVO EN REVISIÓN"},
                {"title":"Vuelo y alabeo","action":"a08_move"},
                {"title":"Abrir bodega y recuperar","action":"a08_attack"},
                {"title":"Reacción a impacto","action":"a08_impact"},
                {"title":"LOD6 · flota","action":"a08_lod6"},
                {"title":"LOD8 · Android","action":"a08_lod8"},
                {"title":"LOD13 · detalle","action":"a08_lod13"},
                {"title":"D0 · intacto","action":"damage_0"},
                {"title":"D1 · marcas","action":"damage_1"},
                {"title":"D2 · humo","action":"damage_2"},
                {"title":"D3 · incendio","action":"damage_3"},
                {"title":"D4 · caída y ala rota","action":"damage_4"},
                {"title":"Detener","action":"stop"}]
        "fighter":
            return [
                {"group":"A07 V%s · VUELO Y REVISIÓN 3D"%P06Models.FIGHTER_CANDIDATE_REVISION},
                {"title":"Vuelo y alabeo", "action":"fighter_move"},
                {"title":"Maniobra de ataque y destello", "action":"fighter_attack"},
                {"title":"Reacción a impacto", "action":"fighter_hit"},
                {"title":"Impacto explosivo", "action":"fighter_hit_explosive"},
                {"title":"LOD8 · Android", "action":"fighter_lod8"},
                {"title":"LOD13 · detalle", "action":"fighter_lod13"},
                {"group":"DAÑO VISUAL · SIN CAMBIOS A HP"},
                {"title":"D0 · reparar", "action":"damage_0"},
                {"title":"D1 · impactos", "action":"damage_1"},
                {"title":"D2 · humo", "action":"damage_2"},
                {"title":"D3 · fuego", "action":"damage_3"},
                {"title":"D4 · caída y ala rota", "action":"damage_4"},
                {"title":"Detener / conservar daño", "action":"stop"}
            ]
        "fpv":
            return [
                {"group":"A02 V31 · ANIMACIONES VISUALES"},
                {"title":"Movimiento", "action":"a02_move"},
                {"title":"Suspensión visual", "action":"a02_hover"},
                {"title":"Reacción a impacto", "action":"a02_hit"},
                {"group":"DAÑO DE PRESENTACIÓN · SIN ALTERAR HP"},
                {"title":"D0 · restaurar aspecto", "action":"a02_d0"},
                {"title":"D1 · desgaste leve", "action":"a02_d1"},
                {"title":"D2 · daño medio", "action":"a02_d2"},
                {"title":"D3 · daño grave", "action":"a02_d3"},
                {"title":"D4 · destrucción visual", "action":"a02_d4"},
                {"title":"Detener pose (conservar daño)", "action":"stop"}
            ]
        "uav_recon":
            return [
                {"group":"A01 V30 · DRON DE RECONOCIMIENTO SIN ARMAMENTO"},
                {"title":"Volar · hélice impulsora", "action":"a01_move"},
                {"title":"Explorar · girar cámara óptica", "action":"a01_scan"},
                {"title":"Simular impacto visual", "action":"a01_hit"},
                {"group":"DAÑO ACUMULATIVO · SOLO ARTE, NO MODIFICA HP"},
                {"title":"D0 · intacto / reparar", "action":"damage_0"},
                {"title":"D1 · impactos superficiales", "action":"damage_1"},
                {"title":"D2 · placa dañada y humo", "action":"damage_2"},
                {"title":"D3 · avería crítica y fuego", "action":"damage_3"},
                {"title":"D4 · fuselaje destruido", "action":"damage_4"},
                {"title":"Detener pose (conservar daño)", "action":"stop"}
            ]
        "tank":
            return [
                {"group":"G09 V32 · MOVIMIENTO Y COMBATE"},
                {"title":"Orugas y suspensión","action":"move"},
                {"title":"Apuntar, cañón y disparar","action":"attack"},
                {"group":"IMPACTOS · ANIMACIONES INDEPENDIENTES"},
                {"title":"Reacción general","action":"damaged"},
                {"title":"Impacto de bala V30","action":"hit_bullet"},
                {"title":"Explosión V30","action":"hit_explosion"},
                {"group":"ESTADOS VISUALES DE DAÑO"},
                {"title":"Impactos leves","action":"damage_1"},
                {"title":"Blindaje dañado","action":"damage_2"},
                {"title":"Daño crítico","action":"damage_3"},
                {"title":"Destrucción","action":"damage_4"},
                {"title":"Reparar por completo","action":"damage_0"},
                {"group":"REVISAR MODELO APROBADO"},
                {"title":"G09 V32 · Visor final separado","action":"tank_standalone"},
                {"title":"Detener animación","action":"stop"}
            ]
        "apc":
            return [
                {"group":"BASTIÓN P06 V25 · MOVIMIENTO Y ARMAMENTO"},
                {"title":"Movimiento 6×6","action":"move"},
                {"title":"Giro y dirección 6×6","action":"move_turn"},
                {"title":"Orientar torreta","action":"turn_turret"},
                {"title":"Ráfaga de ametralladora","action":"attack"},
                {"group":"INTERIOR Y SISTEMAS MÓVILES"},
                {"title":"Abrir rampa","action":"open_ramp"},
                {"title":"Cerrar rampa","action":"close_ramp"},
                {"group":"IMPACTOS Y ESTADOS"},
                {"title":"Impacto de balas","action":"hit_bullet"},
                {"title":"Impacto explosivo","action":"hit_explosive"},
                {"title":"Daño leve","action":"damage_1"},
                {"title":"Daño moderado","action":"damage_2"},
                {"title":"Daño crítico","action":"damage_3"},
                {"title":"Destrucción","action":"damage_4"},
                {"title":"Restaurar blindaje","action":"damage_0"},
                {"group":"SIMULACIÓN DE GRUPO"},
                {"title":"8 vehículos · marcha","action":"p06_fleet_move"},
                {"title":"8 vehículos · ráfagas","action":"p06_fleet_attack"},
                {"title":"Volver a un Bastión","action":"p06_fleet_close"},
                {"title":"Detener animación","action":"stop"}
            ]
        "mlrs":
            return [
                {"group":"LANZADOR G11 V33 · ANIMACIONES"},
                {"title":"Orugas y marcha","action":"move"},
                {"title":"Salva de cohetes","action":"attack"},
                {"title":"Salva a velocidad 0.35×","action":"g11_attack_slow"},
                {"title":"Enfriar y retraer","action":"cooldown"},
                {"title":"Giro sobre oruga izquierda","action":"g11_turn_left"},
                {"title":"Giro sobre oruga derecha","action":"g11_turn_right"},
                {"title":"Suspensión en desnivel","action":"g11_slope"},
                {"group":"IMPACTOS Y DAÑOS"},
                {"title":"Impactos de balas","action":"hit_bullet"},
                {"title":"Explosión y sacudida","action":"hit_explosive"},
                {"title":"Daño leve","action":"damage_1"},
                {"title":"Daño moderado","action":"damage_2"},
                {"title":"Daño crítico","action":"damage_3"},
                {"title":"Destrucción","action":"damage_4"},
                {"title":"Reparación completa","action":"damage_0"},
                {"group":"SIMULACIÓN DE BATALLA V29–V32"},
                {"title":"Mover en escenario","action":"g11_battle_move"},
                {"title":"Salva con humo y cohetes","action":"g11_battle_attack"},
                {"title":"Cerrar escenario de prueba","action":"g11_battle_close"},
                {"title":"Detener animación","action":"stop"}
            ]
        "logistics_mobile":
            return [
                {"group":"G16 V6 · SUMINISTROS MECÁNICOS ARTICULADOS"},
                {"title":"V6 · Mostrar manguera, conector y tapa blindada","action":"g16_v6_on"},
                {"title":"V5 · Comparar sin hardware de servicio V6","action":"g16_v6_off"},
                {"title":"V6 · Desplegar manguera para reabastecimiento visual","action":"g16_v6_connect"},
                {"group":"G16 V5 · MATERIALES PBR, CRISTALES Y DESGASTE"},
                {"title":"V5 · Mostrar metales, brillo, sellos y desgaste físico","action":"g16_v5_on"},
                {"title":"V4 · Comparar carrocería sin el acabado PBR V5","action":"g16_v5_off"},
                {"group":"G16 V4 · ESCULTURA 360°, FACCIÓN Y DESTRUCCIÓN"},
                {"title":"V4 · Mostrar blindaje biselado, faros y detalles premium","action":"g16_v4_on"},
                {"title":"V3 · Comparar sin acabados V4","action":"g16_v4_off"},
                {"title":"V4 · Destrucción progresiva animada","action":"g16_v4_wreck"},
                {"group":"G16 V3 · MECÁNICA, CARGA Y DAÑOS 3D"},
                {"title":"V3 · Mostrar suspensión, tuberías y tapas articuladas","action":"g16_v3_on"},
                {"title":"V2 · Comparar sin mecánica ni detalles V3","action":"g16_v3_off"},
                {"title":"Restaurar carrocería intacta","action":"g16_damage_0"},
                {"title":"V3 · Abolladuras y rayones","action":"g16_damage_1"},
                {"title":"V3 · Carrocería y cristales dañados","action":"g16_damage_2"},
                {"title":"V3 · Carga y depósitos deteriorados","action":"g16_damage_3"},
                {"title":"V3 · Destrucción visual","action":"g16_damage_4"},
                {"group":"G16 V2 · CABINA PBR, LLANTAS Y GRÚA HIDRÁULICA"},
                {"title":"V2 · Mostrar blindaje, llantas y pistón 3D","action":"g16_v2_on"},
                {"title":"V1 · Comparar sin los acabados V2","action":"g16_v2_off"},
                {"group":"G16 V1 · SUMINISTROS Y DESPLIEGUE (VISUAL)"},
                {"title":"Conducir el camión 6×6","action":"g16_move"},
                {"title":"Desplegar rampa, toldo y estabilizadores","action":"g16_deploy"},
                {"title":"Descargar caja con la grúa","action":"g16_unload"},
                {"title":"Simular abastecimiento de combustible y munición","action":"g16_resupply"},
                {"title":"Desplegar campamento temporal","action":"g16_camp"},
                {"title":"Replegar completamente el equipo","action":"g16_pack"},
                {"title":"Reacción visual de impacto","action":"g16_hit"},
                {"title":"Detener y restaurar la carga","action":"stop"}
            ]
        "ew_mobile":
            return [
                {"group":"G15 V11C · IDENTIDAD DE FACCIÓN FINAL"},
                {"title":"V11C · Color de facción reforzado y blindaje cerrado","action":"g15_v11_on"},
                {"title":"V10 · Comparar sin los nuevos detalles","action":"g15_v11_off"},
                {"group":"G15 V10 · CRISTALES CURVOS Y SERVICIO ELECTRÓNICO"},
                {"title":"V10 · Cristales PBR curvos y acabados posteriores","action":"g15_v10_on"},
                {"title":"V9 · Comparar cristales anteriores","action":"g15_v10_off"},
                {"group":"G15 V9 · SUPERFICIES PBR Y CAUCHO"},
                {"title":"V9 · Acero satinado y neumáticos labrados","action":"g15_v9_on"},
                {"title":"V8 · Comparar acabado anterior","action":"g15_v9_off"},
                {"group":"G15 V8 · BLINDAJE CONTINUO Y SUSPENSIÓN"},
                {"title":"V8 · Transición de acero y resortes 6×6","action":"g15_v8_on"},
                {"title":"V7 · Comparar carrocería y suspensión","action":"g15_v8_off"},
                {"group":"G15 V7 · MECÁNICA Y UNIONES DE BLINDAJE"},
                {"title":"V7 · Ejes, bajos y juntas mecánicas","action":"g15_v7_on"},
                {"title":"V6 · Comparar sin detalles mecánicos","action":"g15_v7_off"},
                {"group":"G15 V6 · BLINDAJE Y CRISTALES"},
                {"title":"V6 · Acabados exteriores PBR","action":"g15_v6_on"},
                {"title":"V5 · Comparar carrocería anterior","action":"g15_v6_off"},
                {"group":"G15 V5 · ACABADOS DE ANTENA Y DESTRUCCIÓN"},
                {"title":"V5 · Acabados, juntas y pernos reales","action":"g15_v5_on"},
                {"title":"V4 · Comparar acabados anteriores","action":"g15_v5_off"},
                {"title":"V5 · Antena intacta","action":"g15_damage_0"},
                {"title":"V5 · Daño leve en los paneles","action":"g15_damage_1"},
                {"title":"V5 · Daño moderado en antena","action":"g15_damage_2"},
                {"title":"V5 · Antena parcialmente fracturada","action":"g15_damage_3"},
                {"title":"V5 · Destrucción visual del conjunto","action":"g15_damage_4"},
                {"group":"G15 V4 · ANTENAS ARTICULADAS Y MECÁNICA REAL"},
                {"title":"V4 · Matrices electrónicas, mástil hidráulico","action":"g15_v4_on"},
                {"title":"V3 · Comparar antenas simples anteriores","action":"g15_v4_off"},
                {"group":"G15 V3 · CABINA Y REFUGIO 3D"},
                {"title":"V3 · Cabina y refugio blindados biselados","action":"g15_v3_on"},
                {"title":"V2 · Comparar con refugio rectangular","action":"g15_v3_off"},
                {"title":"V1 · Comparar con guardabarros originales","action":"g15_v2_off"},
                {"title":"V10 · Restaurar última versión","action":"g15_v2_on"},
                {"title":"Movimiento 6×6, antena plegada","action":"move"},
                {"title":"Desplegar mástil articulado","action":"deploy"},
                {"title":"Barrido direccional","action":"scan"},
                {"title":"Interferencia · efecto visual","action":"jam"},
                {"title":"Sacudida por impacto","action":"damage"},
                {"title":"Detener y restaurar","action":"stop"}
            ]
        "aa_mobile","mobile_aa":
            return [
                {"group":"G13 · MOVIMIENTO, RADAR Y APUNTADO"},
                {"title":"Rodaje 4×4","action":"move"},
                {"title":"Barrido del radar","action":"g13_scan"},
                {"title":"Apuntado de barrido V1","action":"g13_aim_legacy"},
                {"title":"Apuntar a objetivo aéreo","action":"g13_aim_air"},
                {"title":"Apuntar a objetivo terrestre","action":"g13_aim_ground"},
                {"group":"G13 V4 · DOS DISPAROS VISUALES"},
                {"title":"Ráfaga antiaérea","action":"g13_attack_air"},
                {"title":"Ráfaga terrestre","action":"g13_attack_ground"},
                {"title":"Restaurar radar y cañones","action":"stop"}
            ]
        "attack_heli":
            return [
                {"group":"HELICÓPTERO HAT-29 V14.2 · VUELO Y ARMAMENTO"},
                {"title":"Vuelo y rotores en marcha","action":"move"},
                {"title":"Mantener posición / hover","action":"hover"},
                {"title":"Ráfaga de cañón frontal","action":"attack"},
                {"title":"Lanzamiento de dos misiles","action":"fire_missiles"},
                {"group":"IMPACTOS DE BALAS Y MISILES · V14"},
                {"title":"Impactos múltiples de balas / chispas","action":"hit_bullet"},
                {"title":"Impactos de balas · cámara lenta","action":"heli_bullet_slow"},
                {"title":"Impacto de misil / doble explosión","action":"hit_explosive"},
                {"title":"Impacto de misil · cámara lenta","action":"heli_missile_slow"},
                {"group":"DAÑOS ACUMULATIVOS, DESTRUCCIÓN Y REPARACIÓN"},
                {"title":"Aeronave intacta / reparar","action":"damage_0"},
                {"title":"Daño leve · perforaciones","action":"damage_1"},
                {"title":"Daño moderado · humo activo","action":"damage_2"},
                {"title":"Daño crítico · incendio activo","action":"damage_3"},
                {"title":"Destrucción · choque y rotor desprendido","action":"damage_4"},
                {"title":"Destrucción · cámara lenta","action":"heli_destroy_slow"},
                {"title":"Detener / conservar estado","action":"stop"}
            ]
    return []

func _studio_rebuild_animation_catalog() -> void:
    if studio_animation_inventory==null:
        return
    var building: bool=category_picker!=null and category_picker.selected==1
    var key: String="building" if building else _role
    if studio_animation_role==key:
        return
    studio_animation_role=key
    studio_animation_rebuild_count+=1
    for node in studio_animation_inventory.get_children():
        studio_animation_inventory.remove_child(node)
        node.queue_free()
    if building:
        studio_animation_message.text="Los edificios tienen inspección y niveles, no animaciones de unidades."
        return
    var specs: Array[Dictionary]=_studio_animation_specs(_role)
    if specs.is_empty():
        studio_animation_message.text=(
            "Este modelo aún no dispone de un rig de animaciones propio. "
            + "Puedes inspeccionarlo desde la pestaña Cámara.")
        return
    studio_animation_message.text="%d opciones disponibles · %s" % [
        specs.filter(func(item: Dictionary)->bool: return item.has("action")).size(),
        studio_overview_label.text]
    # One full-width row per unique animation: pairs clipped the labels
    # on a 306 px Android sidebar and made several actions look absent.
    for spec in specs:
        if spec.has("group"):
            var heading: Label=_title(studio_animation_inventory,
                str(spec["group"]),11)
            heading.add_theme_color_override("font_color",Color("#E7BE70"))
            heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
            continue
        var title: String=str(spec["title"])
        var action: String=str(spec["action"])
        var button: Button=_button(studio_animation_inventory,title,
            Callable(self,"_studio_run_animation").bind(action))
        button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        button.custom_minimum_size.x=0
        button.custom_minimum_size.y=42
        button.clip_text=true
        button.tooltip_text=title
        if _role=="loitering":
            button.set_meta("a03_native_action",action)
            if action in ["a03_move","a03_impact","a03_destroy"]:
                button.tooltip_text=title+" · Pulsa de nuevo para pausar o continuar"
        elif _role=="ucav":
            button.set_meta("a04_native_action",action)
            if action in ["a04_move","a04_attack","a04_impact","a04_wreck"]:
                button.tooltip_text=title+" · Pulsa de nuevo para pausar o continuar"
        elif _role=="bomber":
            button.set_meta("a08_native_action",action)
        elif _role=="transport_heli":
            button.set_meta("a06_native_action",action)
        elif _role=="missile_boat":
            button.set_meta("m02_native_action",action)
            if action in ["m02_move","m02_attack","m02_impact"]:
                button.tooltip_text=title+" · Pulsa de nuevo para pausar o continuar"
        elif _role=="submarine":
            button.set_meta("m06_native_action",action)
            if action in ["m06_move","m06_attack","m06_impact"]:
                button.tooltip_text=title+" · Pulsa de nuevo para pausar o continuar"

    if _role=="loitering":
        _a03_sync_action_buttons()

func _studio_run_animation(action: String) -> void:
    if model_root==null or category_picker==null or category_picker.selected!=0:
        return
    if not _studio_animation_specs(_role).any(
            func(entry: Dictionary)->bool: return str(entry.get("action",""))==action):
        return
    if _legacy_naval_active() and action.begins_with("native_ship_"):
        _legacy_naval_action(action.trim_prefix("native_ship_"))
        return
    if _role=="transport_heli":
        _a06_action_serial+=1
        _a06_last_action=action
        _a06_peak_ramp=0.0
        _a06_peak_rotor=0.0
        _a06_peak_impact=false
        _a06_audio_cues.clear()
    if _role=="bomber":
        _a08_action_serial+=1
        _a08_last_action=action
        _a08_action_peak=0.0
    elif _role=="missile_boat":
        _m02_action_serial+=1
        _m02_last_action=action
    elif _role=="submarine":
        _m06_serial+=1
        _m06_last=action
    match action:
        "a03_move","a03_impact","a03_destroy":
            if _role=="loitering" and _a03_trigger(action.trim_prefix("a03_")):
                damage_picker.select(int(model_root.get_meta("a03_stage",0)))
                _update_details()
        "a03_lod6","a03_lod8","a03_lod13":
            _a03_rebuild(int(action.trim_prefix("a03_lod")))
        "a04_move","a04_attack","a04_impact","a04_wreck":
            if _role=="ucav" and _a04_trigger(action.trim_prefix("a04_")):
                damage_picker.select(int(model_root.get_meta("a04_damage",0)))
                _update_details()
        "a04_lod6","a04_lod8","a04_lod13":
            _a04_rebuild(int(action.trim_prefix("a04_lod")))
        "m06_move","m06_dive","m06_surface","m06_attack","m06_impact","m06_sink":
            _m06_play(action.trim_prefix("m06_"))
        "m06_lod6","m06_lod8","m06_lod13":
            if M06PreviewArt.has_model(model_root):
                _m06_rebuild(int(action.trim_prefix("m06_lod")),int(model_root.get_meta("m06_damage",0)))
        "m02_move","m02_attack","m02_impact","m02_sink":
            _m02_play(action.trim_prefix("m02_"))
        "m02_lod6","m02_lod8","m02_lod13":
            if M02PreviewArt.has_model(model_root):
                _m02_rebuild(int(action.trim_prefix("m02_lod")),int(model_root.get_meta("m02_damage",0)))
        "a06_move","a06_hover","a06_land","a06_load","a06_unload","a06_impact":
            _a06_play(action.trim_prefix("a06_"))
        "a06_lod6","a06_lod8","a06_lod13":
            _a06_rebuild(int(action.trim_prefix("a06_lod")),int(model_root.get_meta("a06_damage",0)))
        "a08_move","a08_attack","a08_impact":
            _a08_play(action.trim_prefix("a08_"))
        "a08_lod6","a08_lod8","a08_lod13":
            _a08_rebuild(int(action.trim_prefix("a08_lod")),A08PreviewArt.stage(model_root))
        "fighter_move","fighter_attack","fighter_hit","fighter_hit_explosive":
            if _role=="fighter":
                _fighter_preview_play(action.trim_prefix("fighter_"))
        "fighter_lod8","fighter_lod13":
            if _role=="fighter":
                _fighter_preview_lod(8 if action=="fighter_lod8" else 13)
        "stop":
            _studio_quick_stop()
        "a02_d0","a02_d1","a02_d2","a02_d3","a02_d4":
            if _role=="fpv":
                _a02_preview_stop()
                _sfx_preview_cancel()
                if A02PreviewArt.set_stage(model_root,int(action.right(1))):
                    status_label.text="A02 V31 · daño visual D%d" % A02PreviewArt.stage(model_root)
                    if A02PreviewArt.stage(model_root)==4:
                        var wreck:Node3D=model_root
                        A02PreviewArt.pose_wreck(wreck,0.0)
                        _sfx_preview_begin(_role,"destroy",1.45)
                        _a02_preview_tween=create_tween()
                        _a02_preview_tween.tween_method(Callable(self,"_a02_wreck_tick").bind(wreck),
                            0.0,1.0,1.45)
                        _a02_preview_tween.tween_callback(Callable(self,"_a02_preview_done").bind(wreck))
        "a02_move","a02_hover","a02_hit":
            if _role=="fpv":
                _a02_preview_play(action.trim_prefix("a02_"))
        "a01_move","a01_scan","a01_hit":
            if _role=="uav_recon":
                _a01_play(action.trim_prefix("a01_"))
        "engineer_v6_inspect","engineer_v6_pack":
            if _role=="infantry_engineer":
                _engineer_v6_run(action=="engineer_v6_inspect")
        "heli_bullet_slow":
            if _role=="attack_heli":
                _heli_play("hit_bullet",0.42)
        "heli_missile_slow":
            if _role=="attack_heli":
                _heli_play("hit_explosive",0.42)
        "heli_destroy_slow":
            if _role=="attack_heli":
                _heli_destroy(0.43)
        "g16_v6_on","g16_v6_off":
            if _role=="logistics_mobile" and model_root!=null and G16ServiceV6.has_model(model_root):
                var enabled:bool=action=="g16_v6_on"
                if enabled:
                    G16ExteriorV2.show_finish(model_root,true)
                    G16MechanicsV3.show_finish(model_root,true)
                    G16SculptV4.show_finish(model_root,true)
                    G16MaterialsV5.show_finish(model_root,true)
                if G16ServiceV6.show_finish(model_root,enabled):
                    status_label.text=("G16 V6 · manguera, conector y tapa metálica visibles" if enabled else "G16 V5 · comparación sin hardware de abastecimiento V6")
        "g16_v6_connect":
            if _role=="logistics_mobile" and model_root!=null and G16ServiceV6.has_model(model_root):
                G16ServiceV6.show_finish(model_root,true)
                _g16_play("resupply")
        "g16_v5_on","g16_v5_off":
            if _role=="logistics_mobile" and model_root!=null and G16MaterialsV5.has_model(model_root):
                var latest:bool=action=="g16_v5_on"
                if latest:
                    G16ExteriorV2.show_finish(model_root,true)
                    G16MechanicsV3.show_finish(model_root,true)
                    G16SculptV4.show_finish(model_root,true)
                if not latest and G16ServiceV6.has_model(model_root):
                    G16ServiceV6.show_finish(model_root,false)
                if G16MaterialsV5.show_finish(model_root,latest):
                    if latest and G16ServiceV6.has_model(model_root):
                        G16ServiceV6.show_finish(model_root,true)
                    status_label.text=("G16 V6 · vidrio PBR opaco y hardware restaurados" if latest else "G16 V4 · comparación sin acabado V5/V6")
        "g16_v4_on","g16_v4_off":
            if _role=="logistics_mobile" and model_root!=null and G16SculptV4.has_model(model_root):
                var on:bool=action=="g16_v4_on"
                if not on and G16ServiceV6.has_model(model_root):
                    G16ServiceV6.show_finish(model_root,false)
                if not on and G16MaterialsV5.has_model(model_root):
                    G16MaterialsV5.show_finish(model_root,false)
                if on:
                    G16ExteriorV2.show_finish(model_root,true)
                    G16MechanicsV3.show_finish(model_root,true)
                if G16SculptV4.show_finish(model_root,on):
                    if on and G16MaterialsV5.has_model(model_root):
                        G16MaterialsV5.show_finish(model_root,true)
                    if on and G16ServiceV6.has_model(model_root):
                        G16ServiceV6.show_finish(model_root,true)
                    status_label.text=("G16 V5 · carrocería, cristales y materiales restaurados" if on else "G16 V3 · comparación sin acabados V4/V5")
        "g16_v4_wreck":
            if _role=="logistics_mobile" and model_root!=null and G16SculptV4.has_model(model_root):
                _g16_v4_destroy()
        "g16_damage_0","g16_damage_1","g16_damage_2","g16_damage_3","g16_damage_4":
            if _role=="logistics_mobile" and model_root!=null and G16MechanicsV3.has_model(model_root):
                _g16_retire_tween()
                _sfx_preview_cancel()
                P06Models.restore_model_pose("logistics_mobile",model_root)
                G16ExteriorV2.show_finish(model_root,true)
                G16MechanicsV3.show_finish(model_root,true)
                var damage_level:int=int(action.trim_prefix("g16_damage_"))
                if G16MaterialsV5.has_model(model_root):
                    G16SculptV4.show_finish(model_root,true)
                    G16MaterialsV5.show_finish(model_root,true)
                    if G16MaterialsV5.set_damage(model_root,damage_level):
                        status_label.text="G16 V5 · daño visual %d/4 · metal, vidrio y calor; sin alterar HP" % damage_level
                elif G16SculptV4.has_model(model_root):
                    G16SculptV4.show_finish(model_root,true)
                    if G16SculptV4.set_damage(model_root,damage_level):
                        status_label.text="G16 V4 · daños físicos %d/4 · sin alterar HP ni logística" % damage_level
                elif G16MechanicsV3.set_damage(model_root,damage_level):
                    status_label.text="G16 V3 · daño visual %d/4 · sin afectar suministros, combate ni HP" % damage_level
        "g16_v3_on","g16_v3_off":
            if _role=="logistics_mobile" and model_root!=null:
                var show_v3:bool=action=="g16_v3_on"
                if show_v3:
                    G16ExteriorV2.show_finish(model_root,true)
                if not show_v3:
                    if G16ServiceV6.has_model(model_root):
                        G16ServiceV6.show_finish(model_root,false)
                    if G16MaterialsV5.has_model(model_root):
                        G16MaterialsV5.show_finish(model_root,false)
                    G16SculptV4.show_finish(model_root,false)
                if G16MechanicsV3.show_finish(model_root,show_v3):
                    if show_v3:
                        G16SculptV4.show_finish(model_root,true)
                        if G16MaterialsV5.has_model(model_root):
                            G16MaterialsV5.show_finish(model_root,true)
                        if G16ServiceV6.has_model(model_root):
                            G16ServiceV6.show_finish(model_root,true)
                    status_label.text=("G16 V6 · carrocería y seis suspensiones restauradas" if show_v3 else "G16 V2 · comparación de acabados anteriores")
        "g16_v2_on","g16_v2_off":
            if _role=="logistics_mobile" and model_root!=null:
                var finish_on:bool=action=="g16_v2_on"
                if not finish_on:
                    if G16ServiceV6.has_model(model_root):
                        G16ServiceV6.show_finish(model_root,false)
                    if G16MaterialsV5.has_model(model_root):
                        G16MaterialsV5.show_finish(model_root,false)
                    G16SculptV4.show_finish(model_root,false)
                    G16MechanicsV3.show_finish(model_root,false)
                if G16ExteriorV2.show_finish(model_root,finish_on):
                    if finish_on:
                        G16MechanicsV3.show_finish(model_root,true)
                        G16SculptV4.show_finish(model_root,true)
                        if G16MaterialsV5.has_model(model_root):
                            G16MaterialsV5.show_finish(model_root,true)
                        if G16ServiceV6.has_model(model_root):
                            G16ServiceV6.show_finish(model_root,true)
                    status_label.text=("G16 V6 · materiales, blindaje y mecánica restaurados" if finish_on else "G16 V1 · comparación sin acabados V2/V3/V4/V5")
        "g16_move","g16_deploy","g16_unload","g16_resupply","g16_camp","g16_pack","g16_hit":
            _g16_play(action.trim_prefix("g16_"))
        "g15_v11_on","g15_v11_off":
            if _role=="ew_mobile" and model_root!=null:
                var latest:bool=action=="g15_v11_on"
                if latest:
                    G15OpticalV10.show_finish(model_root,true)
                if G15DetailV11.show_finish(model_root,latest):
                    status_label.text=("G15 V11C · 14 placas de facción y 13 cierres sólidos" if latest else "G15 V10 · comparación sin acabado V11")
        "g15_v10_on","g15_v10_off":
            if _role=="ew_mobile" and model_root!=null and G15OpticalV10.show_finish(model_root,action=="g15_v10_on"):
                status_label.text=("G15 V11C · identidad de facción y carrocería restauradas" if action=="g15_v10_on" else "G15 V9 · cristales de comparación")
        "g15_v9_on","g15_v9_off":
            if _role=="ew_mobile" and model_root!=null:
                var v9_active:bool=action=="g15_v9_on"
                if not v9_active:
                    G15OpticalV10.show_finish(model_root,false)
                if G15SurfaceV9.show_finish(model_root,v9_active):
                    if v9_active:
                        G15OpticalV10.show_finish(model_root,true)
                    status_label.text=("G15 V9 · acero PBR, caucho y llantas mecanizadas" if action=="g15_v9_on" else "G15 V8 · acabados anteriores")
        "g15_v8_on","g15_v8_off":
            if _role=="ew_mobile" and model_root!=null:
                var v8_active:bool=action=="g15_v8_on"
                if v8_active:
                    G15ExteriorV6.show_finish(model_root,true)
                    G15MechanicalV7.show_finish(model_root,true)
                if not v8_active:
                    G15OpticalV10.show_finish(model_root,false)
                    G15SurfaceV9.show_finish(model_root,false)
                if G15ContinuityV8.show_finish(model_root,v8_active):
                    if v8_active:
                        G15SurfaceV9.show_finish(model_root,true)
                        G15OpticalV10.show_finish(model_root,true)
                    status_label.text=("G15 V8 · acero continuo, biseles y seis muelles" if v8_active else "G15 V7 · comparativa sin refinamiento continuo")
        "g15_v7_on","g15_v7_off":
            if _role=="ew_mobile" and model_root!=null:
                var v7_active:bool=action=="g15_v7_on"
                if not v7_active:
                    G15OpticalV10.show_finish(model_root,false)
                    G15SurfaceV9.show_finish(model_root,false)
                    G15ContinuityV8.show_finish(model_root,false)
                if G15MechanicalV7.show_finish(model_root,v7_active):
                    if v7_active:
                        G15ContinuityV8.show_finish(model_root,true)
                        G15SurfaceV9.show_finish(model_root,true)
                        G15OpticalV10.show_finish(model_root,true)
                    status_label.text=("G15 V8 · ejes, bajos, resortes y uniones" if v7_active else "G15 V6 · comparación sin detalles mecánicos")
        "g15_v6_on","g15_v6_off":
            if _role=="ew_mobile" and model_root!=null:
                var current_v6:bool=action=="g15_v6_on"
                if not current_v6:
                    G15OpticalV10.show_finish(model_root,false)
                    G15SurfaceV9.show_finish(model_root,false)
                    G15ContinuityV8.show_finish(model_root,false)
                    G15MechanicalV7.show_finish(model_root,false)
                if G15ExteriorV6.show_finish(model_root,current_v6):
                    if current_v6:
                        G15MechanicalV7.show_finish(model_root,true)
                        G15ContinuityV8.show_finish(model_root,true)
                        G15SurfaceV9.show_finish(model_root,true)
                        G15OpticalV10.show_finish(model_root,true)
                    status_label.text=("G15 V7 · carrocería, acero y uniones" if current_v6 else "G15 V5 · comparación anterior")
        "g15_v5_on","g15_v5_off":
            if _role=="ew_mobile" and model_root!=null:
                var current_v5:bool=action=="g15_v5_on"
                if current_v5:
                    G15AntennaV4.show_finish(model_root,true)
                if G15FinishV5.show_finish(model_root,current_v5):
                    status_label.text=(
                        "G15 V5: pernos, juntas, cableado protegido y acabados físicos"
                        if current_v5 else "G15 V4: comparación sin microdetalles")
        "g15_damage_0","g15_damage_1","g15_damage_2","g15_damage_3","g15_damage_4":
            if _role=="ew_mobile" and model_root!=null:
                _g15_retire_tween()
                _sfx_preview_cancel()
                G15AntennaV4.show_finish(model_root,true)
                G15FinishV5.show_finish(model_root,true)
                P06Models.restore_model_pose("ew_mobile",model_root)
                var stage_g15:int=int(action.get_slice("_",2))
                if G15FinishV5.set_damage(model_root,stage_g15):
                    status_label.text="G15 V5 · daño visual %d/4 · sin efectos de combate" % stage_g15
        "g15_v4_on","g15_v4_off":
            if _role=="ew_mobile" and model_root!=null:
                var v4_active:bool=action=="g15_v4_on"
                if not v4_active:
                    G15FinishV5.show_finish(model_root,false)
                if G15AntennaV4.show_finish(model_root,v4_active):
                    if v4_active:
                        G15FinishV5.show_finish(model_root,true)
                    status_label.text=(
                        "G15 V5: matrices inclinadas, pistones, juntas y carcasa real"
                        if v4_active else "G15 V3: comparación con las antenas originales")
        "g15_v3_on","g15_v3_off":
            if _role=="ew_mobile" and model_root!=null:
                var show_v3:bool=action=="g15_v3_on"
                if not show_v3:
                    G15OpticalV10.show_finish(model_root,false)
                    G15SurfaceV9.show_finish(model_root,false)
                    G15ContinuityV8.show_finish(model_root,false)
                    G15MechanicalV7.show_finish(model_root,false)
                    G15ExteriorV6.show_finish(model_root,false)
                    G15FinishV5.show_finish(model_root,false)
                    G15AntennaV4.show_finish(model_root,false)
                if G15FinishV3.show_finish(model_root,show_v3):
                    if show_v3:
                        G15AntennaV4.show_finish(model_root,true)
                        G15FinishV5.show_finish(model_root,true)
                        G15ExteriorV6.show_finish(model_root,true)
                        G15MechanicalV7.show_finish(model_root,true)
                        G15ContinuityV8.show_finish(model_root,true)
                        G15SurfaceV9.show_finish(model_root,true)
                        G15OpticalV10.show_finish(model_root,true)
                    status_label.text=(
                        "G15 V4: blindaje biselado y conjunto electrónico mejorado"
                        if show_v3 else
                        "G15 V2: comparación de la carcasa rectangular anterior")
        "g15_v2_on","g15_v2_off":
            if _role=="ew_mobile" and model_root!=null:
                var show_current:bool=action=="g15_v2_on"
                if not show_current:
                    G15OpticalV10.show_finish(model_root,false)
                    G15SurfaceV9.show_finish(model_root,false)
                    G15ContinuityV8.show_finish(model_root,false)
                    G15MechanicalV7.show_finish(model_root,false)
                    G15ExteriorV6.show_finish(model_root,false)
                    G15FinishV5.show_finish(model_root,false)
                    G15AntennaV4.show_finish(model_root,false)
                    G15FinishV3.show_finish(model_root,false)
                if G15SculptV2.show_finish(model_root,show_current):
                    if show_current:
                        G15FinishV3.show_finish(model_root,true)
                        G15AntennaV4.show_finish(model_root,true)
                        G15FinishV5.show_finish(model_root,true)
                        G15ExteriorV6.show_finish(model_root,true)
                        G15MechanicalV7.show_finish(model_root,true)
                        G15ContinuityV8.show_finish(model_root,true)
                        G15SurfaceV9.show_finish(model_root,true)
                        G15OpticalV10.show_finish(model_root,true)
                    status_label.text=(
                        "G15 V4: superficies biseladas, pasos curvos y antenas físicas"
                        if show_current else
                        "G15 V1: comparación histórica del vehículo original")
        "tank_standalone":
            OS.shell_open("https://edwinrodri12.github.io/Tarvoka/tanque/")
        "damage_0","damage_1","damage_2","damage_3","damage_4":
            var selected_stage: int=int(action.get_slice("_",1))
            if _role=="uav_recon" and A01DamageV6.has_model(model_root):
                _a01_retire_tween()
                A01Recon.restore(model_root)
                _sfx_preview_cancel()
                if A01DamageV6.set_stage(model_root,selected_stage):
                    status_label.text=(
                        "A01 V30 · %s · SOLO ARTE · sin cambios a HP, visión o combate" %
                        A01DamageV6.STAGES[selected_stage])
                    if selected_stage==4:
                        var wreck:Node3D=model_root
                        A01DamageV6.pose_crash(wreck,0.0)
                        _sfx_preview_begin(_role,"destroy",1.65)
                        _a01_tween=create_tween()
                        _a01_tween.tween_method(Callable(self,"_a01_crash_tick").bind(wreck),
                            0.0,1.0,1.65).set_trans(Tween.TRANS_LINEAR)
            elif InfantryV1.supports(_role):
                _infantry_retire_tween()
                _engineer_v6_retire_tween()
                _sfx_preview_cancel()
                if InfantryV1.set_damage(model_root,selected_stage):
                    if selected_stage==4:
                        P06Models.pose_model(_role,model_root,"idle",1.0)
                    else:
                        P06Models.pose_model(_role,model_root,"idle",0.0)
                    status_label.text="Infantería · daños D%d · solo arte 3D" % selected_stage
                    if _role=="infantry_medic":
                        _medic_web_entry_report.call_deferred()
                    elif _role=="line" and OS.has_feature("web"):
                        _guard_web_entry_report.call_deferred()
            elif _role=="attack_heli":
                _heli_select_damage(selected_stage)
            else:
                _set_damage(selected_stage)
        "p06_fleet_move","p06_fleet_attack":
            if _role=="apc":
                _show_p06_fleet(8)
                _animate_p06_fleet(
                    "move_turn" if action=="p06_fleet_move" else "attack")
        "p06_fleet_close":
            if _role=="apc":
                _hide_p06_fleet()
        "g11_attack_slow":
            _g11_play("attack",0.35)
        "g11_turn_left":
            _studio_g11_animated_turn(-1)
        "g11_turn_right":
            _studio_g11_animated_turn(1)
        "g11_slope":
            if _g11_context_v25==null:
                _g11_battle_context_v25("temperate")
            _g11_battle_gear_v32("slope")
        "g11_battle_move","g11_battle_attack":
            if _g11_context_v25==null:
                _g11_battle_context_v25("temperate")
            _g11_battle_action_v29(
                "move" if action=="g11_battle_move" else "attack")
        "g11_battle_close":
            _g11_close_context_v25()
        "g13_scan","g13_aim_air","g13_aim_ground","g13_aim_legacy":
            var pose_kind: String=(
                "scan" if action=="g13_scan" else
                "aim" if action=="g13_aim_legacy" else
                "aim_air" if action=="g13_aim_air" else "aim_ground")
            _studio_g13_animated_pose(pose_kind)
        "g13_attack_air","g13_attack_ground":
            _g13_attack_v4(
                "attack_air" if action=="g13_attack_air" else "attack_ground")
        _:
            _studio_quick_action(action)

func _studio_g13_animated_pose(kind: String) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if kind not in ["move","scan","aim","aim_air","aim_ground"]:
        return
    _g13_retire_tween()
    var art: Node3D=model_root
    P06Models.restore_model_pose("aa_mobile",art)
    _sfx_preview_begin("aa_mobile",kind,1.75 if kind=="scan" else 1.25)
    _g13_v4_tick(0.01,art,kind)
    _g13_v4_tween=art.create_tween()
    _g13_v4_tween.tween_method(
        Callable(self,"_g13_v4_tick").bind(art,kind),0.01,0.99,
        1.75 if kind=="scan" else 1.25)
    _g13_v4_tween.tween_callback(Callable(self,"_g13_v4_done").bind(art))
    status_label.text="G13 · "+kind.replace("_"," ")+" · animación completa"

func _studio_g11_animated_turn(direction: int) -> void:
    if _role!="mlrs" or model_root==null or not G11Rig.has_rig(model_root):
        return
    if _g11_turn_tween!=null and _g11_turn_tween.is_running():
        _g11_turn_tween.kill()
    _g11_animation=""
    var art: Node3D=model_root
    var heading:=Vector2i(-1 if direction<0 else 1,-1)
    G11Rig.pose(art,"move",0.01,heading)
    _g11_turn_tween=art.create_tween()
    _g11_turn_tween.tween_method(
        Callable(self,"_studio_g11_turn_tick").bind(art,heading),0.01,0.99,1.20)
    _g11_turn_tween.tween_callback(
        Callable(self,"_studio_g11_turn_done").bind(art))
    status_label.text="G11 V32 · giro diferencial de orugas en reproducción"

func _studio_g11_turn_tick(t: float,art: Node3D,heading: Vector2i) -> void:
    if is_instance_valid(art):
        G11Rig.pose(art,"move",t,heading)

func _studio_g11_turn_done(art: Node3D) -> void:
    if is_instance_valid(art):
        G11Rig.restore(art)

# Reset the original Godot camera AND any specialized G16 close-up.
# Otherwise the shared "Restablecer cámara" button did not exit hose view.
func _studio_review_reset_camera() -> void:
    if _role=="bomber":
        _a08_look("general")
    if _role=="infantry_medic":
        _medic_cancel_spin()
        _infantry_helmet_focus=false
    _fighter_stop_spin()
    _fighter_review_focus="general"
    _a02_hide_inspection_fill()
    _a02_review_stop()
    _a02_review_focus="general"
    if _g16_review_tween!=null and _g16_review_tween.is_running():
        _g16_review_tween.kill()
    if _a01_review_tween!=null and _a01_review_tween.is_running():
        _a01_review_tween.kill()
    _g16_review_focus="general"
    _a01_review_focus="general"
    _reset_camera()

# A02 inspection operates on the original viewport and existing sculpture.
func _a02_review_stop()->void:
    if _a02_review_tween!=null and _a02_review_tween.is_running():
        _a02_review_tween.kill()
    _a02_review_tween=null

# Neutral camera-only fill for the lower inspection view. Never changes
# shared environment, other models, gameplay or the authored sculpture.
func _a02_hide_inspection_fill()->void:
    if is_instance_valid(_a02_inspection_fill):
        _a02_inspection_fill.hide()

func _a02_sync_inspection_fill()->void:
    if _role!="fpv" or _a02_review_focus!="inferior" or not is_instance_valid(camera) or not is_instance_valid(model_root):
        _a02_hide_inspection_fill()
        return
    if not is_instance_valid(_a02_inspection_fill):
        _a02_inspection_fill=DirectionalLight3D.new()
        _a02_inspection_fill.name="A02_StudioLowerInspectionFill"
        _a02_inspection_fill.light_color=Color.WHITE
        _a02_inspection_fill.light_energy=0.55
        _a02_inspection_fill.shadow_enabled=false
        camera.add_child(_a02_inspection_fill)
    _a02_inspection_fill.show()

func _a02_review_look(yaw:float,focus:String)->void:
    if _role!="fpv" or not is_instance_valid(model_root) or not bool(model_root.get_meta(A02PreviewArt.FLAG,false)):
        return
    _a02_review_stop()
    _a02_review_focus=focus if focus in ["general","superior","inferior"] else "general"
    _yaw=yaw
    model_root.rotation_degrees.y=yaw
    _update_camera()

func _a02_review_spin_tick(angle:float,art:Node3D)->void:
    if _role=="fpv" and is_instance_valid(art) and art==model_root:
        _yaw=angle
        art.rotation_degrees.y=angle

func _a02_review_spin()->void:
    if _role!="fpv" or not is_instance_valid(model_root) or not bool(model_root.get_meta(A02PreviewArt.FLAG,false)):
        return
    _a02_review_stop()
    _a02_review_focus="general"
    _update_camera()
    _a02_review_tween=create_tween()
    _a02_review_tween.tween_method(Callable(self,"_a02_review_spin_tick").bind(model_root),
        _yaw,_yaw+360.0,7.0).set_trans(Tween.TRANS_LINEAR)

# A01 cameras operate in the same Godot SubViewport.  No tactical fog,
# combat target acquisition or fake aircraft is introduced by this rig.
func _a01_review_look(yaw:float,focus:String)->void:
    if _role!="uav_recon" or model_root==null or not A01Finish.has_model(model_root):
        return
    if _a01_review_tween!=null and _a01_review_tween.is_running():
        _a01_review_tween.kill()
    _a01_review_focus=focus if focus in ["general","optica","cola","superior"] else "general"
    _yaw=yaw
    model_root.rotation_degrees.y=yaw
    _update_camera()
    if status_label!=null:
        status_label.text="A01 V30 · %s · LOD%d · dron 3D sin armamento" % [
            _a01_review_focus,_a01_review_lod]

# Switch REAL Godot LOD in the existing Studio viewport. Preserve the
# selected faction, 360 camera preset and cumulative D0-D4 artwork. There
# is never a second viewer, a duplicate actor or a gameplay-stat change.
func _a01_review_set_lod(lod:int)->bool:
    if _role!="uav_recon" or preview==null or model_root==null or (
            lod not in [8,13]):
        return false
    if not A01NoseOpticsV10.has_model(model_root) or not A01AirframeV11.has_model(model_root) or not A01WingRootV12.has_model(model_root) or not A01TailOpticsV13.has_model(model_root) or not A01DamageFinishV14.has_model(model_root) or not A01AtmosphereV15.has_model(model_root):
        return false
    if lod==_a01_review_lod:
        return true
    var before_damage:int=A01DamageV6.stage(model_root)
    if before_damage<0:
        return false
    var candidate:Node3D=P06Models.build("uav_recon",_faction,true,lod)
    if candidate==null:
        return false
    if not A01NoseOpticsV10.has_model(candidate) or not A01AirframeV11.has_model(candidate) or not A01WingRootV12.has_model(candidate) or not A01TailOpticsV13.has_model(candidate) or not A01DamageFinishV14.has_model(candidate) or not A01AtmosphereV15.has_model(candidate) or (
            not A01DamageV6.set_stage(candidate,before_damage)):
        candidate.free()
        return false
    # Animated scan and orbit must not retain stale nodes after rebuild.
    _a01_retire_tween()
    _sfx_preview_cancel()
    if _a01_review_tween!=null and _a01_review_tween.is_running():
        _a01_review_tween.kill()
    var previous:Node3D=model_root
    preview.remove_child(previous)
    previous.queue_free()
    model_root=candidate
    preview.add_child(model_root)
    _a01_review_lod=lod
    if a01_lod_readout!=null:
        a01_lod_readout.text=(
            "Calidad activa: LOD13 · detalle" if lod==13 else
            "Calidad activa: LOD8 · Android")
    model_root.rotation_degrees.y=_yaw
    if faction_picker!=null:
        faction_picker.visible=true
        faction_picker.select(_faction)
    _update_camera()
    _update_details()
    if status_label!=null:
        status_label.text="A01 V30 · LOD%d · cámara %s · daño D%d · facción conservada" % [
            lod,_a01_review_focus,before_damage]
    return true

func _a01_review_spin_tick(angle:float)->void:
    if _role!="uav_recon" or model_root==null:
        return
    _yaw=angle
    model_root.rotation_degrees.y=angle

func _a01_review_spin()->void:
    if _role!="uav_recon" or model_root==null or not A01Finish.has_model(model_root):
        return
    if _a01_review_tween!=null and _a01_review_tween.is_running():
        _a01_review_tween.kill()
    _a01_review_focus="general"
    _update_camera()
    _a01_review_tween=create_tween()
    _a01_review_tween.tween_method(Callable(self,"_a01_review_spin_tick"),
        _yaw,_yaw+360.0,7.0).set_trans(Tween.TRANS_LINEAR)
    if status_label!=null:
        status_label.text="A01 V30 · giro 360° · LOD%d · visor 3D TARVOKA" % _a01_review_lod

# G16 V6 native camera presets: same SubViewport and real 3D geometry.
# These are inspection tools only; the playable logistics rules do not change.
func _g16_review_look(yaw: float, focus: String) -> void:
    if _role!="logistics_mobile" or model_root==null or not G16ServiceV6.has_model(model_root):
        return
    if _g16_review_tween!=null and _g16_review_tween.is_running():
        _g16_review_tween.kill()
    _g16_review_focus=focus if focus in ["general","suministros","bajos"] else "general"
    _yaw=yaw
    model_root.rotation_degrees.y=yaw
    if _g16_review_focus=="suministros":
        # A static camera inspection replaces the service animation. Stop
        # its audio and retire paused as well as running native tweens.
        _g16_retire_tween()
        _sfx_preview_cancel()
        G16ServiceV6.show_finish(model_root,true)
        P06Models.restore_model_pose("logistics_mobile",model_root)
        P06Models.pose_model("logistics_mobile",model_root,"resupply",1.0)
    _update_camera()
    if status_label!=null:
        status_label.text="G16 V6 · %s · inspección real del mismo modelo 3D" % (
            "suministros desplegados" if focus=="suministros" else (
                "seis ruedas y bajos" if focus=="bajos" else "vista 360°"))

func _g16_review_spin_tick(angle:float) -> void:
    if _role!="logistics_mobile" or model_root==null:
        return
    _yaw=angle
    model_root.rotation_degrees.y=angle

func _g16_review_spin() -> void:
    if _role!="logistics_mobile" or model_root==null or not G16ServiceV6.has_model(model_root):
        return
    if _g16_review_tween!=null and _g16_review_tween.is_running():
        _g16_review_tween.kill()
    _g16_review_focus="general"
    _update_camera()
    _g16_review_tween=create_tween()
    _g16_review_tween.tween_method(
        Callable(self,"_g16_review_spin_tick"),_yaw,_yaw+360.0,7.0
    ).set_trans(Tween.TRANS_LINEAR)
    if status_label!=null:
        status_label.text="G16 V6 · giro real de 360° en visor online TARVOKA"

# The same SubViewport, camera, scene and role/faction controls are reused.
# V1 and V2 are real Godot MeshInstance3D trees, not image swaps.
func _infantry_review_focus(closeup: bool) -> void:
    if _guard_integral_view_active():
        _guard_integral_view_set("head" if closeup else "body")
        return
    if model_root==null or not InfantryV1.supports(_role):
        return
    if closeup and infantry_review_lod!=13:
        _infantry_review_lod(13)
    if _role in ["infantry_medic","infantry_sniper","infantry_logistic"]:
        _medic_cancel_spin()
    _infantry_helmet_focus=closeup
    _update_camera()
    if status_label!=null:
        status_label.text=(
            "Infantería · acercamiento real al casco y cuello, mismo modelo 3D"
            if closeup else "Infantería · cuerpo completo sin recorte, mismo visor 3D")
    if _role=="infantry_medic":
        _medic_web_entry_report.call_deferred()

func _infantry_review_edition() -> String:
    if not infantry_review_v2:
        return "V1"
    if _role=="line" and is_instance_valid(model_root) and bool(model_root.get_meta(GuardGripReview.FLAG,false)):
        if model_root.has_meta(GuardMaskReview.FLAG):
            return "V2 LOD8 · máscara inferior (experimental)"
        if model_root.has_meta(GuardJawReview.FLAG):
            return "V2 LOD8 · mandíbula (experimental)"
        if model_root.has_meta(GuardFaceFinish.FLAG):
            return "V2 LOD8 · protección facial (revisión)"
        if model_root.has_meta(GuardArmorFinish.FLAG):
            return "V2 LOD8 · blindaje y mochila (revisión)"
        if model_root.has_meta(GuardHelmetTrim.FLAG):
            return "V2 LOD8 · insignia curva (revisión)"
        if model_root.has_meta(GuardBootFinish.FLAG):
            return "V2 LOD8 · casco y botas (revisión)"
        return "V2 LOD8 · acabado curvo" if model_root.has_meta(GuardShoulderReview.FLAG) else "V2 LOD8 · agarre físico"
    if _role=="infantry_medic" and is_instance_valid(model_root):
        return str(_medic_preview_report().get("revision","unverified"))
    if _role=="infantry_logistic" and is_instance_valid(model_root) and bool(model_root.get_meta(P06Models.LOGISTIC_STUDIO_PREVIEW,false)):
        if model_root.has_meta(LogisticCanteenReview.LOGISTIC_CANTEEN_V95):
            return "V95-review" if LogisticCanteenReview.candidate_visible(model_root) else "unverified"
        return "V94.5" if LogisticPackReview.logistic_pack_visible_v94(model_root) else "unverified"
    if _role=="infantry_sniper" and is_instance_valid(model_root) and bool(model_root.get_meta("tarvoka_sniper_studio_preview_v97",false)) and bool(model_root.get_meta("tarvoka_sniper_rounded_crown_v97",false)):
        return "V97 · revisión"
    if _role=="infantry_engineer" and model_root!=null:
        if EngineerDorsalV12.is_visible(model_root):
            if EngineerOuterV17.has_model(model_root) and bool(
                    model_root.get_meta("tarvoka_engineer_v17_visible",false)):
                return "V17"
            if EngineerSilhouetteV16.has_model(model_root) and bool(
                    model_root.get_meta("tarvoka_engineer_v16_visible",false)):
                return "V16"
            if EngineerGearV15.has_model(model_root) and bool(
                    model_root.get_meta("tarvoka_engineer_gear_v15_visible",false)):
                return "V15"
            if EngineerContourV14.has_model(model_root) and bool(
                    model_root.get_meta(
                    "tarvoka_engineer_v14_contours_visible",false)):
                return "V14"
            if EngineerSmoothV13.has_model(model_root) and bool(
                    model_root.get_meta(
                    "tarvoka_engineer_v13_smoothed_visible",false)):
                return "V13"
            return "V12"
        if EngineerMechanicsV11.has_model(model_root):
            return "V11"
        if EngineerFinishV9.has_model(model_root):
            return "V9"
    return "V2"

func _engineer_v12_compare(new_finish: bool) -> void:
    if _role!="infantry_engineer" or model_root==null:
        return
    if EngineerDorsalV12.show_finish(model_root,new_finish):
        status_label.text=("Ingeniero V12 · estuches dorsales y escudo esculpido 3D"
            if new_finish else "Ingeniero V11 · comparativa del acabado anterior")


# The shared 3D viewport toggles only V12.3 closed interior anatomy.
# Original armature, V12.2 armor, camera and gameplay remain unchanged.
func _engineer_v123_compare(sealed: bool) -> void:
    if _role!="infantry_engineer" or model_root==null:
        return
    if not EngineerDorsalV12.is_visible(model_root):
        EngineerDorsalV12.show_finish(model_root,true)
    if EngineerDorsalV12.show_seals(model_root,sealed):
        status_label.text=(
            "Ingeniero V12.3 · casco, cuello, torso y articulaciones sellados en 3D"
            if sealed else
            "Ingeniero V12.2 · comparativa sin sellado interior")


# Identical camera, paint and real native mesh: toggle the smooth V13
# vertices/normals, not a flat stand-in or new separate scene.
func _engineer_v13_compare(smooth: bool) -> void:
    if _role!="infantry_engineer" or model_root==null:
        return
    if not EngineerDorsalV12.is_visible(model_root):
        EngineerDorsalV12.show_finish(model_root,true)
    EngineerOuterV17.show_finish(model_root,false)
    EngineerSilhouetteV16.show_contours(model_root,false)
    # V14 snapshots are V13 meshes, so toggles must happen IN ORDER:
    # V14->V13->V12.3 when hiding; V12.3->V13 when showing.
    # Otherwise a last-step V14 reset would accidentally restore V13's
    # helmet while the status claimed the true polygonal V12.3 comparison.
    if not smooth:
        EngineerContourV14.show_contours(model_root,false)
    if EngineerSmoothV13.show_smoothing(model_root,smooth):
        if smooth:
            EngineerContourV14.show_contours(model_root,false)
        status_label.text=(
            "Ingeniero V13 · blindaje curvo, casco y extremidades suavizados"
            if smooth else
            "Ingeniero V12.3 · mallas poligonales originales")


# Change only real mesh resources and transforms on the SAME Godot scene.
# The helmet's eye alignment, eight faction paints and animated bones remain
# on the original unit; no additional character is instantiated.
func _engineer_v14_compare(refined: bool) -> void:
    if _role!="infantry_engineer" or model_root==null:
        return
    if not EngineerDorsalV12.is_visible(model_root):
        EngineerDorsalV12.show_finish(model_root,true)
    EngineerSmoothV13.show_smoothing(model_root,true)
    # Roll back V17 exterior first, then V16 body before older comparisons.
    EngineerOuterV17.show_finish(model_root,false)
    EngineerSilhouetteV16.show_contours(model_root,false)
    # Prevent the gear revision from leaking into a pure V13/V14 comparison.
    EngineerGearV15.show_finish(model_root,false)
    if EngineerContourV14.show_contours(model_root,refined):
        status_label.text=(
            "Ingeniero V14 · casco, cuello, hombros y peto anatómicos"
            if refined else
            "Ingeniero V13 · comparación con proporciones anteriores")


func _engineer_v15_compare(refined: bool) -> void:
    if _role!="infantry_engineer" or model_root==null:
        return
    if not EngineerDorsalV12.is_visible(model_root):
        EngineerDorsalV12.show_finish(model_root,true)
    EngineerOuterV17.show_finish(model_root,false)
    EngineerSilhouetteV16.show_contours(model_root,false)
    EngineerSmoothV13.show_smoothing(model_root,true)
    EngineerContourV14.show_contours(model_root,true)
    if EngineerGearV15.show_finish(model_root,refined):
        status_label.text=(
            "Ingeniero V15 · fusil y equipo con contornos redondeados"
            if refined else
            "Ingeniero V14 · equipo táctico anterior")


# V16 compares the real anatomical torso, waist and limb meshes with
# exactly the SAME native SubViewport, materials and animated rig.
func _engineer_v16_compare(refined: bool) -> void:
    if _role!="infantry_engineer" or model_root==null:
        return
    if not EngineerDorsalV12.is_visible(model_root):
        EngineerDorsalV12.show_finish(model_root,true)
    EngineerOuterV17.show_finish(model_root,false)
    EngineerSmoothV13.show_smoothing(model_root,true)
    EngineerContourV14.show_contours(model_root,true)
    EngineerGearV15.show_finish(model_root,true)
    if EngineerSilhouetteV16.show_contours(model_root,refined):
        status_label.text=(
            "Ingeniero V16 · tronco, cintura y piernas con silueta anatómica"
            if refined else
            "Ingeniero V15 · proporciones originales de cuerpo")


func _engineer_v17_compare(refined: bool) -> void:
    if _role!="infantry_engineer" or model_root==null:
        return
    if not EngineerDorsalV12.is_visible(model_root):
        EngineerDorsalV12.show_finish(model_root,true)
    EngineerSmoothV13.show_smoothing(model_root,true)
    EngineerContourV14.show_contours(model_root,true)
    EngineerGearV15.show_finish(model_root,true)
    EngineerSilhouetteV16.show_contours(model_root,true)
    if EngineerOuterV17.show_finish(model_root,refined):
        status_label.text=(
            "Ingeniero V17 · coraza exterior y hombreras anatómicas cerradas"
            if refined else
            "Ingeniero V16 · coraza exterior anterior, mismo visor")


func _infantry_review_look(yaw: float, perspective: String) -> void:
    if model_root==null or not InfantryV1.supports(_role):
        return
    if _role in ["infantry_medic","infantry_sniper","infantry_logistic"]:
        _medic_cancel_spin()
    elif infantry_360_tween!=null and infantry_360_tween.is_running():
        infantry_360_tween.kill()
    _yaw=yaw
    model_root.rotation_degrees.y=yaw
    _update_camera()
    status_label.text="Infantería %s · ángulo %s · mismo visor 3D" % [
        _infantry_review_edition(),perspective]
    if _role=="infantry_logistic":
        _medic_web_entry_report.call_deferred()

func _infantry_review_spin_tick(angle: float) -> void:
    if model_root==null or not InfantryV1.supports(_role):
        return
    _yaw=angle
    model_root.rotation_degrees.y=angle

# Invalidate the actual Tween, not just its camera envelope. A paused
# turntable also owns its callback until killed. Clear the reference before
# changing roles, models or categories so it cannot rotate the next model.
func _medic_cancel_spin() -> void:
    if infantry_360_tween!=null and infantry_360_tween.is_valid():
        infantry_360_tween.kill()
    infantry_360_tween=null

func _medic_spin_done() -> void:
    if _role!="infantry_medic":
        return
    infantry_360_tween=null
    _update_camera()

# The sniper owns its actual mesh, not the next selection in the shared Studio.
func _sniper_cancel_pose()->void:
    if _infantry_tween!=null and _infantry_tween.is_valid():
        _infantry_tween.kill()
    _infantry_tween=null

func _sniper_cancel_motion()->void:
    _medic_cancel_spin()
    _sniper_cancel_pose()

func _sniper_motion_owned(art: Node3D)->bool:
    return _role=="infantry_sniper" and is_instance_valid(art) and art==model_root and category_picker!=null and category_picker.selected==0

func _sniper_spin_tick(angle: float,art: Node3D)->void:
    if _sniper_motion_owned(art):
        _infantry_review_spin_tick(angle)

func _sniper_spin_done(art: Node3D)->void:
    if _sniper_motion_owned(art):
        infantry_360_tween=null
        _update_camera()

func _sniper_pose_tick(t: float,kind: String,art: Node3D)->void:
    if _sniper_motion_owned(art):
        P06Models.pose_model("infantry_sniper",art,kind,t,Vector2i(0,-1))
        _sfx_preview_tick(t)

func _sniper_pose_done(art: Node3D)->void:
    if _sniper_motion_owned(art):
        _infantry_tween=null

func _infantry_review_spin() -> void:
    if model_root==null or not InfantryV1.supports(_role):
        return
    if _role=="infantry_medic":
        _medic_cancel_spin()
        _medic_camera_fit(true)
    elif _role=="infantry_logistic":
        _logistic_cancel_motion()
        P06Models.pose_model(_role,model_root,"idle",0.0,Vector2i(0,-1))
        _logistic_camera_fit(true)
    elif _role=="infantry_sniper":
        _medic_cancel_spin()
        _sniper_camera_fit(true)
    elif infantry_360_tween!=null and infantry_360_tween.is_running():
        infantry_360_tween.kill()
    infantry_360_tween=create_tween()
    if _role=="infantry_logistic":
        var logistic_art: Node3D=model_root
        infantry_360_tween.tween_method(Callable(self,"_logistic_spin_tick").bind(logistic_art),_yaw,_yaw+360.0,6.0).set_trans(Tween.TRANS_LINEAR)
        infantry_360_tween.tween_callback(Callable(self,"_logistic_spin_done").bind(logistic_art))
    elif _role=="infantry_sniper":
        var sniper_art: Node3D=model_root
        infantry_360_tween.tween_method(Callable(self,"_sniper_spin_tick").bind(sniper_art),_yaw,_yaw+360.0,6.0).set_trans(Tween.TRANS_LINEAR)
        infantry_360_tween.tween_callback(Callable(self,"_sniper_spin_done").bind(sniper_art))
    else:
        infantry_360_tween.tween_method(Callable(self,"_infantry_review_spin_tick"),
            _yaw,_yaw+360.0,6.0).set_trans(Tween.TRANS_LINEAR)
    if _role=="infantry_medic":
        infantry_360_tween.tween_callback(Callable(self,"_medic_spin_done"))
        if OS.has_feature("web"):
            _medic_web_entry_report.call_deferred()
    status_label.text="Infantería %s · revisión 360° real en Godot" % (
        _infantry_review_edition())

# A01 reconnaissance V1 preview uses the same actual Godot SubViewport.
# No synthetic fog reveal and no attack capability are created by this rig.
func _a02_preview_stop()->void:
    if _a02_preview_tween!=null and _a02_preview_tween.is_running():
        _a02_preview_tween.kill()
    if _role=="fpv" and is_instance_valid(model_root):
        P06Models.restore_model_pose("fpv",model_root)

func _a02_preview_play(kind:String)->void:
    if _role!="fpv" or not is_instance_valid(model_root) or kind not in ["move","hover","hit"]:
        return
    _a02_preview_stop()
    if A02PreviewArt.stage(model_root)==4:
        status_label.text="A02 V31 · restaurar D0 antes de reproducir."
        return
    var art:Node3D=model_root
    _sfx_preview_begin(_role,kind,2.4 if kind=="hover" else 1.5)
    _a02_preview_tween=create_tween()
    _a02_preview_tween.tween_method(Callable(self,"_a02_preview_tick").bind(art,kind),
        0.0,1.0,2.4 if kind=="hover" else 1.5)
    _a02_preview_tween.tween_callback(Callable(self,"_a02_preview_done").bind(art))
    status_label.text="A02 V31 · demostración visual: "+kind

func _a02_preview_tick(progress:float,art:Node3D,kind:String)->void:
    if is_instance_valid(art) and art==model_root and _role=="fpv":
        P06Models.pose_model("fpv",art,kind,progress)
        _sfx_preview_tick(progress)

func _a02_wreck_tick(progress:float,art:Node3D)->void:
    if is_instance_valid(art) and art==model_root and _role=="fpv":
        A02PreviewArt.pose_wreck(art,progress)
        _sfx_preview_tick(progress)

func _a02_preview_done(art:Node3D)->void:
    if is_instance_valid(art) and art==model_root and _role=="fpv":
        P06Models.restore_model_pose("fpv",art)

func _a01_play(kind:String)->void:
    if _role!="uav_recon" or model_root==null or not A01Recon.has_model(model_root):
        return
    if kind not in A01Recon.VALID_POSES:
        return
    if A01DamageV6.has_model(model_root) and A01DamageV6.stage(model_root)==4 and kind in ["move","scan"]:
        status_label.text="A01 V30 · aeronave destruida, selecciona D0 para reparar."
        return
    _a01_retire_tween()
    var art:Node3D=model_root
    A01Recon.restore(art)
    if A01DamageV6.stage(art)==4:
        A01DamageV6.pose_crash(art,1.0)
    if kind=="idle":
        _sfx_preview_cancel()
        return
    _sfx_preview_begin(_role,kind,2.8 if kind=="scan" else 1.5)
    _a01_tween=create_tween()
    _a01_tween.tween_method(Callable(self,"_a01_tick").bind(art,kind),
        0.0,1.0,2.8 if kind=="scan" else 1.5)
    _a01_tween.tween_callback(Callable(self,"_a01_done").bind(art))
    status_label.text="A01 V30 · %s · animación óptica 3D, sin alterar niebla" % kind

func _a01_tick(progress:float,art:Node3D,kind:String)->void:
    if is_instance_valid(art):
        A01Recon.pose(art,kind,progress)
        if art==model_root and _role=="uav_recon":
            _sfx_preview_tick(progress)

func _a01_crash_tick(progress:float,art:Node3D)->void:
    if is_instance_valid(art) and art==model_root and _role=="uav_recon":
        A01DamageV6.pose_crash(art,progress)
        _sfx_preview_tick(progress)

func _a01_done(art:Node3D)->void:
    if is_instance_valid(art):
        A01Recon.restore(art)

# Rebuild the actual native Godot mesh inside the existing SubViewport.
# Preserve faction, damage, camera heading and comparison revision.
func _build_infantry_review(role: String,faction: int,lod: int)->Node3D:
    var art: Node3D=P06Models.build_studio_infantry(role,faction,lod)
    if role=="line" and lod==8 and _guard_grip_requested:
        if art==null or not GuardLod8Review.seat_damage(art) or not GuardGripReview.apply(art):
            if art!=null:
                art.free()
            return null
        if _guard_finish_requested and not GuardShoulderReview.apply(art):
            art.free()
            return null
        if _guard_detail_requested and not GuardBootFinish.apply(art):
            art.free()
            return null
        if _guard_trim_requested and not GuardHelmetTrim.apply(art):
            art.free()
            return null
        if _guard_armor_requested and (not GuardArmorFinish.apply(art) or not GuardPackFinish.apply(art)):
            art.free()
            return null
        if _guard_face_requested and not GuardFaceFinish.apply(art):
            art.free()
            return null
        if _guard_face_requested and _guard_lower_face_review>=1 and not GuardJawReview.apply(art):
            art.free()
            return null
        if _guard_face_requested and _guard_lower_face_review==2 and not GuardMaskReview.apply(art):
            art.free()
            return null
    if role=="infantry_logistic" and lod==13 and _logistic_v95_requested:
        if art==null or not LogisticCanteenReview.apply_candidate(art):
            if art!=null:
                art.free()
            return null
    return art

# A lower-face comparison must not rebuild unrelated coplanar body
# surfaces or refit the camera: it is a three-resource transaction.
# Build a validated donor off-tree, then transfer only the actual jaw
# geometry/materials. Retain the live rig, current pose, damage and viewport.
func _guard_face_cache_clear(owner_id: int)->void:
    if _guard_face_cache_owner_id!=owner_id:
        return
    _guard_face_cache.clear()
    _guard_face_cache_owner_id=0
    _guard_face_cache_builds=0
    _guard_face_cache_hits=0

func _guard_face_rows(actor: Node3D)->Array[Dictionary]:
    var rows: Array[Dictionary]=[]
    if not is_instance_valid(actor):
        return rows
    var head: Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if head==null:
        return rows
    for label in [GuardJawReview.CHEEK%-1,GuardJawReview.CHEEK%1,GuardJawReview.CHIN]:
        var part: MeshInstance3D=head.get_node_or_null(NodePath(label)) as MeshInstance3D
        if not GuardFaceFinish._valid(part,head):
            return []
        rows.append({"mesh":part.mesh,"material":part.material_override,"transform":part.transform})
    return rows

func _guard_swap_lower_face()->bool:
    if not is_instance_valid(model_root) or not model_root.has_meta(GuardFaceFinish.FLAG):
        return false
    var owner_id: int=model_root.get_instance_id()
    var previous_variant: int=2 if model_root.has_meta(GuardMaskReview.FLAG) else (1 if model_root.has_meta(GuardJawReview.FLAG) else 0)
    var current: Array[Dictionary]=_guard_face_rows(model_root)
    if current.size()!=3:
        return false
    var same_owner: bool=_guard_face_cache_owner_id==owner_id
    if same_owner and _guard_face_cache.has(previous_variant) and _guard_face_cache[previous_variant]!=current:
        # A changed live resource is not silently replaced from stale cache.
        return false
    var cached: bool=same_owner and _guard_face_cache.has(_guard_lower_face_review)
    var target: Array[Dictionary]=[]
    if cached:
        target.assign(_guard_face_cache[_guard_lower_face_review])
    else:
        var donor: Node3D=_build_infantry_review("line",_faction,8)
        if donor==null:
            return false
        target=_guard_face_rows(donor)
        donor.free()
    if target.size()!=3:
        return false
    var live_parts: Array[MeshInstance3D]=[]
    var labels: Array[String]=[GuardJawReview.CHEEK%-1,GuardJawReview.CHEEK%1,GuardJawReview.CHIN]
    for index in range(3):
        var live: MeshInstance3D=model_root.find_child(labels[index],true,false) as MeshInstance3D
        var mesh: Mesh=target[index]["mesh"] as Mesh
        var old: Mesh=current[index]["mesh"] as Mesh
        if live==null or mesh==null or old==null or not target[index]["material"] is StandardMaterial3D or target[index]["transform"]!=current[index]["transform"] or not GuardFaceFinish._same_bounds(mesh.get_aabb(),old.get_aabb()):
            return false
        var expected: int=44 if index==2 else (80 if _guard_lower_face_review==2 else 120)
        if _guard_lower_face_review==0:
            if not mesh is SphereMesh:
                return false
        elif not mesh is ArrayMesh or mesh.get_faces().size()!=expected*3:
            return false
        live_parts.append(live)
    # Commit only after all three candidates and their envelopes are valid.
    if not same_owner:
        _guard_face_cache_clear(_guard_face_cache_owner_id)
        _guard_face_cache_owner_id=owner_id
        model_root.tree_exiting.connect(_guard_face_cache_clear.bind(owner_id),CONNECT_ONE_SHOT)
    _guard_face_cache[previous_variant]=current
    for index in range(3):
        var part: MeshInstance3D=live_parts[index]
        part.mesh=target[index]["mesh"] as Mesh
        if index<2:
            if _guard_lower_face_review==2:
                part.material_override=live_parts[2].material_override
            elif previous_variant==2:
                part.material_override=target[index]["material"] as Material
    if _guard_lower_face_review>=1:
        model_root.set_meta(GuardJawReview.FLAG,true)
    elif model_root.has_meta(GuardJawReview.FLAG):
        model_root.remove_meta(GuardJawReview.FLAG)
    if _guard_lower_face_review==2:
        model_root.set_meta(GuardMaskReview.FLAG,true)
    elif model_root.has_meta(GuardMaskReview.FLAG):
        model_root.remove_meta(GuardMaskReview.FLAG)
    _guard_face_cache[_guard_lower_face_review]=_guard_face_rows(model_root)
    if cached:
        _guard_face_cache_hits+=1
    else:
        _guard_face_cache_builds+=1
    _update_details()
    if OS.has_feature("web"):
        _guard_web_entry_report.call_deferred()
    return true

# Re-selecting an already installed facial edition is a no-op, not a
# model rebuild. Validate the actual live mesh envelope first.
# Only an actual native button callback advances this read-only Web QA receipt.
func _guard_face_button(variant: int)->void:
    var before_actor: int=model_root.get_instance_id() if is_instance_valid(model_root) else 0
    var before_variant: int=_guard_lower_face_review
    var before_builds: int=_guard_face_cache_builds
    var before_hits: int=_guard_face_cache_hits
    var accepted: bool=_guard_grip_compare(true,true,true,true,true,true,variant)
    if OS.has_feature("web"):
        _guard_face_click_serial+=1
        _guard_face_click_receipt={"serial":_guard_face_click_serial,"variant":variant,
            "accepted":accepted,"same_variant":before_variant==variant,
            "same_actor":before_actor!=0 and is_instance_valid(model_root) and model_root.get_instance_id()==before_actor,
            "build_delta":_guard_face_cache_builds-before_builds,"hit_delta":_guard_face_cache_hits-before_hits}

func _guard_face_selection_current(variant: int)->bool:
    if not is_instance_valid(model_root) or model_root.is_queued_for_deletion() or not model_root.has_meta(GuardFaceFinish.FLAG):
        return false
    if model_root.has_meta(GuardJawReview.FLAG)!=(variant>=1) or model_root.has_meta(GuardMaskReview.FLAG)!=(variant==2):
        return false
    var rows: Array[Dictionary]=_guard_face_rows(model_root)
    if rows.size()!=3:
        return false
    for index in range(3):
        var mesh: Mesh=rows[index]["mesh"] as Mesh
        if variant==0:
            if not mesh is SphereMesh:
                return false
        elif not mesh is ArrayMesh or mesh.get_faces().size()!=3*(44 if index==2 else (80 if variant==2 else 120)):
            return false
    if _guard_face_cache_owner_id==model_root.get_instance_id():
        if not _guard_face_cache.has(variant) or _guard_face_cache[variant]!=rows:
            return false
    return true

func _guard_grip_compare(enabled: bool,finish: bool=false,detail: bool=false,trim: bool=false,armor: bool=false,face: bool=false,lower_face: int=0)->bool:
    if lower_face not in [0,1,2] or (lower_face!=0 and not (enabled and finish and detail and trim and armor and face)):
        return false
    if _role!="line" or not is_instance_valid(model_root) or (category_picker!=null and category_picker.selected!=0):
        return false
    if enabled and finish and detail and trim and armor and face and infantry_review_v2 and infantry_review_lod==8 and _guard_inspection_frame and _guard_grip_requested and _guard_finish_requested and _guard_detail_requested and _guard_trim_requested and _guard_armor_requested and _guard_face_requested and _guard_lower_face_review==lower_face:
        # Reject a corrupted live selection rather than rebuilding over it.
        return _guard_face_selection_current(lower_face)
    var previous: bool=_guard_grip_requested
    var previous_finish: bool=_guard_finish_requested
    var previous_detail: bool=_guard_detail_requested
    var previous_trim: bool=_guard_trim_requested
    var previous_armor: bool=_guard_armor_requested
    var previous_face: bool=_guard_face_requested
    var previous_lower_face: int=_guard_lower_face_review
    var previous_frame: bool=_guard_inspection_frame
    var previous_focus: bool=_infantry_helmet_focus
    var previous_zoom: float=_zoom
    var was_tactical: bool=infantry_review_lod==8
    _guard_grip_requested=enabled
    _guard_finish_requested=enabled and finish
    _guard_detail_requested=enabled and finish and detail
    _guard_trim_requested=enabled and finish and detail and trim
    _guard_armor_requested=enabled and finish and detail and trim and armor
    _guard_face_requested=_guard_armor_requested and face
    _guard_lower_face_review=lower_face if _guard_face_requested else 0
    _guard_inspection_frame=true
    if not was_tactical or (not previous_frame and is_equal_approx(previous_zoom,0.38)):
        # Entering inspection from the explicit tactical preset resets that
        # preset only. Retain custom zoom and yaw for existing comparisons.
        _infantry_helmet_focus=false
        _zoom=1.0
    var live_swap: bool=was_tactical and infantry_review_v2 and previous_frame and previous_face and _guard_face_requested and previous_lower_face!=_guard_lower_face_review and model_root.has_meta(GuardFaceFinish.FLAG)
    var installed: bool=_guard_swap_lower_face() if live_swap else _infantry_review_rebuild(true,8)
    if not installed:
        _guard_grip_requested=previous
        _guard_finish_requested=previous_finish
        _guard_detail_requested=previous_detail
        _guard_trim_requested=previous_trim
        _guard_armor_requested=previous_armor
        _guard_face_requested=previous_face
        _guard_lower_face_review=previous_lower_face
        _guard_inspection_frame=previous_frame
        _infantry_helmet_focus=previous_focus
        _zoom=previous_zoom
        return false
    if not live_swap:
        _update_camera()
    _refresh_unified_studio_navigation()
    if status_label!=null:
        status_label.text="Guardia · %s · mismo visor 3D"%_infantry_review_edition()
    return true


# Isolated opt-in candidate. Never changes the default tactical factory,
# role identifiers, other infantry or any public Pages package.
func _guard_sync_integral_recovery()->void:
    if not is_instance_valid(_guard_integral_recovery_button):
        return
    var active:bool=_role=="line" and is_instance_valid(model_root) and model_root.has_meta(GuardIntegralRecovery.FLAG)
    _guard_integral_recovery_button.text="Integral · restaurar" if active else "Acabado integral · aplicar"

func _guard_toggle_integral_recovery()->void:
    if _role!="line" or not is_instance_valid(model_root) or (category_picker!=null and category_picker.selected!=0):
        return
    if model_root.has_meta(GuardIntegralRecovery.FLAG):
        if not GuardIntegralRecovery.restore(model_root):
            status_label.text="Guardia · no se pudo restaurar el acabado; se conserva la selección."
            return
        _guard_integral_view_release()
        _guard_sync_integral_recovery()
        _update_details()
        status_label.text="Guardia · acabado anterior restaurado."
        return
    if not GuardIntegralRecovery.eligible(model_root):
        # Respect a user's explicit alternative facial mode. Only activate
        # the existing physical base when starting from the ordinary model.
        if model_root.has_meta(GuardFaceFinish.FLAG):
            status_label.text="Guardia · selecciona protección facial base antes del acabado integral."
            return
        if not _guard_grip_compare(true,true,true,true,true,true):
            status_label.text="Guardia · no se pudo preparar la protección base."
            return
    if not GuardIntegralRecovery.apply(model_root):
        status_label.text="Guardia · acabado integral rechazado; se conserva el modelo anterior."
        return
    _guard_sync_integral_recovery()
    _update_details()
    status_label.text="Guardia · acabado integral recuperado (candidato en revisión)."

func _logistic_compare_v95(enabled: bool)->bool:
    if _role!="infantry_logistic" or not is_instance_valid(model_root) or (category_picker!=null and category_picker.selected!=0):
        return false
    var previous: bool=_logistic_v95_requested
    var was_tactical: bool=infantry_review_lod==8
    _logistic_v95_requested=enabled
    if infantry_review_v2 and infantry_review_lod==13 and bool(model_root.get_meta(P06Models.LOGISTIC_STUDIO_PREVIEW,false)):
        # A revision click only touches the two actual canteens. Avoid
        # recreating the body/render resources and possible coplanar flicker.
        if not LogisticCanteenReview.set_live_candidate(model_root,enabled):
            _logistic_v95_requested=previous
            return false
        _logistic_cancel_motion()
        P06Models.pose_model(_role,model_root,"idle",0.0,Vector2i(0,-1))
        _update_camera()
        _update_details()
        _refresh_unified_studio_navigation()
        _medic_web_entry_report.call_deferred()
    elif not _infantry_review_rebuild(true,13):
        _logistic_v95_requested=previous
        return false
    # Selecting a detailed revision from tactical distance is a LOD change.
    # Preserve yaw and the user's hero zoom only for an actual hero comparison.
    if was_tactical:
        _infantry_helmet_focus=false
        _zoom=1.0
        _update_camera()
    if status_label!=null:
        status_label.text="Logístico · %s · misma cámara y visor"%_infantry_review_edition()
    return true

func _infantry_review_rebuild(latest: bool, lod: int) -> bool:
    if model_root==null or preview==null or not InfantryV1.supports(_role):
        return false
    if lod not in [8,13]:
        return false
    _engineer_v6_retire_tween()
    if _role=="infantry_medic":
        _medic_cancel_spin()
        _medic_cancel_service_animation()
    elif _role=="infantry_logistic":
        _logistic_cancel_motion()
    elif _role=="infantry_sniper":
        _sniper_cancel_motion()
    elif infantry_360_tween!=null and infantry_360_tween.is_running():
        infantry_360_tween.kill()
    _infantry_retire_tween()
    _sfx_preview_cancel()
    var candidate: Node3D=null
    if latest:
        candidate=_build_infantry_review(_role,_faction,lod)
        if candidate==null or not bool(candidate.get_meta(
                "tarvoka_infantry_sculpt_finish_v2",false)):
            if candidate!=null:
                candidate.free()
            push_error("No se pudo cargar infantería 3D V2 en LOD%d"%lod)
            return false
    else:
        candidate=Node3D.new()
        if not InfantryV1.build(candidate,_role,
                P06Models.faction_paint_color(_faction),lod>=13):
            candidate.free()
            push_error("No se pudo cargar la comparación V1")
            return false
    var previous_damage:int=InfantryV1.damage_stage(model_root)
    var previous: Node3D=model_root
    _guard_integral_view_release()
    # Release the old bank synchronously after a successful new build.
    _guard_face_cache_clear(previous.get_instance_id())
    preview.remove_child(previous)
    previous.queue_free()
    model_root=candidate
    preview.add_child(model_root)
    model_root.rotation_degrees.y=_yaw
    InfantryV1.set_damage(model_root,previous_damage)
    if latest:
        P06Models.pose_model(_role,model_root,"idle",0.0,Vector2i(0,-1))
    infantry_review_v2=latest
    infantry_review_lod=lod
    _update_camera()
    _update_details()
    if _role in ["infantry_medic","infantry_logistic"]:
        _refresh_unified_studio_navigation()
        _medic_web_entry_report.call_deferred()
    elif _role=="infantry_engineer" and OS.has_feature("web"):
        _engineer_web_entry_report.call_deferred()
    elif _role=="line" and OS.has_feature("web"):
        _guard_web_entry_report.call_deferred()
    return true

func _infantry_review_version(latest: bool) -> void:
    if _infantry_review_rebuild(latest,infantry_review_lod):
        status_label.text="Infantería %s · LOD%d · comparación en el mismo visor 3D" % [
            _infantry_review_edition(),infantry_review_lod]

func _infantry_review_lod(lod: int) -> void:
    _infantry_helmet_focus=false
    if _infantry_review_rebuild(infantry_review_v2,lod):
        if _role=="line":
            _guard_inspection_frame=false
        # Orthographic preview at reduced visual size, not a separate map.
        # LOD8 uses physically rebuilt low-poly geometry; players may still
        # zoom/pan with the normal controls of the shared Godot Studio.
        _zoom=0.38 if lod==8 else 1.0
        _update_camera()
        status_label.text=("Infantería · LOD8 · prueba de distancia táctica en el visor 3D"
            if lod==8 else "Infantería · LOD13 · inspección de detalle 3D")

func _infantry_retire_tween() -> void:
    if _infantry_tween!=null and _infantry_tween.is_valid():
        _infantry_tween.kill()
    _infantry_tween=null

func _engineer_v6_retire_tween() -> void:
    if _engineer_v6_tween!=null and _engineer_v6_tween.is_valid():
        _engineer_v6_tween.kill()
    _engineer_v6_tween=null

func _a01_retire_tween() -> void:
    if _a01_tween!=null and _a01_tween.is_valid():
        _a01_tween.kill()
    _a01_tween=null

func _g13_retire_tween() -> void:
    if _g13_v4_tween!=null and _g13_v4_tween.is_valid():
        _g13_v4_tween.kill()
    _g13_v4_tween=null

func _engineer_v6_tick(t: float, art: Node3D) -> void:
    if _role=="infantry_engineer" and is_instance_valid(art) and art==model_root and EngineerFinishV6.has_model(art):
        EngineerFinishV6.pose(art,"inspect",t)
        if EngineerFinishV9.has_model(art):
            EngineerFinishV9.sync(art,"idle")

func _engineer_v6_run(opening: bool) -> void:
    if _role!="infantry_engineer" or model_root==null or \
            not EngineerFinishV6.has_model(model_root):
        return
    _infantry_retire_tween()
    _engineer_v6_retire_tween()
    _sfx_preview_cancel()
    # Preserve the actual hinge position when reversing an interrupted
    # inspection: never snap the engineering barrier between its states.
    var hinge: Node3D=model_root.find_child(
        EngineerFinishV6.RIG,true,false) as Node3D
    if hinge==null:
        return
    var start: float=clampf(-hinge.rotation_degrees.x/54.0,0.0,1.0)
    var end: float=1.0 if opening else 0.0
    if absf(end-start)<0.0001:
        _engineer_v6_tick(end,model_root)
    else:
        # Physical hinge moves in either direction, only sound on real travel.
        if is_instance_valid(_studio_sfx_player):
            _studio_sfx_player.play_cue("bay_servo",-21.0)
        _engineer_v6_tween=create_tween()
        _engineer_v6_tween.tween_method(
            Callable(self,"_engineer_v6_tick").bind(model_root),
            start,end,maxf(0.08,1.25*absf(end-start)))
    status_label.text=(
        "Ingeniero V12 · barrera articulada abierta para inspección 360°, sin efecto táctico"
        if opening else
        "Ingeniero V12 · barrera plegada y asegurada en mochila")

func _medic_cancel_service_animation()->void:
    # Paused Tweens are valid but not running. Retire them too.
    if _infantry_tween!=null and _infantry_tween.is_valid():
        _infantry_tween.kill()
    _infantry_tween=null
    _medic_motion_receipt_key=Vector3i(-1,-1,-1)

func _medic_pose_tick(t: float,kind: String,art: Node3D)->void:
    if _role!="infantry_medic" or not is_instance_valid(art) or art!=model_root or category_picker==null or category_picker.selected!=0:
        return
    P06Models.pose_model("infantry_medic",art,kind,t,Vector2i(0,-1))
    _sfx_preview_tick(t)
    if OS.has_feature("web"):
        # Only publish on physical service transitions, not every frame.
        var motion: Dictionary=_medic_service_motion()
        var key:=Vector3i(int(motion["service_active"]),int(motion["service_lowered"]),int(motion["service_focused"]))
        if key!=_medic_motion_receipt_key:
            _medic_motion_receipt_key=key
            _medic_web_entry_report.call_deferred()

func _medic_service_animation_done(art: Node3D)->void:
    if _role=="infantry_medic" and is_instance_valid(art) and art==model_root:
        _infantry_tween=null
        _medic_web_entry_report.call_deferred()

func _infantry_pose_tick(t: float, kind: String) -> void:
    if model_root!=null and InfantryV1.supports(_role):
        P06Models.pose_model(_role,model_root,kind,t,Vector2i(0,-1))
        _sfx_preview_tick(t)

func _infantry_owned_pose_tick(t: float,kind: String,art: Node3D,role: String) -> void:
    if _role==role and is_instance_valid(art) and art==model_root and category_picker!=null and category_picker.selected==0:
        _infantry_pose_tick(t,kind)

func _infantry_play(kind: String) -> void:
    if not InfantryV1.supports(_role) or model_root==null:
        return
    if _role=="infantry_medic":
        _medic_cancel_spin()
        _medic_cancel_service_animation()
        _update_camera()
    elif _role=="infantry_logistic":
        _logistic_cancel_motion()
    elif _role=="infantry_sniper":
        _sniper_cancel_pose()
    _engineer_v6_retire_tween()
    _infantry_retire_tween()
    _sfx_preview_begin(_role,kind,1.15)
    _infantry_tween=create_tween()
    if _role=="infantry_medic":
        var medical_art: Node3D=model_root
        _infantry_tween.tween_method(Callable(self,"_medic_pose_tick").bind(kind,medical_art),0.0,1.0,1.15)
        _infantry_tween.tween_callback(Callable(self,"_medic_service_animation_done").bind(medical_art))
    elif _role=="infantry_logistic":
        var logistic_art: Node3D=model_root
        _infantry_tween.tween_method(Callable(self,"_logistic_pose_tick").bind(kind,logistic_art),0.0,1.0,1.15)
        _infantry_tween.tween_callback(Callable(self,"_logistic_motion_done").bind(logistic_art))
    elif _role=="infantry_sniper":
        var sniper_art: Node3D=model_root
        _infantry_tween.tween_method(Callable(self,"_sniper_pose_tick").bind(kind,sniper_art),0.0,1.0,1.15)
        _infantry_tween.tween_callback(Callable(self,"_sniper_pose_done").bind(sniper_art))
    else:
        _infantry_tween.tween_method(Callable(self,"_infantry_owned_pose_tick").bind(kind,model_root,_role),0.0,1.0,1.15)
    status_label.text="Infantería · animación %s · modelo %s" % [kind,
        "3D "+_infantry_review_edition()]

func _rotate(degrees: float) -> void:
    if _guard_integral_view_owned and infantry_360_tween!=null and infantry_360_tween.is_valid():
        infantry_360_tween.kill()
        infantry_360_tween=null
    if _role=="bomber":
        _a08_stop_spin()
    if _role=="fighter":
        _fighter_stop_spin()
    elif _role in ["infantry_medic","infantry_sniper","infantry_logistic"]:
        _medic_cancel_spin()
    super._rotate(degrees)
    if _role in ["fighter","infantry_medic","infantry_sniper","infantry_logistic","bomber"]:
        _update_camera()

func _fighter_stop_spin() -> void:
    if _fighter_spin_tween!=null and _fighter_spin_tween.is_running():
        _fighter_spin_tween.kill()
    _fighter_spin_tween=null

func _fighter_release_camera() -> void:
    _fighter_stop_spin()
    if is_instance_valid(_fighter_inspection_fill):
        _fighter_inspection_fill.hide()
    if _fighter_camera_owned and is_instance_valid(camera):
        camera.transform=_fighter_camera_saved
    _fighter_camera_owned=false
    _fighter_review_focus="general"

func _fighter_review_look(focus: String) -> void:
    if _role!="fighter" or not is_instance_valid(model_root):
        return
    if not focus in ["general","front","rear","left","right","top","bottom","cockpit","engines","intakes","wings"]:
        return
    _fighter_stop_spin()
    _fighter_review_focus=focus
    _yaw=0.0 if focus!="general" else -32.0
    _zoom=1.0
    model_root.rotation_degrees.y=_yaw
    _update_camera()
    _update_details()

func _fighter_spin_tick(angle: float, art: Node3D) -> void:
    if _role=="fighter" and is_instance_valid(art) and art==model_root:
        _yaw=angle
        art.rotation_degrees.y=angle

func _fighter_spin_done(art: Node3D) -> void:
    if _fighter_camera_owned and _role=="fighter" and is_instance_valid(art) and art==model_root:
        _fighter_spin_tween=null
        _yaw=wrapf(_yaw,-180.0,180.0)
        art.rotation_degrees.y=_yaw
        _fighter_camera_update()

func _fighter_review_spin() -> void:
    if _role!="fighter" or not is_instance_valid(model_root):
        return
    _fighter_stop_spin()
    _fighter_review_focus="general"
    _zoom=1.0
    # Keep one conservative frame throughout the turn, no zoom pumping.
    _fighter_camera_update(true)
    _fighter_spin_tween=create_tween()
    _fighter_spin_tween.tween_method(Callable(self,"_fighter_spin_tick").bind(model_root),
        _yaw,_yaw+360.0,7.0).set_trans(Tween.TRANS_LINEAR)
    _fighter_spin_tween.tween_callback(Callable(self,"_fighter_spin_done").bind(model_root))

# Read actual visible 3D mesh bounds in camera-plane coordinates. This is
# evaluated only on camera controls/resizes, not every rendered frame.
func _fighter_projected_bounds() -> Rect2:
    if not is_instance_valid(camera) or not is_instance_valid(model_root):
        return Rect2()
    var inverse: Transform3D=camera.global_transform.affine_inverse()
    var minimum:=Vector2(INF,INF)
    var maximum:=Vector2(-INF,-INF)
    var count: int=0
    for node in model_root.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part==null or part.mesh==null or not part.is_visible_in_tree():
            continue
        var bounds: AABB=part.get_aabb()
        var transform: Transform3D=inverse*part.global_transform
        for corner in range(8):
            var point: Vector3=transform*bounds.get_endpoint(corner)
            minimum.x=minf(minimum.x,point.x)
            minimum.y=minf(minimum.y,point.y)
            maximum.x=maxf(maximum.x,point.x)
            maximum.y=maxf(maximum.y,point.y)
            count+=1
    return Rect2(minimum,maximum-minimum) if count>0 else Rect2()

func _fighter_framing_evidence() -> Dictionary:
    if not is_instance_valid(preview) or not is_instance_valid(camera) or camera.size<=0.0 or preview.size.y<=0:
        return {}
    var aspect: float=float(preview.size.x)/float(preview.size.y)
    if aspect<=0.0:
        return {}
    var height: float=camera.size/aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
    var width: float=height*aspect
    var bounds: Rect2=_fighter_projected_bounds()
    return {"viewport_width":preview.size.x,"viewport_height":preview.size.y,
        "width_ratio":bounds.size.x/width,"height_ratio":bounds.size.y/height,
        "center_x_ratio":bounds.get_center().x/width,"center_y_ratio":bounds.get_center().y/height,
        "focus":_fighter_review_focus,"zoom":_zoom,
        "nose_facing":(-model_root.global_transform.basis.z.normalized()).dot(
            (camera.global_position-model_root.global_position).normalized()) if is_instance_valid(model_root) else 0.0}

func _fighter_fit_full_view(aspect: float, bounds: Rect2) -> float:
    # Horizontal/vertical safe areas reserve room for wing tips and tail.
    # Orthographic Camera3D uses KEEP_HEIGHT; adapt if another preset uses width.
    var safe_aspect: float=maxf(0.15,aspect)
    var height: float=maxf(bounds.size.y/0.78,bounds.size.x/(0.82*safe_aspect))
    return maxf(1.0,height*(safe_aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else 1.0))

func _fighter_viewport_resized() -> void:
    if _role=="loitering" and A03PreviewArt.has_model(model_root):
        _update_camera()
    if _role=="ucav" and A04PreviewArt.has_model(model_root):
        _update_camera()
    if _role=="transport_heli":
        _a06_fit_camera()
        _a06_publish_entry()
    if _role=="bomber":
        _a08_camera_update()
    if _role=="fighter" and is_instance_valid(model_root):
        _fighter_camera_update()
    elif (_role=="infantry_medic" and _medic_camera_owned or _role=="infantry_sniper" and _sniper_camera_owned or _role=="infantry_logistic" and _logistic_camera_owned) and is_instance_valid(model_root):
        _update_camera()
    elif _role=="line" and _guard_inspection_frame and is_instance_valid(model_root):
        _update_camera()
        if OS.has_feature("web"):
            _guard_web_entry_report.call_deferred()

# Full-body and helmet inspections use the actual visible meshes. During
# a turntable rotation, the radial envelope conservatively covers EVERY yaw
# with a single bounds calculation, rather than moving the camera per frame.
func _medic_projected_bounds(orbit: bool=false) -> Rect2:
    if not is_instance_valid(camera) or not is_instance_valid(model_root):
        return Rect2()
    var head: Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
    var helmet_only: bool=_infantry_helmet_focus and head!=null
    var inverse: Transform3D=camera.global_transform.affine_inverse()
    var axis_x: Vector3=camera.global_transform.basis.x.normalized()
    var axis_y: Vector3=camera.global_transform.basis.y.normalized()
    var radius_x: float=Vector2(axis_x.x,axis_x.z).length()
    var radius_y: float=Vector2(axis_y.x,axis_y.z).length()
    var origin: Vector3=model_root.global_position
    var projected_origin: Vector3=inverse*origin
    var minimum:=Vector2(INF,INF)
    var maximum:=Vector2(-INF,-INF)
    var count: int=0
    for node in model_root.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        if part==null or part.mesh==null or not part.is_visible_in_tree():
            continue
        if helmet_only and not head.is_ancestor_of(part) and str(part.name)!="CuelloProtegido":
            continue
        var bounds: AABB=part.get_aabb()
        for corner in range(8):
            var world: Vector3=part.global_transform*bounds.get_endpoint(corner)
            if orbit:
                var relative: Vector3=world-origin
                var radius: float=Vector2(relative.x,relative.z).length()
                var mid:=Vector2(projected_origin.x+relative.y*axis_x.y,projected_origin.y+relative.y*axis_y.y)
                var span:=Vector2(radius*radius_x,radius*radius_y)
                minimum=minimum.min(mid-span)
                maximum=maximum.max(mid+span)
            else:
                var point: Vector3=inverse*world
                minimum=minimum.min(Vector2(point.x,point.y))
                maximum=maximum.max(Vector2(point.x,point.y))
            count+=1
    return Rect2(minimum,maximum-minimum) if count>0 else Rect2()

# Keep the shared camera transform and the user's zoom. An all-yaw envelope
# only expands the existing frame when a narrow viewport would clip geometry.
func _guard_review_camera_fit()->void:
    if not is_instance_valid(preview) or not is_instance_valid(camera) or preview.size.x<=0 or preview.size.y<=0:
        return
    var bounds: Rect2=_medic_projected_bounds(true)
    if not bounds.has_area():
        return
    var aspect: float=float(preview.size.x)/float(preview.size.y)
    var half_width: float=maxf(absf(bounds.position.x),absf(bounds.end.x))
    var half_height: float=maxf(absf(bounds.position.y),absf(bounds.end.y))
    var height: float=maxf(2.0*half_height/0.84,2.0*half_width/(0.86*aspect))
    var orthographic_size: float=height*(aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else 1.0)
    camera.size=maxf(camera.size,orthographic_size/maxf(0.35,_zoom))

func _guard_framing_evidence()->Dictionary:
    if not is_instance_valid(preview) or not is_instance_valid(camera) or preview.size.x<=0 or preview.size.y<=0 or camera.size<=0.0:
        return {}
    var bounds: Rect2=_medic_projected_bounds()
    if not bounds.has_area():
        return {}
    var aspect: float=float(preview.size.x)/float(preview.size.y)
    var height: float=camera.size/aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
    var width: float=height*aspect
    var holder: Array[float]=[]
    if is_instance_valid(model_holder):
        var rect: Rect2=get_viewport().get_visible_rect()
        if rect.has_area():
            var transform: Transform2D=model_holder.get_global_transform_with_canvas()
            var first: Vector2=(transform*Vector2.ZERO-rect.position)/rect.size
            var last: Vector2=(transform*model_holder.size-rect.position)/rect.size
            holder=[first.x,first.y,last.x,last.y]
    return {"viewport_width":preview.size.x,"viewport_height":preview.size.y,
        "width_ratio":bounds.size.x/width,"height_ratio":bounds.size.y/height,
        "center_x_ratio":bounds.get_center().x/width,"center_y_ratio":bounds.get_center().y/height,
        "holder_normalized":holder,"zoom":_zoom,"camera_size":camera.size,
        "inspection":_guard_inspection_frame}

func _medic_framing_evidence() -> Dictionary:
    if not _medic_camera_owned or not is_instance_valid(preview) or not is_instance_valid(camera) or not is_instance_valid(model_root) or preview.size.y<=0 or camera.size<=0.0:
        return {}
    var aspect: float=float(preview.size.x)/float(preview.size.y)
    if aspect<=0.0:
        return {}
    var height: float=camera.size/aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
    var width: float=height*aspect
    var bounds: Rect2=_medic_projected_bounds()
    if not bounds.has_area():
        return {}
    var holder: Array[float]=[]
    if is_instance_valid(model_holder):
        var root_rect: Rect2=get_viewport().get_visible_rect()
        if root_rect.size.x>0.0 and root_rect.size.y>0.0:
            var canvas_transform: Transform2D=model_holder.get_global_transform_with_canvas()
            var first: Vector2=(canvas_transform*Vector2.ZERO-root_rect.position)/root_rect.size
            var last: Vector2=(canvas_transform*model_holder.size-root_rect.position)/root_rect.size
            holder=[first.x,first.y,last.x,last.y]
    var head: Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
    var front_alignment: float=0.0
    if head!=null:
        # The real helmet faces local -Z; the camera's +Z points toward the viewer.
        front_alignment=(-head.global_transform.basis.z.normalized()).dot(camera.global_transform.basis.z.normalized())
    return {"viewport_width":preview.size.x,"viewport_height":preview.size.y,
        "front_alignment":front_alignment,
        "width_ratio":bounds.size.x/width,"height_ratio":bounds.size.y/height,
        "center_x_ratio":bounds.get_center().x/width,"center_y_ratio":bounds.get_center().y/height,
        "holder_normalized":holder,
        "focus":"helmet" if _infantry_helmet_focus else "general","zoom":_zoom,"camera_size":camera.size}

func _sniper_camera_release()->void:
    if _sniper_camera_owned and is_instance_valid(camera):
        camera.global_transform=_sniper_camera_saved
    _sniper_camera_owned=false

func _logistic_camera_release()->void:
    if _logistic_camera_owned and is_instance_valid(camera):
        camera.global_transform=_logistic_camera_saved
    _logistic_camera_owned=false

func _logistic_camera_fit(orbit: bool=false)->void:
    if not _logistic_camera_owned or not is_instance_valid(camera) or not is_instance_valid(model_root) or not is_instance_valid(preview) or preview.size.y<=0:
        return
    var target: Vector3=model_root.global_position+Vector3(0,1.10,0)
    if _infantry_helmet_focus:
        var head: Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
        if head!=null:
            target=head.global_position
    camera.global_position=target+Vector3(5.3,2.0,6.3)
    camera.look_at(target,Vector3.UP)
    var bounds: Rect2=_medic_projected_bounds(orbit)
    if not bounds.has_area():
        return
    var center: Vector2=bounds.get_center()
    camera.global_position+=camera.global_transform.basis.x*center.x+camera.global_transform.basis.y*center.y
    var aspect: float=maxf(0.15,float(preview.size.x)/float(preview.size.y))
    camera.size=_fighter_fit_full_view(aspect,bounds)/maxf(0.35,_zoom)
    if infantry_review_lod==8:
        camera.size=maxf(camera.size,8.0)

func _logistic_framing_evidence()->Dictionary:
    if not _logistic_camera_owned or not is_instance_valid(camera) or not is_instance_valid(preview) or preview.size.y<=0 or camera.size<=0.0:
        return {}
    var aspect: float=float(preview.size.x)/float(preview.size.y)
    if aspect<=0.0:
        return {}
    var height: float=camera.size/aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
    var width: float=height*aspect
    var bounds: Rect2=_medic_projected_bounds()
    if not bounds.has_area():
        return {}
    return {"focus":"helmet" if _infantry_helmet_focus else "general","width_ratio":bounds.size.x/width,"height_ratio":bounds.size.y/height,"center_x_ratio":bounds.get_center().x/width,"center_y_ratio":bounds.get_center().y/height}

func _sniper_camera_fit(orbit: bool=false)->void:
    if not _sniper_camera_owned or not is_instance_valid(camera) or not is_instance_valid(model_root) or not is_instance_valid(preview) or preview.size.y<=0:
        return
    var target: Vector3=model_root.global_position+Vector3(0,1.10,0)
    if _infantry_helmet_focus:
        var head: Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
        if head!=null:
            target=head.global_position
    camera.global_position=target+Vector3(5.3,2.0,-6.3)
    camera.look_at(target,Vector3.UP)
    var bounds: Rect2=_medic_projected_bounds(orbit)
    if not bounds.has_area():
        return
    var center: Vector2=bounds.get_center()
    camera.global_position+=camera.global_transform.basis.x*center.x+camera.global_transform.basis.y*center.y
    var aspect: float=maxf(0.15,float(preview.size.x)/float(preview.size.y))
    camera.size=_fighter_fit_full_view(aspect,bounds)/maxf(0.35,_zoom)
    if infantry_review_lod==8:
        camera.size=maxf(camera.size,8.0)

func _sniper_framing_evidence()->Dictionary:
    if not _sniper_camera_owned or not is_instance_valid(camera) or not is_instance_valid(preview) or preview.size.y<=0 or camera.size<=0.0:
        return {}
    var aspect: float=float(preview.size.x)/float(preview.size.y)
    if aspect<=0.0:
        return {}
    var height: float=camera.size/aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
    var width: float=height*aspect
    var bounds: Rect2=_medic_projected_bounds()
    if not bounds.has_area():
        return {}
    return {"focus":"helmet" if _infantry_helmet_focus else "general","width_ratio":bounds.size.x/width,"height_ratio":bounds.size.y/height,"center_x_ratio":bounds.get_center().x/width,"center_y_ratio":bounds.get_center().y/height}

func _medic_camera_release() -> void:
    if _medic_camera_owned and is_instance_valid(camera):
        camera.global_transform=_medic_camera_saved
    _medic_camera_owned=false

func _medic_camera_fit(orbit: bool=false) -> void:
    if not _medic_camera_owned or not is_instance_valid(camera) or not is_instance_valid(model_root) or not is_instance_valid(preview) or preview.size.y<=0:
        return
    var target: Vector3=model_root.to_global(Vector3(0,1.10,0))
    if _infantry_helmet_focus:
        var head: Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
        if head!=null:
            target=head.global_position
    # Face-on close-up, separate from the body presentation angle.
    # Fixed world camera retains physical yaw controls and turntable.
    var offset:=Vector3(0,0.10,6.3) if _infantry_helmet_focus else Vector3(5.3,3.0,6.3)
    camera.global_position=target+offset
    camera.look_at(target,Vector3.UP)
    var bounds: Rect2=_medic_projected_bounds(orbit)
    if not bounds.has_area():
        return
    var center: Vector2=bounds.get_center()
    camera.global_position+=camera.global_transform.basis.x*center.x+camera.global_transform.basis.y*center.y
    var aspect: float=maxf(0.15,float(preview.size.x)/float(preview.size.y))
    camera.size=_fighter_fit_full_view(aspect,bounds)/maxf(0.35,_zoom)
    if infantry_review_lod==8:
        camera.size=maxf(camera.size,8.0)


func _fighter_camera_update(conservative_frame: bool=false) -> void:
    # The inherited role switch calls _stop_animation again after releasing
    # this camera but before replacing the old role/model. Never refit A07
    # once its ownership has ended, even while the old rig still exists.
    if not _fighter_camera_owned or _role!="fighter" or not is_instance_valid(model_root) or not is_instance_valid(camera):
        return
    var target: Vector3=model_root.to_global(Vector3(0,0.72,-0.10))
    # A07 nose points toward local -Z; present the cockpit first.
    var offset: Vector3=Vector3(5.3,4.2,-6.3)
    var up: Vector3=Vector3.UP
    var frame: float=4.65
    match _fighter_review_focus:
        "front": offset=Vector3(0,1.0,-6.0)
        "rear": offset=Vector3(0,1.0,6.0)
        "left": offset=Vector3(-6.0,1.0,0)
        "right": offset=Vector3(6.0,1.0,0)
        "top":
            offset=Vector3(0,6.0,0)
            up=Vector3.FORWARD
        "bottom":
            offset=Vector3(0,-6.0,0)
            up=Vector3.BACK
        "cockpit":
            target=model_root.to_global(Vector3(0,1.02,-0.75))
            offset=Vector3(2.7,2.2,-3.0)
            frame=1.8
        "engines":
            target=model_root.to_global(Vector3(0,0.68,1.65))
            offset=Vector3(1.8,1.0,3.7)
            frame=1.95
        "intakes":
            target=model_root.to_global(Vector3(0,0.60,-0.45))
            offset=Vector3(1.35,-0.65,-3.8)
            frame=1.65
        "wings":
            target=model_root.to_global(Vector3(0,0.77,0.35))
            offset=Vector3(0,5.0,0)
            up=Vector3.FORWARD
            frame=3.95
    camera.global_position=target+offset
    camera.look_at(target,up)
    var viewport_size: Vector2=Vector2(preview.size) if is_instance_valid(preview) else Vector2(680,480)
    var aspect: float=maxf(0.15,viewport_size.x/maxf(1.0,viewport_size.y))
    var full_view: bool=_fighter_review_focus in ["general","front","rear","left","right","top","bottom"]
    var spin_running: bool=_fighter_spin_tween!=null and _fighter_spin_tween.is_running()
    var action_running: bool=_fighter_preview_tween!=null and _fighter_preview_tween.is_running()
    if full_view and not conservative_frame and not spin_running and not action_running:
        var bounds: Rect2=_fighter_projected_bounds()
        if bounds.has_area():
            var center: Vector2=bounds.get_center()
            camera.global_position+=camera.global_transform.basis.x*center.x+camera.global_transform.basis.y*center.y
            frame=_fighter_fit_full_view(aspect,bounds)
        else:
            frame=maxf(frame,frame/aspect)
    else:
        # Fixed close-ups deliberately crop the airframe; keep them stable.
        frame=maxf(frame,frame/aspect)
        if camera.keep_aspect==Camera3D.KEEP_WIDTH:
            frame*=aspect
    camera.size=frame/maxf(0.65,_zoom)
    if _fighter_review_focus in ["bottom","intakes"]:
        if not is_instance_valid(_fighter_inspection_fill):
            _fighter_inspection_fill=DirectionalLight3D.new()
            _fighter_inspection_fill.name="A07_LowerInspectionFill"
            _fighter_inspection_fill.light_energy=0.6
            _fighter_inspection_fill.shadow_enabled=false
            camera.add_child(_fighter_inspection_fill)
        _fighter_inspection_fill.show()
    elif is_instance_valid(_fighter_inspection_fill):
        _fighter_inspection_fill.hide()
    _fighter_queue_web_report()

func _fighter_preview_stop() -> void:
    if _fighter_preview_tween!=null and _fighter_preview_tween.is_running():
        _fighter_preview_tween.kill()
    _fighter_preview_tween=null
    if _role=="fighter" and is_instance_valid(model_root):
        P06Models.restore_model_pose("fighter",model_root)
        _fighter_camera_update()

func _fighter_preview_tick(t: float, art: Node3D, kind: String) -> void:
    if _role=="fighter" and is_instance_valid(art) and art==model_root:
        P06Models.pose_model("fighter",art,kind,t)
        _sfx_preview_tick(t)

func _fighter_preview_done(art: Node3D) -> void:
    if _role=="fighter" and is_instance_valid(art) and art==model_root:
        P06Models.restore_model_pose("fighter",art)
        _fighter_preview_tween=null
        _fighter_camera_update()

func _fighter_preview_play(kind: String) -> void:
    if _role!="fighter" or not is_instance_valid(model_root):
        return
    if P06Models.fighter_damage_stage(model_root)==4 and kind!="destroy":
        status_label.text="A07 · restaurar D0 antes de reproducir vuelo."
        return
    _fighter_preview_stop()
    var art: Node3D=model_root
    P06Models.pose_model("fighter",art,kind,0.0)
    # Reuse the wider animation-safe frame; no frame-by-frame camera pumping.
    _fighter_camera_update(true)
    _sfx_preview_begin(_role,kind,1.5 if kind=="destroy" else 1.1)
    _fighter_preview_tween=create_tween()
    _fighter_preview_tween.tween_method(Callable(self,"_fighter_preview_tick").bind(art,kind),
        0.0,1.0,1.5 if kind=="destroy" else 1.1)
    _fighter_preview_tween.tween_callback(Callable(self,"_fighter_preview_done").bind(art))
    status_label.text="A07 V%s · demostración visual: %s"%[P06Models.FIGHTER_CANDIDATE_REVISION,kind]

func _fighter_preview_lod(lod: int) -> void:
    if _role!="fighter" or not is_instance_valid(model_root) or not lod in [6,8,13]:
        return
    if lod==_fighter_review_lod:
        return
    var stage: int=P06Models.fighter_damage_stage(model_root)
    var yaw: float=_yaw
    var zoom: float=_zoom
    var focus: String=_fighter_review_focus
    _fighter_review_lod=lod
    _display_role("fighter")
    if is_instance_valid(model_root):
        P06Models.set_fighter_damage(model_root,stage)
        _yaw=yaw
        _zoom=zoom
        _fighter_review_focus=focus
        model_root.rotation_degrees.y=_yaw
        damage_picker.select(stage)
        _update_camera()
        _update_details()

# Keep the shared camera isolated. A fixed yaw-independent flight envelope
# covers the whole rotor disk, open ramp and wreck even on a narrow viewport.
func _a06_acquire_camera()->void:
    if _a06_camera_owned or not is_instance_valid(camera):return
    _a06_camera_saved={"transform":camera.transform,"size":camera.size,"near":camera.near,"far":camera.far,"keep":camera.keep_aspect}
    _a06_camera_owned=true

func _a06_release_camera()->void:
    if not _a06_camera_owned:return
    if is_instance_valid(camera):
        camera.transform=_a06_camera_saved["transform"]
        camera.size=_a06_camera_saved["size"]
        camera.near=_a06_camera_saved["near"]
        camera.far=_a06_camera_saved["far"]
        camera.keep_aspect=_a06_camera_saved["keep"]
    _a06_camera_saved.clear()
    _a06_camera_owned=false

func _a06_fit_camera()->void:
    if not _a06_camera_owned or _role!="transport_heli" or not is_instance_valid(camera) or not is_instance_valid(preview):return
    if preview.size.x<=0 or preview.size.y<=0:return
    var center:=Vector3(0,1.25,0)
    camera.position=center+Vector3(5.3,4.2,6.3).normalized()*9.0
    camera.look_at(center,Vector3.UP)
    camera.near=0.5
    camera.far=24.0
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    var aspect:float=float(preview.size.x)/float(preview.size.y)
    var y_axis:Vector3=camera.global_transform.basis.y.normalized()
    var vertical:float=3.10*Vector2(y_axis.x,y_axis.z).length()+1.45*absf(y_axis.y)
    camera.size=2.0*maxf(3.10/maxf(aspect,0.10),vertical)*1.10/maxf(0.65,_zoom)

func _a06_stop()->void:
    if _role=="transport_heli":
        _sfx_preview_cancel()
    _a06_pose_kind=""
    _a06_pose_phase=0.0
    if _a06_tween!=null:
        _a06_tween.kill()
        _a06_tween=null
    if _role=="transport_heli" and is_instance_valid(model_root):
        A06PreviewArt.pose(model_root,"idle",0.0,int(model_root.get_meta("a06_damage",0)))

func _a06_tick(t:float,actor:Node3D,kind:String,stage:int)->void:
    if _role=="transport_heli" and is_instance_valid(actor) and actor==model_root:
        if not A06PreviewArt.pose(actor,kind,t,stage):
            _sfx_preview_cancel()
            return
        _a06_pose_phase=t
        _a06_pose_kind=kind
        _a06_peak_impact=_a06_peak_impact or (actor.get_node("Airframe/Effects/Impact") as Node3D).is_visible_in_tree()
        var ramp:=actor.get_node("Airframe/CargoRamp") as Node3D
        var rotor:=actor.get_node("Airframe/MainRotor") as Node3D
        _a06_peak_ramp=maxf(_a06_peak_ramp,absf(ramp.rotation.x))
        _a06_peak_rotor=maxf(_a06_peak_rotor,absf(rotor.rotation.y))
        # Audio callbacks can retire the actor; do not read it after dispatch.
        _sfx_preview_tick(t)

func _a06_done(actor:Node3D)->void:
    _a06_tween=null
    if _role=="transport_heli" and is_instance_valid(actor) and actor==model_root:
        A06PreviewArt.pose(actor,"idle",0.0,int(actor.get_meta("a06_damage",0)))
        _update_details()

func _a06_play(kind:String)->void:
    if _role!="transport_heli" or not is_instance_valid(model_root) or not A06PreviewArt.ACTIONS.has(kind) or kind=="idle":return
    var stage:int=int(model_root.get_meta("a06_damage",0))
    if stage==4 and kind!="destroy":return
    _a06_stop()
    _a06_pose_kind=kind
    _a06_pose_phase=0.0
    _a06_peak_impact=false
    var actor:Node3D=model_root
    var seconds:float=1.8 if kind in ["load","unload"] else 1.2
    _sfx_preview_begin("transport_heli",kind,seconds)
    if kind=="destroy":
        _sfx_preview_bind_fire("Fire",0.0001)
    _a06_tween=create_tween()
    _a06_tween.tween_method(Callable(self,"_a06_tick").bind(actor,kind,stage),0.0,1.0,seconds)
    _a06_tween.tween_callback(Callable(self,"_a06_done").bind(actor))

func _a06_rebuild(lod:int,stage:int)->void:
    if _role!="transport_heli" or lod not in [6,8,13]:return
    _a06_stop()
    var actor:=P06Models.build("transport_heli",_faction,true,lod)
    if actor==null:return
    if is_instance_valid(model_root):
        preview.remove_child(model_root)
        model_root.queue_free()
    model_root=actor
    _a06_lod=lod
    preview.add_child(actor)
    actor.rotation_degrees.y=_yaw
    A06PreviewArt.pose(actor,"idle",0.0,stage)
    faction_picker.visible=true
    faction_picker.select(_faction)
    damage_picker.visible=true
    damage_picker.select(stage)
    _update_camera()
    _update_details()

func _studio_quick_action(kind: String) -> void:
    if _legacy_naval_active():
        var action:String="hit_blast" if kind=="hit_explosive" else "hit_bullet" if kind in ["hit","hit_bullet"] else "attack" if kind.begins_with("attack") else kind
        _legacy_naval_action(action)
        return
    if model_root==null or category_picker==null or category_picker.selected!=0:
        return
    if _role=="transport_heli":
        if kind in ["attack","attack_air","attack_ground"]:
            status_label.text="A06 · transporte sin armamento."
        else:
            _a06_play("impact" if kind in ["hit","hit_bullet","hit_explosive"] else kind)
        return
    match _role:
        "loitering":
            var action:String="impact" if kind in ["hit","hit_bullet","hit_explosive"] else kind
            if action in ["move","impact"] and _a03_trigger(action):
                _update_details()
        "ucav":
            var action:String="impact" if kind in ["hit","hit_bullet","hit_explosive"] else ("attack" if kind in ["attack_air","attack_ground","attack_naval"] else kind)
            if _a04_trigger(action):
                _update_details()
        "submarine":
            if kind=="move":
                _m06_play("move")
            elif kind in ["attack","attack_air","attack_ground","attack_naval"]:
                _m06_play("attack")
            elif kind in ["hit","hit_bullet","hit_explosive"]:
                _m06_play("impact")
        "missile_boat":
            if kind=="move":
                _m02_play("move")
            elif kind in ["attack","attack_air","attack_ground"]:
                _m02_play("attack")
            elif kind in ["hit","hit_bullet","hit_explosive"]:
                _m02_play("impact")
        "bomber":
            if kind in ["attack_air","attack_ground","attack"]:
                _a08_play("attack")
            elif kind in ["hit","hit_bullet","hit_explosive"]:
                _a08_play("impact")
            elif kind=="move":
                _a08_play("move")
        "fighter":
            _fighter_preview_play(kind)
        "line","scout","infantry_urban","infantry_defense","infantry_antitank","infantry_engineer","infantry_sniper","infantry_logistic","infantry_medic","infantry_commando":
            _infantry_play("hit_bullet" if kind=="hit" else kind)
        "fpv":
            if kind in ["move","hover","hit"]:
                _a02_preview_play(kind)
            else:
                status_label.text="A02 V31 · demostración visual disponible en Animaciones."
        "uav_recon":
            if kind in ["attack","attack_air","attack_ground"]:
                status_label.text="A01 es un dron de reconocimiento SIN armamento."
            else:
                _a01_play(kind)
        "logistics_mobile":
            if kind in ["attack","attack_air","attack_ground"]:
                status_label.text="G16 no tiene armamento. Solo logística y descarga."
            else:
                _g16_play("hit" if kind=="hit" else kind)
        "ew_mobile":
            if kind in ["attack","attack_air","attack_ground"]:
                status_label.text="G15 tiene interferencia visual, sin armamento."
            else:
                _g15_play("damage" if kind=="hit" else kind)
        "attack_heli":
            _heli_play("hit_bullet" if kind=="hit" else kind)
        "mlrs":
            _g11_play("hit_bullet" if kind=="hit" else kind)
        "apc":
            _play("hit_bullet" if kind=="hit" else kind)
        "aa_mobile","mobile_aa":
            if kind in ["attack","attack_air","attack_ground"]:
                _g13_attack_v4("attack_ground" if kind=="attack_ground" else "attack_air")
            elif kind=="hit":
                _g13_demo_v1("idle",1.0)
            else:
                _studio_g13_animated_pose(kind)
        "tank":
            _play("hit_bullet" if kind=="hit" else kind)
        _:
            # No misleading animation button on units without a native rig.
            status_label.text="Este modelo no tiene animación propia implementada."

func _studio_sfx_on_started(cue: String) -> void:
    if _role=="transport_heli" and _a06_audio_cues.size()<32:
        _a06_audio_cues.append(cue)
    if is_instance_valid(_studio_sfx_readout):
        _studio_sfx_readout.text="SFX · último efecto del banco: "+cue

func _studio_sfx_visibility_changed() -> void:
    if not is_visible_in_tree():
        _sfx_preview_cancel()
        if _role=="apc" and is_instance_valid(model_root):
            P06Audio.stop(model_root)

func _studio_quick_stop() -> void:
    if _legacy_naval_active():
        _legacy_naval_stop()
        return
    _sfx_preview_cancel()
    if is_instance_valid(_studio_sfx_readout):
        _studio_sfx_readout.text="SFX · detenido"
    if _role=="loitering":
        _a03_control.stop()
        _update_details()
        return
    if _role=="ucav":
        _a04_control.stop()
        _update_details()
        return
    if _role=="transport_heli":
        _a06_stop()
        return
    if _role=="submarine":
        _m06_stop()
        return
    if _role=="missile_boat":
        _m02_stop()
        return
    if _role=="bomber":
        _a08_stop()
        return
    if _role=="fighter":
        _fighter_preview_stop()
    elif _role=="fpv":
        _a02_preview_stop()
    elif _role=="uav_recon":
        _a01_retire_tween()
        if model_root!=null:
            A01Recon.restore(model_root)
            if A01DamageV6.stage(model_root)==4:
                A01DamageV6.pose_crash(model_root,1.0)
    elif InfantryV1.supports(_role):
        if _role=="infantry_medic":
            _medic_cancel_spin()
            _medic_cancel_service_animation()
        elif _role=="infantry_logistic":
            _logistic_cancel_motion()
        elif _role=="infantry_sniper":
            _sniper_cancel_motion()
        _engineer_v6_retire_tween()
        _infantry_retire_tween()
        if model_root!=null:
            P06Models.restore_model_pose(_role,model_root)
        if _role in ["infantry_medic","infantry_sniper","infantry_logistic"]:
            _update_camera()
            _medic_web_entry_report.call_deferred()
    elif _role=="logistics_mobile":
        _g16_retire_tween()
        if model_root!=null:
            P06Models.restore_model_pose("logistics_mobile",model_root)
    elif _role=="ew_mobile":
        _g15_retire_tween()
        if model_root!=null:
            P06Models.restore_model_pose("ew_mobile",model_root)
    elif _role=="attack_heli":
        _heli_stop()
    elif _role=="mlrs":
        _g11_stop()
    elif _role in ["aa_mobile","mobile_aa"]:
        _g13_retire_tween()
        _g13_demo_v1("idle",1.0)
    elif _role=="apc" and _p06_fleet!=null:
        _hide_p06_fleet()
        _stop_animation()
    else:
        _stop_animation()

func _refresh_unified_studio_navigation() -> void:
    if studio_overview_label==null:
        return
    var building: bool=category_picker!=null and category_picker.selected==1
    if OS.has_feature("web"):
        # Only fixed expressions; clear the scoped drawer on other roles or buildings.
        JavaScriptBridge.eval("document.documentElement.dataset.tarvokaGuardNav='1'" if not building and _role=="line" else "delete document.documentElement.dataset.tarvokaGuardNav",true)
    var label: String=""
    if building:
        label="EDIFICIO · "+str(_role).replace("_"," ").to_upper()
    else:
        match _role:
            "infantry_urban": label="G01 · Guardia urbana · V2 en revisión"
            "infantry_defense": label="G01 · Guardia defensiva · V2 en revisión"
            "scout": label="G03 · Rastreador · V2 en revisión"
            "infantry_antitank": label="G04 · Rompedor · V2 en revisión"
            "infantry_engineer": label="Ingeniero · Campamento defensivo"
            "infantry_sniper": label="Francotirador · Campamento reconocimiento"
            "infantry_logistic": label="Logístico a pie · %s · Campamento suministros"%_infantry_review_edition()
            "infantry_medic": label="Médico · %s · Campamento médico"%_infantry_review_edition()
            "infantry_commando": label="Comando especial FS-24 · Infantería"
            "line": label="Infantería básica · Guardia"
            "tank": label="G09 · Tanque · V32 final"
            "apc": label="P06 · Bastión · V25"
            "mlrs": label="G11 · Lanzador · V33"
            "attack_heli": label="A05 · Helicóptero HAT-29 · V14.15"
            "uav_recon": label="A01 · Dron de reconocimiento · V30 FINAL"
            "fpv": label="A02 · Dron FPV · V31 EN REVISIÓN"
            "loitering": label="A03 · Munición merodeadora · V%s EN REVISIÓN"%A03PreviewArt.REVISION
            "ucav": label="A04 · Dron de combate · V%s EN REVISIÓN"%A04PreviewArt.REVISION
            "transport_heli": label="A06 · Helicóptero de transporte · V1.2 EN REVISIÓN"
            "submarine": label="M06 · Submarino · V%s EN REVISIÓN"%M06PreviewArt.REVISION
            "missile_boat": label="M02 · Lancha misilera · V%s EN REVISIÓN"%M02PreviewArt.REVISION
            "bomber": label="A08 · Bombardero táctico · V%s"%A08Production.RELEASE
            "fighter": label=("A07 · Caza multifunción · V%s EN REVISIÓN"%P06Models.FIGHTER_CANDIDATE_REVISION)
            "logistics_mobile": label="G16 · Logística blindada 6×6 · V6 PBR y suministros articulados"
            "ew_mobile": label="G15 · Guerra electrónica · V11 (neumáticos, óptica y electrónica 3D)"
            "aa_mobile","mobile_aa": label="G13 · Antiaéreo · V69 bocachas y anclajes mecanizados"
            _: label="UNIDAD · "+str(_role).replace("_"," ").to_upper()
    studio_overview_label.text=label
    var column: VBoxContainer=role_picker.get_parent() as VBoxContainer
    if column!=null:
        for node in column.get_children():
            if node is Label:
                var name_text: String=str((node as Label).text)
                if name_text=="MODELO" or name_text=="FACCION" or (
                        name_text.begins_with("Visor 3D del motor Godot:")) or (
                        name_text.begins_with("El mismo modelo de Godot")):
                    (node as Label).visible=false
    if building_picker!=null:
        building_picker.visible=building
    role_picker.visible=not building
    if studio_versions_fold!=null:
        studio_versions_fold.visible=studio_active_tab==2 and not building and _role=="tank"
    if studio_advanced_group!=null:
        studio_advanced_group.visible=studio_active_tab==2
    if studio_advanced_content!=null:
        studio_advanced_content.visible=studio_advanced_expanded
    var show_unit_details: bool=not building and studio_active_tab==2 and studio_advanced_expanded
    if p06_controls!=null:
        p06_controls.visible=show_unit_details and _role=="apc"
    if g11_controls!=null:
        g11_controls.visible=show_unit_details and _role=="mlrs"
    if g13_controls!=null:
        g13_controls.visible=show_unit_details and _role in ["aa_mobile","mobile_aa"]
    if heli_controls!=null:
        heli_controls.visible=show_unit_details and _role=="attack_heli"
    if studio_legacy_controls!=null:
        studio_legacy_controls.visible=show_unit_details and _role=="tank"
    if infantry_six_panel!=null:
        infantry_six_panel.visible=not building and InfantryV1.supports(_role)
    if infantry_360_panel!=null:
        infantry_360_panel.visible=not building and InfantryV1.supports(_role)
    if _guard_grip_panel!=null:
        _guard_grip_panel.visible=not building and _role=="line"
        _guard_sync_integral_recovery()
    if _logistic_v95_panel!=null:
        _logistic_v95_panel.visible=not building and _role=="infantry_logistic"
    if _engineer_history_panel!=null:
        _engineer_history_panel.visible=not building and _role=="infantry_engineer"
    if g16_360_panel!=null:
        g16_360_panel.visible=not building and _role=="logistics_mobile"
    if fighter_360_panel!=null:
        fighter_360_panel.visible=not building and _role=="fighter"
    if a08_360_panel!=null:
        a08_360_panel.visible=not building and _role=="bomber"
    if a02_360_panel!=null:
        a02_360_panel.visible=not building and _role=="fpv"
    if a01_360_panel!=null:
        a01_360_panel.visible=not building and _role=="uav_recon"
    if studio_animation_panel!=null:
        studio_animation_panel.visible=not building and studio_active_tab==0
    _studio_rebuild_animation_catalog()
    _native_naval_sync()

func _install_heli_controls() -> void:
    var column: VBoxContainer=role_picker.get_parent() as VBoxContainer
    heli_controls=VBoxContainer.new()
    heli_controls.name="A01_HelicopteroAtaque_V2_Studio"
    heli_controls.add_theme_constant_override("separation",8)
    column.add_child(heli_controls)
    _title(heli_controls,"HELICÓPTERO HAT-29 · V14.15 · CORTES DE ROTURA SELLADOS",14)
    _add_paired(heli_controls,"Vuelo y rotores",func(): _heli_play("move"),
        "Ráfaga frontal",func(): _heli_play("attack"))
    _add_paired(heli_controls,"Impactos de bala",func(): _heli_play("hit_bullet"),
        "Impacto explosivo",func(): _heli_play("hit_explosive"))
    _add_paired(heli_controls,"V14: siguiente nivel de daño",_heli_next_damage,
        "V14: reparar helicóptero",_heli_repair)
    _add_paired(heli_controls,"V14: animar destrucción",_heli_destroy,
        "V14: detalle humo e impactos",
        func(): _heli_inspect_focus(62.0,14.0,2.35,Vector3(0.45,1.55,0.72)))
    _add_paired(heli_controls,"Vista frontal",func(): _heli_view(0.0),
        "Vista 3/4 delantera",func(): _heli_view(40.0))
    _add_paired(heli_controls,"Ver armamento lateral",func(): _heli_view(90.0),
        "Vista trasera y rotor de cola",func(): _heli_view(180.0))
    _add_paired(heli_controls,"Lateral contrario",func(): _heli_view(270.0),
        "Vista superior",_heli_top_view)
    _add_paired(heli_controls,"V2: inspeccionar cabina",func(): _heli_inspect(40.0,0.0,1.55),
        "V2: motores y registros",func(): _heli_inspect(90.0,0.0,1.52))
    _add_paired(heli_controls,"V2: casco y laterales",func(): _heli_inspect(145.0,0.0,1.30),
        "V2: marcos superiores",func(): _heli_inspect(30.0,34.0,1.50))
    _add_paired(heli_controls,"V3: perfil del rotor principal",func(): _heli_inspect(40.0,40.0,1.55),
        "V3: rotor de cola y aro",func(): _heli_inspect(215.0,12.0,1.55))
    _add_paired(heli_controls,"V3: ala y anclajes",func(): _heli_inspect(90.0,7.0,1.66),
        "V3: simetría de las dos alas",func(): _heli_inspect(0.0,31.0,1.44))
    _add_paired(heli_controls,"V4: toma de aire del motor",func(): _heli_inspect(48.0,20.0,1.75),
        "V4: escape y turbina",func(): _heli_inspect(136.0,15.0,1.70))
    _add_paired(heli_controls,"V4: panel blindado lateral",func(): _heli_inspect(89.0,0.0,1.78),
        "V4: transmisión y cubierta",func(): _heli_inspect(29.0,45.0,1.70))
    _add_paired(heli_controls,"V5: patín lateral",func(): _heli_inspect(96.0,-9.0,1.72),
        "V5: vista inferior y soportes",func(): _heli_inspect(36.0,-30.0,1.64))
    _add_paired(heli_controls,"V5: uniones de motores",func(): _heli_inspect(44.0,34.0,1.75),
        "V5: simetría del tren",func(): _heli_inspect(0.0,-12.0,1.48))
    _add_paired(heli_controls,"V6: amortiguadores",func(): _heli_inspect(88.0,-10.0,1.93),
        "V6: collar y bisagra inferior",func(): _heli_inspect(49.0,-21.0,1.86))
    _add_paired(heli_controls,"V6: protección de patines",func(): _heli_inspect(99.0,-9.0,1.88),
        "V6: sellado de los motores",func(): _heli_inspect(52.0,29.0,1.88))
    _add_paired(heli_controls,"V7: cámara de batalla 360p",func(): _heli_inspect(36.0,19.0,0.66),
        "V7: identidad lateral 360p",func(): _heli_inspect(90.0,17.0,0.62))
    _add_paired(heli_controls,"V7: marquesinas y lanzadores",func(): _heli_inspect(44.0,10.0,1.72),
        "V7: puntas de rotores",func(): _heli_inspect(38.0,35.0,1.64))
    _add_paired(heli_controls,"V8: identificación a 320p",func(): _heli_inspect(36.0,20.0,0.68),
        "V8: alas y motor dorsal",func(): _heli_inspect(82.0,27.0,1.68))
    _add_paired(heli_controls,"V8: aleta de cola",func(): _heli_inspect(132.0,14.0,1.70),
        "V8: simetría desde arriba",func(): _heli_inspect(28.0,43.0,1.57))
    _add_paired(heli_controls,"V10: cristal tándem",
        func(): _heli_inspect_focus(34.0,12.0,2.26,Vector3(0,1.53,-0.76)),
        "V10: corona de rotor",
        func(): _heli_inspect_focus(38.0,48.0,2.30,Vector3(0,1.97,0.08)))
    _add_paired(heli_controls,"V10: motor y escape",
        func(): _heli_inspect_focus(130.0,24.0,2.04,Vector3(0.37,1.58,0.77)),
        "V10: cañón y soporte",
        func(): _heli_inspect_focus(25.0,-13.0,2.26,Vector3(0,0.59,-1.49)))
    _add_paired(heli_controls,"V11: transmisión y rotor de cola",
        func(): _heli_inspect_focus(153.0,20.0,2.48,Vector3(0.15,1.39,2.60)),
        "V11: soportes y lanzadores",
        func(): _heli_inspect_focus(63.0,-13.0,2.37,Vector3(1.05,0.68,-0.38)))
    _add_paired(heli_controls,"V12: casco y blindajes del morro",
        func(): _heli_inspect_focus(24.0,-11.0,2.55,Vector3(0,0.90,-1.40)),
        "V12: soporte articulado del cañón",
        func(): _heli_inspect_focus(54.0,-14.0,2.72,Vector3(0.19,0.57,-1.38)))
    # V14.2: real geometry closeups within the unified Studio.
    _add_paired(heli_controls,"V14.2: escotilla inferior",
        _heli_underbody_inspect,
        "V14.2: lamas de motor",
        func(): _heli_inspect_focus(92.0,10.0,2.20,Vector3(0.62,1.61,1.01)))
    _add_paired(heli_controls,"V14.2: registros de cola",
        func(): _heli_inspect_focus(130.0,8.0,2.25,Vector3(0.16,1.10,1.97)),
        "V14.2: posterior completa",
        func(): _heli_inspect(180.0,-6.0,1.30))
    _add_paired(heli_controls,"V14.3: acabado de motores",
        func(): _heli_inspect_focus(90.0,12.0,2.16,Vector3(0.64,1.61,1.08)),
        "V14.3: sellos de cola",
        func(): _heli_inspect_focus(132.0,8.0,2.18,Vector3(0.18,1.10,1.97)))
    _add_paired(heli_controls,"V14.5: anclajes fijos del mástil",
        _heli_mast_inspect_v145,
        "V14.5: corona y bisagras del rotor",
        func(): _heli_inspect_focus(31.0,61.0,2.70,Vector3(0,2.01,0.08)))
    _add_paired(heli_controls,"V14.6: amortiguadores de palas",
        func(): _heli_inspect_focus(42.0,55.0,3.05,Vector3(0,2.04,-0.22)),
        "V14.6: aisladores de mástil",
        _heli_mast_inspect_v145)
    _add_paired(heli_controls,"V14.7: cilindros hidráulicos",
        func(): _heli_inspect_focus(40.0,27.0,3.75,Vector3(0.17,2.07,-0.29)),
        "V14.7: fuelles y anclajes",
        func(): _heli_inspect_focus(40.0,58.0,3.68,Vector3(0.18,2.04,-0.34)))
    _add_paired(heli_controls,"V14.8: horquillas de paso",
        func(): _heli_inspect_focus(310.0,30.0,3.78,Vector3(-0.16,2.06,-0.29)),
        "V14.8: pasadores y bieletas",
        func(): _heli_inspect_focus(315.0,59.0,3.72,Vector3(-0.16,2.07,-0.35)))
    _add_paired(heli_controls,"V14.9: asiento de bieleta",
        func(): _heli_inspect_focus(306.0,18.0,4.14,Vector3(-0.098,2.01,-0.23)),
        "V14.9: anclaje hidráulico",
        func(): _heli_inspect_focus(50.0,18.0,4.12,Vector3(0.108,2.02,-0.42)))
    _add_paired(heli_controls,"V14.10: placas biseladas",
        func(): _heli_inspect_focus(307.0,20.0,4.35,Vector3(-0.094,2.02,-0.28)),
        "V14.10: pernos asentados",
        func(): _heli_inspect_focus(53.0,22.0,4.28,Vector3(0.106,2.02,-0.42)))
    _button(heli_controls,"Comparar rotor V14.9 / V14.10",_heli_toggle_v1410)
    _add_paired(heli_controls,"V14.11: transición aerodinámica",
        func(): _heli_inspect_focus(305.0,36.0,4.06,Vector3(-0.01,2.01,-0.24)),
        "V14.11: perfil y biseles",
        func(): _heli_inspect_focus(125.0,13.0,4.12,Vector3(0,2.02,-0.33)))
    _button(heli_controls,"Comparar raíz V3 / V14.11",_heli_toggle_v1411)
    _add_paired(heli_controls,"V14.12: transición de borde",
        func(): _heli_inspect_focus(311.0,17.0,4.28,Vector3(0.014,2.01,-0.33)),
        "V14.12: perfil desde abajo",
        func(): _heli_inspect_focus(143.0,-17.0,4.20,Vector3(0.020,2.01,-0.42)))
    _button(heli_controls,"Comparar unión V14.11 / V14.12",_heli_toggle_v1412)
    _add_paired(heli_controls,"V14.13: cubierta superior",
        func(): _heli_inspect_focus(30.0,62.0,4.10,Vector3(0,2.07,0.08)),
        "V14.13: perfil de buje",
        func(): _heli_inspect_focus(140.0,14.0,4.06,Vector3(0,2.05,0.08)))
    _button(heli_controls,"Comparar corona V10 / V14.13",_heli_toggle_v1413)
    _button(heli_controls,"V14.13: giro lento de inspección",
        func(): _heli_play("move",0.25))
    _button(heli_controls,"V14.14: desprendimiento del buje",
        func(): _heli_destroy(0.50))
    _button(heli_controls,"Comparar restos V13 / V14.14",_heli_toggle_v1414)
    _add_paired(heli_controls,"V14.15: inspeccionar corte izquierdo",
        func(): _heli_fragment_focus_v1415(1),
        "V14.15: inspeccionar corte derecho",
        func(): _heli_fragment_focus_v1415(0))
    _button(heli_controls,"Comparar corte abierto V14.14 / sellado V14.15",
        _heli_toggle_v1415)
    _heli_night_button_v143=_button(heli_controls,
        "V14.4: activar noche táctica",_heli_toggle_night_v143)
    _heli_v12_button=_button(heli_controls,
        "Comparar morro V11 / V12",_heli_toggle_v12)
    _heli_v11_button=_button(heli_controls,
        "Comparar mecánica V10 / V11",_heli_toggle_v11)
    _heli_v10_button=_button(heli_controls,"Comparar acabados V8 / V10",_heli_toggle_v10)
    _heli_v8_button=_button(heli_controls,"Comparar identidad V7 / V8",_heli_toggle_v8)
    _heli_v7_button=_button(heli_controls,"Comparar legibilidad V6 / V7",_heli_toggle_v7)
    _heli_compare_button=_button(heli_controls,"Comparar casco anterior V1",_heli_toggle_v2)
    _button(heli_controls,"Detener (para reparar: botón V13)",func():
        _sfx_preview_cancel()
        _heli_stop())
    _title(heli_controls,
        "V12: blindaje frontal cerrado, óptica y montura móvil del cañón; "
        + "conserva V10/V11 y animaciones del original. V13 agrega 4 daños y destrucción 3D.",12)
    var index: int=column.get_children().find(detail_label)
    column.move_child(heli_controls,maxi(0,index))
    heli_controls.visible=false

func _heli_is_compact_landscape(view_size: Vector2) -> bool:
    # Screen coordinates from the real browser viewport, not guessed dpi.
    return view_size.x>=770.0 and view_size.y<=740.0 and (
        view_size.x<=1600.0 and view_size.x>=view_size.y*1.30)

func _install_heli_mobile_bar() -> void:
    var column: VBoxContainer=role_picker.get_parent() as VBoxContainer
    heli_mobile_bar=VBoxContainer.new()
    heli_mobile_bar.name="A01V9_AccesoHorizontalAndroid"
    heli_mobile_bar.add_theme_constant_override("separation",5)
    column.add_child(heli_mobile_bar)
    column.move_child(heli_mobile_bar,column.get_children().find(role_picker)+1)
    _title(heli_mobile_bar,"A01 · HERRAMIENTAS RÁPIDAS",13)
    _add_paired(heli_mobile_bar,"Vista general",_heli_mobile_home,
        "Alas / motores",func(): _heli_inspect(58.0,26.0,1.36))
    _add_paired(heli_mobile_bar,"Patines y soportes",
        func(): _heli_inspect(90.0,-15.0,1.54),
        "Probar disparo",func(): _heli_play("attack"))
    _add_paired(heli_mobile_bar,"Comparar V7 / V8",_heli_toggle_v8,
        "Girar 45°",func(): _heli_view(fposmod(_yaw+45.0,360.0)))
    _heli_mobile_expand_button=_button(heli_mobile_bar,
        "Mostrar inspecciones técnicas",_heli_mobile_toggle_advanced)
    _heli_mobile_expand_button.custom_minimum_size.y=44
    _heli_mobile_hint=_title(heli_mobile_bar,
        "Arrastra el helicóptero para girarlo. Pellizca para acercar.",11)
    heli_mobile_bar.visible=false

func _heli_mobile_home() -> void:
    _heli_inspect(35.0,17.0,1.0)

func _heli_mobile_toggle_advanced() -> void:
    if _role!="attack_heli":
        return
    _heli_mobile_expanded=not _heli_mobile_expanded
    _heli_refresh_mobile_layout(get_viewport().get_visible_rect().size)

func _heli_reflow_frame(view_size: Vector2) -> void:
    # The base Studio chooses HBox/VBox only on startup. Rebuild just the
    # container on orientation change; preserve the EXISTING viewport, camera
    # and sidebar instances, so the model/animation does not get recreated.
    if model_holder==null:
        return
    var old: BoxContainer=model_holder.get_parent() as BoxContainer
    if old==null:
        return
    var wide: bool=view_size.x>=770.0
    if (old is HBoxContainer)==wide:
        return
    var replacement: BoxContainer=HBoxContainer.new() if wide else VBoxContainer.new()
    replacement.name="A01V9_ResponsiveFrame"
    replacement.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    replacement.add_theme_constant_override("separation",8)
    var owner_node: Node=old.get_parent()
    var previous_index: int=old.get_index()
    owner_node.add_child(replacement)
    owner_node.move_child(replacement,previous_index)
    for child in old.get_children():
        child.reparent(replacement,false)
    old.queue_free()
    _heli_frame_reflows+=1

func _heli_limit_sidebar_width(compact: bool) -> void:
    # The legacy full role name (and dozens of hidden buttons) used to force
    # a 472px sidebar inside a 960px Android viewport. Actual V9 Godot
    # captures confirmed only 488px remained for the 3D helicopter.
    var column: VBoxContainer=role_picker.get_parent() as VBoxContainer
    if column==null:
        return
    var role_index: int=P06Models.ROLES.find("attack_heli")
    if role_index>=0:
        role_picker.set_item_text(role_index,"A05 · Helicóptero HAT-29 · V14.15")
    # Godot Button.clip_text participates in minimum-size computation.
    # Keep buttons touch-friendly (44px high) instead of truncating canvas.
    for node in column.find_children("*","Button",true,false):
        # All roles, not only the helicopter, must keep long revision and
        # G13/APC names from forcing a 470px sidebar in Android landscape.
        (node as Button).clip_text=true
    # The base Studio's long introduction occupied 130px of a 540px screen.
    # Quick instructions are already repeated in the A01 toolbar.
    for node in column.get_children():
        if node is Label and str((node as Label).text).begins_with(
                "Visor 3D del motor Godot:"):
            (node as Label).visible=false
    if model_holder==null:
        return
    var frame: BoxContainer=model_holder.get_parent() as BoxContainer
    if frame==null or frame.get_child_count()<2:
        return
    var sidebar: Control=frame.get_child(1) as Control
    if sidebar!=null:
        sidebar.custom_minimum_size.x=318.0 if compact else 306.0
        sidebar.size_flags_horizontal=Control.SIZE_SHRINK_END
    var scroll: ScrollContainer=sidebar.get_child(0) as ScrollContainer if (
        sidebar!=null and sidebar.get_child_count()>0) else null
    if scroll!=null:
        scroll.custom_minimum_size.x=318.0 if compact else 0.0

func _heli_refresh_mobile_layout(view_size: Vector2) -> void:
    if heli_mobile_bar==null or heli_controls==null:
        return
    var compact: bool=_heli_is_compact_landscape(view_size)
    if compact!=_heli_compact_landscape:
        _heli_compact_landscape=compact
        _heli_mobile_expanded=false
    var active: bool=_role=="attack_heli" and (
        category_picker==null or category_picker.selected==0)
    # Restore the full shared controls when leaving A01. The compact label,
    # clipped buttons and forced sidebar width must never leak to Bastion,
    # G11, tanks, buildings or naval/air-base inspect modes.
    _heli_limit_sidebar_width(compact if active else false)
    # This compact toolbar predated the unified tabs. Keep its actions
    # wired for compatibility, but never show a second control surface.
    heli_mobile_bar.visible=false
    heli_controls.visible=active and studio_active_tab==2 and studio_advanced_expanded
    if _heli_mobile_expand_button!=null:
        _heli_mobile_expand_button.text=(
            "Ocultar inspecciones técnicas" if _heli_mobile_expanded else
            "Mostrar inspecciones técnicas")
    var column: VBoxContainer=role_picker.get_parent() as VBoxContainer
    # In the unified studio, helicopter controls are children of Details,
    # not the original column. Do not reparent them during viewport resize.
    if heli_controls.get_parent()==column:
        if compact:
            column.move_child(heli_controls,
                column.get_children().find(heli_mobile_bar)+1)
        else:
            column.move_child(heli_controls,
                maxi(0,column.get_children().find(detail_label)))
    if active:
        _heli_reflow_frame(view_size)

func _heli_on_viewport_resize() -> void:
    _heli_refresh_mobile_layout(get_viewport().get_visible_rect().size)
    if _role=="attack_heli" and model_root!=null:
        _update_camera()

func _install_heli_lighting_v10() -> void:
    # Single cool reflection with no extra WebGL shadows; disabled for other roles.
    if preview==null:
        return
    _heli_v10_rim_light=DirectionalLight3D.new()
    _heli_v10_rim_light.name="A01V10_LuzRasanteEstudio"
    _heli_v10_rim_light.rotation_degrees=Vector3(-23.0,137.0,0.0)
    _heli_v10_rim_light.light_color=Color("#c8e1ef")
    _heli_v10_rim_light.light_energy=0.50
    _heli_v10_rim_light.shadow_enabled=false
    _heli_v10_rim_light.visible=false
    preview.add_child(_heli_v10_rim_light)
    # Second independent no-shadow fill, night-only. Battle lights unchanged.
    _heli_night_fill_v143=OmniLight3D.new()
    _heli_night_fill_v143.name="A01V143_LuzTacticaDeInspeccionNocturna"
    _heli_night_fill_v143.position=Vector3(-2.6,2.8,0.65)
    _heli_night_fill_v143.omni_range=7.0
    _heli_night_fill_v143.light_color=Color("#a2c4dc")
    _heli_night_fill_v143.light_energy=0.66
    _heli_night_fill_v143.shadow_enabled=false
    _heli_night_fill_v143.visible=false
    preview.add_child(_heli_night_fill_v143)

# V14.3 night inspection shares the original Studio environment rather than
# adding a second viewer. Snapshot + restore all changed light/sky properties,
# so exiting A01 does not recolor Bastion, tank, buildings or the battlefield.
func _heli_set_night_v143(enabled: bool) -> void:
    if enabled==_heli_night_enabled_v143:
        return
    if hq_key_light==null or hq_fill_light==null or hq_environment==null:
        return
    var scene: Environment=hq_environment.environment
    if scene==null:
        return
    if enabled:
        if _role!="attack_heli" or model_root==null:
            return
        _heli_night_snapshot_v143={
            "key_color":hq_key_light.light_color,
            "key_energy":hq_key_light.light_energy,
            "key_rotation":hq_key_light.rotation_degrees,
            "fill_color":hq_fill_light.light_color,
            "fill_energy":hq_fill_light.light_energy,
            "sky":scene.background_color,
            "ambient_color":scene.ambient_light_color,
            "ambient_energy":scene.ambient_light_energy
        }
        hq_key_light.rotation_degrees=Vector3(-18.0,61.0,0)
        hq_key_light.light_color=Color("#b6cbe2")
        hq_key_light.light_energy=0.22
        hq_fill_light.light_color=Color("#86afce")
        hq_fill_light.light_energy=0.24
        scene.background_color=Color("#0c1622")
        scene.ambient_light_color=Color("#819bb5")
        scene.ambient_light_energy=0.23
    else:
        var day: Dictionary=_heli_night_snapshot_v143
        if not day.is_empty():
            hq_key_light.light_color=day["key_color"]
            hq_key_light.light_energy=day["key_energy"]
            hq_key_light.rotation_degrees=day["key_rotation"]
            hq_fill_light.light_color=day["fill_color"]
            hq_fill_light.light_energy=day["fill_energy"]
            scene.background_color=day["sky"]
            scene.ambient_light_color=day["ambient_color"]
            scene.ambient_light_energy=day["ambient_energy"]
        _heli_night_snapshot_v143.clear()
    _heli_night_enabled_v143=enabled
    if _heli_night_fill_v143!=null:
        _heli_night_fill_v143.visible=enabled
    # Three narrow no-shadow lamps ride with the real high-detail airframe.
    # They illuminate only the old physical metal engine and tail hardware.
    if _role=="attack_heli" and model_root!=null:
        if enabled and not HeliNightV144.has_lights(model_root):
            HeliNightV144.install(model_root)
        HeliNightV144.set_enabled(model_root,enabled)
    if _heli_night_button_v143!=null:
        _heli_night_button_v143.text=(
            "V14.4: volver a iluminación diurna" if enabled
            else "V14.4: activar noche táctica")

func _heli_toggle_night_v143() -> void:
    if _role=="attack_heli":
        _heli_set_night_v143(not _heli_night_enabled_v143)

# Inspection-only camera mode; does not rotate a destroyed helicopter or
# change its fuselage, gear, flight rig or stage. The floor is hidden only
# while looking upward at the octagonal belly panel.
func _heli_underbody_restore_floor() -> void:
    _heli_underbody_view_active=false
    for plane in _heli_hidden_floor_meshes:
        if is_instance_valid(plane):
            plane.visible=true
    _heli_hidden_floor_meshes.clear()

func _heli_underbody_inspect() -> void:
    if _role!="attack_heli" or model_root==null or camera==null:
        return
    _heli_inspect(36.0,0.0,2.08)
    _heli_focus_local=Vector3(0.0,0.605,0.06)
    _heli_underbody_view_active=true
    _heli_hidden_floor_meshes.clear()
    if preview!=null:
        for candidate in preview.find_children("*","MeshInstance3D",true,false):
            var plane: MeshInstance3D=candidate as MeshInstance3D
            if plane==null or model_root.is_ancestor_of(plane):
                continue
            var label: String=str(plane.name).to_lower()
            var ground: bool=plane.mesh is PlaneMesh or (
                label.contains("suelo") or label.contains("floor")
                or label.contains("ground"))
            if ground and plane.visible:
                _heli_hidden_floor_meshes.append(plane)
                plane.visible=false
    _update_camera()

func _heli_mast_inspect_v145() -> void:
    if _role!="attack_heli" or model_root==null or camera==null:
        return
    _heli_inspect(50.0,0.0,2.67)
    _heli_focus_local=Vector3(0,1.72,0.08)
    _heli_mast_view_active_v145=true
    _update_camera()

func _heli_inspect_focus(yaw: float,tilt: float,zoom_level: float,
        local_point: Vector3) -> void:
    _heli_inspect(yaw,tilt,zoom_level)
    if _role!="attack_heli" or model_root==null:
        return
    _heli_focus_local=local_point
    _update_camera()

func _heli_toggle_v10() -> void:
    if _role!="attack_heli" or model_root==null or not HeliV10.has_model(model_root):
        return
    _heli_stop()
    _heli_v10_enabled=not _heli_v10_enabled
    HeliV10.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled)
    HeliV11.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled and _heli_v11_enabled)
    HeliV12.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled and _heli_v11_enabled and _heli_v12_enabled)
    _sync_p06_controls()
    _update_details()
    _update_camera()

func _heli_fragment_focus_v1415(index: int) -> void:
    if _role!="attack_heli" or model_root==null or not HeliHubCutFinishV1415.has_model(model_root):
        return
    if HeliV13.stage(model_root)<4:
        _heli_stop(true)
        _heli_damage_stage=4
        HeliV13.set_stage(model_root,4)
    _heli_animation=""
    _heli_time=0.0
    HeliV13.pose(model_root,"destroy",1.0)
    _heli_wreck_frozen=true
    var debris: Node3D=model_root.find_child(HeliV13.WRECK,true,false) as Node3D
    if debris==null:
        return
    var point: Vector3=debris.to_global(HeliHubWreckV1414.REST_POINTS[index])
    _heli_focus_local=model_root.to_local(point)
    _zoom=4.5
    _update_details()
    _update_camera()

func _heli_toggle_v1415() -> void:
    if _role!="attack_heli" or model_root==null or not HeliHubCutFinishV1415.has_model(model_root):
        return
    var current: bool=bool(model_root.get_meta(HeliHubCutFinishV1415.ENABLED,true))
    HeliHubCutFinishV1415.set_enabled(model_root,not current)
    _update_details()
    _update_camera()

func _heli_toggle_v1414() -> void:
    if _role!="attack_heli" or model_root==null or not HeliHubWreckV1414.has_model(model_root):
        return
    var rendered: bool=bool(model_root.get_meta(HeliHubWreckV1414.ENABLED,true))
    HeliHubWreckV1414.set_enabled(model_root,not rendered)
    if HeliV13.stage(model_root)<4:
        _heli_destroy(0.50)
    _update_details()
    _update_camera()

func _heli_toggle_v1413() -> void:
    if _role!="attack_heli" or model_root==null or not HeliHubCrownV1413.has_model(model_root):
        return
    _heli_stop()
    var polished: bool=bool(model_root.get_meta(HeliHubCrownV1413.ENABLED,true))
    HeliHubCrownV1413.set_enabled(model_root,not polished)
    _update_details()
    _update_camera()

func _heli_toggle_v1412() -> void:
    if _role!="attack_heli" or model_root==null or not HeliBladeSeamV1412.has_model(model_root):
        return
    if not bool(model_root.get_meta(HeliBladeRootsV1411.ENABLED,false)):
        return
    _heli_stop()
    var refined: bool=bool(model_root.get_meta(HeliBladeSeamV1412.ENABLED,true))
    HeliBladeSeamV1412.set_enabled(model_root,not refined)
    _update_details()
    _update_camera()

func _heli_toggle_v1411() -> void:
    if _role!="attack_heli" or model_root==null or not HeliBladeRootsV1411.has_model(model_root):
        return
    _heli_stop()
    var refined: bool=bool(model_root.get_meta(HeliBladeRootsV1411.ENABLED,true))
    if refined:
        var preserve: bool=bool(model_root.get_meta(HeliBladeSeamV1412.ENABLED,false))
        model_root.set_meta("a01_v1412_before_v3_compare",preserve)
        if preserve:
            HeliBladeSeamV1412.set_enabled(model_root,false)
        HeliBladeRootsV1411.set_enabled(model_root,false)
    else:
        HeliBladeRootsV1411.set_enabled(model_root,true)
        if bool(model_root.get_meta("a01_v1412_before_v3_compare",false)):
            HeliBladeSeamV1412.set_enabled(model_root,true)
    _update_details()
    _update_camera()

func _heli_toggle_v1410() -> void:
    if _role!="attack_heli" or model_root==null or not HeliRotorContactV1410.has_model(model_root):
        return
    _heli_stop()
    var refined: bool=bool(model_root.get_meta(HeliRotorContactV1410.ENABLED,true))
    HeliRotorContactV1410.set_enabled(model_root,not refined)
    _update_details()
    _update_camera()

func _heli_toggle_v12() -> void:
    if _role!="attack_heli" or model_root==null or not HeliV12.has_model(model_root):
        return
    _heli_stop()
    _heli_v12_enabled=not _heli_v12_enabled
    HeliV12.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled and _heli_v11_enabled and _heli_v12_enabled)
    _sync_p06_controls()
    _update_details()
    _update_camera()

func _heli_toggle_v11() -> void:
    if _role!="attack_heli" or model_root==null or not HeliV11.has_model(model_root):
        return
    _heli_stop()
    _heli_v11_enabled=not _heli_v11_enabled
    HeliV11.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled and _heli_v11_enabled)
    HeliV12.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled and _heli_v11_enabled and _heli_v12_enabled)
    _sync_p06_controls()
    _update_details()
    _update_camera()

func _heli_inspect(yaw: float,tilt: float,zoom_level: float) -> void:
    if _role!="attack_heli" or model_root==null:
        return
    _heli_underbody_restore_floor()
    _heli_mast_view_active_v145=false
    _heli_stop()
    _heli_focus_local=Vector3.ZERO
    _yaw=yaw
    _zoom=zoom_level
    # A completed crash stays banked and grounded while inspecting it.
    # Only the orbit/tilt changes, never the 70-degree wreck roll.
    var wreck_roll: float=model_root.rotation_degrees.z if _heli_wreck_frozen else 0.0
    model_root.rotation_degrees=Vector3(tilt,yaw,wreck_roll)
    _update_camera()

func _heli_toggle_v2() -> void:
    if _role!="attack_heli" or model_root==null or not HeliV2.has_model(model_root):
        return
    _heli_stop()
    _heli_v2_enabled=not _heli_v2_enabled
    HeliV2.set_enabled(model_root,_heli_v2_enabled)
    HeliV3.set_enabled(model_root,_heli_v2_enabled)
    HeliV4.set_enabled(model_root,_heli_v2_enabled)
    HeliV5.set_enabled(model_root,_heli_v2_enabled)
    HeliV6.set_enabled(model_root,_heli_v2_enabled)
    HeliV7.set_enabled(model_root,_heli_v2_enabled and _heli_v7_enabled)
    HeliV8.set_enabled(model_root,_heli_v2_enabled and _heli_v8_enabled)
    HeliV10.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled)
    HeliV11.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled and _heli_v11_enabled)
    HeliV12.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled and _heli_v11_enabled and _heli_v12_enabled)
    _update_details()
    _update_camera()
    _sync_p06_controls()

func _heli_toggle_v7() -> void:
    if _role!="attack_heli" or model_root==null or not HeliV7.has_model(model_root):
        return
    _heli_stop()
    _heli_v7_enabled=not _heli_v7_enabled
    HeliV7.set_enabled(model_root,_heli_v2_enabled and _heli_v7_enabled)
    _update_details()
    _update_camera()
    _sync_p06_controls()

func _heli_toggle_v8() -> void:
    if _role!="attack_heli" or model_root==null or not HeliV8.has_model(model_root):
        return
    _heli_stop()
    _heli_v8_enabled=not _heli_v8_enabled
    HeliV8.set_enabled(model_root,_heli_v2_enabled and _heli_v8_enabled)
    _update_details()
    _update_camera()
    _sync_p06_controls()

func _heli_view(yaw: float) -> void:
    if _role!="attack_heli" or model_root==null:
        return
    _heli_mast_view_active_v145=false
    _heli_underbody_restore_floor()
    _heli_stop()
    _yaw=yaw
    var wreck_roll: float=model_root.rotation_degrees.z if _heli_wreck_frozen else 0.0
    model_root.rotation_degrees=Vector3(0,yaw,wreck_roll)
    _heli_focus_local=Vector3.ZERO
    _update_camera()

func _heli_top_view() -> void:
    if _role!="attack_heli" or model_root==null:
        return
    _heli_mast_view_active_v145=false
    _heli_underbody_restore_floor()
    _heli_stop()
    _yaw=38.0
    var wreck_roll: float=model_root.rotation_degrees.z if _heli_wreck_frozen else 0.0
    model_root.rotation_degrees=Vector3(43.0,_yaw,wreck_roll)
    _heli_focus_local=Vector3.ZERO
    _update_camera()

func _heli_select_damage(level: int) -> void:
    if _role!="attack_heli" or model_root==null or not HeliV13.has_model(model_root):
        return
    var next_level: int=clampi(level,0,HeliV13.MAX_STAGE)
    if next_level==0:
        _heli_repair()
    elif next_level>=HeliV13.MAX_STAGE:
        _heli_destroy()
    else:
        # If coming back from a wreck, restore the original flight transform
        # before previewing lesser damage stages.
        if _heli_wreck_frozen:
            _heli_repair()
        else:
            _heli_stop(true)
        _heli_damage_stage=next_level
        HeliV13.set_stage(model_root,next_level)
        _update_details()

func _heli_next_damage() -> void:
    if _role!="attack_heli" or model_root==null or not HeliV13.has_model(model_root):
        return
    _heli_stop()
    _heli_damage_stage=mini(HeliV13.stage(model_root)+1,HeliV13.MAX_STAGE)
    if _heli_damage_stage==4 and not _heli_wreck_frozen:
        _heli_destroy()
        return
    HeliV13.set_stage(model_root,_heli_damage_stage)
    _update_details()

func _heli_repair() -> void:
    if _role!="attack_heli" or model_root==null or not HeliV13.has_model(model_root):
        return
    _heli_stop(true)
    _heli_wreck_frozen=false
    _heli_damage_stage=0
    _heli_damage_clock=0.0
    HeliV13.set_stage(model_root,0)
    _update_details()

func _heli_destroy(speed: float=1.0) -> void:
    if _role!="attack_heli" or model_root==null or not HeliV13.has_model(model_root):
        return
    _heli_stop(true)
    _heli_wreck_frozen=false
    _heli_damage_stage=4
    HeliV13.set_stage(model_root,4)
    _heli_play("destroy",speed)

func _heli_play(kind: String,speed: float=1.0) -> void:
    if _role!="attack_heli" or model_root==null or not HeliV1.has_model(model_root):
        return
    if HeliV13.has_model(model_root):
        if kind!="destroy" and HeliV13.stage(model_root)>=4:
            return
        if kind=="hit_bullet":
            _heli_damage_stage=maxi(1,HeliV13.stage(model_root))
            HeliV13.set_stage(model_root,_heli_damage_stage)
        elif kind=="hit_explosive":
            _heli_damage_stage=maxi(2,HeliV13.stage(model_root))
            HeliV13.set_stage(model_root,_heli_damage_stage)
    _heli_animation=kind
    _heli_playback_speed=clampf(speed,0.25,2.0)
    _heli_time=0.0
    var seconds: float=HeliV13.DESTROY_DURATION if kind=="destroy" else (HeliV1.MOVE_DURATION if kind=="move" else (HeliV1.ATTACK_DURATION if kind in ["attack","fire_missiles"] else HeliV1.HIT_DURATION))
    _sfx_preview_begin(_role,kind,seconds/_heli_playback_speed)
    if kind=="destroy" and HeliV13.has_model(model_root):
        _sfx_preview_bind_fire(HeliV13.FIRE,0.29)
    var native_kind: String="hover" if kind=="fire_missiles" else kind
    if HeliV13.has_model(model_root):
        HeliV13.pose(model_root,native_kind,0.0)
        if HeliCombatV14.has_model(model_root):
            HeliCombatV14.pose(model_root,kind,0.0)
    else:
        HeliV1.pose(model_root,native_kind,0.0)
    _update_details()

func _heli_stop(force_restore: bool=false) -> void:
    _sfx_preview_clear_fire()
    _heli_animation=""
    _heli_time=0.0
    _heli_playback_speed=1.0
    if model_root!=null and HeliCombatV14.has_model(model_root):
        HeliCombatV14.pose(model_root,"idle",0.0)
    # Ending preview must NOT magically levitate a destroyed helicopter.
    if _heli_wreck_frozen and not force_restore:
        return
    if model_root!=null and HeliV13.has_model(model_root):
        HeliV13.restore(model_root)
    elif model_root!=null and HeliV1.has_model(model_root):
        HeliV1.restore(model_root)

func _install_p06_controls() -> void:
    var column: VBoxContainer = role_picker.get_parent() as VBoxContainer
    p06_controls = VBoxContainer.new()
    p06_controls.name = "BastionP06_V25_CarcasasCerradas"
    p06_controls.add_theme_constant_override("separation",8)
    column.add_child(p06_controls)
    var heading: Label = _title(p06_controls,
        "BASTIÓN P06 · V25 · CARCASA CERRADA Y RIN",14)
    heading.add_theme_color_override("font_color",Color("#E7BE70"))
    _add_paired(p06_controls,"Movimiento 6×6",func(): _play("move"),
        "Torreta",func(): _play("turn_turret"))
    _add_paired(p06_controls,"Giro con dirección 6×6",
        func(): _play("move_turn"),"Movimiento recto",func(): _play("move"))
    _add_paired(p06_controls,"Ráfaga de ametralladora (6)",func(): _play("attack"),
        "Detener",func():
            _sfx_preview_cancel()
            _stop_animation())
    _add_paired(p06_controls,"Impacto de balas",func(): _play("hit_bullet"),
        "Explosión",func(): _play("hit_explosive"))
    _add_paired(p06_controls,"Vista frontal",func(): _view_p06_angle(0.0),
        "Vista 3/4 delantera",func(): _view_p06_angle(38.0))
    _add_paired(p06_controls,"Acercamiento a la torreta",_inspect_p06_turret,
        "Vista óptica opuesta",func(): _view_p06_angle(-42.0))
    _add_paired(p06_controls,"Inspeccionar junta frontal",_inspect_p06_front_joint,
        "Inspeccionar junta trasera",_inspect_p06_rear_joint)
    _add_paired(p06_controls,"Ver unión superior V17",_inspect_p06_roof_v17,
        "Ver cierres rampa V17",_inspect_p06_ramp_v17)
    _add_paired(p06_controls,"Vista lateral",func(): _view_p06_angle(90.0),
        "Vista trasera",func(): _view_p06_angle(180.0))
    _add_paired(p06_controls,"Examinar ruedas 6×6",_inspect_p06_wheels,
        "Examinar suspensión",_inspect_p06_suspension)
    _add_paired(p06_controls,"V18: faldones entre ejes",_inspect_p06_skirts_v18,
        "V18: daño lateral crítico",_inspect_p06_critical_v18)
    _add_paired(p06_controls,"V19: uniones entre faldones",_inspect_p06_seams_v19,
        "V19: sellos de rueda",_inspect_p06_seals_v19)
    _add_paired(p06_controls,"V19: anclajes suspensión",_inspect_p06_mounts_v19,
        "V19: daño lateral",_inspect_p06_damage_v19)
    _add_paired(p06_controls,"V20: inspeccionar soldaduras",_inspect_p06_welds_v20,
        "V20: tornillos y arandelas",_inspect_p06_bolts_v20)
    _add_paired(p06_controls,"V20: daño medio y costuras",_inspect_p06_medium_v20,
        "V20: fracturas críticas",_inspect_p06_critical_v20)
    _add_paired(p06_controls,"V21: pintura y acero",_inspect_p06_paint_v21,
        "V21: caucho y metal",_inspect_p06_rubber_v21)
    _add_paired(p06_controls,"V21: pintura desgastada",_inspect_p06_wear_v21,
        "V21: metal quemado",_inspect_p06_burnt_v21)
    _add_paired(p06_controls,"V22: clima despejado",func(): _set_p06_weather_v22("clear"),
        "V22: lluvia húmeda",func(): _set_p06_weather_v22("rain"))
    _add_paired(p06_controls,"V22: nieve y escarcha",func(): _set_p06_weather_v22("snow"),
        "V22: luz de día",func(): _set_p06_light_v22(0))
    _add_paired(p06_controls,"V22: atardecer",func(): _set_p06_light_v22(1),
        "V22: noche",func(): _set_p06_light_v22(2))
    _add_paired(p06_controls,"V23: dibujo de neumáticos",_inspect_p06_tread_v23,
        "V23: flanco y talón",_inspect_p06_sidewall_v23)
    _add_paired(p06_controls,"V23: ruedas lado opuesto",_inspect_p06_opposite_v23,
        "V23: nieve en neumáticos",_inspect_p06_snow_v23)
    _add_paired(p06_controls,"V24: transición de hombros",_inspect_p06_shoulders_v24,
        "V24: microsurcos flancos",_inspect_p06_sidegrooves_v24)
    _add_paired(p06_controls,"V24: guardabarros estancos",_inspect_p06_arch_lips_v24,
        "V24: juntas con lluvia",_inspect_p06_wet_lips_v24)
    _add_paired(p06_controls,"V25: ambos flancos cerrados",_inspect_p06_sealed_v25,
        "V25: cara interna y freno",_inspect_p06_inside_v25)
    _add_paired(p06_controls,"V25: seis ruedas completas",_inspect_p06_six_v25,
        "V25: huecos resueltos",_inspect_p06_gap_v25)
    _add_paired(p06_controls,"Vista inferior completa",_inspect_p06_underside,
        "Acercamiento a transmisión",_inspect_p06_transfer)
    _add_paired(p06_controls,"Vista 3/4 trasera",func(): _view_p06_angle(145.0),
        "Rampa y compartimento",func(): _view_p06_angle(180.0))
    p06_ramp_button = _button(p06_controls,"Abrir rampa de tropas",
        _toggle_p06_ramp)
    _add_paired(p06_controls,"Destrucción",func(): _set_damage(4),
        "Reparar completamente",func(): _set_damage(0))
    p06_version_button = _button(p06_controls,"Comparar acabado V3 / V25",
        _toggle_p06_version)
    _add_paired(p06_controls,
        "Prueba 8 vehículos",func(): _show_p06_fleet(8),
        "Prueba 32 vehículos",func(): _show_p06_fleet(32))
    _add_paired(p06_controls,
        "Prueba 64 vehículos",func(): _show_p06_fleet(64),
        "Volver al Bastión V25",_hide_p06_fleet)
    _add_paired(p06_controls,
        "LOD cerca",func(): _set_p06_fleet_quality(0),
        "LOD medio",func(): _set_p06_fleet_quality(1))
    _add_paired(p06_controls,
        "LOD lejos",func(): _set_p06_fleet_quality(2),
        "LOD automático",func(): _set_p06_fleet_quality(-1))
    _add_paired(p06_controls,
        "Flota en marcha",func(): _animate_p06_fleet("move_turn"),
        "Flota disparando",func(): _animate_p06_fleet("attack"))
    p06_hint = _title(p06_controls,
        "V25: reconstrucción cerrada de las seis carcasas sobre el eje correcto X; "
        + "flancos sellados con los rines y respaldo oscuro de frenos. "
        + "Desaparecen los huecos del neumático desalineado V2.",12)
    var index: int = column.get_children().find(detail_label)
    column.move_child(p06_controls,maxi(0,index))
    p06_controls.visible = false


# Only the G13 Studio preview receives reflection radiance. A built-in
# procedural sky lights real metallic StandardMaterial3D surfaces without
# changing the visible neutral background, any battle scene or other units.
func _g13_v53_set_reflections(enabled: bool) -> void:
    if preview==null or hq_environment==null or (
            hq_environment.environment==null):
        return
    var env: Environment = hq_environment.environment
    if enabled:
        if _role not in ["aa_mobile","mobile_aa"] or model_root==null or (
                not bool(model_root.get_meta(G13RealismV53.FLAG,false))):
            return
        if _g13_reflection_saved_v53.is_empty():
            _g13_reflection_saved_v53={
                "sky":env.sky,
                "source":env.reflected_light_source
            }
        var sky:=Sky.new()
        var gradient:=ProceduralSkyMaterial.new()
        gradient.sky_top_color=Color("#89acc5")
        gradient.sky_horizon_color=Color("#e1e9ed")
        gradient.ground_bottom_color=Color("#29343b")
        gradient.ground_horizon_color=Color("#9fb2bc")
        gradient.use_debanding=true
        sky.sky_material=gradient
        env.sky=sky
        env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
        if _g13_rim_light_v53==null:
            _g13_rim_light_v53=DirectionalLight3D.new()
            _g13_rim_light_v53.name="G13V53_LuzRasantePBR"
            _g13_rim_light_v53.rotation_degrees=Vector3(-26.0,122.0,0.0)
            _g13_rim_light_v53.light_color=Color("#c4dce9")
            _g13_rim_light_v53.light_energy=0.54
            _g13_rim_light_v53.shadow_enabled=false
            preview.add_child(_g13_rim_light_v53)
        _g13_rim_light_v53.visible=true
    else:
        if not _g13_reflection_saved_v53.is_empty():
            env.sky=_g13_reflection_saved_v53["sky"]
            env.reflected_light_source=_g13_reflection_saved_v53["source"]
            _g13_reflection_saved_v53.clear()
        if _g13_rim_light_v53!=null:
            _g13_rim_light_v53.visible=false

func _g13_v69_show_muzzle(enabled:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13MuzzleV69.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V69: bocachas y anclajes todavía no cargados."
        return
    if G13MuzzleV69.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V69 · bocachas abiertas, cañones escalonados y pernos exteriores"
                if enabled else
                "G13 V68 · comparación con bocachas y cañones anteriores")

func _g13_v68_show_ejection(enabled:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13EjectorV68.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V68: guías de expulsión sin cargar."
        return
    # V69 replaces the same gun surfaces first refinished by V68.
    if bool(model_root.get_meta(G13MuzzleV69.FLAG,false)):
        G13MuzzleV69.show_finish(model_root,false)
    if G13EjectorV68.show_finish(model_root,enabled):
        if enabled and bool(model_root.get_meta(G13MuzzleV69.FLAG,false)):
            G13MuzzleV69.show_finish(model_root,true)
        if status_label!=null:
            status_label.text=(
                "G13 V68 · guías de casquillos, nervios biselados y acero mecanizado"
                if enabled else
                "G13 V67 · comparar expulsión de casquillos anterior")

func _g13_v67_show_feed(enabled:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13FeedV67.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V67: recámara y tapas de alimentación sin cargar."
        return
    # V69 changes the twin gun steel; remove the latest pass first.
    if bool(model_root.get_meta(G13MuzzleV69.FLAG,false)):
        G13MuzzleV69.show_finish(model_root,false)
    # V68 also owns the top ejection covers and Android moving cheek.
    # Remove that coat before showing the previous V67 geometry.
    if bool(model_root.get_meta(G13EjectorV68.FLAG,false)):
        G13EjectorV68.show_finish(model_root,false)
    if G13FeedV67.show_finish(model_root,enabled):
        if enabled and bool(model_root.get_meta(G13EjectorV68.FLAG,false)):
            G13EjectorV68.show_finish(model_root,true)
        if enabled and bool(model_root.get_meta(G13MuzzleV69.FLAG,false)):
            G13MuzzleV69.show_finish(model_root,true)
        if status_label!=null:
            status_label.text=(
                "G13 V67 · recámara y registros de alimentación biselados"
                if enabled else
                "G13 V66 · comparar tapas y registros de alimentación anteriores")

func _g13_v66_show_mount(enabled:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13MountV66.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V66: soportes de cañones no cargados."
        return
    # V69, V68 and V67 layered materials must be undone in reverse.
    if bool(model_root.get_meta(G13MuzzleV69.FLAG,false)):
        G13MuzzleV69.show_finish(model_root,false)
    # V68 and V67 share the existing moving cheek; compare V66 only
    # after removing both later layers in reverse build order.
    if bool(model_root.get_meta(G13EjectorV68.FLAG,false)):
        G13EjectorV68.show_finish(model_root,false)
    if bool(model_root.get_meta(G13FeedV67.FLAG,false)):
        G13FeedV67.show_finish(model_root,false)
    if G13MountV66.show_finish(model_root,enabled):
        if enabled and bool(model_root.get_meta(G13FeedV67.FLAG,false)):
            G13FeedV67.show_finish(model_root,true)
        if enabled and bool(model_root.get_meta(G13EjectorV68.FLAG,false)):
            G13EjectorV68.show_finish(model_root,true)
        if enabled and bool(model_root.get_meta(G13MuzzleV69.FLAG,false)):
            G13MuzzleV69.show_finish(model_root,true)
        if status_label!=null:
            status_label.text=(
                "G13 V66 · rodamientos abiertos y collares de acero mecanizado"
                if enabled else
                "G13 V65 · comparación con soportes anteriores")

func _g13_v65_show_ring(enabled:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13RingV65.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V65: anillo de giro no cargado."
        return
    if G13RingV65.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V65 · anillo segmentado con 12 biseles de acero"
                if enabled else
                "G13 V64 · comparar unión de torreta anterior")

func _g13_v64_show_edges(enabled:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13EdgesV64.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V64: juntas blindadas no cargadas."
        return
    if G13EdgesV64.show_finish(model_root,enabled):
        # V64 owns the same original V44 rotating ring material.
        # Restore the later V65 on top after historical comparisons.
        if bool(model_root.get_meta(G13RingV65.FLAG,false)):
            G13RingV65.show_finish(model_root,true)
        if status_label!=null:
            status_label.text=(
                "G13 V64 · biseles reales en placas y escotillas, pernos asentados"
                if enabled else
                "G13 V63 · comparación antes del remate de bordes")

func _g13_v63_show_faction(enabled:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13FactionV63.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V63: placas de facción sin cargar."
        return
    if G13FactionV63.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V63 · placas visibles sobre blindaje, torreta y techo"
                if enabled else
                "G13 V59 · comparación con identificación de facción anterior")

func _g13_v62_show_glass(enabled:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13GlassV62.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V62: reflejos del cristal todavía no cargados."
        return
    if G13GlassV62.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V62 · vidrios de seguridad con reflejos ópticos direccionales"
                if enabled else
                "G13 V59 · comparación con reflejo de cristal anterior")

func _g13_v61_show_finish(enabled: bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13WheelArmorV61.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V61: rines mecanizados no cargados."
        return
    if G13WheelArmorV61.show_finish(model_root,enabled):
        # Preserve the later faceted V64 armor treatment when comparing
        # the older V61 rotating hubs in the shared studio.
        if bool(model_root.get_meta(G13EdgesV64.FLAG,false)):
            G13EdgesV64.show_finish(model_root,true)
        if bool(model_root.get_meta(G13RingV65.FLAG,false)):
            G13RingV65.show_finish(model_root,true)
        if status_label!=null:
            status_label.text=(
                "G13 V61 · ocho radios realmente abiertos, 32 pernos y blindaje PBR"
                if enabled else
                "G13 V60 · comparación con discos macizos anteriores")

func _g13_v60_show_finish(enabled: bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13TreadV60.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V60: banda continua no cargada."
        return
    if G13TreadV60.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V60 · 160 tacos distribuidos por rueda y flancos moldeados"
                if enabled else
                "G13 V59 · comparación con los tacos agrupados anteriores")

func _g13_v59_show_finish(enabled: bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13PremiumV59.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V59: neumáticos y cristales no cargados."
        return
    # V64 owns the latest V44/V45 steel geometry, coatings and fittings.
    if not enabled and bool(model_root.get_meta(G13EdgesV64.FLAG,false)):
        G13EdgesV64.show_finish(model_root,false)
    # V63 owns V32/V44/V45 existing enamel surfaces and badge positions.
    if not enabled and bool(model_root.get_meta(G13FactionV63.FLAG,false)):
        G13FactionV63.show_finish(model_root,false)
    # V62 owns the newest pane finish: hide it before historical V59.
    if not enabled and bool(model_root.get_meta(G13GlassV62.FLAG,false)):
        G13GlassV62.show_finish(model_root,false)
    # V61 also owns the latest machined hub. Restore all comparison
    # layers in historical sequence to prevent mixed older materials.
    if not enabled and bool(model_root.get_meta(G13WheelArmorV61.FLAG,false)):
        G13WheelArmorV61.show_finish(model_root,false)
    # V60 owns the final tire mesh. Expose V59 before V58, and restore
    # V60 AFTER V59 so switching old comparisons never destroys the wheel.
    if not enabled and bool(model_root.get_meta(G13TreadV60.FLAG,false)):
        G13TreadV60.show_finish(model_root,false)
    if G13PremiumV59.show_finish(model_root,enabled):
        if enabled and bool(model_root.get_meta(G13TreadV60.FLAG,false)):
            G13TreadV60.show_finish(model_root,true)
        if enabled and bool(model_root.get_meta(G13WheelArmorV61.FLAG,false)):
            G13WheelArmorV61.show_finish(model_root,true)
        if enabled and bool(model_root.get_meta(G13GlassV62.FLAG,false)):
            G13GlassV62.show_finish(model_root,true)
        if enabled and bool(model_root.get_meta(G13FactionV63.FLAG,false)):
            G13FactionV63.show_finish(model_root,true)
        if enabled and bool(model_root.get_meta(G13EdgesV64.FLAG,false)):
            G13EdgesV64.show_finish(model_root,true)
        if enabled and bool(model_root.get_meta(G13RingV65.FLAG,false)):
            G13RingV65.show_finish(model_root,true)
        if status_label!=null:
            status_label.text=(
                "G13 V59 · neumáticos esculpidos, cristales reflectantes y facción"
                if enabled else
                "G13 V58 · comparación de malla y acabados anteriores")

func _g13_v58_show_finish(enabled: bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13IsoV58.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V58: acabado isométrico solo para la G13."
        return
    if G13IsoV58.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V58 · acero y uniones mates; reflejos coherentes en vista isométrica"
                if enabled else
                "G13 V57 · materiales mecánicos originales para comparar")

func _g13_v57_show_finish(enabled: bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13VisibleV57.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V57: soportes exteriores no disponibles."
        return
    if G13VisibleV57.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V57 · soportes visibles en ambas calidades; LOD8 agrupado"
                if enabled else
                "G13 V56 · comparación con los soportes exteriores ocultos")

func _g13_v56_show_finish(enabled: bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13JointV56.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V56: disponible solo en detalle LOD13."
        return
    if G13JointV56.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V56 · amortiguadores, bulones y aro giratorio integrados"
                if enabled else
                "G13 V55 · comparación con articulaciones mecánicas anteriores")

func _g13_v55_show_finish(enabled: bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13MicroV55.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V55: disponible en el modelo 3D detallado LOD13."
        return
    if G13MicroV55.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V55 · acabado físico del acero, pintura y juntas de panel"
                if enabled else
                "G13 V54 · materiales anteriores y juntas ocultas")

func _g13_v54_show_finish(enabled: bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if not bool(model_root.get_meta(G13RubberV54.FLAG,false)):
        if status_label!=null:
            status_label.text="G13 V54 solo disponible en detalle LOD13."
        return
    if G13RubberV54.show_finish(model_root,enabled):
        if status_label!=null:
            status_label.text=(
                "G13 V54 · caucho redondeado y tacos 3D auténticos"
                if enabled else
                "G13 V53 · ruedas anteriores, misma cámara y animación")

func _g13_v53_show_finish(enabled: bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    # Prevent the older V53 button from leaving the V55 panel finish
    # painted over its own historical V47/V52 reference materials.
    var has_v55:bool=bool(model_root.get_meta(G13MicroV55.FLAG,false))
    if has_v55:
        G13MicroV55.show_finish(model_root,false)
    if G13RealismV53.show_finish(model_root,enabled):
        if enabled and has_v55:
            G13MicroV55.show_finish(model_root,true)
        if status_label!=null:
            status_label.text=(
                "G13 V55 · metal y pintura PBR, juntas y microacabados"
                if enabled else
                "G13 V52 · comparación histórica de materiales")
        _update_details()

func _install_g13_controls() -> void:
    var column:=role_picker.get_parent() as VBoxContainer
    g13_controls=VBoxContainer.new()
    g13_controls.name="G13_AntiaereoMovil_V4_DosTiposDeAtaque"
    g13_controls.add_theme_constant_override("separation",8)
    column.add_child(g13_controls)
    var title: Label=_title(g13_controls,
        "G13 V69 · BOCACHAS Y ANCLAJES MECANIZADOS",14)
    title.add_theme_color_override("font_color",Color("#E7BE70"))
    _add_paired(g13_controls,"Barrido del radar",
        func(): _g13_demo_v1("scan",0.78),
        "Orientación de cañones",
        func(): _g13_demo_v1("aim",0.72))
    _add_paired(g13_controls,"Rodaje 4×4",
        func(): _g13_demo_v1("move",0.46),
        "Restaurar posición",
        func(): _g13_demo_v1("idle",1.0))
    _add_paired(g13_controls,"V4 · Ataque terrestre",
        func(): _g13_attack_v4("attack_ground"),
        "V4 · Ataque antiaéreo",
        func(): _g13_attack_v4("attack_air"))
    _add_paired(g13_controls,"V23 · Mostrar faros nuevos",
        func(): _g13_v23_show_lights(false),
        "V23 · Comparar con V22",
        func(): _g13_v23_show_lights(true))
    _add_paired(g13_controls,"V24 · Rejilla frontal 3D",
        func(): _g13_v24_show_intake(),
        "V24 · Comparar frontal V23",
        func(): _g13_v23_show_lights(false))
    _add_paired(g13_controls,"V52 · Ver modelo táctico LOD8",
        func(): _g13_show_tactical_lod(8),
        "V24 · Volver al detalle LOD13",
        func(): _g13_show_tactical_lod(13))
    _add_paired(g13_controls,"LOD8 · Mostrar V26 completa",
        func(): _g13_v25_compare(false),
        "LOD8 · Comparar con original",
        func(): _g13_v25_compare(true))
    _add_paired(g13_controls,"V26 · Blindaje táctico angular",
        func(): _g13_v26_compare(false),
        "V26 · Comparar blindaje V25",
        func(): _g13_v26_compare(true))
    _add_paired(g13_controls,"V27 · Mostrar radar alto 3D",
        func(): _g13_v27_compare(false),
        "V27 · Comparar radar V26",
        func(): _g13_v27_compare(true))
    _add_paired(g13_controls,"V28 · Soporte de radar al techo",
        func(): _g13_v28_compare(false),
        "V28 · Comparar soporte V27",
        func(): _g13_v28_compare(true))
    _add_paired(g13_controls,"V29 · Ataque terrestre hacia atrás",
        func(): _g13_v29_rear_attack("attack_ground"),
        "V29 · Ataque aéreo hacia atrás",
        func(): _g13_v29_rear_attack("attack_air"))
    _add_paired(g13_controls,"V69 · Bocachas y soportes exteriores 3D",
        func(): _g13_v69_show_muzzle(true),
        "V69 · Comparar bocachas anteriores",
        func(): _g13_v69_show_muzzle(false))
    _add_paired(g13_controls,"V68 · Guías de expulsión y acero de cañones",
        func(): _g13_v68_show_ejection(true),
        "V68 · Comparar acabado anterior",
        func(): _g13_v68_show_ejection(false))
    _add_paired(g13_controls,"V67 · Tapas y acceso de recámara",
        func(): _g13_v67_show_feed(true),
        "V67 · Comparar con recámara anterior",
        func(): _g13_v67_show_feed(false))
    _add_paired(g13_controls,"V66 · Soportes de cañones mecanizados",
        func(): _g13_v66_show_mount(true),
        "V66 · Comparar soportes anteriores",
        func(): _g13_v66_show_mount(false))
    _add_paired(g13_controls,"V65 · Anillo giratorio mecanizado",
        func(): _g13_v65_show_ring(true),
        "V65 · Comparar unión anterior",
        func(): _g13_v65_show_ring(false))
    _add_paired(g13_controls,"V64 · Juntas y biseles de acero",
        func(): _g13_v64_show_edges(true),
        "V64 · Comparar blindaje anterior",
        func(): _g13_v64_show_edges(false))
    _add_paired(g13_controls,"V63 · Placas de facción visibles",
        func(): _g13_v63_show_faction(true),
        "V63 · Comparar identificación anterior",
        func(): _g13_v63_show_faction(false))
    _add_paired(g13_controls,"V62 · Cristal óptico y reflejo angular",
        func(): _g13_v62_show_glass(true),
        "V62 · Comparar con cristal anterior",
        func(): _g13_v62_show_glass(false))
    _add_paired(g13_controls,"V61 · Ocho radios abiertos y acero real",
        func(): _g13_v61_show_finish(true),
        "V61 · Comparar con centro plano V60",
        func(): _g13_v61_show_finish(false))
    _add_paired(g13_controls,"V60 · Banda continua real (160 tacos)",
        func(): _g13_v60_show_finish(true),
        "V60 · Comparar con tacos separados V59",
        func(): _g13_v60_show_finish(false))
    _add_paired(g13_controls,"V59 · Caucho, cristal y facción reales",
        func(): _g13_v59_show_finish(true),
        "V59 · Comparar neumáticos y vidrios V58",
        func(): _g13_v59_show_finish(false))
    _add_paired(g13_controls,"V58 · Metales mecánicos unificados",
        func(): _g13_v58_show_finish(true),
        "V58 · Comparar con V57",
        func(): _g13_v58_show_finish(false))
    _add_paired(g13_controls,"V57 · Soportes exteriores integrados",
        func(): _g13_v57_show_finish(true),
        "V57 · Comparar con V56",
        func(): _g13_v57_show_finish(false))
    _add_paired(g13_controls,"V56 · Uniones mecánicas completas",
        func(): _g13_v56_show_finish(true),
        "V56 · Comparar con V55",
        func(): _g13_v56_show_finish(false))
    _add_paired(g13_controls,"V55 · Metales, pintura y juntas",
        func(): _g13_v55_show_finish(true),
        "V55 · Comparar acabado V54",
        func(): _g13_v55_show_finish(false))
    _add_paired(g13_controls,"V54 · Neumáticos esculpidos",
        func(): _g13_v54_show_finish(true),
        "V54 · Comparar ruedas V53",
        func(): _g13_v54_show_finish(false))
    _add_paired(g13_controls,"V53 · Materiales y neumáticos",
        func(): _g13_v53_show_finish(true),
        "V53 · Comparar acabado V52",
        func(): _g13_v53_show_finish(false))
    _add_paired(g13_controls,"V52 · Hombros del techo integrados",
        func(): _g13_v52_compare(true),
        "V52 · Comparar con V51",
        func(): _g13_v52_compare(false))
    _add_paired(g13_controls,"V51 · Techo y visera integrados",
        func(): _g13_v51_compare(true),
        "V51 · Comparar con V50",
        func(): _g13_v51_compare(false))
    _add_paired(g13_controls,"V50 · Cristales integrados 3D",
        func(): _g13_v50_compare(true),
        "V50 · Comparar con V49",
        func(): _g13_v50_compare(false))
    _add_paired(g13_controls,"V49 · Contornos integrados 3D",
        func(): _g13_v49_compare(true),
        "V49 · Comparar con V48",
        func(): _g13_v49_compare(false))
    _add_paired(g13_controls,"V48 · Silueta blindada refinada",
        func(): _g13_v48_compare(true),
        "V48 · Comparar con V47",
        func(): _g13_v48_compare(false))
    _add_paired(g13_controls,"V47 · Materiales PBR refinados",
        func(): _g13_v47_compare(true),
        "V47 · Comparar con V46",
        func(): _g13_v47_compare(false))
    _add_paired(g13_controls,"V46 · Llantas mecanizadas 3D",
        func(): _g13_v46_compare(true),
        "V46 · Comparar con V45",
        func(): _g13_v46_compare(false))
    _add_paired(g13_controls,"V45 · Cabina y puertas 3D",
        func(): _g13_v45_compare(true),
        "V45 · Comparar con V44",
        func(): _g13_v45_compare(false))
    _add_paired(g13_controls,"V44 · Blindaje y pintura real 3D",
        func(): _g13_v44_compare(true),
        "V44 · Comparar con V43",
        func(): _g13_v44_compare(false))
    _add_paired(g13_controls,"V42 · Puntas curvas integradas",
        func(): _g13_v42_compare(true),
        "V42 · Comparar con V41",
        func(): _g13_v42_compare(false))
    _add_paired(g13_controls,"V41 · Perfil de ruedas afinado",
        func(): _g13_v41_compare(true),
        "V41 · Comparar con V40",
        func(): _g13_v41_compare(false))
    _add_paired(g13_controls,"V43 · Frente",func(): _g13_v41_view(0.0),
        "V43 · 3/4 delantero",func(): _g13_v41_view(38.0))
    _add_paired(g13_controls,"V43 · Costado izquierdo",func(): _g13_v41_view(90.0),
        "V43 · 3/4 trasero",func(): _g13_v41_view(145.0))
    _add_paired(g13_controls,"V43 · Parte trasera",func(): _g13_v41_view(180.0),
        "V43 · Costado derecho",func(): _g13_v41_view(270.0))
    # Verified against V51 native PNGs: the old tilt signs were reversed,
    # showing the undercarriage under "Ver techo" and vice versa.
    _add_paired(g13_controls,"V52 · Ver techo",func(): _g13_v41_view(42.0,58.0),
        "V52 · Ver bajos",func(): _g13_v41_view(132.0,-55.0))
    _add_paired(g13_controls,"V40 · Guardabarros curvos",
        func(): _g13_v40_compare(true),
        "V40 · Comparar con V39",
        func(): _g13_v40_compare(false))
    _add_paired(g13_controls,"V39 · Sellos y herrajes exteriores",
        func(): _g13_v39_compare(true),
        "V39 · Comparar con V38",
        func(): _g13_v39_compare(false))
    _add_paired(g13_controls,"V38 · Uniones exteriores de blindaje",
        func(): _g13_v38_compare(true),
        "V38 · Comparar con V37",
        func(): _g13_v38_compare(false))
    _add_paired(g13_controls,"V37 · Mostrar techo, capó y radar",
        func(): _g13_v37_compare(true),
        "V37 · Comparar con V36",
        func(): _g13_v37_compare(false))
    _add_paired(g13_controls,"V36 · Uniones de arcos y zaga",
        func(): _g13_v36_compare(true),
        "V36 · Comparar con V35",
        func(): _g13_v36_compare(false))
    _add_paired(g13_controls,"V35 · Mostrar escapes y compuertas",
        func(): _g13_v35_compare(true),
        "V35 · Comparar con V34",
        func(): _g13_v35_compare(false))
    _add_paired(g13_controls,"V34 · Mostrar acabados del chasis",
        func(): _g13_v34_compare(true),
        "V34 · Comparar con V33",
        func(): _g13_v34_compare(false))
    _add_paired(g13_controls,"V33 · Mostrar pasos de rueda y bisagras",
        func(): _g13_v33_compare(true),
        "V33 · Comparar con V32",
        func(): _g13_v33_compare(false))
    _add_paired(g13_controls,"V32 · Más color de facción",
        func(): _g13_v32_compare(true),
        "V32 · Comparar acabado anterior",
        func(): _g13_v32_compare(false))
    _add_paired(g13_controls,"V31 · Mostrar soportes de cañones",
        func(): _g13_v31_compare(true),
        "V31 · Comparar con V30",
        func(): _g13_v31_compare(false))
    _add_paired(g13_controls,"V29 · Plegar radar para inspección",
        func(): _g13_v29_fold(true),
        "V29 · Desplegar radar",
        func(): _g13_v29_fold(false))
    _add_paired(g13_controls,"V17 · Medir FPS en Android",
        func(): _g13_start_android_test(),
        "V17 · Ver política LOD",
        func(): _g13_lod_status())
    _title(g13_controls,
        "V4: el mismo G13 dispara a tierra con cañones bajos y "
        + "ráfagas más espaciadas, o al aire con elevación alta, "
        + "radar de seguimiento y cadencia más rápida. Destellos, "
        + "humo transparente y retroceso mínimo de los dos cañones. "
        + "Es una simulación visual: aún no ejecuta daño en batalla.",12)
    g13_controls.visible=false

func _g13_show_tactical_lod(art_level:int)->void:
    if _role not in ["aa_mobile","mobile_aa"] or art_level not in [8,13]:
        return
    _g13_preview_lod=art_level
    _g13_v25_show_original=false
    _g13_v26_show_previous=false
    _g13_v27_show_previous=false
    _g13_v28_show_previous=false
    _display_role(_role)
    if status_label!=null:
        status_label.text=(
            "G13 V61 LOD8: rines abiertos optimizados; banda V60 intacta. "
            + "Capturas reales pendientes de verificar."
            if art_level==8 else
            "G13 V61 LOD13: radios abiertos, PBR real y caucho V60 intacto.")

func _g13_v25_compare(show_v1:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    # The original LOD8 comparison removes BOTH V25 paint/barrel tweaks
    # and V26 faceted shapes while keeping camera, faction and pose fixed.
    var guns:bool=false
    var armor:bool=false
    var radar:bool=false
    var deck:bool=G13DeckV28.show_v27_reference(model_root,true)
    if show_v1:
        # Undo newest-to-oldest geometry, preserving true original dish.
        radar=G13RadarV27.show_v26_reference(model_root,true)
        armor=G13ArmorV26.show_v25_reference(model_root,true)
        guns=G13TacticalV25.show_v1_reference(model_root,true)
    else:
        # Restore original-to-latest order so V27 keeps its actual .445 dish.
        guns=G13TacticalV25.show_v1_reference(model_root,false)
        armor=G13ArmorV26.show_v25_reference(model_root,false)
        radar=G13RadarV27.show_v26_reference(model_root,false)
        deck=G13DeckV28.show_v27_reference(model_root,false)
    if guns and armor and radar and deck:
        _g13_v25_show_original=show_v1
        _g13_v26_show_previous=show_v1
        _g13_v27_show_previous=show_v1
        _g13_v28_show_previous=show_v1
        status_label.text=(
            "G13 LOD8 original: mismas ruedas, cámara y poses."
            if show_v1 else
            "G13 V28 LOD8: blindaje, cañones y radar anclado al techo.")
    else:
        status_label.text="Selecciona primero vista táctica LOD8."

func _g13_v26_compare(show_v25:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    # Always compare two complete LOD8 stages with original paint,
    # camera, faction, radar and gun pose held constant.
    if G13DeckV28.show_v27_reference(model_root,true) and (
            G13TacticalV25.show_v1_reference(model_root,false)) and (
            G13ArmorV26.show_v25_reference(model_root,show_v25)) and (
            G13RadarV27.show_v26_reference(model_root,true)):
        _g13_v25_show_original=false
        _g13_v26_show_previous=show_v25
        _g13_v27_show_previous=true
        _g13_v28_show_previous=true
        status_label.text=(
            "G13 V25 LOD8: cabina y torreta rectangulares originales."
            if show_v25 else
            "G13 V26 LOD8: 3 piezas de blindaje biselado, sin nuevos nodos.")
    else:
        status_label.text="Selecciona antes el G13 táctico LOD8."

func _g13_v27_compare(show_v26:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    # Physical same-camera comparison of full V26 vs V27, retaining the
    # unchanged original twin gun rig, faction and all existing poses.
    var deck:bool=G13DeckV28.show_v27_reference(model_root,true)
    var guns:bool=G13TacticalV25.show_v1_reference(model_root,false)
    var armor:bool=G13ArmorV26.show_v25_reference(model_root,false)
    var radar:bool=G13RadarV27.show_v26_reference(model_root,show_v26)
    if guns and armor and radar and deck:
        _g13_v25_show_original=false
        _g13_v26_show_previous=false
        _g13_v27_show_previous=show_v26
        _g13_v28_show_previous=true
        status_label.text=(
            "G13 V26: radar original, mismo blindaje y misma cámara."
            if show_v26 else
            "G13 V27: radar elevado y plato 3D ancho; 0 nodos adicionales.")
    else:
        status_label.text="Selecciona primero el G13 táctico LOD8."

func _g13_v28_compare(show_v27:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    var guns:bool=G13TacticalV25.show_v1_reference(model_root,false)
    var armor:bool=G13ArmorV26.show_v25_reference(model_root,false)
    var radar:bool=G13RadarV27.show_v26_reference(model_root,false)
    var deck:bool=G13DeckV28.show_v27_reference(model_root,show_v27)
    if guns and armor and radar and deck:
        _g13_v25_show_original=false
        _g13_v26_show_previous=false
        _g13_v27_show_previous=false
        _g13_v28_show_previous=show_v27
        status_label.text=(
            "G13 V27: mástil elevado sin soporte anclado al techo."
            if show_v27 else
            "G13 V28: mástil blindado con base apoyada en cubierta trasera.")
    else:
        status_label.text="Selecciona primero el G13 táctico LOD8."

func _g13_v41_view(yaw:float, tilt:float=0.0)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    _yaw=yaw
    model_root.rotation_degrees=Vector3(tilt,yaw,0.0)
    _update_camera()
    if status_label!=null:
        status_label.text="G13 V43: vista %.0f° / inclinación %.0f°; inspección manual." % [yaw,tilt]

func _g13_v52_compare(show_v52:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V52: selecciona primero el vehículo antiaéreo."
        return
    var ok:bool=G13RoofRailsV52.show_finish(model_root,show_v52)
    if status_label!=null:
        status_label.text=(
            ("G13 V52: perfiles de los dos hombros del techo integrados."
            if show_v52 else
            "G13 V51: perfiles anteriores restaurados sin tocar las armas.")
            if ok else "G13 V52: esta versión no está disponible.")

func _g13_v51_compare(show_v51:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V51: selecciona primero la unidad antiaérea."
        return
    var ok:bool=G13RoofV51.show_finish(model_root,show_v51)
    if status_label!=null:
        status_label.text=(
            ("G13 V51: cubierta acortada y visera integrada al parabrisas."
            if show_v51 else
            "G13 V50: cubierta y visera anteriores restauradas.")
            if ok else "G13 V51: acabado no disponible en esta vista.")

func _g13_v50_compare(show_v50:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V50: selecciona primero el vehículo antiaéreo."
        return
    var ok:bool=G13GlazingV50.show_finish(model_root,show_v50)
    if status_label!=null:
        status_label.text=(
            ("G13 V50: cristales cerrados con biseles y juntas de cabina."
            if show_v50 else
            "G13 V49: cristales originales restaurados en la misma escena.")
            if ok else "G13 V50: acabado no disponible en este modelo.")

func _g13_v49_compare(show_v49:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V49: selecciona primero la unidad antiaérea."
        return
    var ok:bool=G13SeamsV49.show_finish(model_root,show_v49)
    if status_label!=null:
        status_label.text=(
            ("G13 V49: ocho niveles de cabina y torreta, techo de cinco."
            if show_v49 else
            "G13 V48: formas originales restauradas sin cambiar materiales.")
            if ok else "G13 V49: perfiles no disponibles en esta vista.")

func _g13_v48_compare(show_v48:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V48: selecciona primero el antiaéreo."
        return
    var ok:bool=G13SculptV48.show_finish(model_root,show_v48)
    if status_label!=null:
        status_label.text=(
            ("G13 V48: cabina, techo y torreta esculpidos con pintura integrada."
            if show_v48 else
            "G13 V47: mallas previas recuperadas, misma cámara y facción.")
            if ok else "G13 V48: esta reforma no se encuentra disponible.")

func _g13_v47_compare(show_v47:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V47: selecciona primero el antiaéreo."
        return
    var ok:bool=G13SurfaceV47.show_finish(model_root,show_v47)
    if status_label!=null:
        status_label.text=(
            ("G13 V47: PBR individual en blindajes, torreta, cabina y cristales."
            if show_v47 else
            "G13 V46: materiales anteriores; misma geometría y cámara.")
            if ok else "G13 V47: no hay materiales disponibles en esta vista.")

func _g13_v46_compare(show_v46:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V46: selecciona primero el antiaéreo."
        return
    var ok:bool=G13WheelV46.show_finish(model_root,show_v46)
    if status_label!=null:
        status_label.text=(
            ("G13 V46: 4 cubos mecanizados, aros de facción y pernos móviles."
            if show_v46 else
            "G13 V45: ruedas anteriores sin el refinamiento V46.")
            if ok else "G13 V46: piezas no disponibles en esta vista.")

func _g13_v45_compare(show_v45:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V45: selecciona primero el antiaéreo."
        return
    var changed:bool=G13CabV45.show_finish(model_root,show_v45)
    if status_label!=null:
        status_label.text=(
            ("G13 V45: cabina biselada, portezuelas y enfriamiento móvil reales."
            if show_v45 else
            "G13 V44: vuelve al blindaje anterior sin detalles V45.")
            if changed else "G13 V45: piezas no disponibles en esta vista.")

func _g13_v44_compare(show_v44:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V44: selecciona primero la unidad antiaérea."
        return
    var changed:bool=G13ExteriorV44.show_finish(model_root,show_v44)
    if status_label!=null:
        status_label.text=(
            ("G13 V44: escudos 3D, arcos pintados, torreta detallada y respiraderos."
            if show_v44 else
            "G13 V43: acabado anterior, sin los seis conjuntos de geometría V44.")
            if changed else
            "G13 V44: acabado no disponible en este modelo.")

func _g13_v42_compare(show_v42:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V42: selecciona primero el vehículo antiaéreo."
        return
    var ok:bool=G13ArcEndsV42.show_finish(model_root,show_v42)
    if status_label!=null:
        status_label.text=(
            ("G13 V42: arcos completos y puntas integradas al guardabarros V33."
            if show_v42 else
            "G13 V41: arcos anteriores con extremos cortados.")
            if ok else "G13 V42: esta revisión no está disponible.")

func _g13_v41_compare(show_v41:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V41: selecciona primero la unidad antiaérea."
        return
    var ok:bool=G13ContourV41.show_finish(model_root,show_v41)
    if status_label!=null:
        status_label.text=(
            ("G13 V41: guardabarros afinados y sellos biselados, mismas piezas."
            if show_v41 else
            "G13 V40: perfil radial original, misma cámara y facción.")
            if ok else "G13 V41: esta revisión no está disponible.")

func _g13_v40_compare(show_v40:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V40: selecciona primero el vehículo antiaéreo."
        return
    var ok:bool=G13FinishV40.show_finish(model_root,show_v40)
    if status_label!=null:
        status_label.text=(
            ("G13 V40: nuevos guardabarros curvos y uniones delanteras."
            if show_v40 else
            "G13 V39: referencia anterior; piezas cuadradas recuperadas en LOD13.")
            if ok else "G13 V40: acabado no disponible en esta vista.")

func _g13_v39_compare(show_v39:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V39: selecciona primero la unidad antiaérea."
        return
    var ok:bool=G13FinishV39.show_finish(model_root,show_v39)
    if status_label!=null:
        status_label.text=(
            ("G13 V39: sellos de cabina, placas delanteras y herrajes visibles."
            if show_v39 else
            "G13 V38: referencia sin las nuevas piezas V39; mismo modelo.")
            if ok else "G13 V39: acabados no disponibles en esta vista.")

func _g13_v38_compare(show_v38:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V38: selecciona primero la unidad antiaérea."
        return
    var ok:bool=G13FinishV38.show_finish(model_root,show_v38)
    if status_label!=null:
        status_label.text=(
            ("G13 V38: remates de techo, juntas blindadas y fijaciones visibles."
            if show_v38 else
            "G13 V37: comparación sin acabados V38; misma facción y rig.")
            if ok else "G13 V38: detalles no disponibles en esta vista.")

func _g13_v37_compare(show_v37:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V37: selecciona primero la unidad antiaérea."
        return
    var ok:bool=G13FinishV37.show_finish(model_root,show_v37)
    if status_label!=null:
        status_label.text=(
            ("G13 V37: remates de techo/capó y soporte fijo del radar visibles."
            if show_v37 else
            "G13 V36: comparación sin las nuevas piezas V37, misma facción.")
            if ok else "G13 V37: detalles no disponibles en esta vista.")

func _g13_v36_compare(show_v36:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V36: selecciona primero la unidad antiaérea."
        return
    var ok:bool=G13FinishV36.show_finish(model_root,show_v36)
    if status_label!=null:
        status_label.text=(
            ("G13 V36: arcos unidos al chasis, zaga afinada y escapes anclados."
            if show_v36 else
            "G13 V35: vista sin uniones V36; conserva armas, radar y facción.")
            if ok else "G13 V36: detalles no disponibles en esta vista.")

func _g13_v35_compare(show_v35:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V35: selecciona primero el modelo antiaéreo."
        return
    var ok:bool=G13RearV35.show_finish(model_root,show_v35)
    if status_label!=null:
        status_label.text=(
            ("G13 V35: tapa trasera, escapes huecos y refuerzos del eje."
            if show_v35 else
            "G13 V34: referencia anterior, misma cámara y color de facción.")
            if ok else "G13 V35: detalles no disponibles en este modelo.")

func _g13_v34_compare(show_v34:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="G13 V34: selecciona primero el antiaéreo G13."
        return
    var ok:bool=G13ClosureV34.show_finish(model_root,show_v34)
    if status_label!=null:
        status_label.text=(
            ("G13 V34: juntas, cierres, parachoques y guardas traseras visibles."
            if show_v34 else
            "G13 V33: referencia sin V34, mismas ruedas, radar y colores.")
            if ok else "G13 V34: acabado no disponible en esta vista.")

func _g13_v33_compare(show_v33:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        if status_label!=null:
            status_label.text="Selecciona primero la unidad antiaérea G13."
        return
    var ok:bool=G13ChassisV33.show_finish(model_root,show_v33)
    if status_label!=null:
        status_label.text=(
            ("G13 V33: arcos 4×4, bisagras y unión blindada de cabina visibles."
            if show_v33 else
            "G13 V32: la escultura V33 está oculta; color y cañones conservados.")
            if ok else "G13 V33: selecciona un modelo con acabado V33.")

func _g13_v32_compare(show_v32:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        status_label.text="G13 V32: selecciona la unidad G13."
        return
    var ok:bool=G13FinishV32.show_finish(model_root,show_v32)
    status_label.text=(
        ("G13 V32: paneles de facción y fijaciones metálicas visibles."
        if show_v32 else
        "G13 V31/V24: vista sin nuevos detalles V32; mismo modelo y cámara.")
        if ok else "G13 V32: cambios no disponibles en este nivel de detalle.")

func _g13_v31_compare(show_v31:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null or _g13_preview_lod!=8:
        status_label.text="G13 V31: abre primero el modelo táctico LOD8."
        return
    var ok:bool=G13GunMountV31.set_detail_visible(model_root,show_v31)
    status_label.text=(
        ("G13 V31: los refuerzos giran con la elevación; dos cañones."
        if show_v31 else
        "G13 V30: referencia sin los nuevos soportes V31, mismo modelo y cámara.")
        if ok else "G13 V31: las piezas articuladas no están disponibles.")

func _g13_v29_fold(folded:bool)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null or (
            _g13_preview_lod!=8):
        status_label.text="G13 V29: selecciona primero la vista táctico LOD8."
        return
    _g13_retire_tween()
    _sfx_preview_cancel()
    P06Models.restore_model_pose("aa_mobile",model_root)
    var ok:bool=G13FoldV29.set_fold(model_root,1.0 if folded else 0.0)
    status_label.text=(
        ("G13 V29: mástil abatido desde el pie fijo en cubierta."
        if folded else "G13 V29: mástil erguido y radar de búsqueda.")
        if ok else "G13 V29: activa antes la versión táctica LOD8.")

func _g13_v29_rear_attack(kind:String)->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null or (
            _g13_preview_lod!=8) or (
            kind not in ["attack_ground","attack_air"]):
        status_label.text="Selecciona G13 en la vista táctica LOD8."
        return
    _g13_retire_tween()
    var art:Node3D=model_root
    P06Models.restore_model_pose("aa_mobile",art)
    _sfx_preview_begin("aa_mobile",kind,1.72)
    _g13_v29_rear_tick(0.02,art,kind)
    _g13_v4_tween=art.create_tween()
    _g13_v4_tween.tween_method(
        Callable(self,"_g13_v29_rear_tick").bind(art,kind),
        0.0,0.99,1.72)
    _g13_v4_tween.tween_callback(
        Callable(self,"_g13_v4_done").bind(art))
    status_label.text=(
        "G13 V29: giro 180°, dos cañones en ataque a tierra y radar plegado."
        if kind=="attack_ground" else
        "G13 V29: giro 180°, ataque antiaéreo y radar plegado.")

func _g13_v29_rear_tick(progress:float,art:Node3D,kind:String)->void:
    if is_instance_valid(art):
        P06Models.pose_model("aa_mobile",art,kind,progress,Vector2i(0,1))
        if art==model_root and _role in ["aa_mobile","mobile_aa"]:
            _sfx_preview_tick(progress)

func _g13_v23_show_lights(show_v22:bool) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    # A V22/V23 reference must also hide the *newer* V24 intake,
    # otherwise this is no longer an honest same-model comparison.
    var previous:bool=preload(
        "res://scripts/ui/G13ArmoredIntakeV24.gd").show_v23_reference(
            model_root,true)
    var finished:bool=preload(
        "res://scripts/ui/G13FrontLightingV23.gd").compare_v22(
            model_root,show_v22)
    status_label.text=(
        ("G13 V22: frontal original y faros originales."
        if show_v22 else
        "G13 V23: biseles y lentes 3D; sin rejilla V24.")
        if finished and previous else
        "G13: selecciona vista detalle LOD13 para comparar.")

func _g13_v24_show_intake()->void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    var lights:bool=preload(
        "res://scripts/ui/G13FrontLightingV23.gd").compare_v22(
            model_root,false)
    var intake:bool=preload(
        "res://scripts/ui/G13ArmoredIntakeV24.gd").show_v23_reference(
            model_root,false)
    status_label.text=(
        "G13 V24: cuatro lamas 3D protegidas dentro del frontal blindado."
        if lights and intake else
        "G13 V24: inspección disponible solo en detalle LOD13.")

func _g13_lod_status() -> void:
    if _role not in ["aa_mobile","mobile_aa"]:
        return
    var mobile:bool=OS.get_name()=="Android"
    var detail:int=P06Models.recommend_g13_art_level(4.0,1,
        mobile,true,13)
    status_label.text=("G13 V17: Android LOD8 obligatorio; "
        if mobile else
        "G13 V17: vista de estudio LOD13; ")
    status_label.text+=(
        "distancia de campo + 3 unidades fuerzan LOD8. "
        + "Este G13 todavía es arte de estudio, no unidad de batalla.")

func _g13_start_android_test() -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null:
        return
    if OS.get_name()!="Android":
        status_label.text=(
            "G13 V17: medición real de FPS solo dentro de una "
            + "compilación nativa Android; GitHub Pages utiliza Web.")
        return
    if g13_android_probe!=null and is_instance_valid(g13_android_probe):
        status_label.text="G13 V17: prueba de rendimiento ya iniciada."
        return
    var profiler:=preload("res://scripts/ui/G13AndroidPerfV17.gd").new()
    g13_android_probe=profiler
    add_child(profiler)
    profiler.finished.connect(Callable(self,"_g13_device_test_finished"))
    profiler.start_test("G13 3D Studio V17 - 1 unit",1,45,180)
    status_label.text="G13 V17: midiendo FPS reales en Android (180 fotogramas)..."

func _g13_device_test_finished(file_path:String,stats:Dictionary)->void:
    status_label.text=("G13 V17 Android: FPS medio %.1f; "
        + "frame p95 %.1f ms. Archivo: %s") % [
        float(stats.get("estimated_mean_fps",0.0)),
        float(stats.get("p95_frame_ms",0.0)),file_path]
    if g13_android_probe!=null and is_instance_valid(g13_android_probe):
        g13_android_probe.queue_free()
    g13_android_probe=null

func _g13_attack_v4(kind: String) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null or (
            kind not in ["attack_ground","attack_air"]):
        return
    _g13_retire_tween()
    var art: Node3D=model_root
    P06Models.restore_model_pose("aa_mobile",art)
    # Apply the first firing pose immediately. Under llvmpipe/WebGL load,
    # the first Tween tick can arrive late and briefly show the idle 12°
    # cannon instead of the requested low 7°/high 42° firing elevation.
    _sfx_preview_begin("aa_mobile",kind,1.60)
    _g13_v4_tick(0.01,art,kind)
    _g13_v4_tween=art.create_tween()
    _g13_v4_tween.tween_method(
        Callable(self,"_g13_v4_tick").bind(art,kind),0.0,0.99,1.60)
    _g13_v4_tween.tween_callback(
        Callable(self,"_g13_v4_done").bind(art))
    status_label.text=(
        "G13 V4 · simulación de ataque terrestre: cañones a baja elevación"
        if kind=="attack_ground" else
        "G13 V4 · simulación antiaérea: radar y cañones elevados")

func _g13_v4_tick(progress: float,art: Node3D,kind: String) -> void:
    if is_instance_valid(art):
        P06Models.pose_model("aa_mobile",art,kind,progress)
        if art==model_root and _role in ["aa_mobile","mobile_aa"]:
            _sfx_preview_tick(progress)

func _g13_v4_done(art: Node3D) -> void:
    if is_instance_valid(art):
        if art==model_root and _role in ["aa_mobile","mobile_aa"]:
            _sfx_preview_tick(1.0)
        P06Models.restore_model_pose("aa_mobile",art)

func _g13_demo_v1(kind: String,progress: float) -> void:
    if _role not in ["aa_mobile","mobile_aa"] or model_root==null or (
            not P06Models.supports("aa_mobile")):
        return
    _g13_retire_tween()
    _sfx_preview_cancel()
    if kind=="idle":
        P06Models.restore_model_pose("aa_mobile",model_root)
    elif not P06Models.pose_model("aa_mobile",model_root,kind,progress,
            Vector2i(1,-1)):
        status_label.text="G13 V1 · no se pudo aplicar la pose"
        return
    status_label.text="G13 V1 · "+(
        "radar en barrido" if kind=="scan" else
        "torreta y cañones orientados" if kind=="aim" else
        "ruedas 4×4 en movimiento" if kind=="move" else
        "disparo aéreo · demostración visual" if kind=="attack_air" else
        "disparo terrestre · demostración visual" if kind=="attack_ground" else
        "pose original restaurada"
    )+" · solo demostración 3D"

func _install_g11_controls() -> void:
    var column: VBoxContainer = role_picker.get_parent() as VBoxContainer
    g11_controls = VBoxContainer.new()
    g11_controls.name = "G11_Lanzador_V1_EstudioReal"
    g11_controls.add_theme_constant_override("separation",8)
    column.add_child(g11_controls)
    var heading: Label = _title(g11_controls,
        "G11 LANZADOR · V33 · REVISIÓN FINAL",14)
    heading.add_theme_color_override("font_color",Color("#E7BE70"))
    _add_paired(g11_controls,"Orugas en movimiento",func(): _g11_play("move"),
        "Salva de cohetes",func(): _g11_play("attack"))
    _add_paired(g11_controls,"V32: oruga izquierda en giro",
        func(): _g11_hero_turn_v32(-1),
        "V32: oruga derecha en giro",func(): _g11_hero_turn_v32(1))
    _add_paired(g11_controls,"Salva lenta x0.35",func(): _g11_play("attack",0.35),
        "Salva normal",func(): _g11_play("attack",1.0))
    _add_paired(g11_controls,"Ver enfriamiento",func(): _g11_play("cooldown",0.50),
        "Volver a reposo",func():
            _sfx_preview_cancel()
            _g11_stop())
    _add_paired(g11_controls,"Impacto de balas",func(): _g11_play("hit_bullet"),
        "Impacto explosivo",func(): _g11_play("hit_explosive"))
    _add_paired(g11_controls,"Daño siguiente",
        func(): _set_damage(mini(4,G11Art.stage(model_root)+1)),
        "Reparación completa",func(): _set_damage(0))
    _add_paired(g11_controls,"Daño leve · impactos",func(): _set_damage(1),
        "Daño medio · blindaje",func(): _set_damage(2))
    _add_paired(g11_controls,"Daño crítico · motor",func(): _set_damage(3),
        "Destrucción · restos",func(): _set_damage(4))
    _button(g11_controls,"Detener animación",func():
        _sfx_preview_cancel()
        _g11_stop())
    _button(g11_controls,"V33: comprobar acabados y trasera",_g11_final_audit_v33)
    _add_paired(g11_controls,"Vista frontal",func(): _g11_view(0.0),
        "Ver orugas y suspensión",func(): _g11_view(90.0))
    _add_paired(g11_controls,"Vista posterior",func(): _g11_view(180.0),
        "Lateral opuesto",func(): _g11_view(270.0))
    _add_paired(g11_controls,
        "V30: revisar debajo de la trasera",func(): _g11_rear_under_v30(false),
        "V30: trasera inferior 3/4",func(): _g11_rear_under_v30(true))
    _add_paired(g11_controls,"V15: trasera en 3/4",func(): _g11_view(145.0),
        "V15: blindaje opuesto",func(): _g11_view(215.0))
    _add_paired(g11_controls,"V16: frente en 3/4",func(): _g11_view(38.0),
        "V16: frente opuesto",func(): _g11_view(322.0))
    _add_paired(g11_controls,"V17: acero de las bocas",func(): _g11_view(18.0),
        "V17: pintura del techo",func(): _g11_view(70.0))
    _add_paired(g11_controls,"V17: desgaste operativo",func(): _g11_set_wear(true),
        "V17: pintura limpia",func(): _g11_set_wear(false))
    _add_paired(g11_controls,"V18: oruga izquierda",func(): _g11_track_closeup(90.0),
        "V18: oruga derecha",func(): _g11_track_closeup(270.0))
    _add_paired(g11_controls,"V18: engranaje trasero",func(): _g11_track_closeup(115.0),
        "V18: tensor delantero",func(): _g11_track_closeup(65.0))
    _add_paired(g11_controls,"V19: 3/4 izquierdo",func(): _g11_track_closeup(125.0),
        "V19: 3/4 derecho",func(): _g11_track_closeup(235.0))
    _add_paired(g11_controls,"V19: zapatas delanteras",func(): _g11_track_closeup(55.0),
        "V19: zapatas posteriores",func(): _g11_track_closeup(305.0))
    _add_paired(g11_controls,"V20: ruedas lado A",func(): _g11_track_closeup(90.0),
        "V20: ruedas lado B",func(): _g11_track_closeup(270.0))
    _add_paired(g11_controls,"V20: muelles y soportes",func(): _g11_track_closeup(105.0),
        "V20: bujes y radios",func(): _g11_track_closeup(255.0))
    _add_paired(g11_controls,"V21: anclajes lado A",func(): _g11_mount_inspect(90.0,false),
        "V21: anclajes lado B",func(): _g11_mount_inspect(270.0,false))
    _add_paired(g11_controls,"V21: suspensión inferior A",func(): _g11_mount_inspect(90.0,true),
        "V21: suspensión inferior B",func(): _g11_mount_inspect(270.0,true))
    _add_paired(g11_controls,"V22: interior lado A",func(): _g11_cutaway(1),
        "V22: interior lado B",func(): _g11_cutaway(-1))
    _add_paired(g11_controls,"V22: restaurar blindaje",func(): _g11_cutaway(0),
        "V22: anclajes con marcha",func(): _g11_play("move"))
    _add_paired(g11_controls,"V23: luz de día",func(): _set_g11_light_v23(0),
        "V23: atardecer",func(): _set_g11_light_v23(1))
    _add_paired(g11_controls,"V23: noche técnica",func(): _set_g11_light_v23(2),
        "V23: inspección pasador A",func(): _g11_joint_macro_v23(1))
    _add_paired(g11_controls,"V23: inspección pasador B",func(): _g11_joint_macro_v23(-1),
        "V23: restablecer luz",func(): _set_g11_light_v23(0))
    _add_paired(g11_controls,"V24: escala juego cercana",func(): _g11_preview_v24(10),
        "V24: escala juego lejana",func(): _g11_preview_v24(8))
    _button(g11_controls,"V24: volver a escultura 3D",func(): _g11_preview_v24(13))
    _add_paired(g11_controls,"V25: valle con unidades",func(): _g11_battle_context_v25("temperate"),
        "V25: nieve con unidades",func(): _g11_battle_context_v25("winter"))
    _add_paired(g11_controls,"V25: cañón rocoso",func(): _g11_battle_context_v25("canyon"),
        "V25: delta costero",func(): _g11_battle_context_v25("coastal"))
    _add_paired(g11_controls,"V25: acercar batalla",func(): _g11_battle_zoom_v25(true),
        "V25: alejar batalla",func(): _g11_battle_zoom_v25(false))
    _button(g11_controls,"V28: zoom intermedio de batalla",_g11_battle_mid_zoom_v28)
    _add_paired(g11_controls,
        "V29: mover G11 en batalla",func(): _g11_battle_action_v29("move"),
        "V31: salva con cohetes y humo",func(): _g11_battle_action_v29("attack"))
    _add_paired(g11_controls,"V32: giro táctico",
        func(): _g11_battle_gear_v32("turn"),
        "V32: desnivel y suspensión",
        func(): _g11_battle_gear_v32("slope"))
    _button(g11_controls,"V25: cerrar mapa de prueba",_g11_close_context_v25)
    _title(g11_controls,
        "V33: diseño principal congelado tras auditar el casco cerrado, "
        + "dos placas traseras retiradas, 92 zapatas, 12 ruedas, "
        + "pintura de facción y materiales de acero, goma y cristal. "
        + "El laboratorio Android usa por fin los LOD8/LOD10 reales "
        + "con 8, 32 y 64 unidades; el rendimiento final requiere "
        + "medición en el teléfono. Sin geometría ni shaders añadidos.",12)
    var index: int = column.get_children().find(detail_label)
    column.move_child(g11_controls,maxi(0,index))
    g11_controls.visible = false

func _g11_clear_battle_context_v25() -> void:
    if _g11_context_v25!=null and is_instance_valid(_g11_context_v25):
        if _g11_context_v25.get_parent()!=null:
            _g11_context_v25.get_parent().remove_child(_g11_context_v25)
        _g11_context_v25.queue_free()
    _g11_context_v25=null
    _g11_context_biome_v25=""
    if model_root!=null and is_instance_valid(model_root):
        model_root.visible=true

func _g11_battle_context_v25(biome: String) -> void:
    if _role!="mlrs" or not biome in [
            "temperate","winter","canyon","coastal"]:
        return
    _g11_animation=""
    _g11_clear_battle_context_v25()
    var context: Node3D=G11ContextV25.build_scene(_faction,biome)
    if context==null:
        status_label.text="G11 V25 · no se pudo cargar el mapa de batalla"
        return
    _g11_context_v25=context
    _g11_context_biome_v25=biome
    if model_root!=null:
        model_root.visible=false
    preview.add_child(context)
    _zoom=0.85
    _yaw=55.0
    _update_camera()
    status_label.text="G11 V28 · visibilidad de facción "+str(_faction+1)+"/8 · "+biome

func _g11_battle_zoom_v25(near: bool) -> void:
    if _role!="mlrs" or _g11_context_v25==null:
        return
    _zoom=2.35 if near else 0.85
    _update_camera()
    var driver := _g11_context_v25.find_child(
        "G11V25_LOD_Camara",true,false) as G11LODDriverV25
    if driver!=null and camera!=null:
        driver.update_now(camera,float(preview.size.y))
    status_label.text=("G11 V25 · batalla cercana, orugas con ruedas"
        if near else "G11 V25 · mapa alejado, silueta optimizada")

func _g11_battle_mid_zoom_v28() -> void:
    if _role!="mlrs" or _g11_context_v25==null:
        return
    _zoom=1.80
    _update_camera()
    var driver := _g11_context_v25.find_child(
        "G11V25_LOD_Camara",true,false) as G11LODDriverV25
    if driver!=null and camera!=null:
        driver.update_now(camera,float(preview.size.y))
    status_label.text="G11 V28 · zoom intermedio: acabado adaptado a cámara"

func _g11_final_audit_v33() -> void:
    if not _g11_require_hero_v24():
        return
    _g11_stop()
    var inspection: Dictionary=G11AuditV33.inspect(model_root,13)
    status_label.text=("G11 V33 · 92 zapatas, 12 ruedas, casco cerrado, "
        + "dos placas traseras eliminadas; acabado aprobado"
        if bool(inspection.get("passed",false)) else
        "G11 V33 · revisión fallida: comprobar geometría y materiales")

func _g11_hero_turn_v32(direction: int) -> void:
    if not _g11_require_hero_v24() or not G11Rig.has_rig(model_root):
        return
    _g11_animation=""
    G11Rig.pose(model_root,"move",0.47,Vector2i(
        -1 if direction<0 else 1,-1))
    status_label.text=("G11 V32 · giro: orugas a velocidades diferentes")

func _g11_battle_gear_v32(kind: String) -> void:
    if _role!="mlrs" or _g11_context_v25==null or (
            kind not in ["turn","slope"]):
        if _role=="mlrs":
            status_label.text="G11 V32 · abre un bioma para revisar el tren de rodaje"
        return
    var controller:=_g11_context_v25.find_child(
        "G11V29_AccionesBatalla",true,false) as G11ActionsV29
    var model:=_g11_context_v25.find_child(
        "Unidad3D_G11-H",true,false) as Node3D
    if controller==null or model==null:
        return
    var source: Vector3=model.position+(
        Vector3(-1.8,0.0,-1.4) if kind=="turn" else
        Vector3(1.8,0.24,-1.5))
    var heading: Vector2i=(
        Vector2i(1,-1) if kind=="turn" else Vector2i(-1,-1))
    if controller.play("G11-H","move",source,heading):
        status_label.text=("G11 V32 · giro diferencial de orugas" if
            kind=="turn" else
            "G11 V32 · inclinación y ruedas en terreno desigual")

func _g11_battle_action_v29(kind: String) -> void:
    if _role!="mlrs" or _g11_context_v25==null or (
            kind not in ["move","attack"]):
        if _role=="mlrs":
            status_label.text="G11 V29 · abre primero un bioma para probar la animación"
        return
    var actions:=_g11_context_v25.find_child(
        "G11V29_AccionesBatalla",true,false) as G11ActionsV29
    var model:=_g11_context_v25.find_child(
        "Unidad3D_G11-H",true,false) as Node3D
    if actions==null or model==null:
        status_label.text="G11 V29 · escena 3D sin lanzador disponible"
        return
    var origin: Vector3=model.position
    if kind=="move":
        origin+=Vector3(0,0,-2.4)
    if not actions.play("G11-H",kind,origin,Vector2i(2,-1)):
        status_label.text="G11 V29 · no se pudo reproducir la acción"
        return
    status_label.text=("G11 V31 · movimiento visual sin órdenes"
        if kind=="move" else
        "G11 V31 · 12 cohetes 3D, humo gradual y retroceso sin daño")

func _g11_close_context_v25() -> void:
    if _role!="mlrs":
        return
    _g11_clear_battle_context_v25()
    _g11_preview_v24(13)

func _g11_preview_v24(level: int) -> void:
    if _role!="mlrs" or (level!=8 and level!=10 and level!=13):
        return
    _g11_animation=""
    _g11_preview_lod_v24=level
    _display_role("mlrs")
    _zoom=0.86 if level==10 else (0.59 if level==8 else 1.34)
    _yaw=65.0
    if model_root!=null:
        model_root.rotation_degrees.y=_yaw
    _update_camera()
    status_label.text=("G11 · escultura V23 restaurada" if level==13
        else "G11 V24 · LOD %d real de batalla, no proxy del Estudio" % level)

func _g11_require_hero_v24() -> bool:
    if _role!="mlrs":
        return false
    if _g11_context_v25!=null:
        _g11_clear_battle_context_v25()
    if _g11_preview_lod_v24!=13:
        _g11_preview_lod_v24=13
        _display_role("mlrs")
    return model_root!=null and G11Art.has_model(model_root)

func _install_g11_lighting_v23() -> void:
    if preview==null or not _g11_lamps_v23.is_empty():
        return
    for side in [-1,1]:
        var lamp := OmniLight3D.new()
        lamp.name = "G11V23_LuzInspeccion_%d" % side
        lamp.position = Vector3(float(side)*1.72,0.75,0.20)
        lamp.omni_range = 4.6
        lamp.light_color = Color("#b5d5e6")
        lamp.light_energy = 0.90
        lamp.shadow_enabled = false
        lamp.visible = false
        preview.add_child(lamp)
        _g11_lamps_v23.append(lamp)

func _set_g11_light_v23(preset: int) -> void:
    if _role != "mlrs" or model_root == null:
        return
    _g11_light_v23 = clampi(preset,0,2)
    _apply_g11_light_v23()
    status_label.text = [
        "G11 V23 · luz diurna",
        "G11 V23 · inspección al atardecer",
        "G11 V23 · inspección nocturna con luces laterales"
    ][_g11_light_v23]

func _apply_g11_light_v23() -> void:
    if _role != "mlrs" or hq_key_light==null or hq_fill_light==null:
        return
    var i: int = clampi(_g11_light_v23,0,2)
    var colors: Array[Color] = [
        Color("#fff1db"),Color("#efb87d"),Color("#accce8")]
    var ambient: Array[Color] = [
        Color("#cedce7"),Color("#c4acaa"),Color("#9bb6d2")]
    var energies: Array[float] = [1.54,0.88,0.28]
    hq_key_light.rotation_degrees = Vector3(
        [-51.0,-27.0,-14.0][i],-33.0,0)
    hq_key_light.light_color = colors[i]
    hq_key_light.light_energy = energies[i]
    hq_key_light.shadow_enabled = true
    hq_fill_light.light_color = ambient[i]
    hq_fill_light.light_energy = [0.72,0.48,0.29][i]
    if hq_environment!=null and hq_environment.environment!=null:
        var env: Environment = hq_environment.environment
        env.background_color = [
            Color("#283b46"),Color("#413340"),Color("#101a2a")][i]
        env.ambient_light_color = ambient[i]
        env.ambient_light_energy = [0.78,0.59,0.47][i]
    for lamp in hq_night_lamps:
        lamp.visible = false
    for lamp in _g11_lamps_v23:
        lamp.visible = i>0
        lamp.light_color = (Color("#ffce9e") if i==1
            else Color("#a9d4f5"))
        lamp.light_energy = (0.42 if i==1 else 1.05)

func _g11_joint_macro_v23(side: int) -> void:
    if _role!="mlrs" or model_root==null:
        return
    _set_g11_light_v23(2)
    _g11_cutaway(side)
    _zoom=2.72
    _update_camera()
    if camera!=null:
        camera.position.y=0.36
        camera.look_at(Vector3(0,0.34,0),Vector3.UP)

func _g11_cutaway(side: int) -> void:
    if not _g11_require_hero_v24():
        return
    if not G11JointsV22.set_inspection(model_root,side):
        return
    if side == 0:
        _g11_view(90.0)
        _zoom = 1.48
        _update_camera()
    else:
        _g11_mount_inspect(90.0 if side > 0 else 270.0,true)
        if camera != null:
            camera.position.y = 0.34
            camera.look_at(Vector3(0,0.37,0),Vector3.UP)
    status_label.text = ("G11 V22 · blindaje completo" if side == 0
        else "G11 V22 · interior real visible, lado %s" % ("A" if side > 0 else "B"))

func _g11_mount_inspect(yaw: float, low: bool) -> void:
    if not _g11_require_hero_v24():
        return
    _g11_stop()
    _yaw = yaw
    _zoom = 2.35 if low else 2.05
    model_root.rotation_degrees.y = yaw
    _update_camera()
    if low and camera != null:
        camera.position.y = 0.45
        camera.look_at(Vector3(0,0.48,0),Vector3.UP)

func _g11_rear_under_v30(three_quarter: bool) -> void:
    if not _g11_require_hero_v24():
        return
    G11JointsV22.set_inspection(model_root,0)
    _g11_stop()
    _yaw=0.0
    model_root.rotation_degrees.y=0.0
    _zoom=2.28
    _update_camera()
    if camera!=null:
        camera.position=(
            Vector3(2.35,0.10,2.88) if three_quarter else
            Vector3(0.88,0.06,3.55))
        camera.look_at(Vector3(0,0.42,0.82),Vector3.UP)
    status_label.text=("G11 V30 · trasera inferior en tres cuartos" if
        three_quarter else "G11 V30 · vista bajo la trasera y orugas")

func _g11_track_closeup(yaw: float) -> void:
    if not _g11_require_hero_v24():
        return
    G11JointsV22.set_inspection(model_root,0)
    _g11_stop()
    _yaw = yaw
    _zoom = 1.94
    model_root.rotation_degrees.y = yaw
    _update_camera()

func _g11_set_wear(enabled: bool) -> void:
    if not _g11_require_hero_v24():
        return
    if G11Weather.set_wear(model_root,enabled):
        status_label.text = ("G11 V17 · desgaste operativo" if enabled
            else "G11 V17 · pintura limpia")

func _g11_view(yaw: float) -> void:
    if not _g11_require_hero_v24():
        return
    G11JointsV22.set_inspection(model_root,0)
    _g11_stop()
    _yaw = yaw
    model_root.rotation_degrees.y = yaw
    _update_camera()

func _g11_play(kind: String, speed: float = 1.0) -> void:
    if _g11_turn_tween!=null and _g11_turn_tween.is_running():
        _g11_turn_tween.kill()
    if not _g11_require_hero_v24() or not G11Rig.has_rig(model_root):
        return
    if G11Art.stage(model_root) >= 4 and kind in ["move","attack"]:
        status_label.text = "Lanzador destruido · reparar para operar"
        return
    _g11_animation = kind
    _g11_time = 0.0
    _g11_playback_speed = clampf(speed,0.20,2.0)
    var seconds: float=G11Rig.MOVE_DURATION if kind=="move" else (G11Rig.SHOT_DURATION if kind=="attack" else (G11Rig.COOLDOWN_DURATION if kind=="cooldown" else G11Rig.IMPACT_DURATION))
    _sfx_preview_begin(_role,kind,seconds/_g11_playback_speed)
    G11Rig.pose(model_root,kind,0.0)

func _g11_stop() -> void:
    if _g11_turn_tween!=null and _g11_turn_tween.is_running():
        _g11_turn_tween.kill()
    _g11_animation = ""
    _g11_time = 0.0
    _g11_playback_speed = 1.0
    if G11Rig.has_rig(model_root):
        G11Rig.restore(model_root)

func _set_p06_fleet_quality(tier: int) -> void:
    _p06_fleet_quality=clampi(tier,-1,2)
    _refresh_p06_fleet_quality()
    if _role=="apc":
        _update_details()

func _refresh_p06_fleet_quality() -> void:
    if _p06_fleet==null or not is_instance_valid(_p06_fleet):
        return
    var samples: float=720.0
    if camera!=null and camera.get_viewport()!=null:
        samples=float(camera.get_viewport().get_visible_rect().size.y)
    var count: int=0
    for node in _p06_fleet.get_children():
        var apc: Node3D=node as Node3D
        if apc==null or not P06Tactical.has_model(apc):
            continue
        if _p06_fleet_quality<0:
            var projected: float=(P06Tactical.VISUAL_HEIGHT*samples*
                apc.scale.y/maxf(0.05,camera.size)) if camera!=null else 160.0
            P06Tactical.set_detail_from_pixels(apc,projected)
        else:
            P06Tactical.set_detail(apc,_p06_fleet_quality)
        count+=P06Tactical.visible_surfaces(apc)
    _p06_fleet_active_surfaces=count

func _animate_p06_fleet(kind: String) -> void:
    if _p06_fleet==null or kind not in ["move_turn","attack"]:
        return
    _p06_fleet_animation=kind
    _p06_fleet_animation_time=0.0
    for node in _p06_fleet.get_children():
        var model: Node3D=node as Node3D
        if model!=null:
            P06Tactical.restore(model)

func _hide_p06_fleet() -> void:
    if _p06_fleet != null and is_instance_valid(_p06_fleet):
        var parent: Node=_p06_fleet.get_parent()
        if parent != null:
            parent.remove_child(_p06_fleet)
        _p06_fleet.queue_free()
    _p06_fleet=null
    _p06_fleet_count=0
    _p06_fleet_surfaces=0
    _p06_fleet_active_surfaces=0
    _p06_fleet_fps_sample=-1
    _p06_fleet_fps_clock=0.0
    _p06_fleet_animation=""
    _p06_fleet_animation_time=0.0
    if model_root != null and is_instance_valid(model_root):
        model_root.visible=true
    if _role=="apc":
        _update_camera()
        _update_details()

func _show_p06_fleet(count: int) -> void:
    if not _studio_p06() or count not in [8,32,64]:
        return
    _stop_animation()
    _hide_p06_fleet()
    var fleet:=Node3D.new()
    fleet.name="P06V8_FlotaTactica_%d" % count
    var cols: int=8
    var rows: int=int(ceil(float(count)/float(cols)))
    var started: int=Time.get_ticks_usec()
    var surfaces: int=0
    for i in range(count):
        var vehicle: Node3D=P06Models.build("apc",i%8,false,8)
        if vehicle==null or not P06Tactical.has_model(vehicle):
            fleet.free()
            status_label.text="Error construyendo flota P06 V8"
            return
        vehicle.name="P06V8_Faccion_%d_Unidad_%d" % [i%8,i]
        vehicle.scale=Vector3.ONE*0.34
        vehicle.position=Vector3(
            (float(i%cols)-3.5)*0.91,0,
            (float(int(i/cols))-float(rows-1)*0.5)*0.98)
        P06Tactical.rebase(vehicle)
        fleet.add_child(vehicle)
        surfaces+=P06Tactical.draw_surfaces(vehicle)
    _p06_fleet_build_ms=float(Time.get_ticks_usec()-started)/1000.0
    _p06_fleet_count=count
    _p06_fleet_surfaces=surfaces
    _p06_fleet=fleet
    _p06_fleet_fps_sample=-1
    _p06_fleet_fps_clock=0.0
    model_root.visible=false
    preview.add_child(fleet)
    _update_camera()
    _refresh_p06_fleet_quality()
    _update_details()

func _reset_camera() -> void:
    _guard_integral_view_release()
    if _role=="loitering":
        _yaw=A03_DEFAULT_YAW
        _zoom=1.0
        if is_instance_valid(model_root):
            model_root.rotation_degrees.y=_yaw
        _update_camera()
        return
    if _role!="ucav":
        super._reset_camera()
        return
    _yaw=A04_DEFAULT_YAW
    _zoom=1.0
    if is_instance_valid(model_root):
        model_root.rotation_degrees.y=_yaw
    _update_camera()

func _update_camera() -> void:
    if _guard_integral_view_owned:
        if _guard_integral_view_active():
            _guard_integral_view_fit()
            return
        _guard_integral_view_release()
    if _native_naval_camera_owned:
        _native_naval_fit()
        return
    super._update_camera()
    if _legacy_naval_active():_native_naval_fit_water()
    if _role=="loitering" and is_instance_valid(camera) and is_instance_valid(preview):
        var aspect_a03:float=float(preview.size.x)/maxf(1.0,float(preview.size.y))
        var height_a03:float=maxf(3.9,4.3/maxf(0.1,aspect_a03))
        camera.size=height_a03*(aspect_a03 if camera.keep_aspect==Camera3D.KEEP_WIDTH else 1.0)/maxf(0.65,_zoom)
    if _role=="ucav" and is_instance_valid(camera) and is_instance_valid(preview):
        var aspect_a04:float=float(preview.size.x)/maxf(1.0,float(preview.size.y))
        # Portrait wreck at yaw 200 reached x=346.84/350 in native CI.
        # Reserve additional width on narrow viewports without shrinking landscape.
        var envelope_a04:float=lerpf(7.1,6.7,smoothstep(0.60,1.0,aspect_a04))
        var height_a04:float=maxf(5.5,envelope_a04/maxf(0.1,aspect_a04))
        camera.size=height_a04*(aspect_a04 if camera.keep_aspect==Camera3D.KEEP_WIDTH else 1.0)/maxf(0.65,_zoom)
    if _role=="transport_heli":
        _a06_fit_camera()
        return
    if _role=="submarine" and is_instance_valid(camera) and is_instance_valid(preview):
        var aspect_m06 := float(preview.size.x)/maxf(1.0,float(preview.size.y))
        # Stable inspection envelope, independent of active animation.
        # Keep both dimensions safe on narrow displays; preserve user zoom.
        var width_envelope:float=lerpf(7.8,6.8,smoothstep(0.65,1.0,aspect_m06))
        camera.size=maxf(5.8,width_envelope/maxf(0.1,aspect_m06))/maxf(0.65,_zoom)
    if _role=="missile_boat" and is_instance_valid(camera) and is_instance_valid(preview):
        var aspect := float(preview.size.x)/maxf(1.0,float(preview.size.y))
        camera.size=5.9/maxf(0.1,minf(1.0,aspect))/maxf(0.65,_zoom)
    if _role=="line" and _guard_inspection_frame and infantry_review_lod==8:
        _guard_review_camera_fit()
    if _role=="bomber":
        _a08_camera_update()
    if _role=="fighter":
        _fighter_camera_update()
    if _role=="fpv" and is_instance_valid(model_root) and camera!=null:
        if _a02_review_focus in ["superior","inferior"]:
            var target:=model_root.to_global(Vector3(0,0.95,0))
            var top:bool=_a02_review_focus=="superior"
            camera.position=target+Vector3(0,5.0 if top else -5.0,0)
            camera.look_at(target,Vector3(0,0,-1 if top else 1))
            camera.size=2.75/maxf(0.65,_zoom)
    _a02_sync_inspection_fill()
    if _role=="infantry_medic" and _medic_camera_owned:
        _medic_camera_fit(infantry_360_tween!=null and infantry_360_tween.is_running())
        if OS.has_feature("web"):
            _medic_web_entry_report.call_deferred()
    elif _role=="infantry_logistic" and _logistic_camera_owned:
        _logistic_camera_fit(infantry_360_tween!=null and infantry_360_tween.is_running())
        if OS.has_feature("web"):
            _medic_web_entry_report.call_deferred()
    elif _role=="infantry_sniper" and _sniper_camera_owned:
        _sniper_camera_fit(infantry_360_tween!=null and infantry_360_tween.is_running())
        if OS.has_feature("web"):
            _medic_web_entry_report.call_deferred()
    elif (model_root!=null and camera!=null and InfantryV1.supports(_role) and
            infantry_review_lod==13):
        if _infantry_helmet_focus:
            camera.size=2.15
            camera.look_at(Vector3(0,2.06,0),Vector3.UP)
        elif _role=="infantry_engineer":
            camera.size=3.8 / maxf(0.90,_zoom)
            camera.look_at(Vector3(0,1.18,0),Vector3.UP)
    if _role=="uav_recon" and model_root!=null and camera!=null:
        if _a01_review_focus=="optica":
            var optics:=model_root.find_child(A01Recon.SENSOR,true,false) as Node3D
            var target:Vector3=optics.global_position if optics!=null else Vector3(0,0.65,-0.60)
            camera.position=target+Vector3(2.5,1.4,-2.9)
            camera.look_at(target,Vector3.UP)
            camera.size=2.05/maxf(0.65,_zoom)
        elif _a01_review_focus=="cola":
            var target:=model_root.to_global(Vector3(0,1.02,1.14))
            camera.position=target+Vector3(3.3,1.9,2.5)
            camera.look_at(target,Vector3.UP)
            camera.size=2.85/maxf(0.65,_zoom)
        elif _a01_review_focus=="superior":
            var target:=model_root.to_global(Vector3(0,1.04,-0.10))
            camera.position=target+Vector3(0.35,5.7,0.25)
            camera.look_at(target,Vector3(0,0,-1))
            camera.size=4.1/maxf(0.65,_zoom)
    if _role=="logistics_mobile" and model_root!=null and camera!=null:
        # The only camera that changes is the existing unified viewer.
        # Keep close-ups stable during faction/color and zoom rebuilds.
        if _g16_review_focus=="suministros":
            var coupling:=model_root.find_child(G16ServiceV6.COUPLING,true,false) as Node3D
            var target:Vector3=coupling.global_position if coupling!=null else Vector3(-2.1,1.3,0)
            camera.position=target+Vector3(-4.6,2.6,3.1)
            camera.look_at(target,Vector3.UP)
            camera.size=3.65/maxf(0.65,_zoom)
        elif _g16_review_focus=="bajos":
            var target:=model_root.to_global(Vector3(-0.55,0.42,0))
            camera.position=target+Vector3(-4.4,0.85,4.2)
            camera.look_at(target,Vector3.UP)
            camera.size=3.9/maxf(0.65,_zoom)
    if _role=="mlrs" and _g11_context_v25!=null and camera!=null:
        var center := Vector3(0,0.8,0)
        var facing: Vector3=(camera.position-center).normalized()
        if facing.length()<0.1:
            facing=Vector3(0.65,0.65,0.4).normalized()
        camera.position=center+facing*43.0
        camera.look_at(center,Vector3.UP)
        camera.size=28.0/maxf(0.60,_zoom)
    if _role=="attack_heli" and model_root!=null and camera!=null:
        # Fit both the four-metre main rotor and the long tail in the actual
        # visible 3D canvas, not the 1000x680 default render resolution.
        # Camera.size in orthographic mode is VERTICAL world-space coverage.
        var size: Vector2=model_holder.size if model_holder!=null else Vector2(680,480)
        var aspect: float=maxf(0.75,size.x/maxf(220.0,size.y))
        var normal: float=P06Models.preview_frame_height("attack_heli")*1.10/maxf(0.65,_zoom)
        var width_limit: float=6.5/aspect/maxf(0.65,_zoom)
        camera.size=maxf(normal,width_limit)
        var home:=Vector3(0,0.98,0.12)
        var target: Vector3=(model_root.to_global(_heli_focus_local)
            if _heli_focus_local!=Vector3.ZERO else home)
        camera.position=_heli_camera_base+(target-home)
        camera.look_at(target,Vector3.UP)
        if _heli_underbody_view_active:
            camera.position=target+Vector3(2.45,-2.65,-2.65)
            camera.look_at(target,Vector3.UP)
        elif _heli_mast_view_active_v145:
            # The original elevated camera hides the new fixed tie rods
            # behind the rotating V1 blades. This is a real SIDE camera.
            camera.position=target+Vector3(1.75,-0.11,-2.25)
            camera.look_at(target,Vector3.UP)
    if _role=="apc" and _p06_fleet!=null and camera!=null:
        # Orthographic view needs size rather than moving the camera closer.
        var full: float=13.4 if _p06_fleet_count<=8 else (
            15.0 if _p06_fleet_count<=32 else 18.2)
        camera.size=full/maxf(0.35,_zoom)
        _refresh_p06_fleet_quality()

func _studio_p06() -> bool:
    return _role == "apc" and model_root != null and \
        bool(model_root.get_meta("tarvoka_apc_finish_v3",false))

func _sync_p06_controls() -> void:
    var p06: bool = _role == "apc"
    if heli_controls != null:
        _heli_refresh_mobile_layout(get_viewport().get_visible_rect().size)
    if _heli_v10_rim_light!=null:
        _heli_v10_rim_light.visible=_role=="attack_heli"
    if _role == "attack_heli" and damage_picker != null:
        if _heli_v12_button!=null:
            _heli_v12_button.text=("Comparar morro V11" if _heli_v12_enabled
                else "Activar carenado V12")
        if _heli_v11_button!=null:
            _heli_v11_button.text=("Comparar mecánica V10" if _heli_v11_enabled
                else "Activar transmisión V11")
        if _heli_v10_button!=null:
            _heli_v10_button.text=("Comparar acabado anterior V8" if _heli_v10_enabled
                else "Activar acabado V10")
        damage_picker.visible=false
        faction_picker.visible=true
        if _heli_v8_button != null:
            _heli_v8_button.text=("Comparar sin identidad V8" if _heli_v8_enabled
                else "Activar paneles de facción V8")
        if _heli_v7_button != null:
            _heli_v7_button.text=("Comparar sin acabado V7" if _heli_v7_enabled
                else "Activar identidad V7 a distancia")
        if _heli_compare_button != null:
            _heli_compare_button.text=("Comparar casco anterior V1" if _heli_v2_enabled
                else "Volver a cabina y casco V2")
    if p06_controls != null:
        p06_controls.visible = p06 and \
            (category_picker == null or category_picker.selected == 0)
    if p06 and damage_picker != null:
        faction_picker.visible = true
        damage_picker.visible = true
        comparison_button.visible = false
        previous_version_button.visible = false
        for i in range(P06Stages.size()):
            damage_picker.set_item_text(i,str(P06Stages[i]))
        damage_picker.select(_stage_p06())
        if p06_version_button != null:
            p06_version_button.text = ("Ver acabado anterior V3"
                if _p06_show_v5 else "Volver al acabado completo V25")
        if p06_ramp_button != null:
            p06_ramp_button.text = ("Cerrar rampa de tropas"
                if model_root != null and model_root.get_meta(
                    "tarvoka_apc_ramp_open",false) else "Abrir rampa de tropas")
    elif damage_picker != null and _role != "mlrs":
        for i in range(TankDamage.STAGES.size()):
            damage_picker.set_item_text(i,str(TankDamage.STAGES[i]))
    if g13_controls!=null:
        g13_controls.visible=_role in ["aa_mobile","mobile_aa"] and (
            category_picker==null or category_picker.selected==0)
    if _role in ["aa_mobile","mobile_aa"] and damage_picker!=null:
        damage_picker.visible=false
        faction_picker.visible=true
    if _role=="loitering" and damage_picker!=null and A03PreviewArt.has_model(model_root):
        faction_picker.visible=true
        damage_picker.visible=true
        for i in range(5):
            damage_picker.set_item_text(i,["D0 · intacto","D1 · desgaste","D2 · humo","D3 · grave","D4 · consumido"][i])
        damage_picker.select(int(model_root.get_meta("a03_stage",0)))
    if _role=="ucav" and damage_picker!=null and A04PreviewArt.has_model(model_root):
        faction_picker.visible=true
        damage_picker.visible=true
        for i in range(5):
            damage_picker.set_item_text(i,["D0 · intacto","D1 · marcas","D2 · humo","D3 · incendio","D4 · destrucción"][i])
        damage_picker.select(int(model_root.get_meta("a04_damage",0)))
    if _role=="bomber" and damage_picker!=null:
        damage_picker.visible=true
        faction_picker.visible=true
        for i in range(5):
            damage_picker.set_item_text(i,["D0 · intacto","D1 · marcas","D2 · humo","D3 · incendio","D4 · ala rota"][i])
        damage_picker.select(A08PreviewArt.stage(model_root))
    if _role=="fighter" and damage_picker!=null:
        damage_picker.visible=true
        faction_picker.visible=true
        for i in range(5):
            damage_picker.set_item_text(i,["D0 · intacto","D1 · impactos","D2 · humo","D3 · incendio","D4 · ala rota"][i])
        damage_picker.select(P06Models.fighter_damage_stage(model_root))
    if g11_controls != null:
        g11_controls.visible = _role == "mlrs" and (
            category_picker == null or category_picker.selected == 0)
    if _role == "mlrs" and damage_picker != null:
        damage_picker.visible = true
        faction_picker.visible = true
        for i in range(G11Art.STAGES.size()):
            damage_picker.set_item_text(i,str(G11Art.STAGES[i]))
        damage_picker.select(G11Art.stage(model_root))

func _stage_p06() -> int:
    if model_root == null:
        return 0
    return clampi(int(model_root.get_meta(
        "tarvoka_apc_v3_damage_stage",0)),0,4)

func _display_role(role: String) -> void:
    _guard_integral_view_release()
    _legacy_naval_stop()
    _native_naval_leave()
    _sfx_preview_cancel()
    if _role=="apc" and is_instance_valid(model_root):
        P06Audio.stop(model_root)
    _a03_control.clear()
    if role!="loitering":
        _a03_lod=13
    _a04_control.clear()
    _a04_ambient=0.0
    if role!="ucav":
        _a04_lod=13
    _a06_stop()
    if role!="transport_heli":
        _a06_clear_web_receipts()
        _a06_release_camera()
        _a06_lod=13
    _m06_stop()
    if role!="submarine":
        _m06_lod=13
    _m02_stop()
    if role!="missile_boat":
        _m02_lod=13
    # Role selection unconditionally replaces the preview model.
    _guard_face_cache_clear(_guard_face_cache_owner_id)
    _guard_inspection_frame=false
    if role!="line":
        _guard_grip_requested=false
        _guard_finish_requested=false
        _guard_detail_requested=false
        _guard_trim_requested=false
        _guard_armor_requested=false
        _guard_face_requested=false
        _guard_lower_face_review=0
    if role!="infantry_logistic":
        _logistic_v95_requested=false
    if _role=="infantry_logistic":
        _logistic_cancel_motion()
    if _role=="infantry_sniper":
        _sniper_cancel_motion()
    _a08_stop()
    _a08_stop_spin()
    if role!="bomber":
        if _role=="bomber":_a08_clear_web_receipts()
        _a08_review_requested=false
        _a08_cockpit_requested=false
        _a08_exhaust_requested=false
        _a08_neutral_requested=false
        _a08_wing_requested=false
        _a08_ventral_requested=false
        _a08_ventral_level_requested=0
        _a08_profile_requested=false
        _a08_sculpt_requested=false
        _a08_machined_requested=false
        _a08_integral_requested=false
        _a08_integral_dorsal_requested=false
        _a08_integral_latches_requested=false
        _a08_coated_requested=false
        _a08_production_requested=true
        _a08_release_camera()
    elif _role!="bomber":
        _a08_focus="general"
    if _role=="infantry_medic":
        _medic_cancel_spin()
        _medic_cancel_service_animation()
    _fighter_preview_stop()
    _fighter_stop_spin()
    if role!="infantry_logistic":
        _logistic_camera_release()
    if role!="infantry_sniper":
        _sniper_camera_release()
    if role!="infantry_medic":
        _medic_camera_release()
    if role!="fighter":
        _fighter_release_camera()
    elif _role!="fighter" and is_instance_valid(camera):
        _fighter_camera_saved=camera.transform
        _fighter_camera_owned=true
        _fighter_review_focus="general"
    if role=="infantry_medic" and not _medic_camera_owned and is_instance_valid(camera):
        _medic_camera_saved=camera.global_transform
        _medic_camera_owned=true
    if role=="infantry_sniper" and not _sniper_camera_owned and is_instance_valid(camera):
        _sniper_camera_saved=camera.global_transform
        _sniper_camera_owned=true
    if role=="infantry_logistic" and not _logistic_camera_owned and is_instance_valid(camera):
        _logistic_camera_saved=camera.global_transform
        _logistic_camera_owned=true
    _a02_hide_inspection_fill()
    _a02_review_stop()
    _a02_review_focus="general"
    _a02_preview_stop()
    _infantry_helmet_focus=false
    _a01_retire_tween()
    if _a01_review_tween!=null and _a01_review_tween.is_running():
        _a01_review_tween.kill()
    _a01_review_focus="general"
    if role!="logistics_mobile":
        _g16_review_focus="general"
    if _g16_review_tween!=null and _g16_review_tween.is_running():
        _g16_review_tween.kill()
    var retain_night_v143: bool=(_heli_night_enabled_v143 and role=="attack_heli")
    if _heli_night_enabled_v143:
        _heli_set_night_v143(false)
    # All eight units and the buildings share the SAME viewport and camera.
    # For the native G09 V32, V25 materials + V30 damage + V31 inboard
    # geometry activate the final V32 animation rig in TankVisualRig3D.gd.
    # The current CombinedArtStudioWeb base has no _v25/_v30/_v31
    # switches: these unused legacy writes broke real Studio import.
    # Tank rendering continues through the base role-selection code.
    if _g11_context_v25!=null:
        _g11_clear_battle_context_v25()
    if _g11_turn_tween!=null and _g11_turn_tween.is_running():
        _g11_turn_tween.kill()
    _g13_retire_tween()
    _g15_retire_tween()
    _g16_retire_tween()
    _infantry_retire_tween()
    _engineer_v6_retire_tween()
    if role!="mlrs":
        _g11_preview_lod_v24=13
    if _p06_fleet!=null:
        _hide_p06_fleet()
    if role!="attack_heli" and _role=="attack_heli" and camera!=null:
        _heli_mast_view_active_v145=false
        _heli_underbody_restore_floor()
        camera.position=_heli_camera_base
        _heli_focus_local=Vector3.ZERO
    if not _g13_reflection_saved_v53.is_empty():
        _g13_v53_set_reflections(false)
    if role=="transport_heli":_a06_acquire_camera()
    super._display_role(role)
    if _legacy_naval_enabled() and role in ["patrol","destroyer"]:
        _legacy_naval_phase=0.0
        _legacy_naval_lod=13
        _legacy_naval_rebuild(_faction,13,0,0.0)
    if role=="loitering":
        _yaw=A03_DEFAULT_YAW
        _a03_rebuild(_a03_lod)
    if role=="ucav":
        _yaw=A04_DEFAULT_YAW
        _a04_rebuild(_a04_lod)
    if role=="submarine":
        _m06_rebuild(_m06_lod,0)
    if role=="missile_boat":
        _m02_rebuild(_m02_lod,0)
    if role=="transport_heli":
        _a06_rebuild(_a06_lod,0)
    if role=="bomber":
        _a08_rebuild(_a08_lod,0)
    if role=="fighter":
        if model_root!=null:
            preview.remove_child(model_root)
            model_root.queue_free()
        model_root=P06Models.build("fighter",_faction,true,_fighter_review_lod)
        if model_root==null or not model_root.has_meta("fighter_art_revision"):
            push_error("A07 native candidate missing")
            return
        preview.add_child(model_root)
        model_root.rotation_degrees.y=_yaw
        faction_picker.visible=true
        faction_picker.select(_faction)
        damage_picker.visible=true
        damage_picker.select(0)
        _update_camera()
    if role=="fpv":
        if model_root!=null:
            preview.remove_child(model_root)
            model_root.queue_free()
        model_root=P06Models.build("fpv",_faction,true,13)
        if model_root==null:
            push_error("A02 native model missing")
            return
        preview.add_child(model_root)
        model_root.rotation_degrees.y=_yaw
        faction_picker.visible=true
        faction_picker.select(_faction)
        _update_camera()
    if role=="uav_recon":
        # UnitArtStudioWeb builds neutral paint (-1) for every role other
        # than the tank. Rebuild this same viewport's A01 with _faction.
        # Calling the base again would silently erase faction colors.
        if model_root!=null:
            preview.remove_child(model_root)
            model_root.queue_free()
        model_root=P06Models.build("uav_recon",_faction,true,_a01_review_lod)
        if a01_lod_readout!=null:
            a01_lod_readout.text=(
                "Calidad activa: LOD13 · detalle" if _a01_review_lod==13 else
                "Calidad activa: LOD8 · Android")
        if model_root==null or not A01NoseOpticsV10.has_model(model_root):
            push_error("A01 V10 nose/optics or conformal winglet paint missing in shared Studio")
            return
        preview.add_child(model_root)
        model_root.rotation_degrees.y=_yaw
        faction_picker.visible=true
        faction_picker.select(_faction)
        _update_camera()
    if InfantryV1.supports(role):
        if infantry_360_tween!=null and infantry_360_tween.is_running():
            infantry_360_tween.kill()
        infantry_review_v2=true
        infantry_review_lod=13
        # Swap the base low-detail preview for the hero-grade native geometry
        # in the SAME shared Studio viewport; battle LOD stays lightweight.
        if model_root!=null:
            preview.remove_child(model_root)
            model_root.queue_free()
        model_root=_build_infantry_review(role,_faction,13)
        if model_root==null or not InfantryV1.has_model(model_root) or not bool(model_root.get_meta("tarvoka_infantry_sculpt_finish_v2",false)):
            push_error("Infantry V2 organic native 3D finish missing in unified Studio")
            return
        preview.add_child(model_root)
        if role=="infantry_medic":
            var eye: Vector3=camera.global_position-model_root.global_position
            _yaw=rad_to_deg(atan2(eye.x,eye.z))+140.0
        model_root.rotation_degrees.y=_yaw
        faction_picker.visible=true
        _update_camera()
    if role=="logistics_mobile":
        if model_root!=null:
            preview.remove_child(model_root)
            model_root.queue_free()
        model_root=P06Models.build("logistics_mobile",_faction,true,13)
        if model_root==null or not G16Logistics.has_model(model_root) or not G16ExteriorV2.has_model(model_root) or not G16MechanicsV3.has_model(model_root) or not G16SculptV4.has_model(model_root) or not G16MaterialsV5.has_model(model_root) or not G16ServiceV6.has_model(model_root):
            push_error("G16 V6 physical supply hose, V5 PBR glazing or prior 6×6 mechanics missing in unified Studio")
            return
        preview.add_child(model_root)
        model_root.rotation_degrees.y=_yaw
        faction_picker.visible=true
        _update_camera()
    if role=="ew_mobile":
        if model_root!=null:
            preview.remove_child(model_root)
            model_root.queue_free()
        model_root=P06Models.build("ew_mobile",_faction,true,13)
        if model_root==null or not G15EW.has_model(model_root):
            push_error("G15 native 3D model absent in unified Studio")
            return
        preview.add_child(model_root)
        model_root.rotation_degrees.y=_yaw
        faction_picker.visible=true
        _update_camera()
    if role == "tank" and model_root != null:
        # The unified Studio navigation QA expects the approved G09 V31
        # track geometry by default. UnitArtStudioWeb's base selector starts
        # at art_level=10 until its legacy V25/V30/V31 comparison flags are
        # enabled; previously this showed a proxy despite the V32 label.
        # Replace ONLY the Studio instance with the already-approved V31
        # native geometry. Do not touch game/battle roles, G13 or G11.
        preview.remove_child(model_root)
        model_root.queue_free()
        model_root=P06Models.build("tank",_faction,true,31)
        if model_root==null:
            push_error("Studio G09 V31 final model was not built")
            return
        preview.add_child(model_root)
        model_root.rotation_degrees.y=_yaw
        _update_camera()
    if role == "attack_heli" and model_root != null:
        preview.remove_child(model_root)
        model_root.queue_free()
        model_root=P06Models.build("attack_heli",_faction,true,14)
        if model_root != null:
            HeliV2.set_enabled(model_root,_heli_v2_enabled)
            HeliV3.set_enabled(model_root,_heli_v2_enabled)
            HeliV4.set_enabled(model_root,_heli_v2_enabled)
            HeliV5.set_enabled(model_root,_heli_v2_enabled)
            HeliV6.set_enabled(model_root,_heli_v2_enabled)
            HeliV7.set_enabled(model_root,_heli_v2_enabled and _heli_v7_enabled)
            HeliV8.set_enabled(model_root,_heli_v2_enabled and _heli_v8_enabled)
            HeliV10.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled)
            HeliV11.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled and _heli_v11_enabled)
            HeliV12.set_enabled(model_root,_heli_v2_enabled and _heli_v10_enabled and _heli_v11_enabled and _heli_v12_enabled)
            preview.add_child(model_root)
            model_root.rotation_degrees.y=_yaw
            # Studio-only, never in build("attack_heli") or Android battle LOD.
            HeliNightV144.install(model_root)
            # World-anchored wreckage MUST spawn after the recolored helicopter
            # is inside the real viewport, with its final faction/yaw transform.
            # Otherwise the launch hub and detached debris get stale globals.
            if HeliV13.has_model(model_root):
                HeliV13.set_stage(model_root,_heli_damage_stage)
                if _heli_wreck_frozen and _heli_damage_stage>=4:
                    HeliV13.pose(model_root,"destroy",1.0)
            _update_camera()
        _heli_animation=""
    if role == "apc" and model_root != null:
        # Replace the proxy outright: leaving hundreds of invisible meshes
        # in the render tree wastes RAM and obscures model QA on mobile.
        preview.remove_child(model_root)
        model_root.queue_free()
        model_root = P06Models.build("apc",_faction,true,14)
        if model_root == null:
            return
        preview.add_child(model_root)
        model_root.rotation_degrees.y = _yaw
        _p06_quality_verified = bool(model_root.get_meta(
            "tarvoka_apc_finish_v3",false)) and bool(model_root.get_meta(
            P06Details.FLAG,false)) and bool(model_root.get_meta(
            P06V6.FLAG,false)) and bool(model_root.get_meta(
            P06Burst.FLAG,false)) and bool(model_root.get_meta(
            P06Wreck.FLAG,false)) and bool(model_root.get_meta(
            P06RearV10.FLAG,false)) and bool(model_root.get_meta(
            P06ExteriorV11.FLAG,false)) and bool(model_root.get_meta(
            P06TurretV12.FLAG,false)) and bool(model_root.get_meta(
            P06SurfaceV13.FLAG,false)) and bool(model_root.get_meta(
            P06WheelsV14.FLAG,false)) and bool(model_root.get_meta(
            P06UnderV15.FLAG,false)) and bool(model_root.get_meta(
            P06JointV16.FLAG,false)) and bool(model_root.get_meta(
            P06ContourV17.FLAG,false)) and bool(model_root.get_meta(
            P06WheelwellV18.FLAG,false)) and bool(model_root.get_meta(
            P06FlankV19.FLAG,false)) and bool(model_root.get_meta(
            P06MicroV20.FLAG,false)) and bool(model_root.get_meta(
            P06MaterialV21.FLAG,false)) and bool(model_root.get_meta(
            P06WeatherV22.FLAG,false)) and bool(model_root.get_meta(
            P06TireV23.FLAG,false)) and bool(model_root.get_meta(
            P06RubberV24.FLAG,false)) and bool(model_root.get_meta(
            P06ClosedV25.FLAG,false)) and bool(model_root.get_meta(
            P06Audio.FLAG,false))
        if _p06_quality_verified:
            P06Details.set_enabled(model_root,_p06_show_v5)
            P06V6.set_enabled(model_root,_p06_show_v5)
            P06Finish.apply_stage(model_root,0)
            P06V6.set_stage(model_root,0)
            P06Wreck.set_stage(model_root,0)
            P06RearV10.set_stage(model_root,0)
            P06ExteriorV11.set_stage(model_root,0)
            P06TurretV12.set_stage(model_root,0)
            P06SurfaceV13.set_stage(model_root,0)
            P06WheelsV14.set_stage(model_root,0)
            P06UnderV15.set_stage(model_root,0)
            P06JointV16.set_stage(model_root,0)
            P06ContourV17.set_stage(model_root,0)
            P06WheelwellV18.set_stage(model_root,0)
            P06FlankV19.set_stage(model_root,0)
            P06MicroV20.set_stage(model_root,0)
            P06MaterialV21.set_stage(model_root,0)
            P06WeatherV22.set_stage(model_root,0)
            P06WeatherV22.set_weather(model_root,_p06_weather_v22)
            P06TireV23.set_stage(model_root,0)
            P06TireV23.set_weather(model_root,_p06_weather_v22)
            P06RubberV24.set_stage(model_root,0)
            P06RubberV24.set_weather(model_root,_p06_weather_v22)
            P06ClosedV25.set_stage(model_root,0)
            P06ClosedV25.set_weather(model_root,_p06_weather_v22)
        else:
            push_error("TARVOKA P06 V25 sealed tire casings were not built; do not label it final")
        _update_camera()
    if role in ["aa_mobile","mobile_aa"] and model_root!=null:
        # Studio only: the new G13 role is a visual-only prototype;
        # keep complete 3D detailing out of the battle renderer.
        preview.remove_child(model_root)
        model_root.queue_free()
        model_root=P06Models.build("aa_mobile",_faction,true,_g13_preview_lod)
        if model_root!=null:
            if _g13_preview_lod==8:
                # Compare versions newest-to-oldest. V25 V1 restoration
                # must win over the V26 previous-radar resource.
                if _g13_v28_show_previous:
                    G13DeckV28.show_v27_reference(model_root,true)
                if _g13_v27_show_previous:
                    G13RadarV27.show_v26_reference(model_root,true)
                if _g13_v26_show_previous:
                    G13ArmorV26.show_v25_reference(model_root,true)
                if _g13_v25_show_original:
                    G13TacticalV25.show_v1_reference(model_root,true)
            preview.add_child(model_root)
            model_root.rotation_degrees.y=_yaw
            _update_camera()
    if role == "mlrs" and model_root != null:
        # Studio only: override the low-poly proxy with the complete V1 sculpt.
        preview.remove_child(model_root)
        model_root.queue_free()
        model_root = P06Models.build("mlrs",_faction,true,_g11_preview_lod_v24)
        if model_root != null:
            preview.add_child(model_root)
            model_root.rotation_degrees.y = _yaw
            _update_camera()
        _g11_animation = ""
    for lamp in _g11_lamps_v23:
        lamp.visible = false
    if role=="apc":
        _apply_p06_lighting_v22()
    else:
        if _p06_night_fill_v22!=null:
            _p06_night_fill_v22.visible=false
        _apply_hq_lighting(_hq_light_preset)
        if role=="mlrs":
            _apply_g11_light_v23()
    if role in ["aa_mobile","mobile_aa"] and model_root!=null:
        _g13_v53_set_reflections(true)
    if retain_night_v143 and role=="attack_heli":
        _heli_set_night_v143(true)
    _sync_p06_controls()
    _update_details()
    _refresh_unified_studio_navigation()
    _medic_web_entry_report.call_deferred()
    _fighter_queue_web_report()

func _switch_category(index: int) -> void:
    _guard_integral_view_release()
    _legacy_naval_stop()
    _native_naval_leave()
    _sfx_preview_cancel()
    if is_instance_valid(_studio_sfx_readout):
        _studio_sfx_readout.text="SFX · sin reproducción del banco"
    _a03_control.clear()
    _a03_lod=13
    _a04_control.clear()
    _a04_lod=13
    _a04_ambient=0.0
    _a06_stop()
    if index!=0:
        _a06_clear_web_receipts()
        _a06_release_camera()
    _m06_stop()
    _m02_stop()
    if index!=0:
        _logistic_v95_requested=false
    if _role=="infantry_logistic":
        _logistic_cancel_motion()
        _logistic_camera_release()
    if _role=="infantry_sniper":
        _sniper_cancel_motion()
        _sniper_camera_release()
    _a08_stop()
    _a08_stop_spin()
    if index!=0:
        if _role=="bomber":_a08_clear_web_receipts()
        _a08_review_requested=false
        _a08_cockpit_requested=false
        _a08_exhaust_requested=false
        _a08_neutral_requested=false
        _a08_wing_requested=false
        _a08_ventral_requested=false
        _a08_ventral_level_requested=0
        _a08_profile_requested=false
        _a08_sculpt_requested=false
        _a08_machined_requested=false
        _a08_integral_requested=false
        _a08_integral_dorsal_requested=false
        _a08_integral_latches_requested=false
        _a08_coated_requested=false
        _a08_production_requested=true
        _a08_release_camera()
    if index in [0,1] and _role=="infantry_medic":
        _medic_cancel_spin()
        _medic_cancel_service_animation()
        _infantry_helmet_focus=false
        _medic_camera_release()
    if index!=0:
        _fighter_preview_stop()
        _fighter_release_camera()
        _medic_camera_release()
    if index!=0:
        _a02_hide_inspection_fill()
        _a02_review_stop()
        _a02_review_focus="general"
    if index!=0:
        _heli_mast_view_active_v145=false
    if index!=0 and _heli_night_enabled_v143:
        _heli_set_night_v143(false)
    super._switch_category(index)
    # The parent directly chooses tank when switching to Units. Rebuild
    # the native approved art after the parent's legacy category transition.
    if index == 0 and _role == "tank":
        _display_role("tank")
    _sync_p06_controls()
    _refresh_unified_studio_navigation()
    _medic_web_entry_report.call_deferred()
    _fighter_queue_web_report()

func _on_faction(index: int) -> void:
    if _legacy_naval_active():
        if index>=0 and index<Factions.FACTIONS.size():
            _legacy_naval_rebuild(index,_legacy_naval_lod,_legacy_naval_stage(),_legacy_naval_phase)
        return
    if _role=="loitering":
        if _a03_control.repaint(index):
            _faction=index
            faction_picker.select(index)
            _update_details()
        return
    if _role=="ucav":
        if A04PreviewArt.repaint(model_root,index):
            _faction=index
            faction_picker.select(index)
            _update_details()
        return
    if _role=="transport_heli":
        if A06PreviewArt.repaint(model_root,index):
            _faction=index
            faction_picker.select(index)
            _update_details()
        return
    if _role=="submarine":
        if M06PreviewArt.repaint(model_root,index):
            _faction=index
            faction_picker.select(index)
            _update_details()
        return
    if _role=="missile_boat":
        if M02PreviewArt.repaint(model_root,index):
            _faction=index
            faction_picker.select(index)
            _update_details()
        return
    if _role=="bomber":
        if A08PreviewArt.repaint(model_root,index):
            _faction=index
            faction_picker.select(index)
            _update_details()
        return
    if _role=="fighter":
        if index<0 or index>=Factions.FACTIONS.size() or not is_instance_valid(model_root):
            return
        _faction=index
        P06Models.apply_faction_palette(model_root,index)
        faction_picker.select(index)
        _update_details()
        _fighter_queue_web_report()
        return
    if _role=="fpv":
        if index<0 or index>=Factions.FACTIONS.size():
            return
        var saved_yaw:float=_yaw
        var saved_zoom:float=_zoom
        var saved_damage:int=A02PreviewArt.stage(model_root)
        var saved_focus:String=_a02_review_focus
        _faction=index
        _display_role("fpv")
        _a02_review_focus=saved_focus
        if is_instance_valid(model_root):
            A02PreviewArt.set_stage(model_root,saved_damage)
        _yaw=saved_yaw
        _zoom=saved_zoom
        if model_root!=null:
            model_root.rotation_degrees.y=_yaw
        _update_camera()
        return
    if InfantryV1.supports(_role):
        if index<0 or index>=Factions.FACTIONS.size():
            return
        # Base Studio only repaints G09; V2 infantry needs brand-new
        # physical 3D armor with the selected palette, including at LOD8.
        var previous_faction: int=_faction
        _faction=index
        if _infantry_review_rebuild(infantry_review_v2,infantry_review_lod):
            faction_picker.select(index)
            status_label.text="Infantería · facción %d · LOD%d · pintura 3D actualizada"%[
                index,infantry_review_lod]
        else:
            # A rejected rebuild keeps the old physical model. Its selector
            # and evidence must never claim a new faction that was not built.
            _faction=previous_faction
            faction_picker.select(previous_faction)
        return
    if _role=="logistics_mobile":
        if index<0 or index>=Factions.FACTIONS.size():
            return
        var saved_yaw:float=_yaw
        var saved_zoom:float=_zoom
        _faction=index
        _display_role("logistics_mobile")
        _yaw=saved_yaw
        _zoom=saved_zoom
        if model_root!=null:
            model_root.rotation_degrees.y=_yaw
        _update_camera()
        return
    if _role=="uav_recon":
        if index<0 or index>=Factions.FACTIONS.size():
            return
        var keep_yaw:float=_yaw
        var keep_zoom:float=_zoom
        # _display_role resets A01 camera preset to general. Reapplying
        # this focus AFTER rebuilding the 3D model prevents an unwanted
        # jump away from sensor/overhead/tail inspection on faction change.
        var keep_focus:String=_a01_review_focus
        var keep_damage:int=(
            A01DamageV6.stage(model_root) if model_root!=null and
            A01DamageV6.has_model(model_root) else 0)
        _faction=index
        _display_role("uav_recon")
        faction_picker.select(index)
        _yaw=keep_yaw
        _zoom=keep_zoom
        _a01_review_focus=keep_focus
        if model_root!=null:
            model_root.rotation_degrees.y=_yaw
            if A01DamageV6.has_model(model_root):
                A01DamageV6.set_stage(model_root,keep_damage)
        _update_camera()
        return
    if _role=="ew_mobile":
        if index<0 or index>=Factions.FACTIONS.size():
            return
        var old_yaw:float=_yaw
        var old_zoom:float=_zoom
        _faction=index
        _display_role("ew_mobile")
        _yaw=old_yaw
        _zoom=old_zoom
        if model_root!=null:
            model_root.rotation_degrees.y=_yaw
        _update_camera()
        return
    if _role == "attack_heli":
        if index < 0 or index >= Factions.FACTIONS.size():
            return
        var last_yaw: float=_yaw
        var last_zoom: float=_zoom
        _heli_stop()
        _faction=index
        _display_role("attack_heli")
        _yaw=last_yaw
        _zoom=last_zoom
        if model_root != null:
            model_root.rotation_degrees.y=_yaw
        _update_camera()
        return
    if _role == "mlrs":
        if index < 0 or index >= Factions.FACTIONS.size():
            return
        var previous_stage: int = G11Art.stage(model_root)
        var previous_yaw: float = _yaw
        var previous_zoom: float = _zoom
        _faction = index
        _display_role("mlrs")
        _yaw = previous_yaw
        _zoom = previous_zoom
        if model_root != null:
            model_root.rotation_degrees.y = _yaw
        _update_camera()
        _set_damage(previous_stage)
        return
    if _role != "apc":
        super._on_faction(index)
        return
    if index < 0 or index >= Factions.FACTIONS.size():
        return
    var last_stage: int = _stage_p06()
    var last_yaw: float = _yaw
    var last_zoom: float = _zoom
    _faction = index
    # Rebuild once on a faction change, so V5 sculpt materials as well as
    # the chassis and roof match the selected official enamel.
    _display_role("apc")
    _yaw = last_yaw
    _zoom = last_zoom
    if model_root != null:
        model_root.rotation_degrees.y = _yaw
    _update_camera()
    _set_damage(last_stage)

func _on_damage(index: int) -> void:
    _set_damage(index)

func _set_damage(stage: int) -> void:
    if _legacy_naval_active():
        _legacy_naval_set_stage(stage)
        return
    _sfx_preview_cancel()
    if InfantryV1.supports(_role):
        _infantry_retire_tween()
        _engineer_v6_retire_tween()
    elif _role=="uav_recon":
        _a01_retire_tween()
    elif _role in ["aa_mobile","mobile_aa"]:
        _g13_retire_tween()
    elif _role=="ew_mobile":
        _g15_retire_tween()
    elif _role=="logistics_mobile":
        _g16_retire_tween()
    if _role=="loitering":
        if _a03_control.set_damage(stage):
            damage_picker.select(stage)
            _update_details()
        return
    if _role=="ucav":
        if _a04_control.set_damage(stage):
            _a04_ambient=0.0
            damage_picker.select(stage)
            _update_details()
        return
    if _role=="transport_heli":
        _a06_stop()
        if A06PreviewArt.pose(model_root,"idle",0.0,stage):
            damage_picker.select(stage)
            _update_details()
            if stage==4:_a06_play("destroy")
        return
    if _role=="submarine":
        if not M06PreviewArt.has_model(model_root):
            return
        _m06_stop()
        stage=clampi(stage,0,4)
        model_root.set_meta("m06_studio_depth",0.0)
        model_root.set_meta("m06_studio_sink_phase",0.0)
        M06PreviewArt.pose(model_root,"idle",0.0,stage)
        damage_picker.select(stage)
        if stage==4:
            _m06_play("sink")
        _update_details()
        return
    if _role=="missile_boat":
        _m02_stop()
        if M02PreviewArt.pose(model_root,"idle",0.0,stage):
            model_root.set_meta("m02_studio_sink_phase",0.0)
            damage_picker.select(clampi(stage,0,4))
            _update_details()
            if stage==4:
                _m02_play("sink")
        return
    if _role=="infantry_sniper":
        _sniper_cancel_pose()
    if _role=="bomber":
        _a08_stop()
        if A08PreviewArt.pose(model_root,"idle",0.0,stage):
            damage_picker.select(stage)
            # Damage changes the visible bounds. Keep the selected angle
            # and zoom, but refit the camera before the next render.
            # Otherwise rebuilding a wreck then restoring D0 clips the wings.
            _a08_camera_update()
            _update_details()
            _a08_web_entry_report.call_deferred()
            if stage==4:
                _a08_play("destroy")
        return
    if _role=="fighter":
        _fighter_preview_stop()
        if P06Models.set_fighter_damage(model_root,stage):
            damage_picker.select(stage)
            _fighter_camera_update()
            _update_details()
            if stage==4:
                _fighter_preview_play("destroy")
        return
    if _role == "mlrs":
        _g11_stop()
        if G11Art.apply_stage(model_root,stage):
            if damage_picker != null:
                damage_picker.select(G11Art.stage(model_root))
            _update_details()
        return
    if _role != "apc":
        super._set_damage(stage)
        return
    if _p06_fleet!=null:
        _hide_p06_fleet()
    if not _studio_p06():
        return
    _stop_animation()
    if P06Finish.apply_stage(model_root,stage):
        P06V6.set_stage(model_root,stage)
        P06Wreck.set_stage(model_root,stage)
        P06RearV10.set_stage(model_root,stage)
        P06ExteriorV11.set_stage(model_root,stage)
        P06TurretV12.set_stage(model_root,stage)
        P06SurfaceV13.set_stage(model_root,stage)
        P06WheelsV14.set_stage(model_root,stage)
        P06UnderV15.set_stage(model_root,stage)
        P06JointV16.set_stage(model_root,stage)
        P06ContourV17.set_stage(model_root,stage)
        P06WheelwellV18.set_stage(model_root,stage)
        P06FlankV19.set_stage(model_root,stage)
        P06MicroV20.set_stage(model_root,stage)
        P06MaterialV21.set_stage(model_root,stage)
        P06WeatherV22.set_stage(model_root,stage)
        P06TireV23.set_stage(model_root,stage)
        P06RubberV24.set_stage(model_root,stage)
        P06ClosedV25.set_stage(model_root,stage)
        damage_picker.select(_stage_p06())
        _update_details()

func _toggle_p06_version() -> void:
    if _p06_fleet!=null:
        _hide_p06_fleet()
    if not _studio_p06():
        return
    _p06_show_v5 = not _p06_show_v5
    P06Details.set_enabled(model_root,_p06_show_v5)
    P06V6.set_enabled(model_root,_p06_show_v5)
    P06Wreck.set_enabled(model_root,_p06_show_v5)
    P06RearV10.set_enabled(model_root,_p06_show_v5)
    P06ExteriorV11.set_enabled(model_root,_p06_show_v5)
    P06TurretV12.set_enabled(model_root,_p06_show_v5)
    P06SurfaceV13.set_enabled(model_root,_p06_show_v5)
    P06WheelsV14.set_enabled(model_root,_p06_show_v5)
    P06UnderV15.set_enabled(model_root,_p06_show_v5)
    P06JointV16.set_enabled(model_root,_p06_show_v5)
    P06ContourV17.set_enabled(model_root,_p06_show_v5)
    P06WheelwellV18.set_enabled(model_root,_p06_show_v5)
    P06FlankV19.set_enabled(model_root,_p06_show_v5)
    P06MicroV20.set_enabled(model_root,_p06_show_v5)
    P06MaterialV21.set_enabled(model_root,_p06_show_v5)
    P06WeatherV22.set_enabled(model_root,_p06_show_v5)
    P06TireV23.set_enabled(model_root,_p06_show_v5)
    P06RubberV24.set_enabled(model_root,_p06_show_v5)
    P06ClosedV25.set_enabled(model_root,_p06_show_v5)
    _sync_p06_controls()
    _update_details()

func _view_p06_angle(angle: float) -> void:
    if _role!="apc":
        return
    if _p06_fleet!=null:
        _hide_p06_fleet()
    if model_root==null:
        return
    _yaw=angle
    # After viewing the underside, restore the original upright chassis.
    model_root.rotation_degrees.x=0.0
    model_root.rotation_degrees.y=angle
    _update_camera()

func _inspect_p06_front_joint() -> void:
    if _role!="apc":
        return
    _view_p06_angle(47.0)
    _zoom=1.82
    _update_camera()

func _inspect_p06_rear_joint() -> void:
    if _role!="apc":
        return
    _view_p06_angle(153.0)
    _zoom=1.72
    _update_camera()

func _inspect_p06_roof_v17() -> void:
    if _role!="apc":
        return
    _view_p06_angle(42.0)
    if model_root!=null:
        model_root.rotation_degrees.x=-24.0
    _zoom=1.65
    _update_camera()

func _inspect_p06_ramp_v17() -> void:
    if _role!="apc":
        return
    _view_p06_angle(176.0)
    _zoom=1.83
    _update_camera()

func _inspect_p06_skirts_v18() -> void:
    if _role!="apc":
        return
    _view_p06_angle(91.0)
    _zoom=1.88
    _update_camera()

func _inspect_p06_critical_v18() -> void:
    if _role!="apc":
        return
    _set_damage(3)
    _view_p06_angle(108.0)
    _zoom=1.84
    _update_camera()

func _inspect_p06_seams_v19() -> void:
    if _role!="apc":
        return
    _view_p06_angle(90.0)
    _zoom=1.94
    _update_camera()

func _inspect_p06_seals_v19() -> void:
    if _role!="apc":
        return
    _view_p06_angle(-82.0)
    _zoom=2.06
    _update_camera()

func _inspect_p06_mounts_v19() -> void:
    if _role!="apc":
        return
    _view_p06_angle(124.0)
    _zoom=1.92
    _update_camera()

func _inspect_p06_damage_v19() -> void:
    if _role!="apc":
        return
    _set_damage(3)
    _view_p06_angle(104.0)
    _zoom=1.89
    _update_camera()

func _inspect_p06_welds_v20() -> void:
    if _role!="apc":
        return
    _set_damage(0)
    _view_p06_angle(91.0)
    _zoom=2.08
    _update_camera()

func _inspect_p06_bolts_v20() -> void:
    if _role!="apc":
        return
    _set_damage(0)
    _view_p06_angle(-76.0)
    _zoom=2.17
    _update_camera()

func _inspect_p06_medium_v20() -> void:
    if _role!="apc":
        return
    _set_damage(2)
    _view_p06_angle(97.0)
    _zoom=2.10
    _update_camera()

func _inspect_p06_critical_v20() -> void:
    if _role!="apc":
        return
    _set_damage(3)
    _view_p06_angle(125.0)
    _zoom=1.95
    _update_camera()

func _inspect_p06_paint_v21() -> void:
    if _role!="apc":
        return
    _set_damage(0)
    _view_p06_angle(86.0)
    _zoom=2.12
    _update_camera()

func _inspect_p06_rubber_v21() -> void:
    if _role!="apc":
        return
    _set_damage(0)
    _view_p06_angle(-77.0)
    _zoom=2.10
    _update_camera()

func _inspect_p06_wear_v21() -> void:
    if _role!="apc":
        return
    _set_damage(1)
    _view_p06_angle(92.0)
    _zoom=2.06
    _update_camera()

func _inspect_p06_burnt_v21() -> void:
    if _role!="apc":
        return
    _set_damage(3)
    _view_p06_angle(114.0)
    _zoom=2.01
    _update_camera()

func _install_p06_lighting_v22() -> void:
    if preview==null or _p06_night_fill_v22!=null:
        return
    _p06_night_fill_v22=OmniLight3D.new()
    _p06_night_fill_v22.name="P06V22_RefuerzoDeLecturaNocturna"
    _p06_night_fill_v22.position=Vector3(2.6,3.2,-2.1)
    _p06_night_fill_v22.omni_range=8.2
    _p06_night_fill_v22.light_energy=1.1
    _p06_night_fill_v22.light_color=Color("#a4c8ea")
    _p06_night_fill_v22.shadow_enabled=false
    _p06_night_fill_v22.visible=false
    preview.add_child(_p06_night_fill_v22)

func _set_p06_weather_v22(mode: String) -> void:
    if _role!="apc" or not mode in P06WeatherV22.WEATHERS:
        return
    _p06_weather_v22=mode
    if model_root!=null:
        P06WeatherV22.set_weather(model_root,mode)
        P06TireV23.set_weather(model_root,mode)
        P06RubberV24.set_weather(model_root,mode)
        P06ClosedV25.set_weather(model_root,mode)
    _apply_p06_lighting_v22()
    _update_details()

func _set_p06_light_v22(preset: int) -> void:
    if _role!="apc":
        return
    _p06_light_v22=clampi(preset,0,2)
    _apply_p06_lighting_v22()
    _update_details()

func _apply_p06_lighting_v22() -> void:
    if _role!="apc" or hq_key_light==null or hq_fill_light==null:
        return
    # Dedicated studio lighting, not the weather rules in the battle map.
    var palette: Array[Color]=[
        Color("#fff2de"),Color("#ffb675"),Color("#b4cbeb")]
    var ambient: Array[Color]=[
        Color("#c8d9e8"),Color("#dfae92"),Color("#a1bbd8")]
    var key: Array[float]=[1.60,1.13,0.43]
    var fill: Array[float]=[0.74,0.53,0.31]
    var sky: Array[Color]=[
        Color("#253945"),Color("#3d3037"),Color("#101724")]
    var n: int=clampi(_p06_light_v22,0,2)
    var cloud: float=1.0
    if _p06_weather_v22=="rain":
        cloud=0.61
    elif _p06_weather_v22=="snow":
        cloud=0.77
    hq_key_light.rotation_degrees=Vector3(
        [-49.0,-17.0,-27.0][n],-32.0,0)
    hq_key_light.light_color=palette[n]
    hq_key_light.light_energy=key[n]*cloud
    hq_key_light.shadow_enabled=true
    hq_fill_light.light_color=ambient[n]
    hq_fill_light.light_energy=fill[n]*(
        0.82 if _p06_weather_v22=="rain" else 1.0)
    if hq_environment!=null and hq_environment.environment!=null:
        var scene: Environment=hq_environment.environment
        scene.background_color=sky[n]
        scene.ambient_light_color=ambient[n]
        scene.ambient_light_energy=(
            0.78 if n==0 else (0.59 if n==1 else 0.46))
        if _p06_weather_v22=="rain":
            scene.background_color=scene.background_color.lerp(
                Color("#253645"),0.67)
            scene.ambient_light_color=scene.ambient_light_color.lerp(
                Color("#97b3ca"),0.48)
        elif _p06_weather_v22=="snow":
            scene.background_color=scene.background_color.lerp(
                Color("#8499ab"),0.48)
            scene.ambient_light_color=scene.ambient_light_color.lerp(
                Color("#dae5f0"),0.54)
    for lamp in hq_night_lamps:
        lamp.visible=false
    if _p06_night_fill_v22!=null:
        _p06_night_fill_v22.visible=(n==2)
        _p06_night_fill_v22.light_energy=(
            0.96 if _p06_weather_v22=="clear" else 1.16)

func _inspect_p06_turret() -> void:
    if _role!="apc":
        return
    _view_p06_angle(34.0)
    # The orthographic camera zooms by adjusting its frustum, not distance.
    _zoom=2.05
    _update_camera()

func _inspect_p06_wheels() -> void:
    if _role!="apc":
        return
    _view_p06_angle(90.0)
    # Keep all three axles in view; no misleading 2D model rendering.
    _zoom=1.43
    _update_camera()

func _inspect_p06_tread_v23() -> void:
    if _role!="apc":
        return
    _view_p06_angle(96.0)
    _zoom=2.08
    _update_camera()

func _inspect_p06_sidewall_v23() -> void:
    if _role!="apc":
        return
    _view_p06_angle(81.0)
    _zoom=2.16
    _update_camera()

func _inspect_p06_opposite_v23() -> void:
    if _role!="apc":
        return
    _view_p06_angle(-94.0)
    _zoom=1.85
    _update_camera()

func _inspect_p06_snow_v23() -> void:
    if _role!="apc":
        return
    _set_p06_weather_v22("snow")
    _view_p06_angle(106.0)
    _zoom=1.94
    _update_camera()

func _inspect_p06_shoulders_v24() -> void:
    if _role!="apc":
        return
    _view_p06_angle(102.0)
    _zoom=2.16
    _update_camera()

func _inspect_p06_sidegrooves_v24() -> void:
    if _role!="apc":
        return
    _view_p06_angle(-84.0)
    _zoom=2.22
    _update_camera()

func _inspect_p06_arch_lips_v24() -> void:
    if _role!="apc":
        return
    _view_p06_angle(91.0)
    _zoom=2.00
    _update_camera()

func _inspect_p06_wet_lips_v24() -> void:
    if _role!="apc":
        return
    _set_p06_weather_v22("rain")
    _view_p06_angle(104.0)
    _zoom=2.02
    _update_camera()

func _inspect_p06_sealed_v25() -> void:
    if _role!="apc":
        return
    _set_damage(0)
    _view_p06_angle(89.0)
    _zoom=2.18
    _update_camera()

func _inspect_p06_inside_v25() -> void:
    if _role!="apc":
        return
    _set_damage(0)
    _view_p06_angle(-89.0)
    _zoom=2.20
    _update_camera()

func _inspect_p06_six_v25() -> void:
    if _role!="apc":
        return
    _set_damage(0)
    _view_p06_angle(98.0)
    _zoom=1.36
    _update_camera()

func _inspect_p06_gap_v25() -> void:
    if _role!="apc":
        return
    _set_damage(0)
    _view_p06_angle(122.0)
    _zoom=2.16
    _update_camera()

func _inspect_p06_suspension() -> void:
    if _role!="apc":
        return
    _view_p06_angle(69.0)
    _zoom=1.63
    _update_camera()

func _inspect_p06_underside() -> void:
    if _role!="apc":
        return
    _view_p06_angle(24.0)
    if model_root!=null:
        # Rotate real mesh to reveal the blast belly from the normal fixed
        # studio camera; do not generate a fake 2D underside illustration.
        model_root.rotation_degrees.x=165.0
        _zoom=1.36
        _update_camera()

func _inspect_p06_transfer() -> void:
    if _role!="apc":
        return
    _view_p06_angle(-18.0)
    if model_root!=null:
        model_root.rotation_degrees.x=157.0
        _zoom=1.96
        _update_camera()

func _toggle_p06_ramp() -> void:
    if not _studio_p06() or _stage_p06() >= 4:
        return
    var opened: bool = bool(model_root.get_meta(
        "tarvoka_apc_ramp_open",false))
    _play("close_ramp" if opened else "open_ramp")

func _play(kind: String) -> void:
    if _role=="loitering":
        _studio_quick_action(kind)
        return
    if _role != "apc":
        super._play(kind)
        return
    if _p06_fleet!=null:
        _hide_p06_fleet()
    if not _studio_p06():
        return
    if _stage_p06() >= 4 and kind not in ["hit_bullet","hit_explosive"]:
        status_label.text = "Bastión destruido · reparar antes de mover o disparar"
        return
    P06Audio.stop(model_root)
    _animation = kind
    _animation_time = 0.0
    var seconds: float=P06Visual.MOVE_DURATION if kind in ["move","move_turn"] else (P06Visual.RAMP_DURATION if kind in ["open_ramp","close_ramp"] else P06Visual.SHOT_DURATION)
    _sfx_preview_begin(_role,kind,seconds)
    P06Visual.pose(model_root,kind,0.0,42.0)
    P06Finish.animate_impact(model_root,kind,0.0)
    if kind=="attack" and is_visible_in_tree():
        P06Audio.play(model_root)

func _stop_animation() -> void:
    if _legacy_naval_active():
        _legacy_naval_stop()
        return
    if _role=="loitering":
        _sfx_preview_cancel()
        _animation=""
        _animation_time=0.0
        _a03_control.stop()
        return
    if _role=="ucav":
        _a04_control.stop()
        return
    if _role=="transport_heli":
        _a06_stop()
        return
    if _role=="submarine":
        _m06_stop()
        return
    if _role=="missile_boat":
        _m02_stop()
        return
    if _role=="infantry_logistic":
        _logistic_cancel_motion()
    if _role=="bomber":
        _a08_stop()
        return
    if _role=="fighter":
        _fighter_preview_stop()
        return
    if _role == "attack_heli":
        _heli_stop()
        return
    if _role == "mlrs":
        _g11_stop()
        return
    if _role != "apc":
        super._stop_animation()
        return
    _animation = ""
    _animation_time = 0.0
    if _studio_p06():
        P06Audio.stop(model_root)
        P06Visual.restore(model_root)
        P06Finish.animate_impact(model_root,"",1.0)
        _sync_p06_controls()

func _process(delta: float) -> void:
    super._process(delta)
    if _legacy_naval_active() and is_finite(delta) and delta>0.0:
        _legacy_naval_ambient=fposmod(_legacy_naval_ambient+delta*0.65,1.0)
        if _role=="patrol":P06Models.animate_patrol_damage(model_root,_legacy_naval_ambient)
        else:P06Models.animate_destroyer_damage(model_root,_legacy_naval_ambient)
    if _role=="loitering" and A03PreviewArt.has_model(model_root):
        if not model_root.is_visible_in_tree() and _studio_sfx_epoch>=0:
            _sfx_preview_cancel()
        var before_a03:Dictionary=_a03_control.snapshot()
        if before_a03.get("playing",false):
            if _a03_control.advance(delta):
                var after_a03:Dictionary=_a03_control.snapshot()
                if after_a03["playing"]:
                    var visible_path:String="Airframe" if after_a03["action"]=="move" else "Effects/Flash"
                    var marker:=model_root.get_node_or_null(visible_path) as Node3D
                    if marker!=null and marker.is_visible_in_tree():
                        _sfx_preview_tick(float(after_a03["progress"]))
                else:
                    # Never manufacture a skipped flash at a completed pose.
                    _studio_sfx_clock.cancel()
                    _sfx_preview_clear_loops()
                    _update_details()
        elif not before_a03.get("paused",false) and int(before_a03.get("damage",0)) in [2,3] and is_finite(delta) and delta>0.0:
            _a03_control.advance_ambient(delta)
    if _role=="ucav" and A04PreviewArt.has_model(model_root):
        var before_a04:Dictionary=_a04_control.snapshot()
        if before_a04.get("playing",false):
            if _a04_control.advance(delta):
                var after_a04:Dictionary=_a04_control.snapshot()
                _sfx_preview_tick(float(after_a04["progress"]) if after_a04["playing"] else 1.0)
                if not after_a04["playing"]:
                    _update_details()
        elif not before_a04.get("paused",false) and int(before_a04.get("damage",0)) in [2,3] and is_finite(delta) and delta>0.0:
            _a04_ambient=fposmod(_a04_ambient+minf(delta,1.0),2.4)
            A04PreviewArt.animate_ambient(model_root,_a04_ambient/2.4)
    if _role=="transport_heli" and is_instance_valid(model_root) and int(model_root.get_meta("a06_damage",0))>=2 and (_a06_tween==null or not _a06_tween.is_running()):
        _effect_time+=maxf(delta,0.0)
        A06PreviewArt.animate_damage(model_root,_effect_time)
    _guard_web_control_tick(delta)
    _a08_web_control_tick(delta)
    _a06_web_control_tick(delta)
    _m02_web_tick(delta)
    _m06_web_tick(delta)
    _a04_web_tick(delta)
    _a03_web_tick(delta)
    if _role=="submarine" and _m06_tween==null and M06PreviewArt.has_model(model_root):
        var stage_m06: int=int(model_root.get_meta("m06_damage",0))
        if stage_m06 in [2,3] and float(model_root.get_meta("m06_studio_depth",0.0))<=0.0 and is_finite(delta):
            _m06_clock=fposmod(_m06_clock+maxf(0.0,delta),2.4)
            M06PreviewArt.pose(model_root,"idle",_m06_clock/2.4,stage_m06)
    if _role=="missile_boat" and _m02_tween==null and M02PreviewArt.has_model(model_root):
        var stage: int=int(model_root.get_meta("m02_damage",0))
        if stage in [2,3] and is_finite(delta):
            _m02_ambient_clock=fposmod(_m02_ambient_clock+maxf(0.0,delta),2.4)
            M02PreviewArt.animate_ambient(model_root,_m02_ambient_clock/2.4)
    if _role=="fighter" and is_instance_valid(model_root) and P06Models.fighter_damage_stage(model_root)>=2:
        _effect_time+=maxf(0.0,delta)
        P06Models.animate_fighter_damage(model_root,_effect_time)
    # A01 V6 is checked once during model build/selection. Avoid a deep
    # model tree audit sixty times per second on mobile browsers.
    if _role=="uav_recon" and model_root!=null and bool(model_root.get_meta(A01DamageV6.FLAG,false)):
        _effect_time+=maxf(0.0,delta)
        A01DamageV6.animate(model_root,_effect_time)
    if _role=="attack_heli" and HeliV13.has_model(model_root):
        _heli_damage_clock+=maxf(0.0,delta)
        if _heli_animation.is_empty():
            HeliV13.animate_ambient(model_root,_heli_damage_clock)
    if _role=="attack_heli" and not _heli_animation.is_empty() and HeliV1.has_model(model_root):
        _heli_time+=maxf(0.0,delta)*_heli_playback_speed
        var duration: float=(HeliV13.DESTROY_DURATION if _heli_animation=="destroy" else (
            HeliV1.MOVE_DURATION if _heli_animation=="move" else (
            HeliV1.ATTACK_DURATION if _heli_animation in ["attack","fire_missiles"] else HeliV1.HIT_DURATION)))
        var t: float=minf(1.0,_heli_time/maxf(0.01,duration))
        var native_kind: String="hover" if _heli_animation=="fire_missiles" else _heli_animation
        if HeliV13.has_model(model_root):
            HeliV13.pose(model_root,native_kind,t)
            if HeliCombatV14.has_model(model_root):
                HeliCombatV14.pose(model_root,_heli_animation,t)
        else:
            HeliV1.pose(model_root,native_kind,t)
        _sfx_preview_tick(t)
        if t>=1.0:
            if _heli_animation=="destroy":
                _heli_wreck_frozen=true
                _heli_animation=""
                _heli_time=0.0
            else:
                _heli_stop()
            _update_details()
    if _role == "mlrs" and model_root != null and _g11_animation.is_empty() and G11Art.stage(model_root) >= 2:
        _g11_fx_clock += maxf(0.0,delta)
        G11Atmos.animate(model_root,"idle",fmod(_g11_fx_clock/2.2,1.0))
    if _role == "mlrs" and not _g11_animation.is_empty() and G11Rig.has_rig(model_root):
        _g11_time += maxf(0.0,delta)*_g11_playback_speed
        var duration: float = G11Rig.MOVE_DURATION if _g11_animation == "move" else (
            G11Rig.SHOT_DURATION if _g11_animation == "attack" else (
            G11Rig.COOLDOWN_DURATION if _g11_animation == "cooldown" else G11Rig.IMPACT_DURATION))
        var t: float = minf(1.0,_g11_time/maxf(duration,0.01))
        G11Rig.pose(model_root,_g11_animation,t)
        _sfx_preview_tick(t)
        if t >= 1.0:
            if _g11_animation == "attack" and G11Art.stage(model_root) < 4:
                # Preserve the end of the rocket salvo and continue directly
                # with a separate slow mechanical return to the home pose.
                _g11_animation = "cooldown"
                _g11_time = 0.0
                # Keep launch tails; the return servo is a separate clock.
                _studio_sfx_clock.begin(_role,"cooldown",G11Rig.COOLDOWN_DURATION/_g11_playback_speed)
                _sfx_preview_tick(0.0)
                G11Rig.pose(model_root,"cooldown",0.0)
            else:
                _g11_stop()
                _update_details()
    if _p06_fleet!=null:
        if not _p06_fleet_animation.is_empty():
            _p06_fleet_animation_time+=maxf(0.0,delta)
            var fleet_duration: float=P06Visual.MOVE_DURATION if (
                _p06_fleet_animation=="move_turn") else P06Visual.SHOT_DURATION
            var fleet_progress: float=minf(1.0,
                _p06_fleet_animation_time/maxf(0.01,fleet_duration))
            for node in _p06_fleet.get_children():
                var unit: Node3D=node as Node3D
                if unit!=null:
                    P06Tactical.pose(unit,_p06_fleet_animation,
                        fleet_progress,Vector2i(1,-1))
            if fleet_progress>=1.0:
                _p06_fleet_animation=""
                for node in _p06_fleet.get_children():
                    var unit: Node3D=node as Node3D
                    if unit!=null:
                        P06Tactical.restore(unit)
        _p06_fleet_update_clock+=maxf(0.0,delta)
        if _p06_fleet_update_clock>=0.25:
            _p06_fleet_update_clock=0.0
            if _p06_fleet_quality<0:
                _refresh_p06_fleet_quality()
        # Collect actual in-viewport FPS on the user device (mobile WebGL
        # if opened in Android Chrome); never present it as native APK FPS.
        _p06_fleet_fps_clock+=maxf(0.0,delta)
        if _p06_fleet_fps_clock>=1.0:
            _p06_fleet_fps_clock=0.0
            _p06_fleet_fps_sample=Engine.get_frames_per_second()
            _update_details()
        return
    if not _studio_p06():
        return
    if _stage_p06() >= 2:
        _effect_time += maxf(0.0,delta)
        P06Finish.animate_damage(model_root,_effect_time)
    if _animation.is_empty():
        return
    _animation_time += maxf(0.0,delta)
    var duration: float = P06Visual.MOVE_DURATION
    if _animation in ["open_ramp","close_ramp"]:
        duration = P06Visual.RAMP_DURATION
    elif _animation not in ["move","move_turn"]:
        duration = P06Visual.SHOT_DURATION
    var t: float = minf(1.0,_animation_time/maxf(duration,0.01))
    P06Visual.pose(model_root,_animation,t,42.0)
    P06Finish.animate_impact(model_root,_animation,t)
    _sfx_preview_tick(t)
    if t >= 1.0:
        _stop_animation()
        _update_details()

func _update_details() -> void:
    if _legacy_naval_active() and detail_label!=null and status_label!=null:
        detail_label.text="%s · V%s · LOD%d · D%d/4"%[_legacy_naval_label(),str(model_root.get_meta("patrol_art_revision" if _role=="patrol" else "destroyer_art_revision","?")),_legacy_naval_lod,_legacy_naval_stage()]
        status_label.text="Inspección naval · acciones exclusivamente visuales"
        return
    if _native_naval_camera_owned and is_instance_valid(model_root):
        detail_label.text="%s · LOD%d · %d mallas"%[_native_naval_caption(_role,model_root),int(model_root.get_meta("native_naval_lod",13)),P06Models.inspect_meshes(model_root)]
        status_label.text="Inspección naval · acciones y daños exclusivamente visuales"
        return
    if _role=="loitering" and A03PreviewArt.has_model(model_root) and detail_label!=null and status_label!=null:
        var state_a03:Dictionary=_a03_control.snapshot()
        _a03_sync_action_buttons()
        detail_label.text="A03 V%s EN REVISIÓN · LOD%d · D%d/4"%[A03PreviewArt.REVISION,int(model_root.get_meta("a03_lod")),int(model_root.get_meta("a03_stage",0))]
        if state_a03.get("paused",false):
            status_label.text="A03 · pausa de inspección"
        elif state_a03.get("playing",false):
            status_label.text="A03 · acción en reproducción; repite para pausar"
        elif int(state_a03.get("damage",0))==4:
            status_label.text="A03 · consumido; restaura D0 o repite destrucción"
        else:
            status_label.text="A03 · repite acción para pausar/continuar"
        return
    if _role=="ucav" and A04PreviewArt.has_model(model_root) and detail_label!=null and status_label!=null:
        var receipt:Dictionary=_a04_control.snapshot()
        detail_label.text="A04 V%s EN REVISIÓN · LOD%d · D%d/4"%[A04PreviewArt.REVISION,int(model_root.get_meta("a04_lod")),int(model_root.get_meta("a04_damage",0))]
        if receipt.get("paused",false):
            status_label.text="A04 · pausa de inspección"
        elif receipt.get("playing",false) and receipt.get("action")=="wreck":
            status_label.text="A04 · caída en reproducción; repite para pausar"
        elif int(receipt.get("damage",0))==4:
            status_label.text="A04 · destruido; reproduce caída o restaura D0"
        else:
            status_label.text="A04 · repite acción para pausar/continuar"
        return
    if _role=="transport_heli" and is_instance_valid(model_root) and detail_label!=null and status_label!=null:
        detail_label.text="A06 V1.2 EN REVISIÓN · LOD%d · %d mallas · D%d/4"%[int(model_root.get_meta("a06_lod",8)),P06Models.inspect_meshes(model_root),int(model_root.get_meta("a06_damage",0))]
        status_label.text="Transporte sin armamento · rampa y rotores · solo arte 3D"
        _a06_publish_entry()
        return
    if _role=="submarine" and M06PreviewArt.has_model(model_root) and detail_label!=null and status_label!=null:
        detail_label.text="M06 V%s EN REVISIÓN · LOD%d · D%d/4"%[M06PreviewArt.REVISION,int(model_root.get_meta("m06_lod")),int(model_root.get_meta("m06_damage",0))]
        var held:bool=_m06_tween!=null and _m06_tween.is_valid() and not _m06_tween.is_running()
        status_label.text="M06 · pausa de inspección" if held else "M06 · repite acción para pausar/continuar"
        return
    if _role=="missile_boat" and M02PreviewArt.has_model(model_root) and detail_label!=null and status_label!=null:
        detail_label.text="M02 V%s EN REVISIÓN · LOD%d · %d mallas · D%d/4"%[M02PreviewArt.REVISION,int(model_root.get_meta("m02_lod")),P06Models.inspect_meshes(model_root),int(model_root.get_meta("m02_damage",0))]
        var held:bool=_m02_tween!=null and _m02_tween.is_valid() and not _m02_tween.is_running()
        status_label.text="M02 · pausa de inspección" if held else "M02 · repite acción para pausar/continuar"
        return
    if _role=="bomber" and A08PreviewArt.has_model(model_root) and detail_label!=null and status_label!=null:
        var edition:String="V%s FINAL"%A08Production.RELEASE if _a08_production_requested and A08Production.valid(model_root) else "V%s EN REVISIÓN"%A08PreviewArt.REVISION
        detail_label.text="A08 %s · LOD%d · %d mallas · D%d/4"%[edition,int(model_root.get_meta("a08_lod")),P06Models.inspect_meshes(model_root),A08PreviewArt.stage(model_root)]
        status_label.text="A08 · %s · modelo y acciones visuales"%str(Factions.FACTIONS[_faction]["name"])
        if _a08_review_requested:
            if model_root.has_meta(A08SatinReview.FLAG):
                status_label.text+=" · CANDIDATO MANDOS SATINADOS NO FINAL"
                if model_root.has_meta(A08CoatedAirframe.BANK):status_label.text+=" · INTEGRAL REVESTIDO"
                elif model_root.has_meta(A08IntegralLatches.BANK):status_label.text+=" · INTEGRAL CIERRES"
                elif model_root.has_meta(A08IntegralDorsal.BANK):status_label.text+=" · INTEGRAL DORSAL"
                elif model_root.has_meta(A08IntegralAirframe.BANK):status_label.text+=" · ACABADO INTEGRAL"
                elif model_root.has_meta(A08MachinedAirframe.BANK):status_label.text+=" · FUSELAJE MECANIZADO"
                elif model_root.has_meta(A08CombinedSculpt.BANK):status_label.text+=" · ESCULTURA AERODINÁMICA"
                elif model_root.has_meta(A08RoundedProfile.BANK):status_label.text+=" · MORRO REFINADO"
            elif model_root.has_meta(A08DorsalReview.FLAG):
                status_label.text+=" · CANDIDATO ACTUADORES DORSALES NO FINAL"
            elif model_root.has_meta(A08SkinReview.FLAG):
                status_label.text+=" · CANDIDATO PIEL VENTRAL NO FINAL"
            elif model_root.has_meta(A08AftReview.FLAG):
                status_label.text+=" · CANDIDATO REFUERZOS NO FINAL"
            elif model_root.has_meta(A08ReliefReview.FLAG):
                status_label.text+=" · CANDIDATO REJILLAS NO FINAL"
            elif model_root.has_meta(A08VentralReview.FLAG):
                status_label.text+=" · CANDIDATO VENTRAL NO FINAL"
            elif model_root.has_meta(A08WingReview.FLAG):
                status_label.text+=" · CANDIDATO ALAS NO FINAL"
            elif model_root.has_meta(A08NeutralReview.FLAG):
                status_label.text+=" · CANDIDATO PANELES NO FINAL"
            elif model_root.has_meta(A08ExhaustReview.FLAG):
                status_label.text+=" · CANDIDATO MOTORES NO FINAL"
            elif model_root.has_meta(A08ReviewFinish.COCKPIT_FLAG):
                status_label.text+=" · CANDIDATO CABINA NO FINAL"
            elif model_root.has_meta(A08ReviewFinish.STRUCTURE_FLAG):
                status_label.text+=" · CANDIDATO ESTRUCTURAL NO FINAL"
            else:
                status_label.text+=" · revisión suspendida en LOD táctico"
        return
    if _role=="fighter" and model_root!=null and detail_label!=null and status_label!=null:
        if fighter_lod_readout!=null:
            fighter_lod_readout.text="Calidad activa: LOD%d · %s"%[_fighter_review_lod,_fighter_review_focus]
        detail_label.text="A07 V%s EN REVISIÓN · LOD%d · %d mallas · D%d/4" % [
            str(model_root.get_meta("fighter_candidate_revision","?")),_fighter_review_lod,P06Models.inspect_meshes(model_root),P06Models.fighter_damage_stage(model_root)]
        status_label.text="A07 · %s · modelo y daños exclusivamente visuales" % str(Factions.FACTIONS[_faction]["name"])
        return
    if _role=="uav_recon" and model_root!=null and detail_label!=null and status_label!=null:
        var ready_a01:bool=A01NoseOpticsV10.has_model(model_root)
        var current_damage:int=A01DamageV6.stage(model_root) if ready_a01 else -1
        detail_label.text="A01 V30 FINAL · LOD%d · UAV SIN ARMAS · %d mallas · %s" % [
            _a01_review_lod,P06Models.inspect_meshes(model_root),
            A01DamageV6.STAGES[current_damage] if ready_a01 else "modelo incompleto"]
        status_label.text="A01 · %s · daño 3D artístico, sin cambiar HP, visión ni ataque" % [
            str(Factions.FACTIONS[_faction]["name"])]
        return
    if _role=="logistics_mobile" and model_root!=null and detail_label!=null and status_label!=null:
        var ready_g16:bool=G16Logistics.has_model(model_root) and G16ExteriorV2.has_model(model_root) and G16MechanicsV3.has_model(model_root) and G16SculptV4.has_model(model_root) and G16MaterialsV5.has_model(model_root) and G16ServiceV6.has_model(model_root)
        var stage:int=G16MechanicsV3.stage(model_root) if G16MechanicsV3.has_model(model_root) else 0
        detail_label.text="G16 V6 FINAL · Logística blindada 6×6 · %d mallas · daño %d/4" % [
            P06Models.inspect_meshes(model_root),stage]
        status_label.text="G16 · %s · %s" % [
            str(Factions.FACTIONS[_faction]["name"]),
            "V6 · manguera articulada PBR y 4 etapas de daño (vista sin consumo de recursos)" if ready_g16 else "acabado V6 incompleto"]
        return
    if _role=="ew_mobile" and model_root!=null and detail_label!=null and status_label!=null:
        var ready:bool=bool(model_root.get_meta(G15DetailV11.FLAG,false))
        detail_label.text="G15 V11C FINAL · Guerra electrónica · 6×6 · %d mallas nativas" % P06Models.inspect_meshes(model_root)
        status_label.text="G15 · %s · %s" % [str(Factions.FACTIONS[_faction]["name"]),"V11C · ocho colores de facción reforzados, blindaje cerrado" if ready else "acabado incompleto"]
        return
    if _role == "attack_heli":
        if model_root == null or detail_label == null or status_label == null:
            return
        # Report the VISIBLE sculpt stage. An installed but hidden V12 root
        # must never be described as active after the V11 comparison toggle.
        var current_stage: String="V1 · casco básico"
        if HeliV2.has_model(model_root) and _heli_v2_enabled:
            current_stage="V2 · cabina y casco"
        if HeliV6.has_model(model_root) and _heli_v2_enabled:
            current_stage="V6 · tren y motores"
        if HeliV7.has_model(model_root) and _heli_v2_enabled and _heli_v7_enabled:
            current_stage="V7 · identidad a 360p"
        if HeliV8.has_model(model_root) and _heli_v2_enabled and _heli_v8_enabled:
            current_stage="V8 · identidad a 320p"
        if HeliV10.has_model(model_root) and bool(model_root.get_meta(HeliV10.ENABLED,false)):
            current_stage="V10 · acabados ópticos"
        if HeliV11.has_model(model_root) and bool(model_root.get_meta(HeliV11.ENABLED,false)):
            current_stage="V11 · transmisión y lanzadores"
        if HeliV12.has_model(model_root) and bool(model_root.get_meta(HeliV12.ENABLED,false)):
            current_stage="V12 · morro y cañón articulado"
        var damage_text: String=""
        if HeliV13.has_model(model_root):
            damage_text=" · daño: %s" % HeliV13.STAGE_LABELS[HeliV13.stage(model_root)]
        detail_label.text="Helicóptero A05 · %s · %d mallas nativas · rotor y armas 3D%s" % [
            current_stage,P06Models.inspect_meshes(model_root),damage_text]
        status_label.text="%s · escultura %s cargada%s" % [
            str(Factions.FACTIONS[_faction]["name"]),current_stage,damage_text]
        return
    if _role == "mlrs":
        if model_root == null or detail_label == null or status_label == null:
            return
        var built: bool = G11Art.has_model(model_root)
        detail_label.text = "G11 Lanzador · 12 tubos · %d mallas 3D · %s" % [
            P06Models.inspect_meshes(model_root),
            "salva V8" if built and bool(model_root.get_meta(
                "tarvoka_g11_salvo_v8",false)) else (
                "escultura V7" if built and bool(model_root.get_meta(
                    "tarvoka_g11_atmosphere_v7",false)) else (
                "escultura V6" if built and bool(model_root.get_meta(
                    "tarvoka_g11_damage_v6",false)) else (
                "escultura V5" if built and bool(model_root.get_meta(
                    "tarvoka_g11_mechanics_v5",false)) else (
                "escultura V4" if built and bool(model_root.get_meta(
                    "tarvoka_g11_geometry_v4",false)) else (
                "acabado V3" if built and bool(model_root.get_meta(
                    "tarvoka_g11_surface_v3",false)) else (
                "acabado V2" if built and bool(model_root.get_meta(
                    "tarvoka_g11_finish_v2",false)) else (
                    "escultura V1" if built else "LOD provisional")))))))]
        if model_root!=null and G11Mobile.has_model(model_root):
            detail_label.text="G11 V24 · representación táctica LOD %d · 12 tubos · dos orugas" % _g11_preview_lod_v24
        elif built and bool(model_root.get_meta("tarvoka_g11_joint_finish_v23",false)):
            detail_label.text = detail_label.text.replace("salva V8","pasadores y retenes PBR V23")
        elif built and bool(model_root.get_meta("tarvoka_g11_suspension_joints_v22",false)):
            detail_label.text = detail_label.text.replace("salva V8","articulaciones reales V22")
        elif built and bool(model_root.get_meta("tarvoka_g11_shock_mount_finish_v21",false)):
            detail_label.text = detail_label.text.replace("salva V8","anclajes y muelles V21")
        elif built and bool(model_root.get_meta("tarvoka_g11_wheel_suspension_v20",false)):
            detail_label.text = detail_label.text.replace("salva V8","llantas y suspensión V20")
        elif built and bool(model_root.get_meta("tarvoka_g11_track_finish_v19",false)):
            detail_label.text = detail_label.text.replace("salva V8","acabado real de orugas V19")
        elif built and bool(model_root.get_meta("tarvoka_g11_track_clearance_v18",false)):
            detail_label.text = detail_label.text.replace("salva V8","orugas integradas V18")
        elif built and bool(model_root.get_meta("tarvoka_g11_surface_weather_v17",false)):
            detail_label.text = detail_label.text.replace("salva V8","acabados y pintura V17")
        elif built and bool(model_root.get_meta("tarvoka_g11_front_frame_v16",false)):
            detail_label.text = detail_label.text.replace("salva V8","acabados V16")
        elif built and bool(model_root.get_meta("tarvoka_g11_aft_pod_finish_v15",false)):
            detail_label.text = detail_label.text.replace("salva V8","bastidor y acabados V15")
        elif built and bool(model_root.get_meta("tarvoka_g11_mechanical_detail_v14",false)):
            detail_label.text = detail_label.text.replace("salva V8","hidráulicos V14")
        elif built and bool(model_root.get_meta("tarvoka_g11_tracks_faction_v13",false)):
            detail_label.text = detail_label.text.replace("salva V8","engranes y facción V13")
        elif built and bool(model_root.get_meta("tarvoka_g11_cab_chassis_v12",false)):
            detail_label.text = detail_label.text.replace("salva V8","cabina V12")
        elif built and bool(model_root.get_meta("tarvoka_g11_armor_finish_v11",false)):
            detail_label.text = detail_label.text.replace("salva V8","acabados V11")
        elif built and bool(model_root.get_meta("tarvoka_g11_cooldown_v10",false)):
            detail_label.text = detail_label.text.replace("salva V8","enfriamiento V10")
        elif built and bool(model_root.get_meta("tarvoka_g11_exhaust_v9",false)):
            detail_label.text = detail_label.text.replace("salva V8","estelas V9")
        status_label.text = "%s · %s · %s" % [
            str(Factions.FACTIONS[_faction]["name"]),
            G11Art.STAGES[G11Art.stage(model_root)],
            "modelo real cargado" if built else "sin modelo de estudio"]
        return
    if _role != "apc":
        super._update_details()
        return
    if _p06_fleet!=null and detail_label!=null and status_label!=null:
        detail_label.text="Bastión V9 · %d vehículos · %d/%d superficies visibles" % [
            _p06_fleet_count,_p06_fleet_active_surfaces,_p06_fleet_surfaces]
        var tier_name: String=(
            "automático" if _p06_fleet_quality<0 else
            ["cerca","media","lejos"][_p06_fleet_quality])
        var fps_text: String=("muestreando" if _p06_fleet_fps_sample<0
            else str(_p06_fleet_fps_sample))
        status_label.text="LOD %s · FPS del visor %s · carga %.1f ms · NO FPS APK" % [
            tier_name,fps_text,_p06_fleet_build_ms]
        return
    if model_root == null or detail_label == null or status_label == null:
        return
    var mesh_count: int = P06Models.inspect_meshes(model_root)
    var true_v5: bool = bool(model_root.get_meta(P06Details.FLAG,false))
    detail_label.text = "Bastión P06 · %d mallas 3D · 6 ruedas · %s" % [
        mesh_count,"V25 completo" if true_v5 and _p06_show_v5 else
        "V3 de comparación"]
    var faction_name: String = str(Factions.FACTIONS[_faction]["name"])
    status_label.text = "%s · %s · %s" % [
        faction_name,P06Stages[_stage_p06()],
        "acabado V25 cargado" if _p06_quality_verified else
        "ERROR: modelo final no cargado"]

# G15 visual-only rig: same shared native 3D viewport as all other units.
# No BattleSession ability is invoked by these previews.
func _g15_retire_tween() -> void:
    if _g15_tween!=null and _g15_tween.is_valid():
        _g15_tween.kill()
    _g15_tween=null

func _g16_retire_tween() -> void:
    if _g16_tween!=null and _g16_tween.is_valid():
        _g16_tween.kill()
    _g16_tween=null

func _g15_play(kind: String) -> void:
    if _role!="ew_mobile" or model_root==null or not G15EW.has_model(model_root):
        return
    if kind not in ["move","deploy","scan","jam","damage","idle"]:
        return
    _g15_retire_tween()
    var art:Node3D=model_root
    P06Models.restore_model_pose("ew_mobile",art)
    if kind=="idle":
        _sfx_preview_cancel()
        return
    _sfx_preview_begin(_role,kind,1.9 if kind in ["deploy","scan"] else 1.2)
    _g15_tick(0.0,art,kind)
    _g15_tween=art.create_tween()
    _g15_tween.tween_method(
        Callable(self,"_g15_tick").bind(art,kind),0.0,1.0,
        1.9 if kind in ["deploy","scan"] else 1.2)
    _g15_tween.tween_callback(Callable(self,"_g15_finish").bind(art))
    status_label.text="G15 · "+kind+" · demostración visual sin combate"

func _g15_tick(t: float,art: Node3D,kind: String) -> void:
    if is_instance_valid(art):
        P06Models.pose_model("ew_mobile",art,kind,t)
        if art==model_root and _role=="ew_mobile":
            _sfx_preview_tick(t)

func _g15_finish(art: Node3D) -> void:
    if is_instance_valid(art):
        P06Models.restore_model_pose("ew_mobile",art)

# Original shared Godot 3D Studio: G16 previews only, NEVER tactical resupply.
func _g16_play(kind: String) -> void:
    if _role!="logistics_mobile" or model_root==null or not G16Logistics.has_model(model_root):
        return
    if kind not in G16Logistics.VALID_POSES:
        return
    _g16_retire_tween()
    var art:Node3D=model_root
    P06Models.restore_model_pose("logistics_mobile",art)
    if kind=="idle":
        _sfx_preview_cancel()
        return
    _sfx_preview_begin(_role,kind,2.10 if kind in ["camp","unload","resupply"] else 1.30)
    P06Models.pose_model("logistics_mobile",art,kind,0.02)
    _g16_tween=art.create_tween()
    _g16_tween.tween_method(
        Callable(self,"_g16_tick").bind(art,kind),0.02,0.98,
        2.10 if kind in ["camp","unload","resupply"] else 1.30)
    _g16_tween.tween_callback(Callable(self,"_g16_done").bind(art,kind))
    status_label.text="G16 V6 · "+kind+" · simulación 3D de suministros, sin aplicar recursos"

func _g16_tick(t:float,art:Node3D,kind:String)->void:
    if is_instance_valid(art):
        P06Models.pose_model("logistics_mobile",art,kind,t)
        if art==model_root and _role=="logistics_mobile":
            _sfx_preview_tick(t)

func _g16_done(art:Node3D,kind:String)->void:
    if not is_instance_valid(art):
        return
    if art==model_root and _role=="logistics_mobile":
        _sfx_preview_tick(1.0)
    # The deployed hose/crane used to disappear after 2.1 seconds, making
    # 360-degree visual review impossible. Keep service and unload poses
    # fully open until the actual Stop/Pack action is requested.
    if kind in ["deploy","camp","resupply","unload"]:
        P06Models.pose_model("logistics_mobile",art,kind,1.0)
    else:
        P06Models.restore_model_pose("logistics_mobile",art)


# V4 native physical wreck sequence: the exact rig shown in the same
# unified Godot Studio moves torn armor fragments and exhaust plumes.
# Never touches HP or writes tactical economy data.
func _g16_v4_destroy() -> void:
    if _role!="logistics_mobile" or model_root==null or not G16SculptV4.has_model(model_root):
        return
    _g16_retire_tween()
    var art:Node3D=model_root
    P06Models.restore_model_pose("logistics_mobile",art)
    G16ExteriorV2.show_finish(art,true)
    G16MechanicsV3.show_finish(art,true)
    G16SculptV4.show_finish(art,true)
    if G16MaterialsV5.has_model(art):
        G16MaterialsV5.show_finish(art,true)
        G16MaterialsV5.set_damage(art,0)
    else:
        G16SculptV4.set_damage(art,0)
    _sfx_preview_begin(_role,"destroy",2.80)
    if G16MaterialsV5.has_model(art):
        _sfx_preview_bind_fire(G16MaterialsV5.FLAMES,0.80)
    _g16_tween=art.create_tween()
    _g16_tween.tween_method(Callable(self,"_g16_v4_tick").bind(art),
        0.0,1.0,2.80)
    _g16_tween.tween_callback(Callable(self,"_g16_v4_done").bind(art))
    status_label.text="G16 V4 · destrucción física 3D en curso · simulación visual"

func _g16_v4_tick(t:float,art:Node3D)->void:
    if is_instance_valid(art) and G16SculptV4.has_model(art):
        if G16MaterialsV5.has_model(art):
            G16MaterialsV5.pose_wreck(art,t)
        else:
            G16SculptV4.pose_wreck(art,t)
        # Existing closed cab stays at every stage; shake the whole model.
        art.rotation_degrees.z=sin(t*TAU*6.0)*1.2*(1.0-t)
        if art==model_root and _role=="logistics_mobile":
            _sfx_preview_tick(t)

func _g16_v4_done(art:Node3D)->void:
    if art==model_root and _role=="logistics_mobile":
        _sfx_preview_clear_fire()
    if not is_instance_valid(art):
        return
    art.rotation_degrees.z=0
    if G16MaterialsV5.has_model(art):
        G16MaterialsV5.pose_wreck(art,1.0)
    else:
        G16SculptV4.pose_wreck(art,1.0)
    status_label.text="G16 V5 · destrucción 4/4 finalizada; Reparar restaura el modelo"

# A08 controls use the original viewport, unit picker and lifecycle.
func _a08_stop() -> void:
    if _a08_tween!=null:
        _a08_tween.kill()
        _a08_tween=null
    if _role=="bomber" and A08PreviewArt.has_model(model_root):
        A08PreviewArt.pose(model_root,"idle",0.0,A08PreviewArt.stage(model_root))

# Historical review keys remain available for controlled QA; normal entry uses the certified production composition.
func _a08_review_key(key:String) -> bool:
    return key.strip_edges().to_lower() in ["revision-estructural","revision-cabina","revision-motores","revision-paneles","revision-alas","revision-ventral","revision-rejillas","revision-refuerzos","revision-piel","revision-dorsal","revision-satinado"]

func _a08_set_review(enabled:bool) -> bool:
    return _a08_set_review_mode("structural" if enabled else "standard")

func _a08_set_review_mode(mode:String) -> bool:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or mode not in ["standard","structural","cockpit","exhaust","neutral","wing","ventral","relief","aft","skin","dorsal","satin"]:
        return false
    _a08_production_requested=false
    if mode!="satin":
        _a08_profile_requested=false
        _a08_sculpt_requested=false
        _a08_machined_requested=false
        _a08_integral_requested=false
        _a08_integral_dorsal_requested=false
        _a08_integral_latches_requested=false
        _a08_coated_requested=false
    _a08_review_requested=mode!="standard"
    _a08_cockpit_requested=mode in ["cockpit","exhaust","neutral","wing","ventral","relief","aft","skin","dorsal","satin"]
    _a08_exhaust_requested=mode in ["exhaust","neutral","wing","ventral","relief","aft","skin","dorsal","satin"]
    _a08_neutral_requested=mode in ["neutral","wing","ventral","relief","aft","skin","dorsal","satin"]
    _a08_wing_requested=mode in ["wing","ventral","relief","aft","skin","dorsal","satin"]
    _a08_ventral_requested=mode in ["ventral","relief","aft","skin","dorsal","satin"]
    _a08_ventral_level_requested=["ventral","relief","aft","skin","dorsal","satin"].find(mode)+1
    _a08_rebuild(_a08_lod,A08PreviewArt.stage(model_root))
    return (_a08_review_requested==(mode!="standard") and _a08_cockpit_requested==(mode in ["cockpit","exhaust","neutral","wing","ventral","relief","aft","skin","dorsal","satin"])
        and _a08_exhaust_requested==(mode in ["exhaust","neutral","wing","ventral","relief","aft","skin","dorsal","satin"])
        and _a08_neutral_requested==(mode in ["neutral","wing","ventral","relief","aft","skin","dorsal","satin"])
        and _a08_wing_requested==(mode in ["wing","ventral","relief","aft","skin","dorsal","satin"])
        and _a08_ventral_requested==(mode in ["ventral","relief","aft","skin","dorsal","satin"])
        and _a08_ventral_level_requested==["ventral","relief","aft","skin","dorsal","satin"].find(mode)+1
        and model_root.has_meta(A08ReviewFinish.STRUCTURE_FLAG)==(mode!="standard" and _a08_lod==13)
        and model_root.has_meta(A08ReviewFinish.COCKPIT_FLAG)==((mode in ["cockpit","exhaust","neutral","wing","ventral","relief","aft","skin","dorsal","satin"]) and _a08_lod==13)
        and model_root.has_meta(A08ExhaustReview.FLAG)==((mode in ["exhaust","neutral","wing","ventral","relief","aft","skin","dorsal","satin"]) and _a08_lod==13)
        and model_root.has_meta(A08NeutralReview.FLAG)==((mode in ["neutral","wing","ventral","relief","aft","skin","dorsal","satin"]) and _a08_lod==13)
        and model_root.has_meta(A08SeatedWingReview.FLAG)==((mode in ["wing","ventral","relief","aft","skin","dorsal","satin"]) and _a08_lod==13)
        and model_root.has_meta(A08WingReview.FLAG)==((mode in ["wing","ventral","relief","aft","skin","dorsal","satin"]) and _a08_lod==13)
        and model_root.has_meta(A08VentralReview.FLAG)==((mode in ["ventral","relief","aft","skin","dorsal","satin"]) and _a08_lod==13)
        and A08VentralStack.level(model_root)==(_a08_ventral_level_requested if _a08_lod==13 else 0))

# Native opt-in uses the same actual actor-rebuild path as the browser key.
# Low LODs retain the request but must never contain the experimental mesh.
func _a08_profile_key(key:String)->bool:
    return key.strip_edges().to_lower()=="refinado"

func _a08_set_profile_review(enabled:bool)->bool:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or _a08_ventral_level_requested!=6 or _a08_sculpt_requested or _a08_machined_requested or _a08_integral_requested or _a08_integral_dorsal_requested or _a08_integral_latches_requested or _a08_coated_requested:
        return false
    if _a08_profile_requested==enabled:
        return model_root.has_meta(A08RoundedProfile.BANK)==(enabled and _a08_lod==13)
    _a08_profile_requested=enabled
    _a08_rebuild(_a08_lod,A08PreviewArt.stage(model_root))
    return _a08_profile_requested==enabled and model_root.has_meta(A08RoundedProfile.BANK)==(enabled and _a08_lod==13)

# Separate non-published comparison of all three certified geometry changes.
func _a08_sculpt_key(key:String)->bool:
    return key.strip_edges().to_lower()=="escultura"

func _a08_set_sculpt_review(enabled:bool)->bool:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or _a08_ventral_level_requested!=6 or _a08_profile_requested or _a08_machined_requested or _a08_integral_requested or _a08_integral_dorsal_requested or _a08_integral_latches_requested or _a08_coated_requested:
        return false
    if _a08_sculpt_requested==enabled:
        return model_root.has_meta(A08CombinedSculpt.BANK)==(enabled and _a08_lod==13)
    _a08_sculpt_requested=enabled
    _a08_rebuild(_a08_lod,A08PreviewArt.stage(model_root))
    return _a08_sculpt_requested==enabled and model_root.has_meta(A08CombinedSculpt.BANK)==(enabled and _a08_lod==13)

func _a08_machined_key(key:String)->bool:
    return key.strip_edges().to_lower()=="mecanizado"

func _a08_set_machined_review(enabled:bool)->bool:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or _a08_ventral_level_requested!=6 or _a08_profile_requested or _a08_sculpt_requested or _a08_integral_requested or _a08_integral_dorsal_requested or _a08_integral_latches_requested or _a08_coated_requested:
        return false
    if _a08_machined_requested==enabled:
        return model_root.has_meta(A08MachinedAirframe.BANK)==(enabled and _a08_lod==13)
    _a08_machined_requested=enabled
    _a08_rebuild(_a08_lod,A08PreviewArt.stage(model_root))
    return _a08_machined_requested==enabled and model_root.has_meta(A08MachinedAirframe.BANK)==(enabled and _a08_lod==13)

func _a08_integral_key(key:String)->bool:
    return key.strip_edges().to_lower()=="integral"

func _a08_set_integral_review(enabled:bool)->bool:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or _a08_ventral_level_requested!=6 or _a08_profile_requested or _a08_sculpt_requested or _a08_machined_requested or _a08_integral_dorsal_requested or _a08_integral_latches_requested or _a08_coated_requested:
        return false
    if _a08_integral_requested==enabled:
        return model_root.has_meta(A08IntegralAirframe.BANK)==(enabled and _a08_lod==13)
    _a08_integral_requested=enabled
    _a08_rebuild(_a08_lod,A08PreviewArt.stage(model_root))
    return _a08_integral_requested==enabled and model_root.has_meta(A08IntegralAirframe.BANK)==(enabled and _a08_lod==13)

func _a08_integral_dorsal_key(key:String)->bool:
    return key.strip_edges().to_lower()=="integral-dorsal"

func _a08_set_integral_dorsal_review(enabled:bool)->bool:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or _a08_ventral_level_requested!=6 or _a08_profile_requested or _a08_sculpt_requested or _a08_machined_requested or _a08_integral_requested or _a08_integral_latches_requested or _a08_coated_requested:
        return false
    if _a08_integral_dorsal_requested==enabled:
        return model_root.has_meta(A08IntegralDorsal.BANK)==(enabled and _a08_lod==13)
    _a08_integral_dorsal_requested=enabled
    _a08_rebuild(_a08_lod,A08PreviewArt.stage(model_root))
    return _a08_integral_dorsal_requested==enabled and model_root.has_meta(A08IntegralDorsal.BANK)==(enabled and _a08_lod==13)

func _a08_integral_latches_key(key:String)->bool:
    return key.strip_edges().to_lower()=="integral-latches"

func _a08_set_integral_latches_review(enabled:bool)->bool:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or _a08_ventral_level_requested!=6 or _a08_profile_requested or _a08_sculpt_requested or _a08_machined_requested or _a08_integral_requested or _a08_integral_dorsal_requested or _a08_coated_requested:
        return false
    if _a08_integral_latches_requested==enabled:
        return model_root.has_meta(A08IntegralLatches.BANK)==(enabled and _a08_lod==13)
    _a08_integral_latches_requested=enabled
    _a08_rebuild(_a08_lod,A08PreviewArt.stage(model_root))
    return _a08_integral_latches_requested==enabled and model_root.has_meta(A08IntegralLatches.BANK)==(enabled and _a08_lod==13)

func _a08_coated_key(key:String)->bool:
    return key.strip_edges().to_lower()=="integral-coated"

func _a08_set_coated_review(enabled:bool)->bool:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or _a08_ventral_level_requested!=6 or _a08_profile_requested or _a08_sculpt_requested or _a08_machined_requested or _a08_integral_requested or _a08_integral_dorsal_requested or _a08_integral_latches_requested:
        return false
    if _a08_coated_requested==enabled:
        return model_root.has_meta(A08CoatedAirframe.BANK)==(enabled and _a08_lod==13)
    _a08_coated_requested=enabled
    _a08_rebuild(_a08_lod,A08PreviewArt.stage(model_root))
    return _a08_coated_requested==enabled and model_root.has_meta(A08CoatedAirframe.BANK)==(enabled and _a08_lod==13)

func _a08_set_production()->bool:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root):return false
    _a08_review_requested=false
    _a08_cockpit_requested=false
    _a08_exhaust_requested=false
    _a08_neutral_requested=false
    _a08_wing_requested=false
    _a08_ventral_requested=false
    _a08_ventral_level_requested=0
    _a08_profile_requested=false
    _a08_sculpt_requested=false
    _a08_machined_requested=false
    _a08_integral_requested=false
    _a08_integral_dorsal_requested=false
    _a08_integral_latches_requested=false
    _a08_coated_requested=false
    _a08_production_requested=true
    _a08_rebuild(_a08_lod,A08PreviewArt.stage(model_root))
    return A08Production.valid(model_root)

func _a08_rebuild(lod: int,stage: int) -> void:
    if _role!="bomber" or lod not in [6,8,13]:
        return
    _a08_stop()
    var replacement:Node3D
    if _a08_production_requested:
        replacement=P06Models.build("bomber",_faction,true,lod)
        if not A08Production.valid(replacement):
            if is_instance_valid(replacement):replacement.free()
            push_error("A08 production build failed; retaining previous actor")
            return
    elif _a08_review_requested and lod==13:
        replacement=A08PreviewArt.build(_faction,lod,true,true,true,true,true,true,true,true,true,_a08_cockpit_requested,_a08_exhaust_requested,_a08_neutral_requested,_a08_wing_requested,_a08_wing_requested)
        var ventral_ok:bool=not _a08_ventral_requested or A08VentralStack.set_level(replacement,_a08_ventral_level_requested)
        if (not ventral_ok or not A08PreviewArt.has_model(replacement) or not replacement.has_meta(A08ReviewFinish.STRUCTURE_FLAG)
                or (_a08_cockpit_requested and not replacement.has_meta(A08ReviewFinish.COCKPIT_FLAG))
                or (_a08_exhaust_requested and not replacement.has_meta(A08ExhaustReview.FLAG))
                or (_a08_neutral_requested and not replacement.has_meta(A08NeutralReview.FLAG))
                or (_a08_wing_requested and (not replacement.has_meta(A08SeatedWingReview.FLAG) or not replacement.has_meta(A08WingReview.FLAG)))):
            if is_instance_valid(replacement): replacement.free()
            _a08_review_requested=false
            _a08_cockpit_requested=false
            _a08_exhaust_requested=false
            _a08_neutral_requested=false
            _a08_wing_requested=false
            _a08_ventral_requested=false
            _a08_ventral_level_requested=0
            _a08_profile_requested=false
            _a08_sculpt_requested=false
            _a08_machined_requested=false
            _a08_integral_requested=false
            _a08_integral_dorsal_requested=false
            _a08_integral_latches_requested=false
            _a08_coated_requested=false
            push_error("A08 optional candidate failed; restoring published default")
            replacement=A08PreviewArt.build(_faction,lod)
    else:
        replacement=A08PreviewArt.build(_faction,lod)
    if not A08PreviewArt.has_model(replacement):
        return
    if _a08_coated_requested and lod==13:
        if _a08_ventral_level_requested!=6 or not A08CoatedAirframe.apply(replacement):
            _a08_coated_requested=false
            push_error("A08 coated airframe rejected; retaining certified satin")
            if not A08CoatedAirframe.clean(replacement):
                replacement.free()
                replacement=A08PreviewArt.build(_faction,lod,true,true,true,true,true,true,true,true,true,_a08_cockpit_requested,_a08_exhaust_requested,_a08_neutral_requested,_a08_wing_requested,_a08_wing_requested)
                if not A08PreviewArt.has_model(replacement) or not A08VentralStack.set_level(replacement,6):
                    if is_instance_valid(replacement):replacement.free()
                    return
    if _a08_integral_latches_requested and lod==13:
        if _a08_ventral_level_requested!=6 or not A08IntegralLatches.apply(replacement):
            _a08_integral_latches_requested=false
            push_error("A08 integral latches rejected; retaining certified satin")
            if not A08IntegralLatches.clean(replacement):
                replacement.free()
                replacement=A08PreviewArt.build(_faction,lod,true,true,true,true,true,true,true,true,true,_a08_cockpit_requested,_a08_exhaust_requested,_a08_neutral_requested,_a08_wing_requested,_a08_wing_requested)
                if not A08PreviewArt.has_model(replacement) or not A08VentralStack.set_level(replacement,6):
                    if is_instance_valid(replacement):replacement.free()
                    return
    if _a08_integral_dorsal_requested and lod==13:
        if _a08_ventral_level_requested!=6 or not A08IntegralDorsal.apply(replacement):
            _a08_integral_dorsal_requested=false
            push_error("A08 integral dorsal rejected; retaining certified satin")
            if not A08IntegralDorsal.clean(replacement):
                replacement.free()
                replacement=A08PreviewArt.build(_faction,lod,true,true,true,true,true,true,true,true,true,_a08_cockpit_requested,_a08_exhaust_requested,_a08_neutral_requested,_a08_wing_requested,_a08_wing_requested)
                if not A08PreviewArt.has_model(replacement) or not A08VentralStack.set_level(replacement,6):
                    if is_instance_valid(replacement):replacement.free()
                    return
    if _a08_integral_requested and lod==13:
        if _a08_ventral_level_requested!=6 or not A08IntegralAirframe.apply(replacement):
            _a08_integral_requested=false
            push_error("A08 integral airframe rejected; retaining certified satin")
            if not A08IntegralAirframe.clean(replacement):
                replacement.free()
                replacement=A08PreviewArt.build(_faction,lod,true,true,true,true,true,true,true,true,true,_a08_cockpit_requested,_a08_exhaust_requested,_a08_neutral_requested,_a08_wing_requested,_a08_wing_requested)
                if not A08PreviewArt.has_model(replacement) or not A08VentralStack.set_level(replacement,6):
                    if is_instance_valid(replacement):replacement.free()
                    return
    if _a08_machined_requested and lod==13:
        if _a08_ventral_level_requested!=6 or not A08MachinedAirframe.apply(replacement):
            _a08_machined_requested=false
            push_error("A08 machined airframe rejected; retaining certified satin")
            if not A08MachinedAirframe.clean(replacement):
                replacement.free()
                replacement=A08PreviewArt.build(_faction,lod,true,true,true,true,true,true,true,true,true,_a08_cockpit_requested,_a08_exhaust_requested,_a08_neutral_requested,_a08_wing_requested,_a08_wing_requested)
                if not A08PreviewArt.has_model(replacement) or not A08VentralStack.set_level(replacement,6):
                    if is_instance_valid(replacement):replacement.free()
                    return
    if _a08_sculpt_requested and lod==13:
        if _a08_ventral_level_requested!=6 or not A08CombinedSculpt.apply(replacement):
            _a08_sculpt_requested=false
            push_error("A08 combined sculpt rejected; retaining certified satin")
            if not A08CombinedSculpt.clean(replacement):
                replacement.free()
                replacement=A08PreviewArt.build(_faction,lod,true,true,true,true,true,true,true,true,true,_a08_cockpit_requested,_a08_exhaust_requested,_a08_neutral_requested,_a08_wing_requested,_a08_wing_requested)
                if not A08PreviewArt.has_model(replacement) or not A08VentralStack.set_level(replacement,6):
                    if is_instance_valid(replacement):replacement.free()
                    return
    if _a08_profile_requested and lod==13:
        if _a08_ventral_level_requested!=6 or not A08RoundedProfile.apply(replacement):
            _a08_profile_requested=false
            push_error("A08 rounded profile opt-in rejected; preserving original satin candidate")
    if model_root!=null:
        preview.remove_child(model_root)
        model_root.queue_free()
    model_root=replacement
    _a08_lod=lod
    _a08_web_entry_report.call_deferred()
    _a08_stop_spin()
    preview.add_child(model_root)
    model_root.rotation_degrees.y=_yaw
    A08PreviewArt.pose(model_root,"idle",0.0,stage)
    _sync_p06_controls()
    _update_camera()
    _update_details()

func _a08_play(kind: String) -> void:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or kind not in ["move","attack","impact","destroy"]:
        return
    _a08_stop()
    if _a08_focus=="engines":
        _a08_look("rear")
    var art: Node3D=model_root
    var stage: int=A08PreviewArt.stage(art)
    if stage==4 and kind!="destroy":
        return
    _sfx_preview_begin(_role,kind,1.35 if kind=="destroy" else 0.9)
    _a08_tween=create_tween()
    _a08_tween.tween_method(Callable(self,"_a08_tick").bind(art,kind,stage),0.0,1.0,1.35 if kind=="destroy" else 0.9)
    _a08_tween.tween_callback(Callable(self,"_a08_done").bind(art))

func _a08_tick(t: float,art: Node3D,kind: String,stage: int) -> void:
    if _role=="bomber" and is_instance_valid(art) and art==model_root:
        A08PreviewArt.pose(art,kind,t,stage)
        _sfx_preview_tick(t)
        if kind=="attack" and _a08_last_action=="a08_attack":
            var door:=art.get_node_or_null("Airframe/Bay/Door_1") as Node3D
            if door!=null:
                _a08_action_peak=maxf(_a08_action_peak,absf(door.rotation.z))

func _a08_done(art: Node3D) -> void:
    _a08_tween=null
    if _role=="bomber" and is_instance_valid(art) and art==model_root:
        A08PreviewArt.pose(art,"idle",0.0,A08PreviewArt.stage(art))
        _update_details()

func _a08_stop_spin() -> void:
    if _a08_spin!=null:
        _a08_spin.kill()
    _a08_spin=null

func _a08_release_camera() -> void:
    _a08_stop_spin()
    if is_instance_valid(_a08_fill):
        _a08_fill.hide()
    if _a08_camera_owned and is_instance_valid(camera):
        camera.global_transform=_a08_saved_camera
        camera.near=_a08_saved_clip.x
        camera.far=_a08_saved_clip.y
    _a08_camera_owned=false
    _a08_focus="general"

func _a08_look(focus: String) -> void:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or focus not in ["general","front","rear","left","right","top","bottom","engines"]:
        return
    if focus=="engines":
        if _a08_neutral_requested or not _a08_exhaust_requested or not model_root.has_meta(A08ExhaustReview.FLAG) or A08PreviewArt.stage(model_root)!=0:
            return
        _a08_stop()
    _a08_stop_spin()
    _a08_focus=focus
    _yaw=-32.0 if focus=="general" else 0.0
    _zoom=1.0
    model_root.rotation_degrees.y=_yaw
    _a08_camera_update()
    _a08_web_entry_report.call_deferred()

# Focus only on the two existing nacelle assemblies; all geometry remains
# visible, and the full-model camera is restored before actions/tactical LOD.
func _a08_engine_bounds() -> Rect2:
    var inverse:Transform3D=camera.global_transform.affine_inverse()
    var low:=Vector2(INF,INF)
    var high:=Vector2(-INF,-INF)
    for side in [-1,1]:
        var engine:=model_root.get_node_or_null("Airframe/Nacelle_%d"%side) as Node3D
        if engine==null:return Rect2()
        for name in ["RecessedExhaust","V1101_ExhaustLiner","ReviewExhaustHub","ReviewExhaustSegments"]:
            var part:=engine.get_node_or_null(name) as MeshInstance3D
            if part==null or part.mesh==null or not part.is_visible_in_tree():return Rect2()
            var xf:Transform3D=inverse*part.global_transform
            var bounds:AABB=part.get_aabb()
            for corner in range(8):
                var point:Vector3=xf*bounds.get_endpoint(corner)
                low.x=minf(low.x,point.x)
                low.y=minf(low.y,point.y)
                high.x=maxf(high.x,point.x)
                high.y=maxf(high.y,point.y)
    return Rect2(low,high-low)

func _a08_camera_update(conservative: bool=false) -> void:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or not is_instance_valid(camera) or not is_instance_valid(preview):
        return
    if not _a08_camera_owned:
        _a08_saved_camera=camera.global_transform
        _a08_saved_clip=Vector2(camera.near,camera.far)
        _a08_camera_owned=true
    # Orthographic inspection only: narrow depth range to avoid depth-buffer
    # ambiguity between close, seated surfaces. Preserve shared camera on exit.
    camera.near=A08_REVIEW_NEAR
    camera.far=A08_REVIEW_FAR
    if _a08_focus=="engines" and (conservative or _a08_neutral_requested or not _a08_exhaust_requested or not model_root.has_meta(A08ExhaustReview.FLAG) or A08PreviewArt.stage(model_root)!=0):
        _a08_focus="rear"
        _yaw=0.0
        _zoom=1.0
        model_root.rotation_degrees.y=0.0
    var target: Vector3=model_root.global_position
    var offset:=Vector3(5.3,4.2,-6.3)
    var up:=Vector3.UP
    match _a08_focus:
        "front": offset=Vector3(0,0,-7)
        "rear": offset=Vector3(0,0,7)
        "engines": offset=model_root.global_transform.basis.z.normalized()*7.0
        "left": offset=Vector3(-7,0,0)
        "right": offset=Vector3(7,0,0)
        "top":
            offset=Vector3(0,7,0)
            up=Vector3.FORWARD
        "bottom":
            offset=Vector3(0,-7,0)
            up=Vector3.BACK
    camera.global_position=target+offset
    camera.look_at(target,up)
    # Reuse the pure projection helper: it reads any active visible mesh,
    # not A07 metadata, and never changes the fighter's camera state.
    var bounds: Rect2=_a08_engine_bounds() if _a08_focus=="engines" else _fighter_projected_bounds()
    if _a08_focus=="engines" and not bounds.has_area():
        _a08_focus="rear"
        _a08_camera_update()
        return
    var aspect: float=maxf(0.15,float(preview.size.x)/maxf(1.0,float(preview.size.y)))
    var height: float=5.7
    if conservative or (_a08_spin!=null and _a08_spin.is_running()):
        var radius: float=0.0
        for node in model_root.find_children("*","MeshInstance3D",true,false):
            var part:=node as MeshInstance3D
            if part==null or not part.is_visible_in_tree() or part.mesh==null:
                continue
            for corner in range(8):
                radius=maxf(radius,(part.global_transform*part.get_aabb().get_endpoint(corner)).distance_to(target))
        height=maxf(2.0*radius/0.78,2.0*radius/(0.82*aspect))
    elif bounds.has_area():
        var center: Vector2=bounds.get_center()
        camera.global_position+=camera.global_transform.basis.x*center.x+camera.global_transform.basis.y*center.y
        height=maxf(bounds.size.y/0.78,bounds.size.x/(0.82*aspect))
    camera.size=maxf(0.8,height*(aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else 1.0)/maxf(0.65,1.0 if _a08_focus=="engines" else _zoom))
    if _a08_focus=="bottom":
        if not is_instance_valid(_a08_fill):
            _a08_fill=DirectionalLight3D.new()
            _a08_fill.name="A08_VentralInspectionFill"
            _a08_fill.light_energy=0.65
            _a08_fill.rotation_degrees=Vector3(65,25,0)
            preview.add_child(_a08_fill)
        _a08_fill.show()
    elif is_instance_valid(_a08_fill):
        _a08_fill.hide()

func _a08_spin_start() -> void:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root):
        return
    _a08_stop_spin()
    _a08_focus="general"
    _zoom=1.0
    _a08_camera_update(true)
    var art: Node3D=model_root
    _a08_spin=create_tween()
    _a08_spin.tween_method(Callable(self,"_a08_spin_tick").bind(art),_yaw,_yaw+360.0,5.0)
    _a08_spin.tween_callback(Callable(self,"_a08_spin_done").bind(art))

func _a08_spin_tick(yaw: float,art: Node3D) -> void:
    if _role=="bomber" and is_instance_valid(art) and art==model_root:
        _yaw=fposmod(yaw,360.0)
        art.rotation_degrees.y=_yaw

func _a08_spin_done(art: Node3D) -> void:
    _a08_spin=null
    if _role=="bomber" and is_instance_valid(art) and art==model_root:
        _a08_camera_update()

# Runtime receipt from the actual shared native viewport, not HTML claims.
# Read actual inspection hardware, not just the actor's review flag.
# This evidence is read-only and uses the six existing native mesh instances.
# Project the actual vertices of each fitting through the same native camera.
# The browser consumes only normalized coordinates, never a new render rig.
func _a08_fitting_screen_rect(part:MeshInstance3D,vertices:PackedVector3Array)->Array[float]:
    if not is_instance_valid(model_holder) or not is_instance_valid(preview) or not is_instance_valid(camera) or preview.size.x<=0 or preview.size.y<=0 or vertices.is_empty():
        return []
    var holder:Array[float]=_guard_control_full_rect(model_holder)
    if holder.size()!=4:return []
    var low:=Vector2(INF,INF)
    var high:=Vector2(-INF,-INF)
    for vertex in vertices:
        var world:Vector3=part.global_transform*vertex
        if camera.is_position_behind(world):return []
        var pixel:Vector2=camera.unproject_position(world)/Vector2(preview.size)
        low=low.min(pixel)
        high=high.max(pixel)
    var origin:=Vector2(holder[0],holder[1])
    var extent:=Vector2(holder[2],holder[3])-origin
    var first:Vector2=origin+low*extent
    var last:Vector2=origin+high*extent
    return [first.x,first.y,last.x,last.y]

func _a08_wing_fitting_evidence()->Dictionary:
    if _role!="bomber" or not is_instance_valid(model_root) or int(model_root.get_meta("a08_lod",0))!=13 or not model_root.has_meta(A08WingReview.FLAG) or not model_root.has_meta(A08SeatedWingReview.FLAG):
        return {}
    var parts:Array[Dictionary]=[]
    var materials:Dictionary={}
    var atlases:Dictionary={}
    var visible_count:int=0
    var triangles:int=0
    for side in [-1,1]:
        for names in [["LeadingEdgeArmor","ReviewLeadingJoint"],["DorsalShoulder","ReviewShoulderService"],["OuterWing","ReviewOuterService"]]:
            var path:String="Airframe/Wing_%d/%s/%s"%[side,names[0],names[1]]
            var part:=model_root.get_node_or_null(NodePath(path)) as MeshInstance3D
            if part==null or not part.mesh is ArrayMesh or part.mesh.get_surface_count()!=1 or part.mesh.get_faces().size()!=84:
                return {}
            var support:=part.get_parent() as MeshInstance3D
            var mat:=part.material_override as StandardMaterial3D
            if support==null or support.name!=StringName(names[0]) or str(part.get_meta("a08_wing_join_support",""))!=str(support.name) or mat==null:
                return {}
            if mat.albedo_texture==null or mat.roughness_texture==null or mat.albedo_texture!=A08WingReview._plate_atlas(false) or mat.roughness_texture!=A08WingReview._plate_atlas(true):
                return {}
            var arrays:Array=part.mesh.surface_get_arrays(0)
            var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
            if vertices.is_empty() or uv.size()!=vertices.size():
                return {}
            var visible:bool=part.is_visible_in_tree()
            var opaque:bool=mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a>=0.999
            if not opaque or not part.visible or visible!=support.is_visible_in_tree() or mat.texture_repeat or mat.texture_filter!=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
                return {}
            materials[mat.get_instance_id()]=true
            atlases[mat.albedo_texture.get_instance_id()]=true
            atlases[mat.roughness_texture.get_instance_id()]=true
            triangles+=28
            if visible:visible_count+=1
            parts.append({"path":path,"triangles":28,"vertices":vertices.size(),"uv_count":uv.size(),"visible":visible,"support_visible":support.is_visible_in_tree(),"opaque":opaque,
                "albedo_size":[mat.albedo_texture.get_width(),mat.albedo_texture.get_height()],"roughness_size":[mat.roughness_texture.get_width(),mat.roughness_texture.get_height()],
                "screen_rect":_a08_fitting_screen_rect(part,vertices) if visible else []})
    if parts.size()!=6 or materials.size()!=2 or atlases.size()!=2:
        return {}
    return {"parts":parts,"triangles":triangles,"visible_count":visible_count,"materials":materials.size(),"atlases":atlases.size(),"holder":_guard_control_full_rect(model_holder)}

func _a08_ventral_fitting_evidence()->Dictionary:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or not model_root.has_meta(A08VentralReview.FLAG):
        return {}
    var parts:=A08VentralReview.parts(model_root)
    if parts.size()!=4:return {}
    var rows:Array[Dictionary]=[]
    var material:StandardMaterial3D=null
    var shared:=model_root.get_node_or_null("Airframe/Wing_-1/DorsalShoulder/ReviewShoulderService") as MeshInstance3D
    if shared==null:return {}
    for part in parts:
        var support:=part.get_parent() as MeshInstance3D
        var mat:=part.material_override as StandardMaterial3D
        if support==null or str(support.name)!="Fuselage" or mat==null or mat!=shared.material_override or part.mesh==null or part.mesh.get_faces().size()!=96 or part.mesh.get_surface_count()!=1:return {}
        if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_texture!=A08WingReview._plate_atlas(false) or mat.roughness_texture!=A08WingReview._plate_atlas(true):return {}
        if material!=null and material!=mat:return {}
        material=mat
        var arrays:Array=part.mesh.surface_get_arrays(0)
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
        if uv.size()!=vertices.size() or not part.visible or part.is_visible_in_tree()!=support.is_visible_in_tree():return {}
        rows.append({"path":str(model_root.get_path_to(part)),"triangles":32,"uv_count":uv.size(),"visible":part.is_visible_in_tree(),"screen_rect":_a08_fitting_screen_rect(part,vertices) if part.is_visible_in_tree() else []})
    return {"parts":rows,"triangles":128,"materials":1,"new_materials":0,"new_textures":0,"holder":_guard_control_full_rect(model_holder)}

func _a08_stack_evidence()->Dictionary:
    var active:int=A08VentralStack.level(model_root)
    if active<0:return {}
    var groups:Array[Dictionary]=[]
    var material:Material=null
    var plates:=A08VentralReview.parts(model_root)
    if not plates.is_empty():material=plates[0].material_override
    for parts in [A08ReliefReview.parts(model_root),A08AftReview.parts(model_root)]:
        var rows:Array[Dictionary]=[]
        for part in parts:
            if part.mesh==null or part.material_override!=material or part.mesh.get_surface_count()!=1:return {}
            var arrays:Array=part.mesh.surface_get_arrays(0)
            var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
            if uv.size()!=vertices.size():return {}
            rows.append({"path":str(model_root.get_path_to(part)),"triangles":int(part.mesh.get_faces().size()/3.0),"visible":part.is_visible_in_tree(),"uv_count":uv.size(),"screen_rect":_a08_fitting_screen_rect(part,vertices) if part.is_visible_in_tree() else []})
        groups.append({"parts":rows})
    var result:Dictionary={"requested":_a08_ventral_level_requested,"active":active,"relief":groups[0]["parts"],"aft":groups[1]["parts"],"holder":_guard_control_full_rect(model_holder)}
    if _a08_ventral_level_requested>=4:
        result["skin"]={"active":active>=4,"mesh_delta":0,"triangle_delta":0,"materials":0,"textures":0}
        if active>=4:
            var hull:=model_root.get_node_or_null("Airframe/Fuselage") as MeshInstance3D
            var mat:=hull.material_override as StandardMaterial3D if hull!=null else null
            if mat==null or mat.albedo_texture!=A08SkinReview.texture(false) or mat.roughness_texture!=A08SkinReview.texture(true):return {}
            result["skin"]["materials"]=1
            result["skin"]["textures"]=2
            result["skin"]["size"]=[mat.albedo_texture.get_width(),mat.albedo_texture.get_height()]
            result["skin"]["path"]=str(model_root.get_path_to(hull))
            result["skin"]["screen_rect"]=_a08_fitting_screen_rect(hull,hull.mesh.get_faces())
    if _a08_ventral_level_requested>=5:
        var dorsal_rows:Array[Dictionary]=[]
        for part in A08DorsalReview.parts(model_root):
            var arrays:Array=part.mesh.surface_get_arrays(0)
            var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
            if uv.size()!=vertices.size():return {}
            dorsal_rows.append({"path":str(model_root.get_path_to(part)),"triangles":int(part.mesh.get_faces().size()/3.0),"uv_count":uv.size(),"visible":part.is_visible_in_tree(),"screen_rect":_a08_fitting_screen_rect(part,vertices) if part.is_visible_in_tree() else []})
        result["dorsal"]={"active":active>=5,"parts":dorsal_rows,"triangles":int(model_root.get_meta("a08_dorsal_control_triangles",0)),"new_materials":0,"new_textures":0}
    if _a08_ventral_level_requested==6:
        var satin_rows:Array[Dictionary]=[]
        if active==6:
            var satin_material:=model_root.get_meta(A08SatinReview.ACTIVE) as StandardMaterial3D
            if satin_material==null or satin_material.albedo_texture!=A08SatinReview.texture(false) or satin_material.roughness_texture!=A08SatinReview.texture(true):return {}
            for part in A08SatinReview.parts(model_root):
                var arrays:Array=part.mesh.surface_get_arrays(0)
                var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
                if uv.size()!=vertices.size() or part.material_override!=satin_material:return {}
                satin_rows.append({"path":str(model_root.get_path_to(part)),"triangles":int(part.mesh.get_faces().size()/3.0),"uv_count":uv.size(),"visible":part.is_visible_in_tree(),"screen_rect":_a08_fitting_screen_rect(part,vertices) if part.is_visible_in_tree() else []})
        result["satin"]={"active":active==6,"parts":satin_rows,"mesh_delta":0,"triangle_delta":0,"materials":1 if active==6 else 0,"textures":2 if active==6 else 0,"size":[128,128] if active==6 else []}
    return result

func _a08_entry_evidence() -> Dictionary:
    if _role!="bomber" or not A08PreviewArt.has_model(model_root) or category_picker==null or category_picker.selected!=0:
        return {}
    var meshes: int=0
    var triangles: int=0
    var transparent: int=0
    for node in model_root.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        meshes+=1
        triangles+=int(part.mesh.get_faces().size()/3.0)
        var mat:=part.material_override as StandardMaterial3D
        if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
            transparent+=1
    var bounds: Rect2=_a08_engine_bounds() if _a08_focus=="engines" else _fighter_projected_bounds()
    var aspect: float=float(preview.size.x)/maxf(1.0,float(preview.size.y))
    var h: float=camera.size/maxf(0.15,aspect) if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
    var actions: Array[String]=[]
    for spec in _studio_animation_specs(_role):
        if spec.has("action"):
            actions.append(str(spec["action"]))
    var result:Dictionary={"role":_role,"revision":str(model_root.get_meta("a08_revision","")),"same_selector":role_picker.selected==P06Models.ROLES.find("bomber"),"lod":int(model_root.get_meta("a08_lod",0)),"stage":A08PreviewArt.stage(model_root),"factions":faction_picker.item_count,"damage_states":damage_picker.item_count,"visible_meshes":meshes,"triangles":triangles,"transparent":transparent,"actions":actions,"width_ratio":bounds.size.x/maxf(0.001,h*aspect),"height_ratio":bounds.size.y/maxf(0.001,h)}
    result["model_holder"]=_guard_control_full_rect(model_holder)
    if _a08_production_requested:
        result["production"]=A08Production.evidence(model_root)
    if _a08_coated_requested:
        result["integral_coated"]={"requested":true,"active":model_root.has_meta(A08CoatedAirframe.BANK),"proof":A08CoatedAirframe.evidence(model_root)}
    if _a08_integral_latches_requested:
        result["integral_latches"]={"requested":true,"active":model_root.has_meta(A08IntegralLatches.BANK),"proof":A08IntegralLatches.evidence(model_root)}
    if _a08_integral_dorsal_requested:
        result["integral_dorsal"]={"requested":true,"active":model_root.has_meta(A08IntegralDorsal.BANK),"proof":A08IntegralDorsal.evidence(model_root)}
    if _a08_integral_requested:
        result["integral_airframe"]={"requested":true,"active":model_root.has_meta(A08IntegralAirframe.BANK),"proof":A08IntegralAirframe.evidence(model_root)}
    if _a08_machined_requested:
        result["machined_airframe"]={"requested":true,"active":model_root.has_meta(A08MachinedAirframe.BANK),"proof":A08MachinedAirframe.evidence(model_root)}
    if _a08_sculpt_requested:
        result["combined_sculpt"]={"requested":true,"active":model_root.has_meta(A08CombinedSculpt.BANK),"proof":A08CombinedSculpt.evidence(model_root)}
    if _a08_profile_requested:
        result["rounded_profile"]={"requested":true,"active":model_root.has_meta(A08RoundedProfile.BANK),"proof":A08RoundedProfile.evidence(model_root)}
    if _a08_focus=="bottom" and _a08_wing_requested:
        result["focus"]="bottom"
    elif _a08_focus=="top" and _a08_ventral_level_requested>=4:
        result["focus"]="top"
    if _a08_focus=="engines":
        result["focus"]="engines"
        result["center_x_ratio"]=bounds.get_center().x/maxf(0.001,h*aspect)
        result["center_y_ratio"]=bounds.get_center().y/maxf(0.001,h)
    if _a08_review_requested:
        result["review"]=["ventral","relief","aft","skin","dorsal","satin"][_a08_ventral_level_requested-1] if _a08_ventral_requested else ("wing" if _a08_wing_requested else ("neutral" if _a08_neutral_requested else ("exhaust" if _a08_exhaust_requested else ("cockpit" if _a08_cockpit_requested else "structural"))))
        result["review_active"]=model_root.has_meta((A08SkinReview.FLAG if _a08_ventral_level_requested==4 else (A08AftReview.FLAG if _a08_ventral_level_requested==3 else (A08ReliefReview.FLAG if _a08_ventral_level_requested==2 else A08VentralReview.FLAG))) if _a08_ventral_requested else (A08WingReview.FLAG if _a08_wing_requested else (A08NeutralReview.FLAG if _a08_neutral_requested else (A08ExhaustReview.FLAG if _a08_exhaust_requested else (A08ReviewFinish.COCKPIT_FLAG if _a08_cockpit_requested else A08ReviewFinish.STRUCTURE_FLAG)))))
        result["review_extra_triangles"]=int(model_root.get_meta("a08_structure_triangles",0))+int(model_root.get_meta("a08_cockpit_triangles",0))+int(model_root.get_meta("a08_exhaust_triangles",0))+int(model_root.get_meta("a08_wing_join_triangles",0))+int(model_root.get_meta("a08_ventral_triangles",0))+int(model_root.get_meta("a08_ventral_relief_triangles",0))+int(model_root.get_meta("a08_aft_rail_triangles",0))
        if _a08_ventral_level_requested>=5:
            result["review_active"]=model_root.has_meta(A08SatinReview.FLAG if _a08_ventral_level_requested==6 else A08DorsalReview.FLAG)
            result["review_extra_triangles"]+=int(model_root.get_meta("a08_dorsal_control_triangles",0))
        if _a08_wing_requested and result["review_active"]:
            result["wing_fittings"]=_a08_wing_fitting_evidence()
        if _a08_ventral_requested and result["review_active"]:
            result["ventral_fittings"]=_a08_ventral_fitting_evidence()
        if _a08_ventral_level_requested>=2:
            result["ventral_stack"]=_a08_stack_evidence()
    return result

# Only native Control bounds and live actor state are exposed; there is no
# browser-callable action API. Use the same clipping rules as Guard.
func _a08_web_controls_snapshot()->Dictionary:
    if _role!="bomber" or category_picker==null or category_picker.selected!=0 or not A08PreviewArt.has_model(model_root) or not is_instance_valid(studio_animation_inventory):
        return {}
    var result:Dictionary={"role":"bomber","tab":studio_active_tab,"animate_tab":_logistic_control_rect(studio_tab_animations),"buttons":{},"scroll":[],"scrollbar":{}}
    var ancestor:Node=studio_animation_inventory.get_parent()
    while ancestor!=null:
        if ancestor is ScrollContainer:
            var scroll:=ancestor as ScrollContainer
            result["scroll"]=_guard_control_full_rect(scroll)
            var bar:VScrollBar=scroll.get_v_scroll_bar()
            if is_instance_valid(bar) and bar.is_visible_in_tree():
                result["scrollbar"]={"rect":_guard_control_full_rect(bar),"value":bar.value,"min":bar.min_value,"max":bar.max_value,"page":bar.page}
            break
        ancestor=ancestor.get_parent()
    for node in studio_animation_inventory.find_children("*","Button",true,false):
        var button:=node as Button
        var key:String=str(button.get_meta("a08_native_action",""))
        if key.is_empty():continue
        var text_width:float=button.get_theme_font("font").get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
        var padding:float=button.get_theme_stylebox("normal").get_minimum_size().x
        result["buttons"][key]={"visible":_logistic_control_rect(button),"full":_guard_control_full_rect(button),"label_fits":button.size.x>=text_width+padding}
    var lod:int=int(model_root.get_meta("a08_lod",0))
    var wing_active:bool=model_root.has_meta(A08WingReview.FLAG)
    var wing_visible:int=0
    if wing_active:
        for side in [-1,1]:
            for names in [["LeadingEdgeArmor","ReviewLeadingJoint"],["DorsalShoulder","ReviewShoulderService"],["OuterWing","ReviewOuterService"]]:
                var fitting:=model_root.get_node_or_null("Airframe/Wing_%d/%s/%s"%[side,names[0],names[1]]) as MeshInstance3D
                if fitting!=null and fitting.is_visible_in_tree():wing_visible+=1
    var door:=model_root.get_node_or_null("Airframe/Bay/Door_1") as Node3D
    result["state"]={"actor":str(model_root.get_instance_id()),"lod":lod,"stage":A08PreviewArt.stage(model_root),"wing_requested":_a08_wing_requested,"wing_active":wing_active,"wing_visible":wing_visible,"playing":_a08_tween!=null and _a08_tween.is_running(),"bay_angle":absf(door.rotation.z) if door!=null else -1.0}
    if _a08_ventral_requested:
        result["state"]["ventral_requested"]=true
        result["state"]["ventral_active"]=model_root.has_meta(A08VentralReview.FLAG)
        var ventral_visible:int=0
        for part in A08VentralReview.parts(model_root):
            if part.is_visible_in_tree():ventral_visible+=1
        result["state"]["ventral_visible"]=ventral_visible
        if _a08_ventral_level_requested>=2:
            result["state"]["ventral_stack_requested"]=_a08_ventral_level_requested
            result["state"]["ventral_stack_active"]=A08VentralStack.level(model_root)
        if _a08_ventral_level_requested>=5:
            var dorsal_visible:int=0
            for part in A08DorsalReview.parts(model_root):
                if part.is_visible_in_tree():dorsal_visible+=1
            result["state"]["dorsal_visible"]=dorsal_visible
        if _a08_ventral_level_requested==6:
            var satin_visible:int=0
            if model_root.has_meta(A08SatinReview.FLAG):
                for part in A08SatinReview.parts(model_root):
                    if part.is_visible_in_tree():satin_visible+=1
            result["state"]["satin_visible"]=satin_visible
    if _a08_production_requested:
        result["state"]["production_version"]=A08Production.RELEASE
        result["state"]["production_active"]=A08Production.valid(model_root)
    if _a08_coated_requested:
        result["state"]["integral_coated_requested"]=true
        result["state"]["integral_coated_active"]=model_root.has_meta(A08CoatedAirframe.BANK)
    if _a08_integral_latches_requested:
        result["state"]["integral_latches_requested"]=true
        result["state"]["integral_latches_active"]=model_root.has_meta(A08IntegralLatches.BANK)
    if _a08_integral_dorsal_requested:
        result["state"]["integral_dorsal_requested"]=true
        result["state"]["integral_dorsal_active"]=model_root.has_meta(A08IntegralDorsal.BANK)
    if _a08_integral_requested:
        result["state"]["integral_airframe_requested"]=true
        result["state"]["integral_airframe_active"]=model_root.has_meta(A08IntegralAirframe.BANK)
    if _a08_machined_requested:
        result["state"]["machined_airframe_requested"]=true
        result["state"]["machined_airframe_active"]=model_root.has_meta(A08MachinedAirframe.BANK)
    if _a08_sculpt_requested:
        result["state"]["combined_sculpt_requested"]=true
        result["state"]["combined_sculpt_active"]=model_root.has_meta(A08CombinedSculpt.BANK)
    if _a08_profile_requested:
        result["state"]["rounded_profile_requested"]=true
        result["state"]["rounded_profile_active"]=model_root.has_meta(A08RoundedProfile.BANK)
    result["last"]={"serial":_a08_action_serial,"action":_a08_last_action,"peak_bay_angle":_a08_action_peak}
    return result

func _a08_clear_web_receipts()->void:
    _a08_control_last=""
    _a08_last_action=""
    _a08_action_peak=0.0
    if OS.has_feature("web"):
        JavaScriptBridge.eval("window.__tarvokaA08Controls={};window.__tarvokaA08Entry={}",true)

func _a08_web_control_tick(delta:float)->void:
    if not OS.has_feature("web"):return
    var active:bool=_role=="bomber" and category_picker!=null and category_picker.selected==0
    if not active and _a08_control_last.is_empty():return
    _a08_control_clock+=maxf(0.0,delta)
    if _a08_control_clock<0.20:return
    _a08_control_clock=0.0
    var snapshot:Dictionary=_a08_web_controls_snapshot()
    if snapshot.is_empty():
        if not _a08_control_last.is_empty():_a08_clear_web_receipts()
        return
    var encoded:String=JSON.stringify(snapshot)
    if encoded!=_a08_control_last:
        JavaScriptBridge.eval("window.__tarvokaA08Controls="+encoded,true)
        _a08_control_last=encoded

func _a08_web_entry_report() -> void:
    if not OS.has_feature("web"):
        return
    await get_tree().process_frame
    await get_tree().process_frame
    if _role=="bomber" and category_picker!=null and category_picker.selected==0:
        JavaScriptBridge.eval("window.__tarvokaA08Entry="+JSON.stringify(_a08_entry_evidence()),true)
    else:
        _a08_clear_web_receipts()

# M02 uses the existing native viewport and selector. Animation ownership
# stays local to this role; no animation callbacks can mutate a replacement.
# Store sinking phase on the actual preview actor, not global Studio state.
# Stop and LOD replacement retain the wreck pose without freezing surface FX.
func _m02_apply_rest(actor: Node3D, stage: int, sink_phase: float=0.0) -> void:
    if not M02PreviewArt.has_model(actor):
        return
    if stage==4:
        var phase: float=clampf(sink_phase,0.0,1.0) if is_finite(sink_phase) else 1.0
        actor.set_meta("m02_studio_sink_phase",phase)
        M02PreviewArt.pose(actor,"sink",phase,4)
        actor.get_node("WaterFX/Disturbance").visible=false
    else:
        actor.set_meta("m02_studio_sink_phase",0.0)
        M02PreviewArt.pose(actor,"idle",0.0,stage)

func _m02_stop() -> void:
    if _role=="missile_boat":
        _sfx_preview_cancel()
    if _m02_tween!=null and _m02_tween.is_valid():
        _m02_tween.kill()
    _m02_tween=null
    _m02_kind="idle"
    _m02_phase=0.0
    if _role=="missile_boat" and M02PreviewArt.has_model(model_root):
        _m02_apply_rest(model_root,int(model_root.get_meta("m02_damage",0)),float(model_root.get_meta("m02_studio_sink_phase",0.0)))

func _m02_rebuild(lod: int, stage: int) -> void:
    if _role!="missile_boat" or lod not in [6,8,13]:
        return
    var replacement := P06Models.build("missile_boat",_faction,true,lod)
    if not M02PreviewArt.has_model(replacement):
        if is_instance_valid(replacement):
            replacement.free()
        return
    _m02_stop()
    var sink_phase: float=1.0
    if stage==4 and M02PreviewArt.has_model(model_root) and int(model_root.get_meta("m02_damage",0))==4:
        sink_phase=float(model_root.get_meta("m02_studio_sink_phase",1.0))
    if is_instance_valid(model_root):
        preview.remove_child(model_root)
        model_root.queue_free()
    model_root=replacement
    preview.add_child(model_root)
    model_root.rotation_degrees.y=_yaw
    _m02_lod=lod
    _m02_apply_rest(model_root,stage,sink_phase)
    if stage in [2,3]:
        M02PreviewArt.animate_ambient(model_root,_m02_ambient_clock/2.4)
    faction_picker.visible=true
    faction_picker.select(_faction)
    damage_picker.visible=true
    damage_picker.select(clampi(stage,0,4))
    _update_camera()
    _update_details()

func _m02_play(kind: String) -> void:
    if _role!="missile_boat" or not M02PreviewArt.has_model(model_root) or kind not in ["move","attack","impact","sink"]:
        return
    if kind in ["move","attack","impact"] and kind==_m02_kind and _m02_tween!=null and _m02_tween.is_valid():
        if _m02_tween.is_running():
            _m02_tween.pause()
            _sfx_preview_pause()
        else:
            _m02_tween.play()
            _m02_resumes+=1
            _sfx_preview_resume("missile_boat",kind,_m02_phase)
        _update_details()
        return
    var actor: Node3D=model_root
    var stage: int=4 if kind=="sink" else int(actor.get_meta("m02_damage",0))
    if stage==4 and kind!="sink":
        return
    _m02_stop()
    _m02_kind=kind
    _m02_playback_id+=1
    actor.set_meta("m02_studio_sink_phase",0.0)
    damage_picker.select(stage)
    M02PreviewArt.pose(actor,kind,0.0,stage)
    var seconds: float=2.0 if kind=="sink" else (4.6 if kind in ["attack","impact"] else 3.6)
    _sfx_preview_begin("missile_boat",kind,seconds)
    if kind in ["impact","sink"] and stage>=3:
        _sfx_preview_bind_fire("Fire",0.20 if kind=="impact" else 0.0)
        _sfx_preview_tick(0.0)
    _m02_tween=create_tween()
    var tick:Callable=Callable(self,"_m02_tick").bind(actor,kind,stage)
    # Inspection playback, not battle timing. Hold short authored flash
    # windows at their natural peak so mobile users can examine them.
    if kind in ["attack","impact"]:
        var peak:float=0.31 if kind=="attack" else 0.21
        _m02_tween.tween_method(tick,0.0,peak,1.0)
        _m02_tween.tween_interval(1.8)
        _m02_tween.tween_method(tick,peak,1.0,1.8)
    else:
        _m02_tween.tween_method(tick,0.0,1.0,2.0 if kind=="sink" else 3.6)
    _m02_tween.tween_callback(Callable(self,"_m02_done").bind(actor,kind,stage))

func _m02_tick(progress: float, actor: Node3D, kind: String, stage: int) -> void:
    if _role=="missile_boat" and is_instance_valid(actor) and actor==model_root:
        if M02PreviewArt.pose(actor,kind,progress,stage):
            _m02_phase=clampf(progress,0.0,1.0)
            if kind=="sink":
                actor.set_meta("m02_studio_sink_phase",_m02_phase)
            _sfx_preview_tick(progress)

func _m02_done(actor: Node3D, kind: String, stage: int) -> void:
    if _role=="missile_boat" and is_instance_valid(actor) and actor==model_root:
        _sfx_preview_tick(1.0)
        _m02_apply_rest(actor,stage,1.0 if kind=="sink" else 0.0)
        _m02_completed_id=_m02_playback_id
        _m02_tween=null
        _m02_kind="idle"
        _m02_phase=0.0
        _update_details()

# Read-only native evidence used by the real WebGL smoke test. No web-side
# action API, model substitution, private gameplay data or arbitrary JS.
func _m02_web_snapshot() -> Dictionary:
    if _role!="missile_boat" or category_picker==null or category_picker.selected!=0 or not M02PreviewArt.has_model(model_root):
        return {}
    var holder_rect: Array[float]=[]
    if is_instance_valid(model_holder):
        var viewport_rect: Rect2=get_viewport().get_visible_rect()
        if viewport_rect.size.x>0.0 and viewport_rect.size.y>0.0:
            var tr: Transform2D=model_holder.get_global_transform_with_canvas()
            var first: Vector2=(tr*Vector2.ZERO-viewport_rect.position)/viewport_rect.size
            var last: Vector2=(tr*model_holder.size-viewport_rect.position)/viewport_rect.size
            holder_rect=[first.x,first.y,last.x,last.y]
    var buttons: Dictionary={}
    var scroll_rect: Array[float]=[]
    var scrollbar: Dictionary={}
    if is_instance_valid(studio_animation_inventory):
        var ancestor: Node=studio_animation_inventory.get_parent()
        while ancestor!=null:
            if ancestor is ScrollContainer:
                var scroll:=ancestor as ScrollContainer
                scroll_rect=_guard_control_full_rect(scroll)
                var bar:VScrollBar=scroll.get_v_scroll_bar()
                if is_instance_valid(bar) and bar.is_visible_in_tree():
                    scrollbar={"rect":_guard_control_full_rect(bar),"value":bar.value,"min":bar.min_value,"max":bar.max_value,"page":bar.page}
                break
            ancestor=ancestor.get_parent()
        for node in studio_animation_inventory.find_children("*","Button",true,false):
            var button:=node as Button
            var action: String=str(button.get_meta("m02_native_action",""))
            if not action.is_empty():
                buttons[action]={"visible":_logistic_control_rect(button),"full":_guard_control_full_rect(button)}
    var body:=model_root.get_node("Body") as Node3D
    var wake:=model_root.get_node("WaterFX/Wake") as Node3D
    var foam:=model_root.get_node("WaterFX/Disturbance") as Node3D
    var flash:=model_root.get_node("Body/Damage/ActionFlash") as Node3D
    var impact:=model_root.get_node("Body/Damage/ImpactFlash") as Node3D
    return {"role":_role,"revision":M02PreviewArt.REVISION,
        "actor":str(model_root.get_instance_id()),"native_viewport":model_root.get_parent()==preview,
        "selector":role_picker.selected,"same_selector":role_picker.selected==P06Models.ROLES.find("missile_boat"),
        "lod":int(model_root.get_meta("m02_lod",0)),"faction":int(model_root.get_meta("m02_faction",-1)),
        "stage":int(model_root.get_meta("m02_damage",0)),"playing":_m02_tween!=null and _m02_tween.is_running(),
        "paused":_m02_tween!=null and _m02_tween.is_valid() and not _m02_tween.is_running(),"phase":_m02_phase,"active_kind":_m02_kind,
        "playback_id":_m02_playback_id,"completed_id":_m02_completed_id,"resumes":_m02_resumes,
        "wake":wake.is_visible_in_tree(),"foam":foam.is_visible_in_tree(),"attack":flash.is_visible_in_tree(),
        "impact":impact.is_visible_in_tree(),"sink_y":body.position.y,
        "sink_phase":float(model_root.get_meta("m02_studio_sink_phase",0.0)),
        "holder":holder_rect,"buttons":buttons,"scroll":scroll_rect,"scrollbar":scrollbar,"tab":studio_active_tab,
        "last":{"serial":_m02_action_serial,"action":_m02_last_action}}

func _m02_web_tick(delta: float) -> void:
    if not OS.has_feature("web"):
        return
    var active: bool=_role=="missile_boat" and category_picker!=null and category_picker.selected==0 and M02PreviewArt.has_model(model_root)
    if not active:
        if _m02_web_active:
            JavaScriptBridge.eval("delete window.__tarvokaM02Entry",true)
        _m02_web_active=false
        _m02_web_elapsed=0.0
        return
    _m02_web_elapsed+=maxf(0.0,delta)
    if _m02_web_active and _m02_web_elapsed<0.08:
        return
    _m02_web_active=true
    _m02_web_elapsed=0.0
    JavaScriptBridge.eval("window.__tarvokaM02Entry="+JSON.stringify(_m02_web_snapshot()),true)

# M06 visual state belongs to the native preview actor only.
func _m06_rest(actor: Node3D, stage: int, depth: float, sink: float) -> void:
    if not M06PreviewArt.has_model(actor):
        return
    depth=clampf(depth,0.0,1.0)
    sink=clampf(sink,0.0,1.0)
    actor.set_meta("m06_studio_depth",depth if stage<4 else 0.0)
    actor.set_meta("m06_studio_sink_phase",sink if stage==4 else 0.0)
    if stage==4:
        M06PreviewArt.pose(actor,"sink",sink,4)
    elif depth>0.0:
        M06PreviewArt.pose(actor,"dive",depth,stage)
    else:
        M06PreviewArt.pose(actor,"idle",0.0,stage)
    for key in ["Wake","Disturbance","Bubbles"]:
        actor.get_node("WaterFX/"+key).visible=false

func _m06_stop() -> void:
    if _role=="submarine":
        _sfx_preview_cancel()
    if _m06_tween!=null and _m06_tween.is_valid():
        _m06_tween.kill()
    _m06_tween=null
    _m06_kind="idle"
    _m06_phase=0.0
    if _role=="submarine" and M06PreviewArt.has_model(model_root):
        _m06_rest(model_root,int(model_root.get_meta("m06_damage",0)),float(model_root.get_meta("m06_studio_depth",0.0)),float(model_root.get_meta("m06_studio_sink_phase",1.0)))

func _m06_rebuild(lod: int,stage: int) -> void:
    if _role!="submarine" or lod not in [6,8,13]:
        return
    var replacement:=P06Models.build("submarine",_faction,true,lod)
    if not M06PreviewArt.has_model(replacement):
        if is_instance_valid(replacement):
            replacement.free()
        return
    _m06_stop()
    var depth: float=0.0
    var sink: float=1.0
    if M06PreviewArt.has_model(model_root):
        depth=float(model_root.get_meta("m06_studio_depth",0.0))
        sink=float(model_root.get_meta("m06_studio_sink_phase",1.0))
    if is_instance_valid(model_root):
        preview.remove_child(model_root)
        model_root.queue_free()
    model_root=replacement
    preview.add_child(model_root)
    model_root.rotation_degrees.y=_yaw
    _m06_lod=lod
    _m06_rest(model_root,stage,depth,sink)
    faction_picker.visible=true
    faction_picker.select(_faction)
    damage_picker.visible=true
    damage_picker.select(clampi(stage,0,4))
    _update_camera()
    _update_details()

func _m06_play(kind: String) -> void:
    if _role!="submarine" or not M06PreviewArt.has_model(model_root) or kind not in ["move","dive","surface","attack","impact","sink"]:
        return
    # An animation button is also its pause/resume control, avoiding a
    # second button outside the visible mobile scroll area.
    if kind in ["move","attack","impact"] and kind==_m06_kind and _m06_tween!=null and _m06_tween.is_valid():
        if _m06_tween.is_running():
            _m06_tween.pause()
            _sfx_preview_pause()
        else:
            _m06_tween.play()
            _m06_resumes+=1
            _sfx_preview_resume("submarine",kind,_m06_phase)
        _update_details()
        return
    var actor: Node3D=model_root
    var stage: int=int(actor.get_meta("m06_damage",0))
    if stage==4 and kind!="sink":
        return
    var depth: float=float(actor.get_meta("m06_studio_depth",0.0))
    # Preview-only behavior: avoid visually teleporting a submerged actor.
    if depth>0.0 and kind not in ["dive","surface","sink"]:
        return
    _m06_stop()
    _m06_kind=kind
    _m06_playback_id+=1
    if kind=="sink":
        stage=4
        actor.set_meta("m06_studio_depth",0.0)
        actor.set_meta("m06_studio_sink_phase",0.0)
    damage_picker.select(stage)
    var begin: float=depth if kind=="dive" else (1.0-depth if kind=="surface" else 0.0)
    _m06_tick(begin,actor,kind,stage)
    _m06_tween=create_tween()
    # Longer inspection-only timing for the three short visual effects.
    # Tactical battle playback and dive/surface timing remain unchanged.
    var duration:float=3.6 if kind in ["move","attack","impact"] else (2.0 if kind=="sink" else 1.15)
    _sfx_preview_begin("submarine",kind,duration/maxf(0.05,1.0-begin))
    if kind=="impact" and stage==3:
        _sfx_preview_bind_fire("Fire",0.20)
    _sfx_preview_tick(begin)
    _m06_tween.tween_method(Callable(self,"_m06_tick").bind(actor,kind,stage),begin,1.0,duration)
    _m06_tween.tween_callback(Callable(self,"_m06_done").bind(actor,kind,stage))

func _m06_tick(progress: float,actor: Node3D,kind: String,stage: int) -> void:
    if _role!="submarine" or not is_instance_valid(actor) or actor!=model_root:
        return
    if M06PreviewArt.pose(actor,kind,progress,stage):
        _m06_phase=clampf(progress,0.0,1.0)
        if kind=="sink":
            actor.set_meta("m06_studio_sink_phase",clampf(progress,0.0,1.0))
        elif kind in ["dive","surface"]:
            actor.set_meta("m06_studio_depth",clampf(progress if kind=="dive" else 1.0-progress,0.0,1.0))
        _sfx_preview_tick(progress)

func _m06_done(actor: Node3D,kind: String,stage: int) -> void:
    if _role=="submarine" and is_instance_valid(actor) and actor==model_root:
        _sfx_preview_tick(1.0)
        _m06_rest(actor,stage,float(actor.get_meta("m06_studio_depth",0.0)),1.0 if kind=="sink" else 0.0)
        _m06_completed_id=_m06_playback_id
        _m06_tween=null
        _m06_kind="idle"
        _m06_phase=0.0
        _update_details()

func _m06_web_snapshot() -> Dictionary:
    if _role!="submarine" or category_picker==null or category_picker.selected!=0 or not M06PreviewArt.has_model(model_root):
        return {}
    var holder_rect: Array[float]=[]
    if is_instance_valid(model_holder):
        var viewport_rect: Rect2=get_viewport().get_visible_rect()
        if viewport_rect.size.x>0.0 and viewport_rect.size.y>0.0:
            var tr: Transform2D=model_holder.get_global_transform_with_canvas()
            var first: Vector2=(tr*Vector2.ZERO-viewport_rect.position)/viewport_rect.size
            var last: Vector2=(tr*model_holder.size-viewport_rect.position)/viewport_rect.size
            holder_rect=[first.x,first.y,last.x,last.y]
    var buttons: Dictionary={}
    var scroll_rect: Array[float]=[]
    var scrollbar: Dictionary={}
    if is_instance_valid(studio_animation_inventory):
        var ancestor: Node=studio_animation_inventory.get_parent()
        while ancestor!=null:
            if ancestor is ScrollContainer:
                var scroll:=ancestor as ScrollContainer
                scroll_rect=_guard_control_full_rect(scroll)
                var bar:VScrollBar=scroll.get_v_scroll_bar()
                if is_instance_valid(bar) and bar.is_visible_in_tree():
                    scrollbar={"rect":_guard_control_full_rect(bar),"value":bar.value,"min":bar.min_value,"max":bar.max_value,"page":bar.page}
                break
            ancestor=ancestor.get_parent()
        for node in studio_animation_inventory.find_children("*","Button",true,false):
            var button:=node as Button
            var action: String=str(button.get_meta("m06_native_action",""))
            if not action.is_empty():
                buttons[action]={"visible":_logistic_control_rect(button),"full":_guard_control_full_rect(button)}
    var body:=model_root.get_node("Body") as Node3D
    var wake:=model_root.get_node("WaterFX/Wake") as Node3D
    var foam:=model_root.get_node("WaterFX/Disturbance") as Node3D
    var impact:=model_root.get_node("Body/Damage/Impact") as Node3D
    var smoke:=model_root.get_node("Body/Damage/Smoke") as Node3D
    var fire:=model_root.get_node("Body/Damage/Fire") as Node3D
    return {"role":_role,"revision":M06PreviewArt.REVISION,
        "actor":str(model_root.get_instance_id()),"native_viewport":model_root.get_parent()==preview,
        "selector":role_picker.selected,"same_selector":role_picker.selected==P06Models.ROLES.find("submarine"),
        "lod":int(model_root.get_meta("m06_lod",0)),"faction":int(model_root.get_meta("m06_faction",-1)),
        "stage":int(model_root.get_meta("m06_damage",0)),"playing":_m06_tween!=null and _m06_tween.is_running(),
        "paused":_m06_tween!=null and _m06_tween.is_valid() and not _m06_tween.is_running(),"phase":_m06_phase,"active_kind":_m06_kind,
        "playback_id":_m06_playback_id,"completed_id":_m06_completed_id,"resumes":_m06_resumes,
        "wake":wake.is_visible_in_tree(),"foam":foam.is_visible_in_tree(),"attack":_m06_kind=="attack" and foam.is_visible_in_tree(),
        "impact":impact.is_visible_in_tree(),"sink_y":body.position.y,
        "depth":float(model_root.get_meta("m06_studio_depth",0.0)),"smoke":smoke.is_visible_in_tree(),"fire":fire.is_visible_in_tree(),
        "sink_phase":float(model_root.get_meta("m06_studio_sink_phase",0.0)),
        "holder":holder_rect,"buttons":buttons,"scroll":scroll_rect,"scrollbar":scrollbar,"tab":studio_active_tab,
        "last":{"serial":_m06_serial,"action":_m06_last}}

func _m06_web_tick(delta: float) -> void:
    if not OS.has_feature("web"):
        return
    var active: bool=_role=="submarine" and category_picker!=null and category_picker.selected==0 and M06PreviewArt.has_model(model_root)
    if not active:
        if _m06_web_active:
            JavaScriptBridge.eval("delete window.__tarvokaM06Entry",true)
        _m06_web_active=false
        _m06_web_elapsed=0.0
        return
    _m06_web_elapsed+=maxf(0.0,delta)
    if _m06_web_active and _m06_web_elapsed<0.08:
        return
    _m06_web_active=true
    _m06_web_elapsed=0.0
    JavaScriptBridge.eval("window.__tarvokaM06Entry="+JSON.stringify(_m06_web_snapshot()),true)

# A04 inspection uses the common viewport. Bind before replacing the old
# actor so LOD changes retain pause, damage, elapsed phase and playback ID.
# Keep the audio clock tied to the original native playback identity.
# Static damage, painting, LOD selection and paused frames emit no new reports.
func _a04_trigger(kind:String)->bool:
    var before:Dictionary=_a04_control.snapshot()
    if not _a04_control.trigger(kind):
        return false
    var after:Dictionary=_a04_control.snapshot()
    if after["paused"]:
        _sfx_preview_pause()
    elif before["paused"] and before["playback_id"]==after["playback_id"]:
        _sfx_preview_resume("ucav",kind,float(after["progress"]))
    else:
        _sfx_preview_begin("ucav",kind,float(A04Playback.DURATIONS[kind]))
        if kind=="wreck" or (kind=="impact" and int(after["damage"])==3):
            _sfx_preview_bind_fire("Flame",.10)
    return true

# Use the same native action identity for pause/resume, not a parallel timer.
func _a03_trigger(kind:String)->bool:
    var before:Dictionary=_a03_control.snapshot()
    if not _a03_control.trigger(kind):
        return false
    var after:Dictionary=_a03_control.snapshot()
    if not is_instance_valid(model_root) or not model_root.is_visible_in_tree() or not is_visible_in_tree():
        _sfx_preview_cancel()
    elif after["paused"]:
        _sfx_preview_pause()
    elif before["paused"] and before["playback_id"]==after["playback_id"]:
        _sfx_preview_resume("loitering",kind,float(after["progress"]))
    else:
        _sfx_preview_begin("loitering",kind,float(A03Playback.DURATIONS[kind]))
    return true

func _a03_rebuild(lod:int)->void:
    if _role!="loitering" or lod not in [6,8,13]:
        return
    var replacement:=P06Models.build("loitering",_faction,true,lod)
    if not A03PreviewArt.has_model(replacement) or not _a03_control.bind(replacement):
        if is_instance_valid(replacement):
            replacement.free()
        return
    if is_instance_valid(model_root):
        preview.remove_child(model_root)
        model_root.queue_free()
    model_root=replacement
    preview.add_child(model_root)
    model_root.rotation_degrees.y=_yaw
    _a03_lod=lod
    faction_picker.visible=true
    faction_picker.select(_faction)
    damage_picker.visible=true
    damage_picker.select(int(model_root.get_meta("a03_stage",0)))
    _update_camera()
    _update_details()

func _a04_rebuild(lod:int)->void:
    if _role!="ucav" or lod not in [6,8,13]:
        return
    var replacement:=P06Models.build("ucav",_faction,true,lod)
    if not A04PreviewArt.has_model(replacement) or not _a04_control.bind(replacement):
        if is_instance_valid(replacement):
            replacement.free()
        return
    if is_instance_valid(model_root):
        preview.remove_child(model_root)
        model_root.queue_free()
    var transfer_fire:bool=_studio_fire_model!=null and _studio_fire_model.get_ref()==model_root
    model_root=replacement
    preview.add_child(model_root)
    if transfer_fire:
        # A04.bind preserved the exact phase; keep the existing finite voice
        # and marker cursor, but point the visibility gate at the new model.
        _studio_fire_model=weakref(model_root)
        _studio_fire_path=NodePath("Airframe/Effects/Flame")
    model_root.rotation_degrees.y=_yaw
    _a04_lod=lod
    faction_picker.visible=true
    faction_picker.select(_faction)
    damage_picker.visible=true
    damage_picker.select(int(model_root.get_meta("a04_damage",0)))
    _update_camera()
    _update_details()

# Read-only browser QA receipt from the SAME native inspection viewport.
# No browser command may invoke actions, mutate state or select resources.
func _a04_web_snapshot()->Dictionary:
    if _role!="ucav" or category_picker==null or category_picker.selected!=0 or not A04PreviewArt.has_model(model_root):
        return {}
    var playback:Dictionary=_a04_control.snapshot()
    playback["actor_id"]=str(playback["actor_id"])
    var buttons:Dictionary={}
    var scroll_rect:Array[float]=[]
    if is_instance_valid(studio_animation_inventory):
        var ancestor:Node=studio_animation_inventory.get_parent()
        while ancestor!=null:
            if ancestor is ScrollContainer:
                scroll_rect=_guard_control_full_rect(ancestor as ScrollContainer)
                break
            ancestor=ancestor.get_parent()
        for node in studio_animation_inventory.find_children("*","Button",true,false):
            var button:=node as Button
            var action:String=str(button.get_meta("a04_native_action",""))
            if not action.is_empty():
                buttons[action]={"visible":_logistic_control_rect(button),"full":_guard_control_full_rect(button)}
    var effects:=model_root.get_node("Airframe/Effects") as Node3D
    var airframe:=model_root.get_node("Airframe") as Node3D
    var smoke:int=0
    for child in effects.get_children():
        if str(child.name).begins_with("Puff") and child is Node3D and child.visible:
            smoke+=1
    return {"role":"ucav","revision":A04PreviewArt.REVISION,
        "actor":str(model_root.get_instance_id()),"native_viewport":model_root.get_parent()==preview,
        "selector":role_picker.selected,"same_selector":role_picker.selected==P06Models.ROLES.find("ucav"),
        "lod":int(model_root.get_meta("a04_lod",0)),"faction":int(model_root.get_meta("a04_faction",-1)),
        "playback":playback,"yaw":_yaw,"zoom":_zoom,"camera_size":camera.size,
        "pose":[airframe.position.x,airframe.position.y,airframe.position.z,airframe.rotation.x,airframe.rotation.y,airframe.rotation.z],
        "flash":(effects.get_node("Flash") as Node3D).visible,
        "flame":(effects.get_node("Flame") as Node3D).visible,"smoke":smoke,
        "holder":_guard_control_full_rect(model_holder),"buttons":buttons,"scroll":scroll_rect,"tab":studio_active_tab}

func _a04_web_tick(delta:float)->void:
    if not OS.has_feature("web"):
        return
    var active:bool=_role=="ucav" and category_picker!=null and category_picker.selected==0 and A04PreviewArt.has_model(model_root)
    if not active:
        if _a04_web_active:
            JavaScriptBridge.eval("delete window.__tarvokaA04Entry",true)
        _a04_web_active=false
        _a04_web_elapsed=0.0
        return
    if is_finite(delta):
        _a04_web_elapsed+=maxf(0.0,delta)
    if _a04_web_active and _a04_web_elapsed<0.10:
        return
    _a04_web_active=true
    _a04_web_elapsed=0.0
    JavaScriptBridge.eval("window.__tarvokaA04Entry="+JSON.stringify(_a04_web_snapshot()),true)

# Read-only browser evidence. All actions still require genuine native
# button input. No JavaScript-callable controls and no private game state.
func _a06_active_model()->bool:
    return _role=="transport_heli" and category_picker!=null and category_picker.selected==0 and is_instance_valid(model_root) and model_root.has_meta(A06PreviewArt.FLAG)

func _a06_entry_evidence()->Dictionary:
    if not _a06_active_model() or not is_instance_valid(camera) or not is_instance_valid(preview):return {}
    var meshes:int=0
    var triangles:int=0
    var transparent:int=0
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    var depth_ok:bool=true
    for node in model_root.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():continue
        meshes+=1
        triangles+=int(part.mesh.get_faces().size()/3.0)
        var mat:=part.material_override as StandardMaterial3D
        if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<0.999:transparent+=1
        for i in range(8):
            var p:Vector3=part.to_global(part.get_aabb().get_endpoint(i))
            var local:Vector3=camera.to_local(p)
            depth_ok=depth_ok and -local.z>camera.near and -local.z<camera.far
            var screen:Vector2=camera.unproject_position(p)
            lo=lo.min(screen)
            hi=hi.max(screen)
    var dimensions:=Vector2(preview.size)
    var actions:Array[String]=[]
    for spec in _studio_animation_specs(_role):
        if spec.has("action"):actions.append(str(spec["action"]))
    var livery:=model_root.get_meta(A06PreviewArt.LIVERY) as StandardMaterial3D
    var texture:Texture2D=livery.albedo_texture if livery!=null else null
    return {"role":"transport_heli","candidate":true,"same_selector":role_picker.selected==P06Models.ROLES.find(_role),
        "lod":int(model_root.get_meta("a06_lod")),"stage":int(model_root.get_meta("a06_damage")),
        "faction":int(model_root.get_meta("a06_faction")),"factions":faction_picker.item_count,"damage_states":damage_picker.item_count,
        "meshes":meshes,"triangles":triangles,"transparent":transparent,"actions":actions,
        "livery_size":[texture.get_width(),texture.get_height()] if texture!=null else [],
        "near":camera.near,"far":camera.far,"depth_ok":depth_ok,
        "inside_frame":meshes>0 and lo.x>=0.0 and lo.y>=0.0 and hi.x<=dimensions.x and hi.y<=dimensions.y,
        "model_holder":_guard_control_full_rect(model_holder)}

func _a06_publish_entry()->void:
    if not OS.has_feature("web") or _a06_entry_pending:return
    _a06_entry_pending=true
    _a06_finish_entry.call_deferred()

func _a06_finish_entry()->void:
    await get_tree().process_frame
    await get_tree().process_frame
    _a06_entry_pending=false
    if OS.has_feature("web"):
        JavaScriptBridge.eval("window.__tarvokaA06Entry="+JSON.stringify(_a06_entry_evidence()),true)

func _a06_web_controls_snapshot()->Dictionary:
    if not _a06_active_model() or not is_instance_valid(studio_animation_inventory):return {}
    var result:Dictionary={"role":"transport_heli","tab":studio_active_tab,"animate_tab":_logistic_control_rect(studio_tab_animations),
        "buttons":{},"scroll":[],"scrollbar":{},"faction_picker":_logistic_control_rect(faction_picker)}
    var ancestor:Node=studio_animation_inventory.get_parent()
    while ancestor!=null:
        if ancestor is ScrollContainer:
            var scroll:=ancestor as ScrollContainer
            result["scroll"]=_guard_control_full_rect(scroll)
            var bar:VScrollBar=scroll.get_v_scroll_bar()
            if is_instance_valid(bar) and bar.is_visible_in_tree():
                result["scrollbar"]={"rect":_guard_control_full_rect(bar),"value":bar.value,"min":bar.min_value,"max":bar.max_value,"page":bar.page}
            break
        ancestor=ancestor.get_parent()
    for node in studio_animation_inventory.find_children("*","Button",true,false):
        var button:=node as Button
        var key:String=str(button.get_meta("a06_native_action",""))
        if key.is_empty():continue
        var width:float=button.get_theme_font("font").get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
        var padding:float=button.get_theme_stylebox("normal").get_minimum_size().x
        result["buttons"][key]={"visible":_logistic_control_rect(button),"full":_guard_control_full_rect(button),"label_fits":button.size.x>=width+padding}
    var body:=model_root.get_node("Airframe") as Node3D
    var ramp:=body.get_node("CargoRamp") as Node3D
    var main:=body.get_node("MainRotor") as Node3D
    var tail:=body.get_node("TailRotor") as Node3D
    result["state"]={"actor":str(model_root.get_instance_id()),"lod":int(model_root.get_meta("a06_lod")),
        "stage":int(model_root.get_meta("a06_damage")),"faction":int(model_root.get_meta("a06_faction")),
        "playing":_a06_tween!=null and _a06_tween.is_running(),"ramp":ramp.rotation.x,"rotor":main.rotation.y,
        "pose_kind":_a06_pose_kind,"progress":_a06_pose_phase,"impact":(body.get_node("Effects/Impact") as Node3D).is_visible_in_tree(),
        "main_blade":(main.get_node("Blade_2") as Node3D).visible,"tail_blade":(tail.get_node("Blade_1") as Node3D).visible,
        "smoke":(body.get_node("Effects/Smoke") as Node3D).visible,"fire":(body.get_node("Effects/Fire") as Node3D).visible}
    result["last"]={"serial":_a06_action_serial,"action":_a06_last_action,"peak_ramp":_a06_peak_ramp,"peak_rotor":_a06_peak_rotor,"peak_impact":_a06_peak_impact,"cues":_a06_audio_cues.duplicate()}
    return result

func _a06_clear_web_receipts()->void:
    _a06_control_clock=0.0
    _a06_control_last=""
    _a06_last_action=""
    _a06_peak_ramp=0.0
    _a06_peak_rotor=0.0
    _a06_peak_impact=false
    _a06_pose_kind=""
    _a06_pose_phase=0.0
    _a06_audio_cues.clear()
    if OS.has_feature("web"):
        JavaScriptBridge.eval("window.__tarvokaA06Controls={};window.__tarvokaA06Entry={}",true)

func _a06_web_control_tick(delta:float)->void:
    if not OS.has_feature("web"):return
    if not _a06_active_model():
        if not _a06_control_last.is_empty():_a06_clear_web_receipts()
        return
    _a06_control_clock+=maxf(delta,0.0)
    if _a06_control_clock<0.20:return
    _a06_control_clock=0.0
    var encoded:String=JSON.stringify(_a06_web_controls_snapshot())
    if encoded!=_a06_control_last:
        JavaScriptBridge.eval("window.__tarvokaA06Controls="+encoded,true)
        _a06_control_last=encoded

# Read-only A03 browser evidence from the actual common Studio viewport.
func _a03_web_snapshot()->Dictionary:
    if _role!="loitering" or category_picker==null or category_picker.selected!=0 or not A03PreviewArt.has_model(model_root):
        return {}
    if not is_instance_valid(camera) or not is_instance_valid(preview) or not is_instance_valid(role_picker):
        return {}
    var body:=model_root.get_node_or_null("Airframe") as Node3D
    var effects:=model_root.get_node_or_null("Effects") as Node3D
    if body==null or effects==null:
        return {}
    var playback:Dictionary=_a03_control.snapshot()
    playback["actor_id"]=str(playback["actor_id"])
    var buttons:Dictionary={}
    var scroll_rect:Array[float]=[]
    var scrollbar:Dictionary={}
    if is_instance_valid(studio_animation_inventory):
        var ancestor:Node=studio_animation_inventory.get_parent()
        while ancestor!=null:
            if ancestor is ScrollContainer:
                var scroll:=ancestor as ScrollContainer
                scroll_rect=_guard_control_full_rect(scroll)
                var bar:=scroll.get_v_scroll_bar()
                if is_instance_valid(bar) and bar.is_visible_in_tree():
                    scrollbar={"rect":_guard_control_full_rect(bar),"value":bar.value,"min":bar.min_value,"max":bar.max_value,"page":bar.page}
                break
            ancestor=ancestor.get_parent()
        for node in studio_animation_inventory.find_children("*","Button",true,false):
            var button:=node as Button
            var action:String=str(button.get_meta("a03_native_action",""))
            if not action.is_empty():
                buttons[action]={"visible":_logistic_control_rect(button),"full":_guard_control_full_rect(button),
                    "disabled":button.disabled,"label":button.text}
    var smoke:int=0
    for child in effects.get_children():
        if child is Node3D and str(child.name).begins_with("Puff_") and child.is_visible_in_tree():
            smoke+=1
    var flash:=effects.get_node_or_null("Flash") as Node3D
    var actor_id:String=str(model_root.get_instance_id())
    if actor_id!=_a03_web_inventory_actor:
        _a03_web_inventory_actor=actor_id
        _a03_web_triangles=0
        _a03_web_parts=0
        for child in body.get_children():
            var part:=child as MeshInstance3D
            if part!=null and part.mesh!=null:
                _a03_web_parts+=1
                _a03_web_triangles+=int(part.mesh.get_faces().size()/3)
    return {"role":"loitering","revision":A03PreviewArt.REVISION,"actor":actor_id,
        "native_viewport":model_root.get_parent()==preview,"selector":role_picker.selected,
        "same_selector":role_picker.selected==P06Models.ROLES.find("loitering"),
        "lod":int(model_root.get_meta("a03_lod",0)),"faction":int(model_root.get_meta("a03_faction",-1)),
        "stage":int(model_root.get_meta("a03_stage",-1)),"playback":playback,
        "parts":_a03_web_parts,"triangles":_a03_web_triangles,
        "body_visible":body.is_visible_in_tree(),"flash":flash!=null and flash.is_visible_in_tree(),"smoke":smoke,
        "pose":[body.position.x,body.position.y,body.position.z,body.rotation.x,body.rotation.y,body.rotation.z],
        "camera_size":camera.size,"holder":_guard_control_full_rect(model_holder),
        "tab":studio_active_tab,"animate_tab":_logistic_control_rect(studio_tab_animations),
        "buttons":buttons,"scroll":scroll_rect,"scrollbar":scrollbar}

func _a03_web_tick(delta:float)->void:
    if not OS.has_feature("web"):
        return
    var active:bool=_role=="loitering" and category_picker!=null and category_picker.selected==0 and A03PreviewArt.has_model(model_root)
    if not active:
        if _a03_web_active:
            JavaScriptBridge.eval("delete window.__tarvokaA03Entry",true)
        _a03_web_active=false
        _a03_web_elapsed=0.0
        _a03_web_inventory_actor=""
        return
    if is_finite(delta):
        _a03_web_elapsed+=maxf(0.0,delta)
    if _a03_web_active and _a03_web_elapsed<0.10:
        return
    _a03_web_active=true
    _a03_web_elapsed=0.0
    JavaScriptBridge.eval("window.__tarvokaA03Entry="+JSON.stringify(_a03_web_snapshot()),true)

# Keep the existing native buttons in place, so a pause/repair never resets
# the scroll position or requires a second animation catalog.
func _a03_sync_action_buttons()->void:
    if _role!="loitering" or not A03PreviewArt.has_model(model_root) or not is_instance_valid(studio_animation_inventory):
        return
    var state:Dictionary=_a03_control.snapshot()
    var stage:int=int(state.get("damage",0))
    var current:String=str(state.get("action","idle"))
    var playing:bool=bool(state.get("playing",false))
    var paused:bool=bool(state.get("paused",false))
    var labels:Dictionary={"a03_move":["move","Vuelo","Pausar vuelo","Continuar vuelo"],
        "a03_impact":["impact","Impacto recibido","Pausar impacto","Continuar impacto"],
        "a03_destroy":["destroy","Destrucción visual","Pausar destrucción","Continuar destrucción"]}
    for node in studio_animation_inventory.find_children("*","Button",true,false):
        var button:=node as Button
        var key:String=str(button.get_meta("a03_native_action",""))
        if not labels.has(key):
            continue
        var names:Array=labels[key]
        var blocked:bool=stage==4 and key!="a03_destroy"
        button.disabled=blocked
        button.text=str(names[3] if paused and current==names[0] else (names[2] if playing and current==names[0] else names[1]))
        button.tooltip_text="Restaura D0 para volver a reproducir esta acción" if blocked else str(button.text)+" · Pulsa para reproducir, pausar o continuar"


# Optional camera-only inspection of the recovered physical LOD8. No
# automatic LOD13 replacement, no resource mutation and no second camera.
var _guard_integral_view_owned:bool=false
var _guard_integral_view_mode:String=""
var _guard_integral_saved_transform:Transform3D
var _guard_integral_saved_projection:int
var _guard_integral_saved_size:float
var _guard_integral_saved_zoom:float
var _guard_integral_saved_focus:bool

func _guard_integral_view_active()->bool:
    return _role=="line" and is_instance_valid(model_root) and model_root.has_meta(GuardIntegralRecovery.FLAG) and category_picker!=null and category_picker.selected==0 and infantry_review_lod==8

func _guard_integral_view_set(mode:String)->void:
    if not _guard_integral_view_active() or mode not in ["body","head"] or not is_instance_valid(camera):
        return
    if infantry_360_tween!=null and infantry_360_tween.is_valid():
        infantry_360_tween.kill()
        infantry_360_tween=null
    if not _guard_integral_view_owned:
        _guard_integral_saved_transform=camera.global_transform
        _guard_integral_saved_projection=camera.projection
        _guard_integral_saved_size=camera.size
        _guard_integral_saved_zoom=_zoom
        _guard_integral_saved_focus=_infantry_helmet_focus
        _guard_integral_view_owned=true
    if mode!=_guard_integral_view_mode:_zoom=1.0
    _guard_integral_view_mode=mode
    _infantry_helmet_focus=mode=="head"
    _guard_integral_view_fit()
    status_label.text="Guardia · inspección de casco sin cambiar LOD8" if mode=="head" else "Guardia · acabado integral encuadrado"

func _guard_integral_view_fit()->void:
    if not _guard_integral_view_active() or not is_instance_valid(camera) or not is_instance_valid(preview) or preview.size.x<=0 or preview.size.y<=0:
        return
    var head:Node3D=model_root.find_child("CabezaRig",true,false) as Node3D
    var close:bool=_guard_integral_view_mode=="head" and is_instance_valid(head)
    var target:Vector3=head.global_position if close else model_root.to_global(Vector3(0,1.10,0))
    var offset:Vector3=Vector3(0,0.10,6.3) if close else Vector3(5.3,3.0,6.3)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.global_position=target+offset
    camera.look_at(target,Vector3.UP)
    var bounds:Rect2=_medic_projected_bounds(true)
    if not bounds.has_area():return
    var center:Vector2=bounds.get_center()
    camera.global_position+=camera.global_transform.basis.x*center.x+camera.global_transform.basis.y*center.y
    var aspect:float=maxf(0.15,float(preview.size.x)/float(preview.size.y))
    var height:float=maxf(bounds.size.y/0.80,bounds.size.x/(0.84*aspect))
    camera.size=height*(aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else 1.0)/maxf(0.35,_zoom)

func _guard_integral_view_release()->void:
    if not _guard_integral_view_owned:return
    _guard_integral_view_owned=false
    _guard_integral_view_mode=""
    if is_instance_valid(camera):
        camera.global_transform=_guard_integral_saved_transform
        camera.projection=_guard_integral_saved_projection
        camera.size=_guard_integral_saved_size
    _zoom=_guard_integral_saved_zoom
    _infantry_helmet_focus=_guard_integral_saved_focus


# Native standalone Studio only. The published Camp/Weather host already
# owns these four selectors: do not append duplicates or change tactical roles.
const NATIVE_NAVAL_ENTRIES: Dictionary = {
    "m03_corvette":["M03 · Corbeta","M03CorvetteV1","M03StudioControlsV1","M03StudioFrameV1","m03"],
    "m04_frigate":["M04 · Fragata","M04FrigateV1","M04StudioControlsV1","M04StudioFrameV1","m04"],
    "m07_landing":["M07 · Buque de desembarco","M07InspectionFinishV16","M07StudioControlsV1","M07StudioFrameV16","m07"],
    "m08_usv":["M08 · Dron naval","M08SurfaceDroneV1","M08StudioControlsV1","M08StudioFrameV1","m08"]
}
var _native_naval_indices:Dictionary={}
var _native_naval_panels:Dictionary={}
var _native_naval_water:MeshInstance3D
var _native_naval_camera_owned:bool=false
var _native_naval_saved_camera:Transform3D
var _native_naval_saved_projection:int
var _native_naval_saved_size:float
var _native_naval_points:PackedVector3Array

func _native_naval_install()->void:
    if OS.has_feature("web") or get_script().resource_path!="res://scripts/ui/BastionStudioAdapter.gd":
        return
    if role_picker==null or studio_quick_panel==null or preview==null:
        return
    for role in NATIVE_NAVAL_ENTRIES:
        var spec:Array=NATIVE_NAVAL_ENTRIES[role]
        var panel_script:Variant=load("res://scripts/ui/%s.gd"%spec[2])
        if panel_script==null:
            push_error("Native naval controls missing: "+str(role))
            continue
        var panel:Control=panel_script.new()
        panel.hide()
        studio_quick_panel.add_child(panel)
        panel.connect("rebuild_requested",Callable(self,"_native_naval_rebuild_requested").bind(str(role)))
        _native_naval_panels[role]=panel
        var index:int=role_picker.item_count
        role_picker.add_item(str(spec[0]))
        role_picker.set_item_metadata(index,role)
        _native_naval_indices[index]=role
    _native_naval_water=MeshInstance3D.new()
    _native_naval_water.name="NativeNavalWater"
    var plane:=PlaneMesh.new()
    plane.size=Vector2(20,20)
    _native_naval_water.mesh=plane
    var material:=StandardMaterial3D.new()
    material.albedo_color=Color("#315D72")
    material.roughness=0.68
    _native_naval_water.material_override=material
    _native_naval_water.position.y=0.035
    _native_naval_water.hide()
    preview.add_child(_native_naval_water)
    preview.size_changed.connect(_native_naval_fit)

func _on_role(index:int)->void:
    if _native_naval_indices.has(index):
        _native_naval_open(str(_native_naval_indices[index]),index)
        return
    super._on_role(index)

func _native_naval_open(role:String,index:int)->void:
    if category_picker.selected!=0 or not _native_naval_panels.has(role):
        return
    _display_role("line")
    _native_naval_saved_camera=camera.global_transform
    _native_naval_saved_projection=camera.projection
    _native_naval_saved_size=camera.size
    _native_naval_camera_owned=true
    _role=role
    var panel:Control=_native_naval_panels[role]
    panel.call("select_damage",0)
    var fp:OptionButton=panel.get("faction_picker")
    var lp:OptionButton=panel.get("lod_picker")
    if not _native_naval_rebuild(role,fp.selected-1,[6,8,13][lp.selected]):
        _display_role("line")
        role_picker.select(P06Models.ROLES.find("line"))
        return
    role_picker.select(index)
    _refresh_unified_studio_navigation()

func _native_naval_revision_ok(role:String,model:Node3D,lod:int)->bool:
    if not is_instance_valid(model):
        return false
    var prefix:String=NATIVE_NAVAL_ENTRIES[role][4]
    if int(model.get_meta(prefix+"_lod",-1))!=lod:
        return false
    var revision:String=str(model.get_meta(prefix+"_art_revision",""))
    match role:
        "m03_corvette":return revision=="1.39"
        "m04_frigate":return revision==("1.3" if lod==13 else "1.2")
        "m07_landing":
            return revision=="1.5" and (lod!=13 or (model.get_meta("m07_uv_finish_candidate","")=="1.6" and model.get_meta("m07_damage_finish_candidate","")=="1.6" and model.get_meta("m07_mechanism_finish_candidate","")=="1.6"))
        "m08_usv":return revision==("1.7" if lod==13 else "1.3")
    return false

func _native_naval_caption(role:String,model:Node3D)->String:
    var spec:Array=NATIVE_NAVAL_ENTRIES[role]
    var revision:String=str(model.get_meta(str(spec[4])+"_art_revision","?"))
    if role=="m07_landing" and model.get_meta("m07_uv_finish_candidate","")=="1.6":
        revision="1.6 inspección (base 1.5)"
    return "%s · V%s"%[spec[0],revision]

func _native_naval_rebuild_requested(faction:int,lod:int,role:String)->void:
    if not _native_naval_camera_owned or _role!=role:
        return
    if not _native_naval_rebuild(role,faction,lod) and is_instance_valid(model_root):
        var panel:Control=_native_naval_panels[role]
        var fp:OptionButton=panel.get("faction_picker")
        var lp:OptionButton=panel.get("lod_picker")
        fp.select(int(model_root.get_meta("native_naval_faction",-1))+1)
        lp.select([6,8,13].find(int(model_root.get_meta("native_naval_lod",13))))
        status_label.text="No se pudo reconstruir la variante; se conserva la anterior."

func _native_naval_rebuild(role:String,faction:int,lod:int)->bool:
    if faction< -1 or faction>=Factions.FACTIONS.size() or lod not in [6,8,13]:
        return false
    var spec:Array=NATIVE_NAVAL_ENTRIES[role]
    var factory:Variant=load("res://scripts/ui/%s.gd"%spec[1])
    var frame:Variant=load("res://scripts/ui/%s.gd"%spec[3])
    if factory==null or frame==null:
        return false
    var candidate:Node3D=factory.build(faction,lod,true) if role=="m03_corvette" else factory.build(faction,lod)
    if not _native_naval_revision_ok(role,candidate,lod):
        if is_instance_valid(candidate):candidate.free()
        return false
    candidate.set_meta("native_naval_lod",lod)
    candidate.set_meta("native_naval_faction",faction)
    preview.add_child(candidate)
    candidate.rotation_degrees.y=_yaw
    var original:Transform3D=camera.global_transform
    var projection:int=camera.projection
    var camera_size:float=camera.size
    var aligned:bool=true
    if role=="m08_usv":
        aligned=frame.align_wake_to_water(candidate,candidate.to_local(_native_naval_water.global_position).y)
    var points:PackedVector3Array=frame.capture_new_model(candidate)
    var fitted:bool=aligned and not points.is_empty() and frame.fit(camera,candidate,preview,points,_zoom)
    var panel:Control=_native_naval_panels[role]
    var attached:bool=false
    if fitted:
        attached=bool(panel.call("attach_model",candidate,faction)) if role in ["m04_frigate","m08_usv"] else bool(panel.call("attach_model",candidate))
    if not attached:
        candidate.free()
        camera.global_transform=original
        camera.projection=projection
        camera.size=camera_size
        return false
    if is_instance_valid(model_root):
        preview.remove_child(model_root)
        model_root.queue_free()
    model_root=candidate
    _native_naval_points=points
    _update_details()
    _native_naval_sync()
    return true

func _native_naval_fit()->void:
    if not _native_naval_camera_owned or not is_instance_valid(model_root) or _native_naval_points.is_empty():
        if _legacy_naval_active():_native_naval_fit_water()
        return
    var spec:Array=NATIVE_NAVAL_ENTRIES[_role]
    var frame:Variant=load("res://scripts/ui/%s.gd"%spec[3])
    if frame!=null:
        frame.fit(camera,model_root,preview,_native_naval_points,_zoom)
    _native_naval_fit_water()

# The original 20m inspection plane can expose an edge in tall viewports.
# Fit its extent to actual orthographic corner rays, not guessed screen size.
# Only the shared preview water scales: never the ship, materials or battle.
func _native_naval_fit_water()->void:
    if not is_instance_valid(_native_naval_water) or not is_instance_valid(camera) or not is_instance_valid(preview) or preview.size.x<=0 or preview.size.y<=0:
        return
    var half_extent:Vector2=Vector2(10,10)
    var dimensions:Vector2=Vector2(preview.size)
    var sea_y:float=_native_naval_water.global_position.y
    for point in [Vector2.ZERO,Vector2(dimensions.x,0),dimensions,Vector2(0,dimensions.y)]:
        var origin:Vector3=camera.project_ray_origin(point)
        var direction:Vector3=camera.project_ray_normal(point)
        if absf(direction.y)<0.00001:continue
        var distance:float=(sea_y-origin.y)/direction.y
        if distance<0.0 or not is_finite(distance):continue
        var hit:Vector3=origin+direction*distance-_native_naval_water.global_position
        half_extent=half_extent.max(Vector2(absf(hit.x),absf(hit.z))+Vector2.ONE)
    _native_naval_water.scale=Vector3(half_extent.x/10.0,1.0,half_extent.y/10.0)

func _native_naval_sync()->void:
    if _native_naval_panels.is_empty():
        return
    var active:bool=_native_naval_camera_owned and category_picker.selected==0 and _native_naval_panels.has(_role)
    for role in _native_naval_panels:
        var panel:Control=_native_naval_panels[role]
        var show_panel:bool=active and role==_role and studio_active_tab==0
        if panel.visible and not show_panel:
            panel.call("stop")
        panel.visible=show_panel
    _native_naval_water.visible=active or _legacy_naval_active()
    if _native_naval_water.visible:_native_naval_fit_water()
    if _legacy_naval_active():
        studio_overview_label.text=_legacy_naval_label()
        faction_picker.visible=true
        damage_picker.visible=true
    if active:
        studio_animation_panel.hide()
        faction_picker.hide()
        damage_picker.hide()
        studio_overview_label.text=_native_naval_caption(_role,model_root)

func _native_naval_leave()->void:
    if not _native_naval_camera_owned:
        return
    if _native_naval_panels.has(_role):
        var panel:Control=_native_naval_panels[_role]
        panel.call("detach_model")
        panel.hide()
    _native_naval_water.hide()
    camera.global_transform=_native_naval_saved_camera
    camera.projection=_native_naval_saved_projection
    camera.size=_native_naval_saved_size
    _native_naval_points=PackedVector3Array()
    _native_naval_camera_owned=false


# Reuse the existing native patrol/destroyer factory and pose APIs. The
# published derived host retains its more extensive original custom controls.
var _legacy_naval_tween:Tween
var _legacy_naval_lod:int=13
var _legacy_naval_phase:float=0.0
var _legacy_naval_ambient:float=0.0

func _legacy_naval_enabled()->bool:
    return not OS.has_feature("web") and get_script().resource_path=="res://scripts/ui/BastionStudioAdapter.gd"

func _legacy_naval_active()->bool:
    return _legacy_naval_enabled() and _role in ["patrol","destroyer"] and is_instance_valid(model_root) and category_picker!=null and category_picker.selected==0

func _legacy_naval_label()->String:
    return "M01 · Patrullero" if _role=="patrol" else "M05 · Destructor"

func _legacy_naval_stage()->int:
    if not is_instance_valid(model_root):return 0
    return int(model_root.get_meta("patrol_damage" if _role=="patrol" else "destroyer_damage_stage",0))

func _legacy_naval_damage(actor:Node3D,stage:int,phase:float)->bool:
    return P06Models.set_patrol_damage(actor,stage,phase) if _role=="patrol" else P06Models.set_destroyer_damage(actor,stage,phase)

func _legacy_naval_stop()->void:
    if _legacy_naval_tween!=null and _legacy_naval_tween.is_valid():_legacy_naval_tween.kill()
    _legacy_naval_tween=null
    if not _legacy_naval_active():return
    _sfx_preview_cancel()
    if _legacy_naval_stage()<4:P06Models.restore_model_pose(_role,model_root)

func _legacy_naval_rebuild(faction:int,lod:int,stage:int,phase:float)->bool:
    if not _legacy_naval_active() or faction<0 or faction>=Factions.FACTIONS.size() or lod not in [8,13]:return false
    var next:Node3D=P06Models.build(_role,faction,true,lod)
    if not is_instance_valid(next):return false
    if not _legacy_naval_damage(next,stage,phase):
        next.free()
        return false
    _legacy_naval_stop()
    preview.add_child(next)
    next.rotation_degrees.y=_yaw
    var prior:Node3D=model_root
    model_root=next
    if is_instance_valid(prior):
        preview.remove_child(prior)
        prior.queue_free()
    _faction=faction
    _legacy_naval_lod=lod
    _legacy_naval_phase=phase
    _legacy_naval_ambient=0.0
    faction_picker.select(faction)
    faction_picker.show()
    damage_picker.select(stage)
    damage_picker.show()
    var index:int=P06Models.ROLES.find(_role)
    role_picker.set_item_text(index,"%s · V%s"%[_legacy_naval_label(),str(next.get_meta("patrol_art_revision" if _role=="patrol" else "destroyer_art_revision","?"))])
    _update_camera()
    _update_details()
    return true

func _legacy_naval_set_stage(stage:int)->void:
    if not _legacy_naval_active() or stage<0 or stage>4:return
    _legacy_naval_stop()
    _legacy_naval_phase=0.5 if stage==4 else 0.0
    _legacy_naval_ambient=0.0
    if _legacy_naval_damage(model_root,stage,_legacy_naval_phase):
        damage_picker.select(stage)
        _update_details()

func _legacy_naval_action(action:String)->void:
    if not _legacy_naval_active():return
    if action in ["lod8","lod13"]:
        _legacy_naval_rebuild(_faction,int(action.trim_prefix("lod")),_legacy_naval_stage(),_legacy_naval_phase)
        return
    if action in ["d0","d1","d2","d3","d4"]:
        _legacy_naval_set_stage(int(action.right(1)))
        return
    if action=="stop":
        _legacy_naval_stop()
        return
    if action not in ["move","attack","scan","hit_bullet","hit_blast","sink"]:return
    if action!="sink" and (_legacy_naval_stage()==4 or (_role=="destroyer" and _legacy_naval_stage()>=3)):
        status_label.text="Repara el modelo antes de iniciar otra animación."
        return
    _legacy_naval_stop()
    var actor:Node3D=model_root
    if action=="sink":
        _legacy_naval_phase=0.0
        _legacy_naval_damage(actor,4,0.0)
        damage_picker.select(4)
    var duration:float=2.5 if action=="sink" and _role=="patrol" else 2.7 if action=="sink" else 1.5
    var pose_kind:String="idle" if action=="scan" else "hit" if _role=="patrol" and action in ["hit_bullet","hit_blast"] else action
    var audio_kind:String="idle" if action=="scan" else "hit_explosive" if action=="hit_blast" else action
    _sfx_preview_begin(_role,audio_kind,duration)
    if action=="sink":
        _sfx_preview_bind_fire("Fuego" if _role=="patrol" else "Fuego_0",0.0)
        _sfx_preview_fire_tick(0.0)
    _legacy_naval_tween=create_tween()
    _legacy_naval_tween.tween_method(func(t:float):
        if not _legacy_naval_active() or model_root!=actor:return
        var ok:bool=false
        if action=="sink":
            _legacy_naval_phase=t
            ok=_legacy_naval_damage(actor,4,t)
            if t>=0.5:_sfx_preview_clear_fire()
        else:ok=P06Models.pose_model(_role,actor,pose_kind,t)
        if ok:_sfx_preview_tick(t),0.0,1.0,duration)
    _legacy_naval_tween.finished.connect(func():
        if _legacy_naval_active() and model_root==actor:
            if action!="sink":P06Models.restore_model_pose(_role,actor)
            _legacy_naval_tween=null
            _sfx_preview_clear_fire()
            _sfx_preview_clear_loops()
            _update_details())
