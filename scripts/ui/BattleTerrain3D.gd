extends RefCounted
class_name TarvokaBattleTerrain3D

# Read-only 3D representation of an ACTUAL battle state.
# The 2D tactical board, movement rules, saved games and touch orders remain
# authoritative. This renderer can never alter battle state.
const Rules = preload("res://scripts/core/Rules.gd")
const Progression = preload("res://scripts/core/FacilityProgression.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const ReviewVisibility = preload("res://scripts/ui/BattleReviewVisibility.gd")
const Adapter = preload("res://scripts/ui/TerrainVisualMapBridge3D.gd")
const SurfaceFinish = preload("res://scripts/ui/TerrainSurfaceFinish3D.gd")
const SurfaceSampler = preload("res://scripts/ui/TerrainSurfaceSampler3D.gd")
const InfantryGroundContact = preload("res://scripts/ui/InfantryGroundContact.gd")
const GuardLod8Review = preload("res://scripts/ui/InfantryGuardLod8Review.gd")
const GuardGripReview = preload("res://scripts/ui/InfantryGuardGripReview.gd")
const GuardShoulderReview = preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const GuardEquipmentReview = preload("res://scripts/ui/InfantryGuardEquipmentReview.gd")
const GuardFaceReview = preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const RoadShore = preload("res://scripts/ui/TerrainStudioRoadShore3D.gd")
const Roads = preload("res://scripts/ui/BattleRoads3D.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const UnitTransfer = preload("res://scripts/ui/BattleUnitTransfer3D.gd")
const TemplateCache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Variants = preload("res://scripts/ui/TacticalVariants3D.gd")
const A06Motion = preload("res://scripts/ui/A06BattleMotion.gd")
const A06Batch = preload("res://scripts/ui/A06TacticalBatch.gd")
const InfantryBarracks = preload("res://scripts/ui/InfantryBarracksBattle3D.gd")
const ArmoredWorkshop = preload("res://scripts/ui/ArmoredWorkshopBattle3D.gd")
const ArmoredWorkshopLOD = preload("res://scripts/ui/ArmoredWorkshopBattleLOD.gd")
const Airbase3D = preload("res://scripts/ui/AirbaseBattle3D.gd")
const AirbaseLOD = preload("res://scripts/ui/AirbaseBattleLOD.gd")
const NavalBase3D = preload("res://scripts/ui/NavalBaseBattle3D.gd")
const NavalBaseLOD = preload("res://scripts/ui/NavalBaseBattleLOD.gd")
const DroneCenter3D = preload("res://scripts/ui/DroneCenterBattle3D.gd")
const DroneCenterLOD = preload("res://scripts/ui/DroneCenterBattleLOD.gd")
const CivilianCity = preload("res://scripts/ui/CivilianCityBattle3D.gd")
const Headquarters3D = preload("res://scripts/ui/HeadquartersBattle3D.gd")
const FinishedBuilding = preload("res://scripts/ui/FinishedBuilding3D.gd")
const CityDistance = preload("res://scripts/ui/CivilianCityDistanceLODV6.gd")
const CampArt = preload("res://scripts/ui/CampModels3DV1.gd")
const CampRules = preload("res://scripts/core/CampTactics.gd")
const APCTactical = preload("res://scripts/ui/APCTacticalLOD8.gd")
const APCCameraLOD = preload("res://scripts/ui/APCDistanceLODControllerV9.gd")
const G11BattleLOD = preload("res://scripts/ui/G11BattleLODControllerV25.gd")
const G11Tactical = preload("res://scripts/ui/G11TacticalReadabilityV24.gd")
const G11ActionsV29 = preload("res://scripts/ui/G11BattleActionsV29.gd")
const G13ActionsV70 = preload("res://scripts/ui/G13BattleActionsV70.gd")
const PatrolActions = preload("res://scripts/ui/PatrolBattleActionsV1.gd")
const M02Actions = preload("res://scripts/ui/M02BattleActionsV1.gd")
const M06Actions = preload("res://scripts/ui/M06BattleActionsV1.gd")
const M02Art = preload("res://scripts/ui/M02MissileBoatV1.gd")
const M06Art = preload("res://scripts/ui/M06SubmarineV1.gd")
const A04Art = preload("res://scripts/ui/A04CombatDroneV1.gd")
const A03Art = preload("res://scripts/ui/A03LoiteringArtV1.gd")
const A04Actions = preload("res://scripts/ui/A04BattleActionsV1.gd")
const A03Actions = preload("res://scripts/ui/A03BattleActionsV1.gd")
const LandingArt = preload("res://scripts/ui/M07LandingShipV1.gd")
const SurfaceDroneArt = preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const CorvetteArt = preload("res://scripts/ui/M03CorvetteV1.gd")
const FrigateArt = preload("res://scripts/ui/M04FrigateV1.gd")
const FactionIdentity = preload("res://scripts/ui/FactionIdentity.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const StudioForest = preload("res://scripts/ui/BattleStudioForest3D.gd")
const StudioMountains = preload("res://scripts/ui/BattleStudioMountain3D.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const CELL := 2.40
const MAX_DETAILED_UNITS := 8
const WATER_LEVEL := -0.17
const FOG_LEVEL := -0.23
const ROAD_LIFT := 0.065
const COLORS := {
    "unknown":Color("#101822"),
    "plain":Color("#6e8c63"),
    "forest":Color("#446e55"),
    "mountain":Color("#82929c"),
    "road":Color("#8d8675"),
    "water":Color("#468aa6")}

# Post-confirmation visual playback for existing, public A07 aircraft.
# Nested here so the Pages publisher copies the driver with the actual
# tactical renderer; there is no separate model or rules dependency.
# A08 independent cosmetic controller. Only public models already present in the
# rebuilt battle tree may be animated; no state, AI or hidden actors are read.
# M07 visual playback on the existing public tactical scene. Ambient FX is
# automatic; move/hit entry points are reserved for confirmed orders.
# Keep the controller nested: the shared Pages exporter already copies this
# renderer and the original M07 art, so no additional export dependency.
class LandingActions extends Node:
    const Art=preload("res://scripts/ui/M07LandingShipV1.gd")
    const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
    var _sfx_lease:=SfxLease.new()
    const MOVE_TIME: float=0.85
    const HIT_TIME: float=0.65
    const SINK_TIME: float=1.7
    const MAX_WRECKS: int=2
    const WRECK_FLAG: String="m07_wreck_visual"
    const AMBIENT_INTERVAL: float=0.125
    const AMBIENT_PERIOD: float=2.4
    const AMBIENT_BATCH: int=8
    const MAX_HITS: int=2
    const MOVE_FLAG: String="m07_visual_move"
    const HIT_FLAG: String="m07_visual_hit"
    var cell_span: float=0.0
    var _ambient: Array[Node3D]=[]
    var _cursor: int=0
    var _clock: float=0.0
    var _pending: float=0.0
    var _moving: Node3D
    var _move_elapsed: float=0.0
    var _start: Vector3=Vector3.ZERO
    var _end: Vector3=Vector3.ZERO
    var _rest_yaw: float=0.0
    var _hits: Array[Dictionary]=[]
    var _wrecks: Array[Dictionary]=[]

    func _ready() -> void:
        var scene: Node=get_parent()
        if scene!=null and bool(scene.get_meta("visual_only",false)):
            for child in scene.get_children():
                if child is Node3D and _public(child as Node3D) and int(child.get_meta("m07_damage",0))>=2:
                    _ambient.append(child as Node3D)
        _refresh_processing()

    func _public(model: Node3D) -> bool:
        var scene: Node=get_parent()
        if not is_instance_valid(model) or scene==null or model.get_parent()!=scene or model.is_queued_for_deletion():
            return false
        if not bool(scene.get_meta("visual_only",false)) or not str(model.name).begins_with("Unidad3D_") or not model.has_meta("m07_art_revision"):
            return false
        if not model.visible or str(model.get_meta("tarvoka_m07_game_role",""))!="landing_ship":
            return false
        var stage: int=int(model.get_meta("m07_damage",-1))
        if stage<0 or stage>=4:
            return false
        var cell: Variant=model.get_meta("cell",null)
        var cells: Dictionary=scene.get_meta("public_cells",{})
        if not cell is Vector2i or not cells.has(cell):
            return false
        var tile: Dictionary=cells[cell]
        return str(tile.get("kind",""))=="water" and bool(tile.get("seen",false)) and bool(tile.get("visible",false))

    func _model_for(id: String) -> Node3D:
        if id.is_empty() or get_parent()==null:
            return null
        var model:=get_parent().find_child("Unidad3D_"+id,false,false) as Node3D
        return model if _public(model) else null

    func ambient_count() -> int:
        return _ambient.size()

    func moving() -> bool:
        return is_instance_valid(_moving) and not _moving.is_queued_for_deletion()

    func hit_count() -> int:
        return _hits.size()

    func _refresh_processing() -> void:
        set_process(moving() or not _hits.is_empty() or not _ambient.is_empty() or not _wrecks.is_empty())

    static func can_interpolate(cells: Dictionary, origin: Vector2i, target: Vector2i) -> bool:
        var step: Vector2i=target-origin
        if absi(step.x)+absi(step.y)!=1:
            return false
        for cell in [origin,target]:
            var tile: Dictionary=cells.get(cell,{})
            if str(tile.get("kind",""))!="water" or not bool(tile.get("seen",false)) or not bool(tile.get("visible",false)):
                return false
        return true

    func play_move(id: String, origin: Vector2i, from_position: Vector3) -> bool:
        var model: Node3D=_model_for(id)
        if model==null or not from_position.is_finite() or model.has_meta(HIT_FLAG):
            return false
        if int(model.get_meta("faction",-2))!=int(get_parent().get_meta("viewer",-1)):
            return false
        var target: Vector2i=model.get_meta("cell")
        if origin==target:
            return false
        stop_move()
        _moving=model
        _end=model.position
        var cells: Dictionary=get_parent().get_meta("public_cells",{})
        var step: Vector2i=target-origin
        # The engine confirms a destination, not a traversed path. Only an
        # adjacent visible water step may translate; otherwise sail in place.
        var expected_start: Vector3=_end-Vector3(float(step.x)*cell_span,0,float(step.y)*cell_span)
        var translate: bool=cell_span>0.0 and can_interpolate(cells,origin,target) and from_position.is_equal_approx(expected_start)
        _start=expected_start if translate else _end
        _rest_yaw=model.rotation.y
        _move_elapsed=0.0
        model.position=_start
        if step!=Vector2i.ZERO:
            model.rotation.y=atan2(-float(step.x),-float(step.y))
        model.set_meta(MOVE_FLAG,true)
        Art.pose(model,"move",0.0)
        _refresh_processing()
        return true

    # Enemy movement is a distinct visual API: it may only replay an
    # adjacent step between two public water cells, never infer a route.
    # The caller separately verifies both cells in the prior scene.
    func play_observed_move(id: String, origin: Vector2i, from_position: Vector3) -> bool:
        var model: Node3D=_model_for(id)
        if model==null or not from_position.is_finite() or model.has_meta(HIT_FLAG) or model.has_meta(MOVE_FLAG):
            return false
        var viewer: int=int(get_parent().get_meta("viewer",-1))
        if viewer not in [0,1] or int(model.get_meta("faction",-1))!=1-viewer:
            return false
        var target: Vector2i=model.get_meta("cell")
        var cells: Dictionary=get_parent().get_meta("public_cells",{})
        if cell_span<=0.0 or not can_interpolate(cells,origin,target):
            return false
        var step: Vector2i=target-origin
        var expected: Vector3=model.position-Vector3(float(step.x)*cell_span,0,float(step.y)*cell_span)
        if not from_position.is_equal_approx(expected):
            return false
        stop_move()
        _moving=model
        _end=model.position
        _start=expected
        _rest_yaw=model.rotation.y
        _move_elapsed=0.0
        model.position=_start
        model.rotation.y=atan2(-float(step.x),-float(step.y))
        model.set_meta(MOVE_FLAG,true)
        Art.pose(model,"move",0.0)
        _refresh_processing()
        return true

    func bind_confirmed_sfx(audio: Node, owner: Control) -> void:
        if moving() and _sfx_lease.bind(audio,owner):
            _sfx_lease.loop("ship_heavy",-20.0,MOVE_TIME)

    func _exit_tree() -> void:
        _sfx_lease.cancel()
        for entry in _hits:
            SfxLease.cancel_record(entry)

    func stop_move() -> void:
        _sfx_lease.cancel()
        if moving() and _moving.get_parent()==get_parent():
            _moving.position=_end
            _moving.rotation.y=_rest_yaw
            if int(_moving.get_meta("m07_damage",4))<4:
                Art.pose(_moving,"idle",0.0)
            _moving.remove_meta(MOVE_FLAG)
        _moving=null
        _move_elapsed=0.0
        _refresh_processing()

    func play_hit(id: String, kind: String, side: int=1) -> bool:
        var model: Node3D=_model_for(id)
        if model==null or kind not in ["bullet","explosive"] or side not in [-1,1]:
            return false
        if _hits.size()>=MAX_HITS or model.has_meta(HIT_FLAG) or model.has_meta(MOVE_FLAG):
            return false
        # Called only after a confirmed HP loss by the order coordinator.
        # This API never reads or mutates private battle data.
        model.set_meta(HIT_FLAG,true)
        Art.pose_impact(model,kind,0.0,side)
        _hits.append({"model":model,"kind":kind,"side":side,"elapsed":0.0,"started":false})
        _refresh_processing()
        return true

    func bind_confirmed_hit_sfx(id: String,audio: Node,owner: Control,cue: String) -> void:
        for entry in _hits:
            var model: Variant=entry.get("model")
            if is_instance_valid(model) and str(model.name)=="Unidad3D_"+id and not bool(entry["started"]) and not entry.has("sfx"):
                var lease:=SfxLease.new()
                if lease.bind(audio,owner):
                    entry["sfx"]=lease
                    entry["cue"]=cue
                return

    func _water_is_public(cell: Variant) -> bool:
        var scene: Node=get_parent()
        if scene==null or not bool(scene.get_meta("visual_only",false)) or not cell is Vector2i:
            return false
        var cells: Dictionary=scene.get_meta("public_cells",{})
        var tile: Dictionary=cells.get(cell,{})
        return str(tile.get("kind",""))=="water" and bool(tile.get("seen",false)) and bool(tile.get("visible",false))

    # Caller must have committed an attack. Engine keeps defeated records
    # with HP=0; never synthesize wrecks from missing or hidden units.
    func take_defeated(id: String, after: Dictionary) -> Dictionary:
        var model: Node3D=_model_for(id)
        if model==null or not after.get("units") is Array:
            return {}
        var viewer: int=int(get_parent().get_meta("viewer",-1))
        if viewer not in [0,1]:
            return {}
        var cell: Vector2i=model.get_meta("cell")
        var matches: int=0
        for unit in after["units"]:
            if not unit is Dictionary:
                return {}
            if str(unit.get("id",""))!=id:
                continue
            matches+=1
            if str(unit.get("role",""))!="landing_ship" or not unit.get("hp") is int or int(unit["hp"])!=0:
                return {}
            if unit.get("pos")!=cell or not unit.get("faction") is int or int(unit["faction"])!=int(model.get_meta("faction",-1)):
                return {}
        if matches!=1:
            return {}
        if _moving==model:
            stop_move()
        for i in range(_hits.size()-1,-1,-1):
            if _hits[i].get("model")==model:
                SfxLease.cancel_record(_hits[i])
                _hits.remove_at(i)
        _ambient.erase(model)
        _cursor=posmod(_cursor,maxi(1,_ambient.size()))
        get_parent().remove_child(model)
        model.name="EfectoHundimientoM07_"+id
        for key in ["cell","selected","faction","visual_layer","tarvoka_m07_game_role","tarvoka_m07_visual_faction",MOVE_FLAG,HIT_FLAG]:
            if model.has_meta(key):
                model.remove_meta(key)
        model.set_meta(WRECK_FLAG,true)
        Art.set_damage(model,4,0.0)
        _refresh_processing()
        return {"model":model,"unit_id":id,"cell":cell,"viewer":viewer,"elapsed":0.0}

    func wreck_count() -> int:
        return _wrecks.size()

    # Ownership transfers only on success. Caller frees rejected wrecks.
    func adopt_wreck(entry: Dictionary) -> bool:
        var reference: Variant=entry.get("model")
        if not is_instance_valid(reference) or not reference is Node3D:
            return false
        var wreck: Node3D=reference as Node3D
        var scene: Node=get_parent()
        if scene==null or wreck.get_parent()!=null or wreck.is_queued_for_deletion() or _wrecks.size()>=MAX_WRECKS:
            return false
        var viewer: int=int(scene.get_meta("viewer",-1))
        if viewer not in [0,1] or not entry.get("viewer") is int or viewer!=int(entry["viewer"]) or not _water_is_public(entry.get("cell")):
            return false
        if not entry.get("unit_id") is String:
            return false
        var id: String=entry["unit_id"]
        if id.is_empty() or str(wreck.name)!="EfectoHundimientoM07_"+id:
            return false
        if not bool(wreck.get_meta(WRECK_FLAG,false)) or not wreck.has_meta("m07_art_revision") or int(wreck.get_meta("m07_damage",-1))!=4:
            return false
        if scene.find_child("Unidad3D_"+id,false,false)!=null or scene.find_child(str(wreck.name),false,false)!=null:
            return false
        for key in ["cell","selected","faction","visual_layer","tarvoka_m07_game_role",MOVE_FLAG,HIT_FLAG]:
            if wreck.has_meta(key):
                return false
        var cell: Vector2i=entry["cell"]
        if cell_span<=0.0 or not wreck.position.is_finite() or not Vector2(wreck.position.x,wreck.position.z).is_equal_approx(Vector2(cell)*cell_span):
            return false
        if not (entry.get("elapsed") is float or entry.get("elapsed") is int):
            return false
        var elapsed: float=float(entry["elapsed"])
        if not is_finite(elapsed) or elapsed<0.0 or elapsed>=SINK_TIME or not is_equal_approx(float(wreck.get_meta("m07_sink_phase",-1.0)),elapsed/SINK_TIME):
            return false
        scene.add_child(wreck)
        _wrecks.append(entry.duplicate())
        _refresh_processing()
        return true

    func bind_confirmed_wreck_sfx(model: Node3D,audio: Node,owner: Control) -> void:
        for entry in _wrecks:
            if entry.get("model")==model and not entry.has("sfx_wreck"):
                var lease:=SfxLease.new()
                if lease.bind(audio,owner):
                    entry["sfx_wreck"]=lease
                return

    func take_wrecks_for_refresh() -> Array[Dictionary]:
        var carried: Array[Dictionary]=[]
        for entry in _wrecks:
            var reference: Variant=entry.get("model")
            if not is_instance_valid(reference):
                continue
            var wreck: Node3D=reference as Node3D
            if wreck==null or wreck.is_queued_for_deletion() or wreck.get_parent()!=get_parent():
                continue
            get_parent().remove_child(wreck)
            carried.append(entry)
        _wrecks.clear()
        _refresh_processing()
        return carried

    func advance_wrecks(delta: float) -> void:
        if not is_finite(delta) or delta<0.0:
            return
        for index in range(_wrecks.size()-1,-1,-1):
            var entry: Dictionary=_wrecks[index]
            var reference: Variant=entry.get("model")
            if not is_instance_valid(reference):
                _wrecks.remove_at(index)
                continue
            var wreck: Node3D=reference as Node3D
            if wreck==null or wreck.is_queued_for_deletion() or wreck.get_parent()!=get_parent():
                _wrecks.remove_at(index)
                continue
            var elapsed: float=float(entry["elapsed"])
            var next: float=elapsed+minf(delta,SINK_TIME)
            # Present a partial sink even after a stalled frame.
            if elapsed<SINK_TIME*0.5 and next>=SINK_TIME:
                next=SINK_TIME*0.5
            var phase: float=clampf(next/SINK_TIME,0.0,1.0)
            var visible: bool=_water_is_public(entry.get("cell")) and int(get_parent().get_meta("viewer",-1))==int(entry["viewer"])
            if not visible or phase>=1.0:
                Art.set_damage(wreck,4,1.0)
                get_parent().remove_child(wreck)
                wreck.queue_free()
                _wrecks.remove_at(index)
            else:
                Art.set_damage(wreck,4,phase)
                if entry.has("sfx_wreck"):
                    entry["sfx_wreck"].once_at(phase,0.24,"sinking_hull",-15.0)
                entry["elapsed"]=next
                _wrecks[index]=entry
        _refresh_processing()

    func advance_ambient(delta: float) -> void:
        if _ambient.is_empty() or not is_finite(delta) or delta<=0.0:
            return
        _clock=fposmod(_clock+fposmod(delta,AMBIENT_PERIOD),AMBIENT_PERIOD)
        _pending+=minf(delta,AMBIENT_INTERVAL)
        if _pending<AMBIENT_INTERVAL:
            return
        _pending=fposmod(_pending,AMBIENT_INTERVAL)
        for i in range(mini(_ambient.size(),AMBIENT_BATCH)):
            if _ambient.is_empty():
                break
            var index: int=posmod(_cursor,_ambient.size())
            var reference: Variant=_ambient[index]
            if not is_instance_valid(reference) or not _public(reference as Node3D) or int(reference.get_meta("m07_damage",0))<2:
                _ambient.remove_at(index)
                _cursor=index
                continue
            var model: Node3D=reference as Node3D
            _cursor=(index+1)%_ambient.size()
            if model.has_meta(MOVE_FLAG) or model.has_meta(HIT_FLAG):
                continue
            var cell: Vector2i=model.get_meta("cell")
            var phase: float=fposmod(_clock/AMBIENT_PERIOD+float(cell.x*3+cell.y*5)*0.071,1.0)
            Art.animate_damage(model,phase)
        _refresh_processing()

    func advance(delta: float) -> void:
        if not is_finite(delta) or delta<0.0:
            return
        if moving():
            if not _public(_moving):
                stop_move()
            else:
                var next_elapsed: float=minf(MOVE_TIME,_move_elapsed+minf(delta,MOVE_TIME))
                if is_zero_approx(_move_elapsed) and next_elapsed>=MOVE_TIME:
                    next_elapsed=MOVE_TIME*0.5
                _move_elapsed=next_elapsed
                var t: float=_move_elapsed/MOVE_TIME
                _moving.position=_start.lerp(_end,smoothstep(0.0,1.0,t))
                Art.pose(_moving,"move",t)
                _sfx_lease.live()
                Art.animate_damage(_moving,t)
                if t>=1.0:
                    stop_move()
        for index in range(_hits.size()-1,-1,-1):
            var entry: Dictionary=_hits[index]
            var reference: Variant=entry["model"]
            if not is_instance_valid(reference):
                SfxLease.cancel_record(entry)
                _hits.remove_at(index)
                continue
            var model: Node3D=reference as Node3D
            var elapsed: float=minf(HIT_TIME,float(entry["elapsed"])+minf(delta,HIT_TIME))
            var live: bool=_public(model)
            # A delayed first frame must still show a real impact before
            # clearing it. A bullet is visible only in the first 35%.
            if live and not bool(entry.get("started",false)):
                if entry.has("sfx"):
                    entry["sfx"].cue(str(entry["cue"]),-12.0)
                entry["started"]=true
                if elapsed>=HIT_TIME*0.35:
                    elapsed=HIT_TIME*0.10
            if not live or elapsed>=HIT_TIME:
                SfxLease.cancel_record(entry)
                if is_instance_valid(model) and model.get_parent()==get_parent():
                    Art.pose_impact(model,str(entry["kind"]),1.0,int(entry["side"]))
                    model.remove_meta(HIT_FLAG)
                _hits.remove_at(index)
                continue
            entry["elapsed"]=elapsed
            _hits[index]=entry
            Art.pose_impact(model,str(entry["kind"]),elapsed/HIT_TIME,int(entry["side"]))
            if bool(entry["started"]) and entry.has("sfx"):
                entry["sfx"].fire_if_visible(model,NodePath("Buque/Dano/Fuego"),HIT_TIME-elapsed)
        advance_wrecks(delta)
        advance_ambient(delta)
        _refresh_processing()

    func _process(delta: float) -> void:
        advance(delta)

class BomberActions extends Node:
    const Art=preload("res://scripts/ui/A08BomberV1.gd")
    const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
    var _sfx_lease:=SfxLease.new()
    # The board presents observable AI actions every 0.60 s. Keep the
    # existing full-length player poses and fit enemy playback to that
    # fixed window, with slack before the next authoritative refresh.
    const AI_MOVE_TIME:float=0.55
    const AI_ATTACK_TIME:float=0.55
    const AI_COUNTER_ATTACK_TIME:float=0.34
    const AI_COUNTER_IMPACT_TIME:float=0.20
    const AI_IMPACT_DELAY:float=0.10
    const AI_IMPACT_TIME:float=0.38
    # Injected from the owning terrain builder; no global class cache needed.
    var cell_span:float=0.0
    var _active: Dictionary={}
    var _hits: Dictionary={}
    var _damaged: Array[Node3D]=[]
    var _clock: float=0.0
    var _pending: float=0.0

    func _ready() -> void:
        for child in get_parent().get_children():
            if child is Node3D and Art.has_model(child) and Art.stage(child)>=2:
                _damaged.append(child as Node3D)
        _refresh()

    func _public(id: String) -> Node3D:
        if id.is_empty() or get_parent()==null:
            return null
        var actor:=get_parent().get_node_or_null("Unidad3D_"+id) as Node3D
        if not Art.has_model(actor) or actor.is_queued_for_deletion() or actor.get_meta("visual_layer","")!="air" or Art.stage(actor)>=4:
            return null
        return actor

    func active() -> bool:
        return not _active.is_empty() and is_instance_valid(_active.get("actor"))

    func impact_active() -> bool:
        return not _hits.is_empty()

    func _refresh() -> void:
        set_process(active() or impact_active() or not _damaged.is_empty())

    func play(id: String,kind: String,origin: Vector3,heading: Vector2i=Vector2i.ZERO) -> bool:
        if kind not in ["move","attack"] or not origin.is_finite():
            return false
        var actor:=_public(id)
        if actor==null:
            return false
        _finish()
        if kind=="move" and origin.distance_to(actor.position)<0.005:
            return false
        _active={"actor":actor,"kind":kind,"origin":origin,"dest":actor.position,"rot":actor.rotation,"time":0.0,
            "duration":0.85 if kind=="move" else 1.10}
        if heading!=Vector2i.ZERO:
            actor.rotation.y=atan2(-float(heading.x),-float(heading.y))
        actor.set_meta("tarvoka_a08_live_action",kind)
        advance(0.0)
        return true

    func play_observed_move(id:String,origin:Vector2i,target:Vector2i,world:Vector3,heading:Vector2i) -> bool:
        var actor:=_public(id)
        if actor==null or active() or actor.get_meta("faction",-1)!=1 or actor.get_meta("cell")!=target or not world.is_finite():
            return false
        var delta:Vector2i=target-origin
        if delta==Vector2i.ZERO or (delta.x!=0 and delta.y!=0) or heading!=Vector2i(signi(delta.x),signi(delta.y)):
            return false
        if not is_finite(cell_span) or cell_span<=0.0:
            return false
        var expected:Vector2=Vector2(origin)*cell_span
        if not Vector2(world.x,world.z).is_equal_approx(expected):
            return false
        if not play(id,"move",world,heading):
            return false
        _active["duration"]=AI_MOVE_TIME
        # Preserve the canonical idle orientation while easing into and out
        # of the public movement heading. No orientation is saved in state.
        _active["observed_heading"]=actor.rotation.y
        advance(0.0)
        return true

    func play_observed_attack(id:String,origin:Vector3,heading:Vector2i,has_counter:bool) -> bool:
        if not play(id,"attack",origin,heading):
            return false
        _active["duration"]=AI_COUNTER_ATTACK_TIME if has_counter else AI_ATTACK_TIME
        return true

    func queue_observed_impact(id:String,after_primary:bool=false) -> bool:
        if not queue_impact(id,0.0 if after_primary else AI_IMPACT_DELAY):
            return false
        var actor:=_public(id)
        if actor==null:
            return false
        var key:int=actor.get_instance_id()
        _hits[key]["duration"]=AI_COUNTER_IMPACT_TIME if after_primary else AI_IMPACT_TIME
        return true

    func queue_impact(id: String,delay: float=0.22) -> bool:
        var actor:=_public(id)
        if actor==null or not is_finite(delay):
            return false
        var key: int=actor.get_instance_id()
        if _hits.has(key):
            return false
        _hits[key]={"actor":actor,"time":-maxf(0.0,delay),"duration":0.48}
        _refresh()
        return true

    func bind_confirmed_hit_sfx(id: String,audio: Node,owner: Control,cue: String) -> void:
        var actor:=_public(id)
        if actor==null:
            return
        var key: int=actor.get_instance_id()
        if _hits.has(key) and not _hits[key].has("sfx"):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                _hits[key]["sfx"]=lease
                _hits[key]["cue"]=cue

    func bind_confirmed_sfx(audio: Node, owner: Control) -> void:
        if active() and _active.get("kind")=="move" and _sfx_lease.bind(audio,owner):
            _sfx_lease.loop("jet_heavy",-21.0,float(_active["duration"]))

    func _exit_tree() -> void:
        _sfx_lease.cancel()
        for hit in _hits.values():
            SfxLease.cancel_record(hit)

    func _finish() -> void:
        _sfx_lease.cancel()
        if active():
            var actor: Node3D=_active["actor"]
            actor.position=_active["dest"]
            actor.rotation=_active["rot"]
            actor.remove_meta("tarvoka_a08_live_action")
            Art.pose(actor,"idle",0.0,Art.stage(actor))
        _active.clear()

    func advance(delta: float) -> void:
        if not is_finite(delta) or delta<0.0:
            return
        var primary_id: int=0
        var consumed: float=0.0
        if active():
            var actor: Node3D=_active["actor"]
            primary_id=actor.get_instance_id()
            var kind: String=_active["kind"]
            var duration:float=float(_active["duration"])
            consumed=minf(delta,maxf(0.0,duration-float(_active["time"])))
            _active["time"]=float(_active["time"])+delta
            var t: float=clampf(float(_active["time"])/duration,0.0,1.0)
            if kind=="move":
                var origin: Vector3=_active["origin"]
                var dest: Vector3=_active["dest"]
                actor.position=origin.lerp(dest,t*t*(3.0-2.0*t))+Vector3(0,0.15*sin(PI*t),0)
                if _active.has("observed_heading"):
                    var rest:Vector3=_active["rot"]
                    var weight:float=smoothstep(0.0,0.18,t)*(1.0-smoothstep(0.70,1.0,t))
                    actor.rotation.y=lerp_angle(rest.y,float(_active["observed_heading"]),weight)
            Art.pose(actor,kind,t,Art.stage(actor))
            _sfx_lease.live()
            if t>=1.0:
                _finish()
        elif not _active.is_empty():
            _sfx_lease.cancel()
            _active.clear()
        for key in _hits.keys():
            var hit: Dictionary=_hits[key]
            if not is_instance_valid(hit.get("actor")):
                SfxLease.cancel_record(hit)
                _hits.erase(key)
                continue
            var actor: Node3D=hit["actor"]
            if actor.is_queued_for_deletion():
                SfxLease.cancel_record(hit)
                _hits.erase(key)
                continue
            if not SfxLease.public_actor(actor,get_parent()) or Art.stage(actor)>=4:
                SfxLease.cancel_record(hit)
            var step: float=delta
            if int(key)==primary_id:
                if active():
                    continue
                step=maxf(0.0,delta-consumed)
            hit["time"]=float(hit["time"])+step
            var elapsed: float=hit["time"]
            var hit_duration:float=float(hit["duration"])
            # Actual native impact pose exposes its flash from the first
            # nonnegative tick (phase is clamped to at least 0.01 below).
            if elapsed>=0.0 and hit.has("sfx"):
                hit["sfx"].once_at(elapsed,0.0,str(hit["cue"]),-15.0)
            if elapsed>=hit_duration:
                SfxLease.cancel_record(hit)
                Art.pose(actor,"idle",0.0,Art.stage(actor))
                actor.remove_meta("tarvoka_a08_live_hit")
                _hits.erase(key)
            elif elapsed>=0.0:
                actor.set_meta("tarvoka_a08_live_hit",true)
                var phase:float=maxf(0.01,elapsed/hit_duration)
                Art.pose(actor,"impact",phase,Art.stage(actor))
                Art.emphasize_tactical_impact(actor,phase)
                if hit.has("sfx"):
                    hit["sfx"].fire_if_visible(actor,NodePath("Effects/Fire"),hit_duration-elapsed)
        _refresh()

    func _process(delta: float) -> void:
        advance(delta)
        _clock+=maxf(delta,0.0)
        _pending+=maxf(delta,0.0)
        if _pending>=0.125:
            _pending=fposmod(_pending,0.125)
            for i in range(_damaged.size()-1,-1,-1):
                var actor: Node3D=_damaged[i]
                if not is_instance_valid(actor) or actor.is_queued_for_deletion() or Art.stage(actor)<2:
                    _damaged.remove_at(i)
                elif not actor.has_meta("tarvoka_a08_live_action") and not actor.has_meta("tarvoka_a08_live_hit"):
                    Art.ambient(actor,_clock)
            _refresh()

# A defeated, previously public A08 is retained only as a short-lived FX.
# This root owns its meshes; it has no selectable unit or tactical state.
class BomberWrecks extends Node3D:
    const Art=preload("res://scripts/ui/A08BomberV1.gd")
    const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
    const DELAY: float=0.22
    const FALL: float=1.2
    const LIFE: float=2.0
    var _entries: Array[Dictionary]=[]

    func count() -> int:
        return _entries.size()

    func adopt(record: Dictionary,ground_y: float) -> bool:
        var actor:=record.get("model") as Node3D
        if not Art.has_model(actor) or actor.get_parent()!=null or not is_finite(ground_y):
            return false
        var origin: Vector3=record.get("origin",Vector3.ZERO)
        var elapsed: float=float(record.get("elapsed",0.0))
        if not origin.is_finite() or not is_finite(elapsed) or elapsed<0.0 or elapsed>=LIFE:
            return false
        var prior_stage:Variant=record.get("prior_stage",Art.stage(actor))
        if not prior_stage is int or int(prior_stage)<0 or int(prior_stage)>3:
            return false
        record["prior_stage"]=prior_stage
        actor.name="A08_Wreck_%d"%actor.get_instance_id()
        for key in ["cell","faction","selected","visual_layer","tarvoka_a08_live_action","tarvoka_a08_live_hit"]:
            actor.remove_meta(key)
        actor.set_meta("tarvoka_a08_crash_visual_only",true)
        add_child(actor)
        record["ground_y"]=ground_y
        record["elapsed"]=elapsed
        _entries.append(record)
        _apply(record)
        set_process(true)
        return true

    func bind_confirmed_wreck_sfx(model: Node3D,audio: Node,owner: Control) -> void:
        for entry in _entries:
            if entry.get("model")==model and not entry.has("sfx_wreck"):
                var lease:=SfxLease.new()
                if lease.bind(audio,owner):
                    entry["sfx_wreck"]=lease
                return

    func _apply(record: Dictionary) -> void:
        var actor: Node3D=record["model"]
        var elapsed: float=record["elapsed"]
        var origin: Vector3=record["origin"]
        var t: float=clampf((elapsed-DELAY)/FALL,0.0,1.0)
        var target:=Vector3(origin.x,float(record["ground_y"]),origin.z)
        # Retain the actual prior aircraft during the impact lead-in. It
        # is visual-only from adoption onward; never disappear/reappear.
        actor.visible=true
        actor.position=origin.lerp(target,t*t)
        if elapsed<DELAY:
            var phase:float=0.05+0.60*elapsed/DELAY
            Art.pose(actor,"impact",phase,int(record["prior_stage"]))
            Art.emphasize_tactical_impact(actor,phase)
            return
        Art.pose(actor,"destroy",t,4)
        Art.emphasize_tactical_wreck(actor,t,elapsed)
        if record.has("sfx_wreck"):
            record["sfx_wreck"].fire_if_visible(actor,NodePath("Effects/Fire"),maxf(0.0,LIFE-elapsed))
            record["sfx_wreck"].once_at(t,1.0,"airframe_crash",-14.0)

    func advance(delta: float) -> void:
        if not is_finite(delta) or delta<0.0:
            return
        for i in range(_entries.size()-1,-1,-1):
            var record: Dictionary=_entries[i]
            var actor: Node3D=record["model"]
            if not is_instance_valid(actor):
                _cancel_wreck_audio(record)
                _entries.remove_at(i)
                continue
            var before: float=float(record["elapsed"])
            record["elapsed"]=before+delta
            if float(record["elapsed"])>=LIFE:
                # Preserve the approved absolute visual lifetime. A late frame
                # may cross contact and expiry together; finish the contact pose
                # and its one-shot without keeping an expired wreck or fire.
                if before<DELAY+FALL and record.has("sfx_wreck") and record["sfx_wreck"].live():
                    record["elapsed"]=LIFE
                    _apply(record)
                _cancel_wreck_audio(record)
                actor.queue_free()
                _entries.remove_at(i)
            else:
                _apply(record)
        if _entries.is_empty():
            set_process(false)
            queue_free()

    func take_for_refresh() -> Array[Dictionary]:
        var carried: Array[Dictionary]=[]
        for record in _entries:
            var actor: Node3D=record["model"]
            if is_instance_valid(actor) and actor.get_parent()==self and not actor.is_queued_for_deletion():
                remove_child(actor)
                carried.append(record)
            else:
                _cancel_wreck_audio(record)
        _entries.clear()
        set_process(false)
        return carried

    func _cancel_wreck_audio(record: Dictionary) -> void:
        if record.has("sfx_wreck"):
            record["sfx_wreck"].cancel()

    func _exit_tree() -> void:
        for record in _entries:
            _cancel_wreck_audio(record)

    func _process(delta: float) -> void:
        advance(delta)

class FighterActions extends Node:
    const Art=preload("res://scripts/ui/UnitModels3D.gd")
    const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
    var _sfx_lease:=SfxLease.new()
    var _sfx_fired:=false
    const MOVE_TIME: float=0.85
    const ATTACK_TIME: float=1.1
    const HIT_TIME: float=0.48
    const AMBIENT_INTERVAL: float=0.125
    const FLAG: String="tarvoka_a07_live_action"
    const HIT_FLAG: String="tarvoka_a07_live_hit"
    var _model: Node3D
    var _kind: String=""
    var _elapsed: float=0.0
    var _origin: Vector3
    var _destination: Vector3
    var _original_rotation: Vector3
    var _damaged: Array[Node3D]=[]
    var _impacts: Dictionary={}
    var _ambient_time: float=0.0
    var _ambient_pending: float=0.0

    func _ready() -> void:
        # Fixed public models only, no scene scan each frame. A clean fleet
        # has zero idle animation processing.
        for child in get_parent().get_children():
            if child is Node3D and child.has_meta("fighter_art_revision"):
                var stage: int=Art.fighter_damage_stage(child)
                if stage>=2 and stage<4:
                    _damaged.append(child as Node3D)
        _refresh_processing()

    func active() -> bool:
        return is_instance_valid(_model) and not _model.is_queued_for_deletion()

    func impact_active() -> bool:
        return not _impacts.is_empty()

    func ambient_count() -> int:
        return _damaged.size()

    func _refresh_processing() -> void:
        set_process(active() or impact_active() or not _damaged.is_empty())

    func _public_aircraft(unit_id: String) -> Node3D:
        if unit_id.is_empty() or get_parent()==null:
            return null
        var candidate:=get_parent().find_child("Unidad3D_"+unit_id,false,false) as Node3D
        if not is_instance_valid(candidate) or candidate.is_queued_for_deletion() or (
                not candidate.has_meta("fighter_art_revision") or
                candidate.get_meta("visual_layer","")!="air" or
                Art.fighter_damage_stage(candidate)>=4):
            return null
        return candidate

    func play(unit_id: String,kind: String,from_position: Vector3,
            heading: Vector2i=Vector2i(0,-1)) -> bool:
        if not kind in ["move","attack"] or not from_position.is_finite():
            return false
        var candidate:=_public_aircraft(unit_id)
        if candidate==null:
            return false
        if kind=="move" and from_position.distance_to(candidate.position)<0.005 and (not active() or candidate!=_model):
            return false
        stop()
        if kind=="move" and from_position.distance_to(candidate.position)<0.005:
            return false
        _model=candidate
        _kind=kind
        _origin=from_position
        _destination=candidate.position
        _original_rotation=candidate.rotation
        _elapsed=0.0
        if heading!=Vector2i.ZERO:
            # Native nose points to local -Z.
            candidate.rotation.y=atan2(-float(heading.x),-float(heading.y))
        candidate.set_meta(FLAG,kind)
        _refresh_processing()
        advance(0.0)
        return true

    func queue_impact(unit_id: String,heavy: bool,delay: float=0.25) -> bool:
        var aircraft:=_public_aircraft(unit_id)
        if aircraft==null or not is_finite(delay):
            return false
        var key: int=aircraft.get_instance_id()
        if _impacts.has(key):
            return false
        _impacts[key]={"aircraft":aircraft,"elapsed":-maxf(0.0,delay),
            "kind":"hit_explosive" if heavy else "hit_bullet"}
        _refresh_processing()
        return true

    func bind_confirmed_hit_sfx(id: String,audio: Node,owner: Control,cue: String) -> void:
        var aircraft:=_public_aircraft(id)
        if aircraft==null:
            return
        var key: int=aircraft.get_instance_id()
        if _impacts.has(key) and not _impacts[key].has("sfx"):
            var lease:=SfxLease.new()
            if lease.bind(audio,owner):
                _impacts[key]["sfx"]=lease
                _impacts[key]["cue"]=cue

    func bind_confirmed_sfx(audio: Node, owner: Control) -> void:
        if active() and _sfx_lease.bind(audio,owner):
            _sfx_fired=false
            if _kind=="move":
                _sfx_lease.loop("jet_light",-20.0,MOVE_TIME)

    func _exit_tree() -> void:
        _sfx_lease.cancel()
        for entry in _impacts.values():
            SfxLease.cancel_record(entry)

    func _finish_primary() -> void:
        _sfx_lease.cancel()
        _sfx_fired=false
        if active():
            _model.position=_destination
            _model.rotation=_original_rotation
            Art.restore_model_pose("fighter",_model)
            _model.remove_meta(FLAG)
        _model=null
        _kind=""
        _elapsed=0.0

    func advance(delta: float) -> void:
        if not is_finite(delta) or delta<0.0:
            return
        var step: float=delta
        # Only the unconsumed part of a frame advances a deferred self-hit.
        # Parallel target impacts continue to use the entire frame interval.
        var primary_id: int=0
        var primary_consumed: float=0.0
        if active():
            primary_id=_model.get_instance_id()
            var duration: float=MOVE_TIME if _kind=="move" else ATTACK_TIME
            primary_consumed=minf(step,maxf(0.0,duration-_elapsed))
            _elapsed+=step
            var t: float=clampf(_elapsed/duration,0.0,1.0)
            if _kind=="move":
                var ease: float=t*t*(3.0-2.0*t)
                _model.position=_origin.lerp(_destination,ease)+Vector3(0,0.18*sin(PI*t),0)
            Art.pose_model("fighter",_model,_kind,t)
            _sfx_lease.live()
            if _kind=="attack" and not _sfx_fired and t>=0.14:
                _sfx_lease.cue("missile",-12.0)
                _sfx_fired=true
            if t>=1.0:
                _finish_primary()
        elif not _kind.is_empty():
            _finish_primary()
        # Counterfire against the attacking A07 must wait until its own
        # attack pose is complete; another visible target may react in parallel.
        for key in _impacts.keys():
            var entry: Dictionary=_impacts[key]
            var reference: Variant=entry["aircraft"]
            if not is_instance_valid(reference):
                SfxLease.cancel_record(entry)
                _impacts.erase(key)
                continue
            var aircraft:=reference as Node3D
            if aircraft==null or aircraft.is_queued_for_deletion():
                SfxLease.cancel_record(entry)
                _impacts.erase(key)
                continue
            if not SfxLease.public_actor(aircraft,get_parent()) or Art.fighter_damage_stage(aircraft)>=4:
                SfxLease.cancel_record(entry)
            var impact_step: float=step
            if int(key)==primary_id:
                if active():
                    continue
                impact_step=maxf(0.0,step-primary_consumed)
            var elapsed: float=float(entry["elapsed"])+impact_step
            entry["elapsed"]=elapsed
            if elapsed<0.0:
                continue
            # UnitModels3D shows the hit flash only above phase 0.04.
            # Keep the crossing even when a delayed frame skips the flash.
            if elapsed/HIT_TIME>0.04 and entry.has("sfx"):
                entry["sfx"].once_at(elapsed,0.0,str(entry["cue"]),-15.0)
            if elapsed>=HIT_TIME:
                SfxLease.cancel_record(entry)
                Art.restore_model_pose("fighter",aircraft)
                aircraft.remove_meta(HIT_FLAG)
                _impacts.erase(key)
            else:
                aircraft.set_meta(HIT_FLAG,entry["kind"])
                Art.pose_model("fighter",aircraft,str(entry["kind"]),elapsed/HIT_TIME)
                if elapsed/HIT_TIME>0.04 and entry.has("sfx"):
                    entry["sfx"].fire_if_visible(aircraft,NodePath("FighterAirframe/FighterDamageFlame"),HIT_TIME-elapsed)
        _refresh_processing()

    func advance_ambient(delta: float) -> void:
        if _damaged.is_empty():
            return
        if not is_finite(delta) or delta<0.0:
            return
        var step: float=delta
        _ambient_time+=step
        _ambient_pending+=step
        if _ambient_pending<AMBIENT_INTERVAL:
            return
        _ambient_pending=fposmod(_ambient_pending,AMBIENT_INTERVAL)
        for i in range(_damaged.size()-1,-1,-1):
            var reference: Variant=_damaged[i]
            if not is_instance_valid(reference):
                _damaged.remove_at(i)
                continue
            var aircraft:=reference as Node3D
            if aircraft==null or aircraft.is_queued_for_deletion():
                _damaged.remove_at(i)
                continue
            var stage: int=Art.fighter_damage_stage(aircraft)
            if stage<2 or stage>=4:
                _damaged.remove_at(i)
            else:
                Art.animate_fighter_damage(aircraft,_ambient_time)
        _refresh_processing()

    func stop() -> void:
        _finish_primary()
        for entry in _impacts.values():
            SfxLease.cancel_record(entry)
            var reference: Variant=entry["aircraft"]
            if not is_instance_valid(reference):
                continue
            var aircraft:=reference as Node3D
            if aircraft!=null and not aircraft.is_queued_for_deletion():
                Art.restore_model_pose("fighter",aircraft)
                aircraft.remove_meta(HIT_FLAG)
        _impacts.clear()
        _refresh_processing()

    func _process(delta: float) -> void:
        if not _kind.is_empty() or impact_active():
            advance(delta)
        advance_ambient(delta)

# Transient crash effect: adopt only an already rendered, detached model
# after a confirmed defeat. No new unit ID, gameplay actor, save or collider.
class FighterWrecks extends Node3D:
    const Art=preload("res://scripts/ui/UnitModels3D.gd")
    const FALL_TIME: float=1.0
    const HOLD_TIME: float=0.65
    const MAX_WRECKS: int=2
    const SfxLease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
    var _entries: Array[Dictionary]=[]

    func _ready() -> void:
        set_process(false)

    func count() -> int:
        return _entries.size()

    # Ownership transfers only on success. Caller frees on rejection.
    func adopt(aircraft: Node3D, origin: Vector3, ground_y: float,
            delay: float=0.25) -> bool:
        if not is_instance_valid(aircraft) or aircraft.is_queued_for_deletion() or aircraft.get_parent()!=null or (
                not aircraft.has_meta("fighter_art_revision") or
                not origin.is_finite() or not is_finite(ground_y) or not is_finite(delay) or
                ground_y>=origin.y or _entries.size()>=MAX_WRECKS):
            return false
        # Never let visual remains impersonate a selectable tactical unit.
        aircraft.name="A07_CrashFX_%d"%aircraft.get_instance_id()
        for key in ["cell","faction","selected","visual_layer",
                "tarvoka_a07_live_action","tarvoka_a07_live_hit",
                "tarvoka_fighter_visual_faction"]:
            aircraft.remove_meta(key)
        aircraft.set_meta("tarvoka_a07_crash_visual_only",true)
        add_child(aircraft)
        aircraft.position=origin
        Art.set_fighter_damage(aircraft,4)
        Art.pose_fighter(aircraft,"destroy",0.0)
        aircraft.hide()
        _entries.append({"model":aircraft,"origin":origin,"ground_y":ground_y,
            "elapsed":-maxf(0.0,delay)})
        set_process(true)
        return true

    func bind_confirmed_wreck_sfx(model: Node3D,audio: Node,owner: Control) -> void:
        for entry in _entries:
            if entry.get("model")==model and not entry.has("sfx_wreck"):
                var lease:=SfxLease.new()
                if lease.bind(audio,owner):
                    entry["sfx_wreck"]=lease
                return

    func advance(delta: float) -> void:
        if not is_finite(delta) or delta<0.0:
            return
        for i in range(_entries.size()-1,-1,-1):
            var entry: Dictionary=_entries[i]
            var reference: Variant=entry["model"]
            if not is_instance_valid(reference):
                _cancel_wreck_audio(entry)
                _entries.remove_at(i)
                continue
            var aircraft:=reference as Node3D
            if aircraft==null or aircraft.is_queued_for_deletion():
                _cancel_wreck_audio(entry)
                _entries.remove_at(i)
                continue
            var before: float=float(entry["elapsed"])
            var elapsed: float=before+delta
            entry["elapsed"]=elapsed
            if elapsed<0.0:
                continue
            var expired: bool=elapsed>=FALL_TIME+HOLD_TIME
            # Complete a crossed ground-contact marker but never extend the
            # approved visual lifetime to accommodate the audio callback.
            if expired and not (before<FALL_TIME and entry.has("sfx_wreck") and entry["sfx_wreck"].live()):
                _cancel_wreck_audio(entry)
                aircraft.queue_free()
                _entries.remove_at(i)
                continue
            aircraft.show()
            var t: float=clampf(elapsed/FALL_TIME,0.0,1.0)
            var origin: Vector3=entry["origin"]
            aircraft.position=origin
            aircraft.position.y=lerpf(origin.y,float(entry["ground_y"]),t*t)
            Art.pose_fighter(aircraft,"destroy",t)
            if entry.has("sfx_wreck"):
                entry["sfx_wreck"].fire_if_visible(aircraft,NodePath("FighterAirframe/FighterDamageFlame"),maxf(0.0,FALL_TIME+HOLD_TIME-elapsed))
                entry["sfx_wreck"].once_at(t,1.0,"airframe_crash",-14.0)
            Art.animate_fighter_damage(aircraft,elapsed)
            if expired:
                _cancel_wreck_audio(entry)
                aircraft.queue_free()
                _entries.remove_at(i)
        if _entries.is_empty():
            set_process(false)
            queue_free()

    func _cancel_wreck_audio(entry: Dictionary) -> void:
        if entry.has("sfx_wreck"):
            entry["sfx_wreck"].cancel()

    func _exit_tree() -> void:
        for entry in _entries:
            _cancel_wreck_audio(entry)

    func _process(delta: float) -> void:
        advance(delta)

static func world_at(cell: Vector2i) -> Vector3:
    return Vector3(float(cell.x)*CELL,0.0,float(cell.y)*CELL)

static func _cell_height(tile: Dictionary) -> float:
    var kind: String = str(tile.get("kind","unknown"))
    match kind:
        "mountain":
            return 0.80
        "road":
            return 0.14
        "forest":
            return 0.23
        "plain":
            return 0.19
        "water":
            return WATER_LEVEL
    return FOG_LEVEL

static func _vertex_height(cells: Dictionary, at: Vector2i) -> float:
    var total := 0.0
    var count := 0
    var top := INF
    for dy in [-1,0]:
        for dx in [-1,0]:
            var record: Dictionary = cells.get(at+Vector2i(dx,dy),{})
            var kind: String = str(record.get("kind","unknown"))
            if kind in ["unknown","water"]:
                continue
            total += _cell_height(record)
            count += 1
            if kind == "road":
                top = minf(top,0.25)
            # Level ground under a building: next to a mountain, the slope
            # came up through its floor and covered part of it.
            if record.has("building"):
                top = minf(top,_cell_height(record))
    return WATER_LEVEL if count == 0 else minf(total/float(count),top)

static func _corners(cells: Dictionary, cell: Vector2i) -> PackedFloat32Array:
    return PackedFloat32Array([
        _vertex_height(cells,cell),
        _vertex_height(cells,cell+Vector2i(1,0)),
        _vertex_height(cells,cell+Vector2i(1,1)),
        _vertex_height(cells,cell+Vector2i(0,1))])

static func height_at(cells: Dictionary, cell: Vector2i,
        x: float = 0.0, z: float = 0.0) -> float:
    var record: Dictionary = cells.get(cell,{})
    if str(record.get("kind","unknown")) in ["water","unknown"]:
        return _cell_height(record)
    return SurfaceSampler.height(_cell_height(record),_corners(cells,cell),
        x,z,CELL*0.5)

# Snow and pale sand under the midday sun went past full white: 70 % of a
# winter map, 47 % of a desert and 28 % of an archipelago showed no texture
# at all. The lightest grounds keep their hue and give up only the excess
# brightness; every colour below the knee is untouched.
const SUNLIT_KNEE := 0.62
const SUNLIT_SLOPE := 0.12

static func _sunlit(tint: Color) -> Color:
    var light: float = tint.get_luminance()
    if light <= SUNLIT_KNEE:
        return tint
    var scale: float = (SUNLIT_KNEE+(light-SUNLIT_KNEE)*SUNLIT_SLOPE)/light
    return Color(tint.r*scale,tint.g*scale,tint.b*scale,tint.a)

static func _biome_color(kind: String,cell: Vector2i,
        biome: String) -> Color:
    if kind == "unknown":
        return COLORS["unknown"]
    if biome == Biomes.TEMPERATE:
        return COLORS.get(kind,COLORS["plain"])
    return _sunlit(Biomes.tile_color(kind,cell.x,cell.y,biome))

static func _tint(record: Dictionary,biome: String = Biomes.TEMPERATE) -> Color:
    var tint: Color = _biome_color(str(record.get("kind","unknown")),
        record.get("cell",Vector2i.ZERO),biome)
    if not bool(record.get("visible",false)) and bool(record.get("seen",false)):
        tint = tint.darkened(0.60)
    return tint

# V17: every visible LAND corner gets one deterministic, world-space
# palette sample. Neighbouring 8x8 chunks cannot assign different colours
# to a shared corner, and unexplored tiles never enter the sample.
# Water reads as alluvial shoreline and roads as a dusty verge, instead of
# spilling water-blue or dark asphalt across the surrounding ground.
static func _shared_corner_tint(cells: Dictionary, corner: Vector2i,
        biome: String = Biomes.TEMPERATE) -> Color:
    var total := Color(0.0,0.0,0.0,0.0)
    var weight_sum := 0.0
    for dy in [-1,0]:
        for dx in [-1,0]:
            var tile: Dictionary = cells.get(corner+Vector2i(dx,dy),{})
            if not bool(tile.get("details",false)):
                continue
            var kind: String = str(tile.get("kind","unknown"))
            var tint: Color = _biome_color(
                kind,corner+Vector2i(dx,dy),biome)
            var weight := 1.0
            if kind == "water":
                tint = Color("#c6dce0") if biome == Biomes.WINTER else (
                    Color("#bbaa89") if biome != Biomes.COASTAL else Color("#7aa99b"))
                weight = 0.74
            elif kind == "mountain":
                # The ground around a mountain is the ground of the biome: its
                # rock colour belongs to the ridge, not to the grass.
                tint = _biome_color("plain",corner+Vector2i(dx,dy),biome)
            elif kind == "road":
                tint = Color("#abbac0") if biome == Biomes.WINTER else (
                    Color("#999481") if biome != Biomes.CANYON else Color("#b79b76"))
                weight = 0.88
            total += tint*weight
            weight_sum += weight
    if weight_sum <= 0.0:
        return _biome_color("plain",corner,biome)
    return total*(1.0/weight_sum)

static func _cached_corner_tint(cells: Dictionary,corner: Vector2i,
        cache: Dictionary,biome: String = Biomes.TEMPERATE) -> Color:
    if not cache.has(corner):
        cache[corner] = _shared_corner_tint(cells,corner,biome)
    return cache[corner]

static func _vertex(tool: SurfaceTool, at: Vector3,
        color: Color) -> void:
    tool.set_color(color)
    tool.set_uv(Vector2(at.x*0.06,at.z*0.06))
    tool.add_vertex(at)

static func _tri(tool: SurfaceTool, a: Vector3,b: Vector3,c: Vector3,
        color: Color) -> void:
    _vertex(tool,a,color)
    _vertex(tool,b,color)
    _vertex(tool,c,color)

static func _tri_tinted(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,
        ca: Color,cb: Color,cc: Color) -> void:
    _vertex(tool,a,ca)
    _vertex(tool,b,cb)
    _vertex(tool,c,cc)

static func _panel(tool: SurfaceTool, nw: Vector3,ne: Vector3,
        se: Vector3,sw: Vector3,color: Color) -> void:
    _tri(tool,nw,sw,ne,color)
    _tri(tool,ne,sw,se,color)

static func _finish(parent: Node3D, label: String,
        tool: SurfaceTool, count: int, kind: String, high_quality: bool = false,
        shared: StandardMaterial3D = null, own_normals: bool = false) -> void:
    if count == 0:
        return
    if not own_normals:
        tool.generate_normals()
    var mesh := MeshInstance3D.new()
    mesh.name = label
    mesh.mesh = tool.commit()
    var mat: StandardMaterial3D = shared
    if mat==null:
        mat = StandardMaterial3D.new()
        SurfaceFinish.apply(mat,kind,high_quality)
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    mesh.material_override = mat
    parent.add_child(mesh)

static func _road_color(biome: String) -> Color:
    if biome==Biomes.URBAN:
        return Color("#41494d")
    if biome==Biomes.DESERT:
        return Color("#8f826d")
    if biome == Biomes.WINTER:
        return Biomes.ROAD_DARK
    if biome == Biomes.CANYON:
        return Color("#777068")
    if biome == Biomes.COASTAL:
        return Color("#56676b")
    return Color("#5f6566")

static func _shore_color(biome: String) -> Color:
    if biome==Biomes.WETLAND:
        return Color("#8a8962")
    if biome==Biomes.TROPICAL:
        return Color("#91a67b")
    if biome==Biomes.ARCHIPELAGO:
        return _sunlit(Color("#e9d9aa"))
    if biome == Biomes.WINTER:
        return _sunlit(Biomes.FROZEN_SHORE)
    if biome == Biomes.CANYON:
        return Color("#c5a980")
    if biome == Biomes.COASTAL:
        return Color("#7fa896")
    return Color("#c4b18d")

# R1 (#1857): a confirmed move rebuilds the 3D scene, but most 8x8 sectors
# keep exactly the same public tiles. A sector mesh is a pure function of
# its tiles, the one-tile ring read by vertex heights and corner tints, the
# biome and the quality flag, so an identical sector is instantiated from a
# packed copy instead of regenerating its SurfaceTool geometry. Any change
# in fog, terrain or biome changes the key; equality is checked on the full
# key data, not only its hash. Sector meshes and materials are never edited
# after construction (weather uses its own overlay).
const CHUNK_CACHE_LIMIT := 96
static var _chunk_cache: Dictionary = {}
static var chunk_cache_hits: int = 0
static var chunk_cache_misses: int = 0
static var last_site_build_us: Dictionary = {}

static func clear_chunk_cache() -> void:
    _chunk_cache.clear()
    chunk_cache_hits = 0
    chunk_cache_misses = 0

static func _chunk_key_data(data: Dictionary, cells: Dictionary,
        biome: String, high_quality: bool) -> Array:
    var origin: Vector2i = data["origin"]
    var ring: Array = []
    for y in range(origin.y-1, origin.y+Adapter.CHUNK_SIDE+1):
        for x in range(origin.x-1, origin.x+Adapter.CHUNK_SIDE+1):
            ring.append(cells.get(Vector2i(x,y), null))
    return [biome, high_quality, origin, data.get("tile_count",0), data["cells"].size(), ring]

static func _chunk_corners(data: Dictionary) -> Array[Vector2i]:
    var corners: Array[Vector2i] = []
    for tile in data["cells"]:
        var kind: String = str(tile["kind"])
        if kind in ["unknown","water"] or not bool(tile.get("details",false)):
            continue
        var cell: Vector2i = tile["cell"]
        corners.append_array([cell,cell+Vector2i(1,0),cell+Vector2i(1,1),cell+Vector2i(0,1)])
    return corners

static func _build_chunk_cached(parent: Node3D, data: Dictionary,
        cells: Dictionary, corner_cache: Dictionary,
        biome: String, high_quality: bool, water_material: StandardMaterial3D,
        water_cache: Dictionary) -> Dictionary:
    var key_data: Array = _chunk_key_data(data,cells,biome,high_quality)
    var key: int = hash(key_data)
    var entry: Dictionary = _chunk_cache.get(key,{})
    if not entry.is_empty() and entry["data"] == key_data:
        var node: Node = (entry["packed"] as PackedScene).instantiate()
        if node != null:
            for child in node.get_children():
                child.owner = null
            _bind_scene_water(node,water_material)
            parent.add_child(node)
            # Keep the public palette-sample counter identical.
            var sampled: Dictionary = entry["corners"]
            for corner in sampled:
                if not corner_cache.has(corner):
                    corner_cache[corner] = sampled[corner]
            chunk_cache_hits += 1
            return (entry["stats"] as Dictionary).duplicate()
    chunk_cache_misses += 1
    var stats: Dictionary = _build_chunk(parent,data,cells,corner_cache,biome,high_quality,null,water_cache)
    var built: Node = parent.get_child(parent.get_child_count()-1)
    if _chunk_cache.size() >= CHUNK_CACHE_LIMIT:
        _chunk_cache.clear()
    var sampled: Dictionary = {}
    for corner in _chunk_corners(data):
        if corner_cache.has(corner):
            sampled[corner] = corner_cache[corner]
    for child in built.get_children():
        child.owner = built
    var packed := PackedScene.new()
    if packed.pack(built) == OK:
        # A copy: the tiles of this scene are still to be told about their
        # buildings and ridges, and then no later scene would ever match.
        _chunk_cache[key] = {"data":key_data.duplicate(true),"packed":packed,"stats":stats.duplicate(),"corners":sampled}
    for child in built.get_children():
        child.owner = null
    _bind_scene_water(built,water_material)
    return stats

# Cache immutable geometry only. Each live battle owns the animated material.
static func _bind_scene_water(chunk: Node, material: StandardMaterial3D) -> void:
    var mesh := chunk.get_node_or_null("AguaVisible") as MeshInstance3D
    if mesh != null:
        mesh.material_override = material

# A point of land with open water around ends in a curve. With its right
# angles, an islet of one mountain looked like a crate left in the sea.
const COAST_ROUND := 0.80
const COAST_STEPS := 5
const COAST_CORNERS := [Vector2i(-1,-1),Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1)]
const COAST_NORMALS := [Vector2(-1,0),Vector2(0,-1),Vector2(1,0),Vector2(0,1)]

static func _open_corner(cells: Dictionary,cell: Vector2i,out: Vector2i) -> bool:
    for step in [out,Vector2i(out.x,0),Vector2i(0,out.y)]:
        if cells.get(cell+step,{}).get("kind","") != "water":
            return false
    return str(cells.get(cell,{}).get("kind","unknown")) not in ["water","unknown"] and Roads.bridge(cells,cell) < 0

# Points of the curve of one corner, in the order nw, ne, se, sw.
static func _coast_arc(at: Vector3,surface: Dictionary,corner: int,
        inset: float = 0.0,lift: float = 0.0) -> Array[Vector3]:
    var points: Array[Vector3] = []
    var center: Vector2 = Vector2(COAST_CORNERS[corner])*(float(surface["half"])-COAST_ROUND)
    for i in range(COAST_STEPS+1):
        var angle: float = PI*0.5*float(i)/float(COAST_STEPS)
        var out: Vector2 = COAST_NORMALS[corner]*cos(angle)+COAST_NORMALS[(corner+1)%4]*sin(angle)
        var place: Vector2 = center+out*(COAST_ROUND-inset)
        points.append(RoadShore._point(at,surface,place.x,place.y,lift))
    return points

# V47: shore bands follow the existing land fan. Only exposed public
# shore directions are used. Coastal sand, wet mud and rock use distinct
# widths; no added cells, collisions or navigation routes.
static func _append_shore_bands(tool: SurfaceTool,at: Vector3,
        surface: Dictionary,key: String,biome: String,arcs: Dictionary = {}) -> void:
    var half: float = float(surface["half"])
    var width: float = 0.36 if biome in [Biomes.COASTAL,Biomes.ARCHIPELAGO] else 0.22
    var color: Color = _shore_color(biome)
    for band in range(2):
        var inner: float = half-width+float(band)*width*0.50
        var outer: float = half-width+float(band+1)*width*0.50-0.015
        var tint: Color = color.lightened(0.09) if band==0 else color.darkened(0.13)
        var ends: Array = {"north":[0,1],"east":[1,2],"south":[3,2],"west":[0,3]}[key]
        # Up to the next tile: the shore is one line, not a row of dashes.
        var from: float = -half+(COAST_ROUND if arcs.has(ends[0]) else 0.0)
        var to: float = half-(COAST_ROUND if arcs.has(ends[1]) else 0.0)
        if key=="north":
            RoadShore._rect(tool,at,surface,from,to,-outer,-inner,tint,0.033)
        elif key=="south":
            RoadShore._rect(tool,at,surface,from,to,inner,outer,tint,0.033)
        elif key=="west":
            RoadShore._rect(tool,at,surface,-outer,-inner,from,to,tint,0.033)
        elif key=="east":
            RoadShore._rect(tool,at,surface,inner,outer,from,to,tint,0.033)
        # Each curve belongs to the edge that begins it, clockwise.
        var corner: int = ["west","north","east","south"].find(key)
        if arcs.has(corner):
            var near: Array[Vector3] = _coast_arc(at,surface,corner,half-outer,0.033)
            var far: Array[Vector3] = _coast_arc(at,surface,corner,half-inner,0.033)
            for i in range(COAST_STEPS):
                RoadShore._tri(tool,near[i],far[i],near[i+1],tint)
                RoadShore._tri(tool,near[i+1],far[i],far[i+1],tint)

# Where the sea makes an inner corner, the tile behind it closes the line.
static func _append_shore_turns(tool: SurfaceTool,cells: Dictionary,cell: Vector2i,
        at: Vector3,surface: Dictionary,biome: String) -> int:
    var count := 0
    for out: Vector2i in COAST_CORNERS:
        if str(cells.get(cell+out,{}).get("kind","unknown")) != "water" or [Vector2i(out.x,0),Vector2i(0,out.y)].any(func(step): return str(cells.get(cell+step,{}).get("kind","unknown")) == "unknown" or Roads.is_sea(cells,cell+step)):
            continue
        var width: float = 0.36 if biome in [Biomes.COASTAL,Biomes.ARCHIPELAGO] else 0.22
        var color: Color = _shore_color(biome)
        for band in [[0.015,width*0.5,color.darkened(0.13)],[width*0.5+0.015,width,color.lightened(0.09)]]:
            var near: Array[Vector3] = []
            var far: Array[Vector3] = []
            for i in range(COAST_STEPS+1):
                var way := Vector2(out)*-1.0*Vector2(cos(PI*0.5*i/COAST_STEPS),sin(PI*0.5*i/COAST_STEPS))
                var corner: Vector2 = Vector2(out)*float(surface["half"])
                near.append(RoadShore._point(at,surface,corner.x+way.x*band[0],corner.y+way.y*band[0],0.033))
                far.append(RoadShore._point(at,surface,corner.x+way.x*band[1],corner.y+way.y*band[1],0.033))
            if out.x == out.y: # All the shore turns the same way for the light.
                near.reverse()
                far.reverse()
            for i in range(COAST_STEPS):
                RoadShore._tri(tool,near[i],far[i],near[i+1],band[2])
                RoadShore._tri(tool,near[i+1],far[i],far[i+1],band[2])
        count += 1
    return count

# One line of foam along the whole shore, wider here and there, that melts into
# the colour of the sea. In dashes it looked like the paint of a road. Its width
# depends only on the place, so the pieces of two tiles always meet.
const FOAM_STEPS := 6
const FOAM_LIFT := 0.006

static func _has_foam(biome: String) -> bool:
    return biome in [Biomes.COASTAL,Biomes.TROPICAL,Biomes.ARCHIPELAGO]

static func _foam_reach(at: Vector3) -> float:
    return 0.115+0.040*sin(at.x*2.3+at.z*1.7)+0.020*sin(at.x*5.1-at.z*4.3)

static func _foam_strip(tool: SurfaceTool,shore: Array[Vector3],open: Array[Vector3],
        sea: Array[Color]) -> void:
    for i in range(shore.size()-1):
        var here: Color = sea[i].lightened(0.55)
        var there: Color = sea[i+1].lightened(0.55)
        _tri_tinted(tool,shore[i],open[i],shore[i+1],here,sea[i],there)
        _tri_tinted(tool,shore[i+1],open[i],open[i+1],there,sea[i],sea[i+1])

static func _append_coastal_foam(tool: SurfaceTool,cells: Dictionary,
        cell: Vector2i,biome: String,cache: Dictionary = {}) -> int:
    if not _has_foam(biome):
        return 0
    var at: Vector3 = world_at(cell)+Vector3(0,WATER_LEVEL+FOAM_LIFT,0)
    var half: float = CELL*0.5
    var sides: Array[Vector2i] = [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
    var corners: Array[Vector2i] = [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]
    var land: Array[bool] = []
    for side in sides:
        var neighbor: Dictionary = cells.get(cell+side,{})
        land.append(bool(neighbor.get("details",false)) and str(neighbor.get("kind","unknown")) != "unknown" and not Roads.is_sea(cells,cell+side))
    for k in range(4):
        if not land[k]:
            continue
        var side: Vector2i = sides[k]
        var next := Vector2i(-side.y,side.x)
        var normal := Vector3(side.x,0,side.y)
        var tangent := Vector3(next.x,0,next.y)
        # Where the land curves away the line goes on in the tile of the land.
        var from: float = -half+(COAST_ROUND if _open_corner(cells,cell+side,-side-next) else 0.0)
        var to: float = half-(COAST_ROUND if _open_corner(cells,cell+side,-side+next) else 0.0)
        var first: Color = _cached_water_tint(cells,cell+corners[k],cache,biome)
        var last: Color = _cached_water_tint(cells,cell+corners[(k+1)%4],cache,biome)
        var shore: Array[Vector3] = []
        var open: Array[Vector3] = []
        var sea: Array[Color] = []
        for i in range(FOAM_STEPS+1):
            var along: float = lerpf(from,to,float(i)/FOAM_STEPS)
            var point: Vector3 = at+normal*half+tangent*along
            var reach: float = _foam_reach(point)
            # In a corner of the sea the two lines meet on its diagonal.
            var turn: float = reach if i == 0 and land[(k+3)%4] else -reach if i == FOAM_STEPS and land[(k+1)%4] else 0.0
            shore.append(point)
            open.append(point-normal*reach+tangent*turn)
            sea.append(first.lerp(last,(along+half)/CELL))
        _foam_strip(tool,shore,open,sea)
    return land.count(true)

static func _append_curve_foam(tool: SurfaceTool,cells: Dictionary,cell: Vector2i,
        arcs: Dictionary,biome: String,cache: Dictionary = {}) -> void:
    if not _has_foam(biome):
        return
    var corners: Array[Vector2i] = [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]
    for corner: int in arcs:
        var center: Vector2 = Vector2(cell)*CELL+Vector2(COAST_CORNERS[corner])*(CELL*0.5-COAST_ROUND)
        var tint: Color = _cached_water_tint(cells,cell+corners[corner],cache,biome)
        var shore: Array[Vector3] = []
        var open: Array[Vector3] = []
        var sea: Array[Color] = []
        for i in range(COAST_STEPS,-1,-1):
            var point := Vector3(arcs[corner][i].x,WATER_LEVEL+FOAM_LIFT,arcs[corner][i].z)
            var out := Vector2(point.x-center.x,point.z-center.y).normalized()*_foam_reach(point)
            shore.append(point)
            open.append(point+Vector3(out.x,0,out.y))
            sea.append(tint)
        _foam_strip(tool,shore,open,sea)

# Known water only: never infer a shoreline from an unexplored neighbour.
static func _append_water_banks(tool: SurfaceTool,cells: Dictionary,
        cell: Vector2i,top: Array[Vector3],tint: Color,arcs: Dictionary = {}) -> int:
    var count := 0
    for arc in arcs.values():
        for i in range(COAST_STEPS):
            _append_bank(tool,arc[i],arc[i+1],tint)
    var directions: Array[Vector2i] = [Vector2i(0,-1),Vector2i(1,0),
        Vector2i(0,1),Vector2i(-1,0)]
    for i in range(4):
        if not Roads.is_sea(cells,cell+directions[i]):
            continue
        _append_bank(tool,arcs[i][-1] if arcs.has(i) else top[i],
            arcs[(i+1)%4][0] if arcs.has((i+1)%4) else top[(i+1)%4],tint)
        count += 1
    return count

# Where the land that is seen ends, at the mist or at the edge of the map, its
# side showed the dark void under it. It is cut earth of the tile itself: it
# says nothing of what there is beyond.
static func _append_cut_earth(tool: SurfaceTool,cells: Dictionary,
        cell: Vector2i,top: Array[Vector3],tints: Array) -> void:
    tool.set_smooth_group(-1) # The ground keeps its own light.
    for i in range(4):
        var beyond: Dictionary = cells.get(cell+[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][i],{})
        if str(beyond.get("kind","unknown")) != "unknown":
            continue
        var from: Vector3 = top[i]
        var to: Vector3 = top[(i+1)%4]
        var under := Vector3(from.x,FOG_LEVEL,from.z)
        var near: Color = tints[i].darkened(0.35)
        var far: Color = tints[(i+1)%4].darkened(0.35)
        _tri_tinted(tool,from,under,to,near,near,far)
        _tri_tinted(tool,to,under,Vector3(to.x,FOG_LEVEL,to.z),far,near,far)
    tool.set_smooth_group(0)

static func _append_bank(tool: SurfaceTool,a: Vector3,b: Vector3,tint: Color) -> void:
    var low_a := Vector3(a.x,WATER_LEVEL,a.z)
    var low_b := Vector3(b.x,WATER_LEVEL,b.z)
    var lower_tint: Color = tint.darkened(0.27)
    _tri_tinted(tool,a,low_a,b,tint,lower_tint,tint)
    _tri_tinted(tool,b,low_a,low_b,tint,lower_tint,lower_tint)

# Land of a tile with curved corners, and the sea that takes their place.
static func _append_curved_land(ground: SurfaceTool,water: SurfaceTool,at: Vector3,
        middle: Vector3,top: Array[Vector3],arcs: Dictionary,tint: Color,
        corner_tints: Array,sea_tints: Array) -> void:
    var outline: Array[Vector3] = []
    var tints: Array[Color] = []
    for corner in range(4):
        var points: Array = arcs.get(corner,[top[corner]])
        for point in points:
            outline.append(point)
            tints.append(corner_tints[corner])
        if arcs.has(corner):
            var tip := Vector3(top[corner].x,at.y+WATER_LEVEL,top[corner].z)
            for i in range(COAST_STEPS):
                _tri(water,tip,Vector3(points[i].x,tip.y,points[i].z),
                    Vector3(points[i+1].x,tip.y,points[i+1].z),sea_tints[corner])
    for i in range(outline.size()):
        var next: int = (i+1)%outline.size()
        _tri_tinted(ground,outline[i],middle,outline[next],tints[i],tint,tints[next])

static func _water_corner_tint(cells: Dictionary,corner: Vector2i,
        biome: String) -> Color:
    var known_land := 0
    for dy in [-1,0]:
        for dx in [-1,0]:
            var tile: Dictionary = cells.get(corner+Vector2i(dx,dy),{})
            var kind: String = str(tile.get("kind","unknown"))
            if kind not in ["unknown","water"] and Roads.bridge(cells,corner+Vector2i(dx,dy)) < 0:
                known_land += 1
    var deep: Color = _biome_color("water",corner,biome)
    var shallow: Color = deep.lightened(0.23)
    return deep.lerp(shallow,clampf(float(known_land)*0.34,0.0,1.0))

static func _cached_water_tint(cells: Dictionary,corner: Vector2i,
        cache: Dictionary,biome: String) -> Color:
    if not cache.has(corner):
        cache[corner] = _water_corner_tint(cells,corner,biome)
    return cache[corner]

static func _append_sea(water: SurfaceTool,cells: Dictionary,tile: Dictionary,
        cache: Dictionary,biome: String) -> void:
    var cell: Vector2i = tile["cell"]
    var half: float = CELL*0.5
    var sea: Vector3 = world_at(cell)+Vector3(0,WATER_LEVEL,0)
    var wn: Vector3 = sea+Vector3(-half,0,-half)
    var we: Vector3 = sea+Vector3(half,0,-half)
    var ws: Vector3 = sea+Vector3(half,0,half)
    var ww: Vector3 = sea+Vector3(-half,0,half)
    if not bool(tile.get("details",false)):
        _panel(water,wn,we,ws,ww,_tint(tile,biome))
        return
    var cn: Color = _cached_water_tint(cells,cell,cache,biome)
    var ce: Color = _cached_water_tint(cells,cell+Vector2i.RIGHT,cache,biome)
    var cs: Color = _cached_water_tint(cells,cell+Vector2i(1,1),cache,biome)
    var cw: Color = _cached_water_tint(cells,cell+Vector2i.DOWN,cache,biome)
    _tri_tinted(water,wn,ww,we,cn,cw,ce)
    _tri_tinted(water,we,ww,ws,ce,cw,cs)

static func _build_chunk(parent: Node3D, data: Dictionary,
        cells: Dictionary,corner_cache: Dictionary,
        biome: String = Biomes.TEMPERATE, high_quality: bool = false,
        water_material: StandardMaterial3D = null, water_cache: Dictionary = {}) -> Dictionary:
    var ground := SurfaceTool.new()
    var water := SurfaceTool.new()
    var unknown := SurfaceTool.new()
    var road := SurfaceTool.new()
    var shore := SurfaceTool.new()
    for tool in [ground,water,unknown,road,shore]:
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var land_count := 0
    var water_count := 0
    var hidden_count := 0
    var roads_count := 0
    var shores_count := 0
    var blended_count := 0
    var bank_count := 0
    var curved_count := 0
    var bridges_count := 0
    var turns_count := 0
    var heights: Dictionary = {}
    for tile in data["cells"]:
        var cell: Vector2i = tile["cell"]
        var kind: String = str(tile["kind"])
        var at: Vector3 = world_at(cell)
        var half: float = CELL*0.5
        var tinted: Color = _tint(tile,biome)
        if kind == "unknown":
            var flat: Vector3 = at+Vector3(0,FOG_LEVEL,0)
            _panel(unknown,flat+Vector3(-half,0,-half),
                flat+Vector3(half,0,-half),flat+Vector3(half,0,half),
                flat+Vector3(-half,0,half),tinted)
            hidden_count += 1
            continue
        if kind == "water":
            _append_sea(water,cells,tile,water_cache,biome)
            if bool(tile.get("details",false)):
                _append_coastal_foam(water,cells,cell,biome,water_cache)
            water_count += 1
            continue
        # Each corner is shared by up to four tiles.
        var corners := PackedFloat32Array()
        for step: Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]:
            if not heights.has(cell+step):
                heights[cell+step] = _vertex_height(cells,cell+step)
            corners.append(heights[cell+step])
        var nw: Vector3 = at+Vector3(-half,corners[0],-half)
        var ne: Vector3 = at+Vector3(half,corners[1],-half)
        var se: Vector3 = at+Vector3(half,corners[2],half)
        var sw: Vector3 = at+Vector3(-half,corners[3],half)
        var middle: Vector3 = at+Vector3(0,_cell_height(tile),0)
        var bank_top: Array[Vector3] = [nw,ne,se,sw]
        var surface_cell: Dictionary = {
            "x":cell.x,"z":cell.y,"top":_cell_height(tile),
            "half":half,"corners":corners}
        if Roads.bridge(cells,cell) >= 0:
            # The river goes on under it: there is no ground here.
            _append_sea(water,cells,tile,water_cache,biome)
            _append_coastal_foam(water,cells,cell,biome,water_cache)
            Roads.road(road,cells,tile,at,surface_cell,_road_color(biome),biome)
            land_count += 1
            bridges_count += 1
            roads_count += 1
            continue
        var arcs: Dictionary = {}
        for corner in range(4):
            if _open_corner(cells,cell,COAST_CORNERS[corner]):
                arcs[corner] = _coast_arc(at,surface_cell,corner)
        curved_count += arcs.size()
        var edge_tints: Array = [tinted,tinted,tinted,tinted]
        # No new geometry or draw calls: only vertex pigments change.
        # Explored but not presently visible tiles stay uniformly dim.
        if bool(tile.get("details",false)):
            var nw_tint: Color = _cached_corner_tint(cells,cell,corner_cache,biome)
            var ne_tint: Color = _cached_corner_tint(cells,cell+Vector2i(1,0),corner_cache,biome)
            var se_tint: Color = _cached_corner_tint(cells,cell+Vector2i(1,1),corner_cache,biome)
            var sw_tint: Color = _cached_corner_tint(cells,cell+Vector2i(0,1),corner_cache,biome)
            edge_tints = [nw_tint,ne_tint,se_tint,sw_tint]
            if arcs.is_empty():
                _tri_tinted(ground,nw,middle,ne,nw_tint,tinted,ne_tint)
                _tri_tinted(ground,ne,middle,se,ne_tint,tinted,se_tint)
                _tri_tinted(ground,se,middle,sw,se_tint,tinted,sw_tint)
                _tri_tinted(ground,sw,middle,nw,sw_tint,tinted,nw_tint)
            else:
                _append_curved_land(ground,water,at,middle,bank_top,arcs,tinted,
                    [nw_tint,ne_tint,se_tint,sw_tint],
                    [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN].map(func(step: Vector2i) -> Color:
                        return _cached_water_tint(cells,cell+step,water_cache,biome)))
                _append_curve_foam(water,cells,cell,arcs,biome,water_cache)
            blended_count += 1
        elif not arcs.is_empty():
            var sea_tint: Color = _biome_color("water",cell,biome).darkened(0.60)
            _append_curved_land(ground,water,at,middle,bank_top,arcs,tinted,
                [tinted,tinted,tinted,tinted],[sea_tint,sea_tint,sea_tint,sea_tint])
        else:
            _tri(ground,nw,middle,ne,tinted)
            _tri(ground,ne,middle,se,tinted)
            _tri(ground,se,middle,sw,tinted)
            _tri(ground,sw,middle,nw,tinted)
        land_count += 1
        var bank_color: Color = _shore_color(biome)
        if not bool(tile.get("details",false)):
            bank_color = bank_color.darkened(0.60)
        bank_count += _append_water_banks(ground,cells,cell,bank_top,bank_color,arcs)
        _append_cut_earth(ground,cells,cell,bank_top,edge_tints)
        # No landscape detail on explored-but-currently-hidden positions.
        if not bool(tile.get("details",false)):
            continue
        if kind == "road":
            Roads.road(road,cells,tile,at,surface_cell,_road_color(biome),biome)
            roads_count += 1
        var shore_edges: Dictionary = tile["shore"]
        for key in ["north","south","west","east"]:
            if not bool(shore_edges.get(key,false)):
                continue
            _append_shore_bands(shore,at,surface_cell,key,biome,arcs)
            shores_count += 1
        turns_count += _append_shore_turns(shore,cells,cell,at,surface_cell,biome)
    var chunk := Node3D.new()
    chunk.name = "Sector3D_%d_%d" % [data["origin"].x,data["origin"].y]
    parent.add_child(chunk)
    var ground_style: String = "sand" if biome==Biomes.DESERT else "pavement" if biome==Biomes.URBAN else "soil"
    _finish(chunk,"SueloVisible",ground,land_count-bridges_count,ground_style,high_quality)
    if land_count>bridges_count and ground_style=="soil":
        var soil_mesh := chunk.get_node("SueloVisible") as MeshInstance3D
        var soil := soil_mesh.material_override as StandardMaterial3D
        soil.albedo_texture = SurfaceFinish.biome_texture(biome,high_quality)
    _finish(chunk,"AguaVisible",water,water_count+curved_count+bridges_count,"water",high_quality,water_material)
    # Unknown terrain stays opaque and the same everywhere.
    if hidden_count > 0:
        unknown.generate_normals()
        var mesh := MeshInstance3D.new()
        mesh.name = "NieblaNoExplorada"
        mesh.mesh = unknown.commit()
        mesh.material_override = _mist_material()
        chunk.add_child(mesh)
    _finish(chunk,"CaminosVisibles",road,roads_count,"asphalt",false,null,true)
    _finish(chunk,"OrillasVisibles",shore,shores_count+turns_count,"soil",high_quality)
    chunk.set_meta("known_water_banks",bank_count)
    chunk.set_meta("origin",data["origin"])
    chunk.set_meta("tiles",data["tile_count"])
    return {"land":land_count,"water":water_count,"unknown":hidden_count,
        "roads":roads_count,"shore_edges":shores_count,
        "blended_tiles":blended_count}

# V20b: use one reusable 21-facet layered fir mesh, NOT hundreds of
# separate trees. Snow is painted directly into the upper branches.
static func _append_tropical_palm(tool: SurfaceTool) -> void:
    var bark := Color("#76583e")
    var leaf := Color("#387749")
    var base := Vector3(0,-0.32,0)
    var head := Vector3(0.10,0.83,0)
    for i in range(6):
        var a: float = TAU*float(i)/6.0
        var b: float = TAU*float(i+1)/6.0
        var u := Vector3(cos(a),0,sin(a))
        var v := Vector3(cos(b),0,sin(b))
        _panel(tool,base+u*0.09,base+v*0.09,head+v*0.055,head+u*0.055,bark)
        _tri(tool,head,head+u*0.055,head+v*0.055,bark)
        _tri(tool,base,base+v*0.09,base+u*0.09,bark)
    for i in range(7):
        var angle: float = TAU*float(i)/7.0
        var radial := Vector3(cos(angle),0,sin(angle))
        var side := Vector3(-sin(angle),0,cos(angle))*0.12
        var middle: Vector3 = head+radial*0.32+Vector3.UP*0.19
        var tip: Vector3 = head+radial*0.66-Vector3.UP*0.09
        # V46: a closed, creased leaf volume with four perimeter vertices.
        # The underside is darker but opaque, not an alpha cutout.
        var rim: Array[Vector3] = [head,middle+side,tip,middle-side]
        var upper: Vector3 = middle+Vector3.UP*0.026
        var lower: Vector3 = middle-Vector3.UP*0.035
        for edge in range(4):
            var a: Vector3 = rim[edge]
            var b: Vector3 = rim[(edge+1)%4]
            _tri_tinted(tool,a,b,upper,leaf,leaf.darkened(0.12),leaf.lightened(0.22))
            _tri(tool,b,a,lower,leaf.darkened(0.26))

# Wetland reeds and urban broadleaf crowns use the same instancing path.
static func _append_reeds(tool: SurfaceTool) -> void:
    for i in range(7):
        var a: float = TAU*float(i)/7.0
        var radial := Vector3(cos(a),0,sin(a))
        var side := Vector3(-sin(a),0,cos(a))*0.045
        var base: Vector3 = radial*0.13+Vector3(0,-0.32,0)
        var tip: Vector3 = radial*0.29+Vector3(0,0.44+0.08*float(i%3),0)
        _tri_tinted(tool,base-side,base+side,tip,Color("#526a3e"),
            Color("#78834e"),Color("#a2a26a"))
        var head: Vector3 = tip-Vector3.UP*0.08
        var cap: Vector3 = head+Vector3.UP*0.15
        # Closed seed heads, while grass blades remain thin solid foliage.
        var seed_color := Color("#8d6d42")
        for edge in range(4):
            var u: float = TAU*float(edge)/4.0
            var v: float = TAU*float(edge+1)/4.0
            var p := Vector3(cos(u)*0.040,0,sin(u)*0.040)
            var q := Vector3(cos(v)*0.040,0,sin(v)*0.040)
            _panel(tool,head+p,head+q,cap+q*0.75,cap+p*0.75,seed_color)
            _tri(tool,head,head+q,head+p,seed_color.darkened(0.18))
            _tri(tool,cap,cap+p*0.75,cap+q*0.75,seed_color.lightened(0.12))

static func _append_urban_tree(tool: SurfaceTool,
        foliage: Color = Color("#657b54")) -> void:
    var bottom := Vector3(0,-0.32,0)
    var top := Vector3(0,0.32,0)
    for i in range(6):
        var a: float = TAU*float(i)/6.0
        var b: float = TAU*float(i+1)/6.0
        var u := Vector3(cos(a),0,sin(a))
        var v := Vector3(cos(b),0,sin(b))
        _panel(tool,bottom+u*0.065,bottom+v*0.065,
            top+v*0.04,top+u*0.04,Color("#75634e"))
        _tri(tool,bottom,bottom+v*0.065,bottom+u*0.065,Color("#594a39"))
        _tri(tool,top,top+u*0.04,top+v*0.04,Color("#75634e"))
        var edge_a: Vector3 = top+u*0.42+Vector3.UP*0.18
        var edge_b: Vector3 = top+v*0.42+Vector3.UP*0.18
        _tri_tinted(tool,top-Vector3.UP*0.08,edge_b,edge_a,
            foliage.darkened(0.28),foliage.darkened(0.06),foliage.lightened(0.10))
        _tri_tinted(tool,edge_a,edge_b,top+Vector3.UP*0.61,
            foliage.lightened(0.06),foliage.lightened(0.16),foliage.lightened(0.29))

static func _make_studio_forest(parent: Node3D,cells: Dictionary,
        biome: String,high_quality: bool) -> int:
    var variants: Array = [[],[],[]]
    var total := 0
    for cell: Vector2i in cells:
        var tile: Dictionary = cells[cell]
        if str(tile.get("kind",""))!="forest" or not bool(tile.get("details",false)) or tile.has("building"):
            continue
        var corners := _corners(cells,cell)
        var center_y := _cell_height(tile)
        for i in range(2):
            var seed: int = cell.x*719+cell.y*397+i*49
            var shift := Vector2(-0.48,0.27) if i==0 else Vector2(0.48,-0.27)
            var at: Vector3 = world_at(cell)+Vector3(shift.x,
                SurfaceSampler.height(center_y,corners,shift.x,shift.y,CELL*0.5),shift.y)
            var species: int = 2 if biome==Biomes.COASTAL else (
                0 if i==0 else (2 if posmod(cell.x+cell.y,3)!=1 else 1))
            var size: float = 0.83+float(posmod(seed,9))*0.027
            var angle: float = float(posmod(seed,17))/17.0*TAU
            var basis := Basis(Vector3.UP,angle).scaled(Vector3(size,size,size))
            variants[species].append(Transform3D(basis,at))
            total+=1
    var batches := 0
    for kind in range(3):
        var entries: Array = variants[kind]
        if entries.is_empty():
            continue
        var group := MultiMesh.new()
        group.transform_format=MultiMesh.TRANSFORM_3D
        group.mesh=StudioForest.tree_geometry(kind,2 if biome==Biomes.COASTAL else 0,high_quality)
        group.instance_count=entries.size()
        for i in range(entries.size()):
            group.set_instance_transform(i,entries[i])
        var plant := MultiMeshInstance3D.new()
        plant.name="BosqueInstanciado3D" if batches==0 else "BosqueEspecieEstudio_%d"%kind
        plant.multimesh=group
        plant.set_meta("high_quality",high_quality)
        plant.set_meta("studio_forest_species",kind)
        plant.set_meta("biome_vegetation",biome)
        parent.add_child(plant)
        batches+=1
    parent.set_meta("studio_forest_batches",batches)
    return total

static func _make_cone_trees(parent: Node3D,cells: Dictionary,
        biome: String = Biomes.TEMPERATE, high_quality: bool = false) -> int:
    if biome in [Biomes.TEMPERATE,Biomes.COASTAL]:
        return _make_studio_forest(parent,cells,biome,high_quality)
    var positions: Array[Transform3D] = []
    for cell in cells:
        var tile: Dictionary = cells[cell]
        if str(tile["kind"]) != "forest" or not bool(tile.get("details",false)) or tile.has("building"):
            continue
        var corners := _corners(cells,cell)
        var center_y := _cell_height(tile)
        for j in range(1 if biome in [Biomes.CANYON,Biomes.DESERT] else 2):
            var shift: Vector2 = Vector2(-0.38,0.26) if j==0 else Vector2(0.38,-0.28)
            var ground_y := SurfaceSampler.height(center_y,corners,shift.x,shift.y,CELL*0.5)
            var at: Vector3 = world_at(cell)+Vector3(shift.x,ground_y+0.41,shift.y)
            var angle: float = float(posmod(
                cell.x*37+cell.y*83+j*19,16))/16.0*TAU
            var scale: float = 0.82+float(posmod(cell.x*7+cell.y*13+j,5))*0.075
            if biome==Biomes.DESERT:
                scale *= 0.55
            var heights: float = scale
            var crown: float = scale
            if biome in [Biomes.TROPICAL,Biomes.ARCHIPELAGO]:
                crown*=0.85
                heights*=1.12
            elif biome==Biomes.WETLAND:
                heights*=0.72
            if biome in [Biomes.TROPICAL,Biomes.ARCHIPELAGO,Biomes.WETLAND]:
                at.y = ground_y+0.32*heights
            var rotated := Basis(Vector3.UP,angle).scaled(
                Vector3(crown,heights,crown))
            positions.append(Transform3D(rotated,at))
    if positions.is_empty():
        return 0
    var foliage: Color = (
        Color("#40625b") if biome==Biomes.WINTER else
        Color("#91845c") if biome==Biomes.CANYON else
        Color("#7f8451") if biome==Biomes.DESERT else
        Color("#567456") if biome==Biomes.URBAN else
        Color("#2e7665") if biome==Biomes.COASTAL else Color("#396b4c"))
    var tree_mesh := SurfaceTool.new()
    tree_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
    var segments: int = 12 if high_quality else 7
    if biome in [Biomes.TROPICAL,Biomes.ARCHIPELAGO]:
        _append_tropical_palm(tree_mesh)
    elif biome==Biomes.WETLAND:
        _append_reeds(tree_mesh)
    elif biome in [Biomes.COASTAL,Biomes.DESERT,Biomes.URBAN]:
        _append_urban_tree(tree_mesh,foliage)
    else:
        # Same positions, silhouette and one instanced draw. Higher quality
        # adds closed rounded trunk/branches instead of three open cones.
        if high_quality:
            var bark := Color("#625344") if biome!=Biomes.DESERT else Color("#8b7551")
            for seg in range(8):
                var aa: float = TAU*float(seg)/8.0
                var bb: float = TAU*float(seg+1)/8.0
                var a := Vector3(cos(aa)*0.075,-0.42,sin(aa)*0.075)
                var b := Vector3(cos(bb)*0.075,-0.42,sin(bb)*0.075)
                var c := Vector3(cos(bb)*0.045,0.32,sin(bb)*0.045)
                var d := Vector3(cos(aa)*0.045,0.32,sin(aa)*0.045)
                _panel(tree_mesh,a,b,c,d,bark.darkened(float(seg%3)*0.06))
                _tri(tree_mesh,b,a,Vector3(0,-0.42,0),bark)
                _tri(tree_mesh,d,c,Vector3(0,0.32,0),bark)
        for layer in range(3):
            var radius: float = 0.45-float(layer)*0.10
            var low: float = -0.32+float(layer)*0.29
            var tip: Vector3 = Vector3(0,0.63+float(layer)*0.25,0)
            for seg in range(segments):
                var angle_a: float = TAU*float(seg)/float(segments)
                var angle_b: float = TAU*float(seg+1)/float(segments)
                var a := Vector3(cos(angle_a)*radius,low,sin(angle_a)*radius)
                var b := Vector3(cos(angle_b)*radius,low,sin(angle_b)*radius)
                var top_tint: Color = (
                    Biomes.HARDPACK if biome==Biomes.WINTER and layer>=1 else
                    foliage.lightened(0.08+0.045*float(layer)))
                var side: Color = foliage.darkened(0.065*float(seg%3))
                _tri_tinted(tree_mesh,a,b,tip,side,foliage.lightened(0.055),
                    top_tint)
                if high_quality:
                    _tri(tree_mesh,b,a,Vector3(0,low-0.025,0),foliage.darkened(0.19))
    tree_mesh.generate_normals()
    var mesh: ArrayMesh = tree_mesh.commit()
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color.WHITE
    mat.vertex_color_use_as_albedo = true
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    mat.roughness = 0.96
    mesh.surface_set_material(0,mat)
    var group := MultiMesh.new()
    group.transform_format = MultiMesh.TRANSFORM_3D
    group.mesh = mesh
    group.instance_count = positions.size()
    for i in range(positions.size()):
        group.set_instance_transform(i,positions[i])
    var draw := MultiMeshInstance3D.new()
    draw.name = "BosqueInstanciado3D"
    draw.set_meta("high_quality",high_quality)
    draw.set_meta("biome_vegetation",biome)
    draw.multimesh = group
    parent.add_child(draw)
    if biome == Biomes.WINTER:
        var cap := CylinderMesh.new()
        cap.top_radius = 0.0
        cap.bottom_radius = 0.14
        cap.height = 0.22
        cap.radial_segments = segments
        var snow_mat := StandardMaterial3D.new()
        snow_mat.albedo_color = Biomes.SNOW
        snow_mat.roughness = 0.99
        cap.material = snow_mat
        var snow := MultiMesh.new()
        snow.transform_format = MultiMesh.TRANSFORM_3D
        snow.mesh = cap
        snow.instance_count = positions.size()
        for i in range(positions.size()):
            snow.set_instance_transform(i,positions[i].translated_local(
                Vector3(0,0.99,0)))
        var snow_draw := MultiMeshInstance3D.new()
        snow_draw.name = "NieveEnConiferasInstanciadaV20"
        snow_draw.multimesh = snow
        parent.add_child(snow_draw)
    return positions.size()

# Ridges, dunes and pavements depend only on the public ground. Most orders
# change none of it, and yet its corners and colours were worked out again
# for every tile of the map: a third of the pause after each move without fog.
const GROUND_CACHE_LIMIT := 3
static var _ground_cache: Dictionary = {}

static func _ground_key(cells: Dictionary, biome: String, high_quality: bool) -> Array:
    var kinds := PackedStringArray()
    for cell: Vector2i in cells:
        var tile: Dictionary = cells[cell]
        kinds.append(str(tile.get("kind",""))+("+" if bool(tile.get("details",false)) else "")+("#" if tile.has("building") else ""))
    return [biome,high_quality,cells.keys().back(),kinds]

static func _remember_ground(key: Array, what: String, value: Variant) -> void:
    if not _ground_cache.has(key):
        if _ground_cache.size() >= GROUND_CACHE_LIMIT:
            _ground_cache.erase(_ground_cache.keys()[0])
        _ground_cache[key] = {}
    _ground_cache[key][what] = value

static func _make_mountain_ridges(parent: Node3D,cells: Dictionary,
        biome: String,high_quality: bool) -> int:
    var ground: Array = _ground_key(cells,biome,high_quality)
    var known: Dictionary = _ground_cache.get(ground,{})
    if known.has("ridges") and (known["ridges"][1] == 0 or StudioMountains.reuse(parent,known["ridges"][0],cells)):
        return known["ridges"][1]
    var visual_tiles: Dictionary = {}
    # Each public grid vertex may border four tiles in the same ridge mesh.
    var corner_heights := {}
    var corner_tints := {}
    var offsets := [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]
    for cell: Vector2i in cells:
        var public: Dictionary = cells[cell]
        if not bool(public.get("details",false)):
            continue
        var kind: String = str(public.get("kind",""))
        if kind not in ["mountain","plain","forest"]:
            continue
        var corners := PackedFloat32Array()
        var tints: Array[Color] = []
        for offset: Vector2i in offsets:
            var vertex := cell+offset
            if not corner_heights.has(vertex):
                corner_heights[vertex] = _vertex_height(cells,vertex)
            corners.append(corner_heights[vertex])
            tints.append(_cached_corner_tint(cells,vertex,corner_tints,biome))
        visual_tiles[cell] = {"x":cell.x,"z":cell.y,"center":world_at(cell),
            "top":_cell_height(public),"corners":corners,"half":CELL*0.5,
            "kind":kind,"tints":tints}
    var count: int = StudioMountains.build(parent,visual_tiles,biome,high_quality)
    for cell in visual_tiles:
        if visual_tiles[cell].has("ridge_center"):
            cells[cell]["ridge_center"] = visual_tiles[cell]["ridge_center"]
    _remember_ground(ground,"ridges",[StudioMountains.last_signature,count])
    return count

static func model_surface_y(cells: Dictionary,cell: Vector2i) -> float:
    return height_at(cells,cell)+float(cells.get(cell,{}).get("ridge_center",0.0))

static func _relay_box(tool:SurfaceTool,center:Vector3,size:Vector3,basis:Basis=Basis.IDENTITY)->void:
    var part:=BoxMesh.new()
    part.size=size
    tool.append_from(part,0,Transform3D(basis,center))

static func _relay_beam(tool:SurfaceTool,a:Vector3,b:Vector3,width:float)->void:
    var axis:Vector3=(b-a).normalized()
    var other:Vector3=Vector3.BACK if absf(axis.dot(Vector3.BACK))<0.95 else Vector3.RIGHT
    var side:Vector3=axis.cross(other).normalized()
    var normal:Vector3=side.cross(axis).normalized()
    _relay_box(tool,(a+b)*0.5,Vector3(width,a.distance_to(b),width),Basis(side,axis,normal))

static func _relay_surface(tool:SurfaceTool,mesh:ArrayMesh,color:Color,metal:float=0.0)->void:
    var material:=StandardMaterial3D.new()
    material.albedo_color=color
    material.roughness=0.72 if metal<0.1 else 0.46
    material.metallic=metal
    tool.set_material(material)
    tool.commit(mesh)

static func _build_relay_mesh(high_quality:bool)->ArrayMesh:
    var mesh:=ArrayMesh.new()
    var armor:=SurfaceTool.new()
    armor.begin(Mesh.PRIMITIVE_TRIANGLES)
    _relay_box(armor,Vector3(0,0.07,0),Vector3(1.02,0.14,1.02))
    _relay_box(armor,Vector3(0,0.19,0),Vector3(0.84,0.10,0.84))
    _relay_box(armor,Vector3(0,0.37,0),Vector3(0.54,0.28,0.42))
    _relay_box(armor,Vector3(0,1.23,0),Vector3(0.38,0.18,0.38))
    _relay_box(armor,Vector3(0,1.45,0),Vector3(0.58,0.30,0.12))
    _relay_box(armor,Vector3(0,1.45,0),Vector3(0.12,0.30,0.58))
    _relay_surface(armor,mesh,Color("#46545D"),0.25)
    var steel:=SurfaceTool.new()
    steel.begin(Mesh.PRIMITIVE_TRIANGLES)
    for x in [-1,1]:
        for z in [-1,1]:
            var foot:=Vector3(float(x)*0.33,0.22,float(z)*0.33)
            var top:=Vector3(float(x)*0.11,1.22,float(z)*0.11)
            _relay_beam(steel,foot,top,0.07)
            _relay_box(steel,foot,Vector3(0.15,0.07,0.15))
    for y in [0.58,0.92]:
        var radius:float=lerpf(0.33,0.11,(float(y)-0.22))
        for sign_value in [-1,1]:
            var side:float=float(sign_value)*radius
            _relay_beam(steel,Vector3(-radius,y,side),Vector3(radius,y,side),0.04)
            _relay_beam(steel,Vector3(side,y,-radius),Vector3(side,y,radius),0.04)
    if high_quality:
        for x in [-1,1]:
            for z in [-1,1]:
                _relay_beam(steel,Vector3(float(x)*0.29,0.40,float(z)*0.29),Vector3(float(-x)*0.17,0.93,float(z)*0.17),0.027)
                _relay_box(steel,Vector3(float(x)*0.34,0.15,float(z)*0.34),Vector3(0.065,0.035,0.065))
        for i in range(4):
            _relay_box(steel,Vector3(-0.18+0.12*float(i),0.38,0.215),Vector3(0.045,0.16,0.014))
        for i in range(3):
            _relay_box(steel,Vector3(-0.18+0.18*float(i),1.45,0.068),Vector3(0.045,0.23,0.014))
            _relay_box(steel,Vector3(0.068,1.45,-0.18+0.18*float(i)),Vector3(0.014,0.23,0.045))
    _relay_box(steel,Vector3(0,1.65,0),Vector3(0.075,0.20,0.075))
    _relay_surface(steel,mesh,Color("#A2B3BB"),0.55)
    var badge:=SurfaceTool.new()
    badge.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Four-sided ownership readout, visible from every camera azimuth.
    for sign_value in [-1,1]:
        var sign_f:float=float(sign_value)
        _relay_box(badge,Vector3(0,0.225,0.426*sign_f),Vector3(0.69,0.075,0.022))
        _relay_box(badge,Vector3(0.426*sign_f,0.225,0),Vector3(0.022,0.075,0.69))
        _relay_box(badge,Vector3(0,1.29,0.20*sign_f),Vector3(0.37,0.075,0.026))
        _relay_box(badge,Vector3(0.20*sign_f,1.29,0),Vector3(0.026,0.075,0.37))
    _relay_box(badge,Vector3(0,1.78,0),Vector3(0.11,0.11,0.11))
    # Geometry and its default materials are immutable within a board.
    _relay_surface(badge,mesh,Color("#A9ADA5"),0.1)
    mesh.set_meta("tarvoka_relay_mesh_detail",13 if high_quality else 8)
    return mesh

static func build_relay_visual(color:Color,high_quality:bool=false,shared_mesh:ArrayMesh=null)->MeshInstance3D:
    var detail:int=13 if high_quality else 8
    var mesh:ArrayMesh=shared_mesh
    if mesh==null or int(mesh.get_meta("tarvoka_relay_mesh_detail",0))!=detail or mesh.get_surface_count()!=3:
        mesh=_build_relay_mesh(high_quality)
    var relay:=MeshInstance3D.new()
    relay.mesh=mesh
    # Isolate ownership: never recolor a material on the shared ArrayMesh.
    var badge_material:StandardMaterial3D=mesh.surface_get_material(2).duplicate() as StandardMaterial3D
    badge_material.albedo_color=color
    relay.set_surface_override_material(2,badge_material)
    relay.set_meta("relay_visual_revision","1.0-candidate")
    relay.set_meta("relay_public_color",color)
    relay.set_meta("relay_detail",13 if high_quality else 8)
    return relay

# High quality draws the approved final building instead of its stand-in.
static func _finish_site(scene: Node3D, cell: Vector2i, site: Node3D, kind: String) -> bool:
    var done: bool = FinishedBuilding.lift(site) if kind == "drone_center" else FinishedBuilding.dress(site,kind,int(site.get_meta("visual_tier",site.get_meta("visual_level",1))),
        int(site.get_meta("visual_faction",-1)),
        int(site.get_meta("visual_damage_stage",site.get_meta("visual_damage",0))))
    if done:
        var finished: Dictionary = scene.get_meta(FinishedBuilding.CELLS,{})
        finished[cell] = true
        scene.set_meta(FinishedBuilding.CELLS,finished)
    return done

# What stands on a road stands on its asphalt: from below, the asphalt covered
# the whole floor of the air base.
static func _paving(cells: Dictionary,cell: Vector2i) -> float:
    return ROAD_LIFT if str(cells.get(cell,{}).get("kind","")) == "road" else 0.0

static func _site_floor(cells: Dictionary,cell: Vector2i) -> Vector3:
    return world_at(cell)+Vector3.UP*(height_at(cells,cell)+0.07+_paving(cells,cell))

static func _make_sites(parent: Node3D,state: Dictionary,
        cells: Dictionary, high_quality: bool = false) -> int:
    var sites: Array = []
    var economy: Dictionary = state.get("economy",{})
    for site in economy.get("sites",[]):
        var visual_site: Dictionary={
            "kind":str(site["kind"]),"pos":site["pos"],
            "owner":int(site.get("owner",-1)),
            "visual_damage_stage":int(site.get("visual_damage_stage",0))}
        if site.has(FactionIdentity.Commands.TAG):
            visual_site[FactionIdentity.Commands.TAG]=site[FactionIdentity.Commands.TAG]
        # The live tier overrides previews only for opt-in battles. Keep
        # legacy city silhouettes and never write art fields to a save.
        if Progression.enabled(economy):
            visual_site["visual_level"]=Progression.tier(site)+1
        elif site.has("visual_level"):
            visual_site["visual_level"]=int(site["visual_level"])
        sites.append(visual_site)
    var control: Dictionary = state.get("control",{})
    for objective in control.get("nodes",[]):
        sites.append({"kind":"relay","pos":objective["pos"],
            "owner":int(objective.get("owner",-1))})
    var occupied_public:Dictionary={}
    if not control.get("nodes",[]).is_empty():
        for unit in state.get("units",[]):
            if not unit is Dictionary or int(unit.get("hp",0))<=0 or Domains.domain(unit)!=Domains.GROUND:
                continue
            var pos:Variant=unit.get("pos")
            if cells.has(pos) and bool(cells[pos].get("visible",false)):
                occupied_public[pos]=true
    # At most one generated relay mesh per board/detail profile. Its
    # surface overrides and transforms remain independent for every site.
    var relay_mesh:ArrayMesh=null
    var drawn: int = 0
    # R1 instrumentation: CPU microseconds per public site kind.
    var site_us: Dictionary = {}
    var timed_kind: String = ""
    var timed_since: int = 0
    for site in sites:
        if not timed_kind.is_empty():
            site_us[timed_kind] = int(site_us.get(timed_kind,0))+Time.get_ticks_usec()-timed_since
        timed_kind = str(site["kind"])
        timed_since = Time.get_ticks_usec()
        var cell: Vector2i = site["pos"]
        if not cells.has(cell):
            continue
        var known: Dictionary = cells[cell]
        if not bool(known.get("seen",false)):
            continue
        var visible: bool = bool(known.get("visible",false))
        # Ownership cannot leak through fog; unknown allegiance is neutral.
        var owner: int = int(site["owner"]) if visible else -1
        var seat: int = FactionIdentity.seat_of(state,site,owner)
        # Every explored-but-unobserved building uses the public default
        # architecture. Never reveal a fresh upgrade or damage behind fog,
        # including ordinary cities and infantry barracks.
        if not visible:
            site["visual_damage_stage"]=0
            site.erase("visual_level")
        # Real civil V4 district, identical to the shared Art Studio.
        # CELL_MODEL_SCALE confines all geometry to one 2.4 m board tile.
        # An explored-but-not-visible city must not reveal its new owner.
        if str(site["kind"])=="city":
            # The same TWO command-city landmarks as the approved 2D HQ:
            # native tactical 3D architecture, still a capturable income city.
            # Never use the hidden real owner or upgrades through fog.
            var command_hq:Node3D=Headquarters3D.build_site(
                state,site,seat,visible)
            if command_hq!=null:
                if high_quality:
                    _finish_site(parent,cell,command_hq,"headquarters")
                command_hq.name="Instalacion3D_city_%d_%d" % [cell.x,cell.y]
                command_hq.position=_site_floor(cells,cell)
                command_hq.set_meta("owner_public",owner)
                command_hq.set_meta("kind","city")
                command_hq.set_meta("battle_cell",cell)
                parent.add_child(command_hq)
                drawn+=1
                continue
            var city: Node3D=CivilianCity.build_site(state,site,seat,0 if high_quality else 2)
            if city!=null:
                if high_quality:
                    _finish_site(parent,cell,city,"city")
                city.name="Instalacion3D_city_%d_%d" % [cell.x,cell.y]
                city.position=_site_floor(cells,cell)
                city.set_meta("owner_public",owner)
                city.set_meta("kind","city")
                city.set_meta("battle_cell",cell)
                parent.add_child(city)
                drawn+=1
                continue
        # The approved Infantry Barracks V11 replaces the generic cube
        # for the pre-existing factory site in actual playable 3D battles.
        # FOW still hides unexplored cells and unknown ownership.
        if str(site["kind"])=="factory":
            var barracks: Node3D=InfantryBarracks.build_site(state,site,seat)
            if barracks!=null:
                if high_quality:
                    _finish_site(parent,cell,barracks,"barracks")
                barracks.name="Instalacion3D_factory_%d_%d" % [cell.x,cell.y]
                barracks.position=_site_floor(cells,cell)
                barracks.set_meta("owner_public",owner)
                barracks.set_meta("kind","factory")
                barracks.set_meta("battle_cell",cell)
                parent.add_child(barracks)
                drawn+=1
                continue
        # Existing armor and artillery producers share the approved workshop
        # art, not production rules. Keep their original game/save identity.
        if ArmoredWorkshop.supports_site_kind(str(site["kind"])):
            var workshop:Node3D=ArmoredWorkshop.build_site(
                state,site,seat)
            if workshop!=null:
                if high_quality:
                    _finish_site(parent,cell,workshop,"workshop")
                workshop.name="Instalacion3D_%s_%d_%d" % [
                    str(site["kind"]),cell.x,cell.y]
                workshop.position=_site_floor(cells,cell)
                workshop.set_meta("owner_public",owner)
                workshop.set_meta("kind",str(site["kind"]))
                workshop.set_meta("battle_cell",cell)
                parent.add_child(workshop)
                drawn+=1
                continue
        # The existing airbase already produces aircraft. Render its
        # approved V4 single-mesh tactical building in that SAME tile.
        # Do not insert new sites or touch prices / production / capture.
        if str(site["kind"])=="airbase":
            var airfield:Node3D=Airbase3D.build_site(state,site,seat)
            if airfield!=null:
                if high_quality and not _finish_site(parent,cell,airfield,"airbase"):
                    Airbase3D.set_runtime_detail(airfield,Airbase3D.PROFILE_CLOSE)
                airfield.name="Instalacion3D_airbase_%d_%d" % [
                    cell.x,cell.y]
                airfield.position=_site_floor(cells,cell)
                airfield.set_meta("owner_public",owner)
                airfield.set_meta("kind","airbase")
                airfield.set_meta("battle_cell",cell)
                parent.add_child(airfield)
                drawn+=1
                continue
        # Existing modern shipyard site is the NAVAL BASE on navigable water.
        # One sculpted native 3D visual replaces its generic gameplay cube.
        # No extra shipyard building or production rules are introduced.
        if str(site["kind"])=="shipyard":
            var port:Node3D=NavalBase3D.build_site(state,site,seat)
            if port!=null:
                if high_quality and not _finish_site(parent,cell,port,"naval_base"):
                    NavalBase3D.set_runtime_detail(port,NavalBase3D.PROFILE_CLOSE)
                port.name="Instalacion3D_shipyard_%d_%d" % [
                    cell.x,cell.y]
                port.position=_site_floor(cells,cell)
                port.set_meta("owner_public",owner)
                port.set_meta("kind","shipyard")
                port.set_meta("battle_cell",cell)
                parent.add_child(port)
                drawn+=1
                continue
        # Existing drone producer uses its real tactical 3D building.
        # No new site or drone production change; only public geometry.
        if str(site["kind"])=="drone_center":
            var drone_site:Node3D=DroneCenter3D.build_site(state,site,seat)
            if drone_site!=null:
                if high_quality:
                    DroneCenter3D.set_runtime_detail(drone_site,DroneCenter3D.CLOSE)
                    _finish_site(parent,cell,drone_site,"drone_center")
                drone_site.name="Instalacion3D_drone_center_%d_%d" % [
                    cell.x,cell.y]
                drone_site.position=_site_floor(cells,cell)
                drone_site.set_meta("owner_public",owner)
                drone_site.set_meta("kind","drone_center")
                drone_site.set_meta("battle_cell",cell)
                parent.add_child(drone_site)
                drawn+=1
                continue
        if str(site["kind"])=="relay":
            var color_public:Color=FactionIdentity.color_for(state,owner) if owner in [0,1] else Color("#A9ADA5")
            if relay_mesh==null:
                relay_mesh=_build_relay_mesh(high_quality)
            var relay:MeshInstance3D=build_relay_visual(color_public,high_quality,relay_mesh)
            var occupied:bool=visible and occupied_public.has(cell)
            var offset:float=-CELL*0.31 if occupied else 0.0
            relay.scale=Vector3.ONE*(0.72 if occupied else 1.0)
            relay.name="Instalacion3D_relay_%d_%d"%[cell.x,cell.y]
            relay.position=world_at(cell)+Vector3(0,height_at(cells,cell,0.0,offset)+0.045+_paving(cells,cell),offset)
            relay.set_meta("owner_public",owner)
            relay.set_meta("kind","relay")
            relay.set_meta("battle_cell",cell)
            relay.set_meta("relay_occupied_public",occupied)
            relay.set_meta("tarvoka_missing_site_model",false)
            parent.add_child(relay)
            drawn+=1
            continue
        var color: Color = Color("#a9ada5")
        if owner == 0:
            color = Color("#6099db")
        elif owner == 1:
            color = Color("#dc6c65")
        # Unknown producer fallback only. Every relay above uses native art.
        var mesh:=BoxMesh.new()
        mesh.size=Vector3(1.15,0.72,0.90)
        var material := StandardMaterial3D.new()
        material.albedo_color = color
        mesh.material = material
        var marker := MeshInstance3D.new()
        marker.name = "Instalacion3D_%s_%d_%d" % [
            str(site["kind"]),cell.x,cell.y]
        marker.mesh = mesh
        var lift: float = 0.37
        marker.position = world_at(cell)+Vector3(0,height_at(cells,cell)+lift,0)
        marker.set_meta("owner_public",owner)
        marker.set_meta("kind",site["kind"])
        marker.set_meta("battle_cell",cell)
        marker.set_meta("tarvoka_missing_site_model",true)
        parent.add_child(marker)
        drawn += 1
    if not timed_kind.is_empty():
        site_us[timed_kind] = int(site_us.get(timed_kind,0))+Time.get_ticks_usec()-timed_since
    last_site_build_us = site_us
    return drawn

# Native camp presentation: the same approved art as the unified Studio.
# Derive an exact horizontal fit from the posed visible meshes. Empty camps
# use one tile; occupied camps use the rear strip to keep the unit readable.
static func _camp_bounds(root: Node3D) -> AABB:
    var bounds := AABB()
    var found: bool = false
    var pending: Array[Dictionary] = [{"node":root,"frame":Transform3D.IDENTITY}]
    while not pending.is_empty():
        var visit: Dictionary = pending.pop_back()
        var node: Node3D = visit["node"]
        if not node.visible:
            continue
        var frame: Transform3D = visit["frame"]
        if node!=root:
            frame=frame*node.transform
        if node is MeshInstance3D and node.mesh!=null:
            var box: AABB = frame*node.mesh.get_aabb()
            bounds=box if not found else bounds.merge(box)
            found=true
        for child in node.get_children():
            if child is Node3D:
                pending.append({"node":child,"frame":frame})
    return bounds

static func _make_camps(parent: Node3D,state: Dictionary,cells: Dictionary,viewer: int, high_quality: bool = false) -> int:
    if not state.get("camps",[]) is Array or state.get("camps",[]).is_empty() or viewer not in [0,1] or not state.get("terrain") is Array:
        return 0
    var public_camps:Array=CampRules.public_entries(state)
    if public_camps.is_empty():
        return 0
    var occupied: Dictionary = {}
    for unit in state.get("units",[]):
        if unit is Dictionary and int(unit.get("hp",0))>0 and Domains.domain(unit)==Domains.GROUND:
            var pos: Variant=unit.get("pos")
            if cells.has(pos) and (int(unit.get("faction",-1))==viewer or bool(cells[pos].get("visible",false))):
                occupied[pos]=true
    var count: int=0
    # Same unambiguous public roster as the classic map and fog.
    for camp in public_camps:
        var cell:Vector2i=camp["pos"]
        var owner:int=camp["owner"]
        var kind:String=camp["kind"]
        if not cells.has(cell) or kind not in CampArt.CAMPS:
            continue
        # Camps are removable, not permanent landmarks: a stale explored
        # tile MUST NOT reveal the existence, owner or health of a new camp.
        if not bool(cells[cell].get("seen",false)) or (owner!=viewer and not bool(cells[cell].get("visible",false))):
            continue
        var faction: int=FactionIdentity.index_for(FactionIdentity.key_for(state,FactionIdentity.banner_seat(state,owner)))
        var ratio: float=clampf(float(camp["hp"])/float(camp["max_hp"]),0.0,1.0)
        var stage: int=0 if ratio>=0.75 else 1 if ratio>=0.4 else 2
        var model: Node3D=CampArt.battle_model(kind,faction,13 if high_quality else 8,stage)
        if model==null:
            continue
        if not CampArt.pose_deploy(model,1.0):
            model.free()
            continue
        var footprint: AABB=_camp_bounds(model)
        if footprint.size.x<=0.0 or footprint.size.z<=0.0:
            model.free()
            continue
        var has_occupant: bool=occupied.has(cell)
        var allowed: Vector2=Vector2(CELL*0.87,CELL*(0.30 if has_occupant else 0.87))
        var scale_factor: float=minf(allowed.x/footprint.size.x,allowed.y/footprint.size.z)
        var offset: Vector2=Vector2(0.0,-CELL*0.32 if has_occupant else 0.0)
        var center: Vector3=footprint.get_center()
        model.scale=Vector3.ONE*scale_factor
        model.position=world_at(cell)+Vector3(offset.x-center.x*scale_factor,
            height_at(cells,cell,offset.x,offset.y)+0.045+_paving(cells,cell)-footprint.position.y*scale_factor,
            offset.y-center.z*scale_factor)
        model.name="CampamentoTactico_%s_%d_%d" % [kind,cell.x,cell.y]
        model.set_meta("battle_cell",cell)
        model.set_meta("owner_public",owner)
        model.set_meta("camp_occupied_public",has_occupant)
        model.set_meta("camp_visual_footprint",Vector2(footprint.size.x,footprint.size.z)*scale_factor)
        model.set_meta("camp_native_battle",true)
        parent.add_child(model)
        count+=1
    return count

# M01 tactical-only, per-build primitive sharing. Never pool ArrayMesh
# (faction-colored hull), materials, nodes, or resources with custom options.
# Geometry is final before sharing; damage and motion modify node transforms
# and visibility only. The scene's mesh references own the resources.
static func _patrol_primitive_key(mesh: Mesh) -> String:
    if not mesh is PrimitiveMesh:
        return ""
    var primitive: PrimitiveMesh=mesh as PrimitiveMesh
    if primitive.material!=null or primitive.flip_faces or primitive.add_uv2 or primitive.custom_aabb!=AABB() or primitive.resource_local_to_scene or not primitive.resource_path.is_empty():
        return ""
    var parameters: Array=[]
    if primitive is BoxMesh:
        var box: BoxMesh=primitive as BoxMesh
        parameters=["box",box.size,box.subdivide_width,box.subdivide_height,box.subdivide_depth]
    elif primitive is SphereMesh:
        var sphere: SphereMesh=primitive as SphereMesh
        parameters=["sphere",sphere.radius,sphere.height,sphere.radial_segments,sphere.rings,sphere.is_hemisphere]
    elif primitive is CylinderMesh:
        var cylinder: CylinderMesh=primitive as CylinderMesh
        parameters=["cylinder",cylinder.top_radius,cylinder.bottom_radius,cylinder.height,cylinder.radial_segments,cylinder.rings,cylinder.cap_top,cylinder.cap_bottom]
    if parameters.is_empty():
        return ""
    # Serialize exact typed values, not rounded display strings or a hash
    # with possible collisions. LOD tessellation is included in the key.
    return var_to_bytes(parameters).hex_encode()

static func _share_patrol_primitives(model: Node3D,pool: Dictionary) -> Vector2i:
    var instances: int=0
    var reused: int=0
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        if part.mesh==null or part.material_override==null:
            continue
        var key: String=_patrol_primitive_key(part.mesh)
        if key.is_empty():
            continue
        instances+=1
        if pool.has(key):
            part.mesh=pool[key] as Mesh
            reused+=1
        else:
            pool[key]=part.mesh
    return Vector2i(instances,reused)

# Visual compatibility for old saves and active family variants. This
# registry does not alter unit IDs, combat stats or production. Shared family
# geometry is explicitly marked; distinct variant art is a separate gate.
# High quality selects the latest native art factory where the existing
# battle pose/damage rig supports its full composition.
# Infantry studio-only replacement sculptures are not silently promoted.
static func tactical_quality_level(role: String) -> int:
    match role:
        "tank": return 31
        "apc": return 14
        # Its LOD8 is the same V17 sculpture with a third of the triangles.
        "infantry_engineer": return 8
    return 13

# Edwin (S23 Ultra, 23-dic): high quality draws the finished carrier and
# launcher, the ones the shop and the Studio show. Battery saver keeps the
# reduced models with their camera LOD.
static func _finished_or_reduced(art: String, faction: int, high_quality: bool) -> Node3D:
    if high_quality:
        return TemplateCache.build(art,faction,true,tactical_quality_level(art))
    return TemplateCache.build(art,faction,false,8)

static func _is_launcher(model: Node3D) -> bool:
    return model != null and (bool(model.get_meta(G11Tactical.FLAG,false))
        or bool(model.get_meta(TemplateCache.FINISHED["mlrs"],false)))

static func native_quality_lod(high_quality: bool, used: int, limit: int) -> int:
    return 13 if high_quality else (8 if used<limit else 6)

# Edwin (S23 Ultra, 20-dic): the slanted sun shadow of an aircraft flying 2.45
# above its tile lands one or two tiles away, so it was hard to tell which
# tile an air unit occupies. Air units no longer cast that shadow; a soft round
# shadow lies flat on their own tile instead (child of the model, so it
# follows moves; compensated for the model's scale and altitude).
# A flat Sprite3D, not a MeshInstance3D: airframe audits (rotor envelope,
# piece counts, static batching) only inspect the aircraft's own meshes.
static var _air_shadow_texture: GradientTexture2D
static func _air_ground_shadow(model: Node3D, altitude: float) -> void:
    for node in model.find_children("*","GeometryInstance3D",true,false):
        var part: GeometryInstance3D = node
        # Pieces that only exist to cast it would show up instead.
        if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
            part.visible = false
        else:
            part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    if _air_shadow_texture == null:
        var fade := Gradient.new()
        fade.set_color(0,Color(0,0,0,0.66))
        fade.set_color(1,Color(0,0,0,0.0))
        fade.add_point(0.6,Color(0,0,0,0.46))
        _air_shadow_texture = GradientTexture2D.new()
        _air_shadow_texture.gradient = fade
        _air_shadow_texture.fill = GradientTexture2D.FILL_RADIAL
        _air_shadow_texture.fill_from = Vector2(0.5,0.5)
        _air_shadow_texture.fill_to = Vector2(0.5,0.0)
        _air_shadow_texture.width = 64
        _air_shadow_texture.height = 64
    var blob := Sprite3D.new()
    blob.name = "SombraAereaEnCasilla"
    blob.texture = _air_shadow_texture
    blob.axis = Vector3.AXIS_Y
    blob.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    blob.shaded = false
    blob.transparent = true
    blob.double_sided = true
    blob.render_priority = -1
    blob.pixel_size = 1.75/64.0
    blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var k: Vector3 = model.scale
    blob.scale = Vector3(1.0/maxf(k.x,0.01),1.0,1.0/maxf(k.z,0.01))
    blob.position = Vector3(0,(-altitude+0.035)/maxf(k.y,0.01),0)
    model.add_child(blob)
static func tactical_art_role(role: String) -> String:
    match role:
        "assault": return "infantry_urban"
        "piercer": return "infantry_antitank"
        "engineer": return "infantry_engineer"
        "bulwark": return "infantry_defense"
        "ifv": return "apc"
        "artillery", "spg": return "mlrs"
        "sam": return "mobile_aa"
        "ew": return "ew_mobile"
        "logistics": return "logistics_mobile"
    return role

# Set by every driver that moves, poses or decorates a live model.
const TOUCHED := UnitTransfer.TOUCHED

# Everything a model's construction depends on. Infantry also stand on the
# exact ground under their boots. Any difference means a normal build.
static func _reuse_key(unit: Dictionary, role: String, faction: int, art_faction: int,
        high_quality: bool, slot_free: bool, cells: Dictionary, cell: Vector2i) -> Array:
    var key: Array = [role,faction,art_faction,int(unit.get("hp",0)),unit.get("kit"),unit.get("merit"),high_quality,slot_free]
    if role in UnitTransfer.INFANTRY:
        var tile: Dictionary = cells[cell]
        key.append_array([cell,str(tile.get("kind","unknown")),_cell_height(tile),
            float(tile.get("ridge_center",0.0)),_corners(cells,cell)])
    return key

static func _make_units(parent: Node3D,state: Dictionary,
        cells: Dictionary, selected_id: String, viewer: int = 0,
        share_guard_primitives: bool = true, guard_sculpt: bool = false, guard_grip: bool = false, guard_finish: bool = false, guard_equipment: bool = false, guard_face: bool = false, high_quality: bool = false, transfer: UnitTransfer = null) -> Dictionary:
    var visible_count := 0
    var detailed := 0
    var detail_limit: int = 256 if high_quality else MAX_DETAILED_UNITS
    var native_models := 0
    var family_compatibility_models := 0
    var fallback_markers := 0
    var apc_lod := 0
    var g11_lod := 0
    var g13_visible := 0
    var g13_lod8 := 0
    var g13_lod13 := 0
    var patrol_visible := 0
    var patrol_lod8 := 0
    var m02_visible := 0
    var m02_lod8 := 0
    var m06_visible := 0
    var m06_lod8 := 0
    var a04_visible:=0
    var a04_lod8:=0
    var a03_visible:=0
    var a03_lod8:=0
    var landing_visible := 0
    var landing_lod8 := 0
    var usv_visible := 0
    var usv_lod8 := 0
    var corvette_visible := 0
    var corvette_lod8 := 0
    var frigate_visible := 0
    var frigate_lod8 := 0
    var patrol_primitives: Dictionary={}
    # Same exact typed primitive key already proven for M01. Keep the
    # Guard pool separate and local to this single public map build.
    var guard_primitives: Dictionary={}
    var guard_primitive_instances: int=0
    var guard_primitive_reused: int=0
    var guard_arrays: Dictionary=GuardLod8Review.new_pool()
    var guard_array_selected: int=0
    var guard_sculpt_count: int=0
    var guard_grip_count: int=0
    var guard_finish_count: int=0
    var guard_equipment_count: int=0
    var guard_face_count: int=0
    var patrol_primitive_instances: int=0
    var patrol_primitive_reused: int=0
    var fighter_visible := 0
    var fighter_lod8 := 0
    var bomber_lod8 := 0
    var bomber_visible := 0
    var transport_visible := 0
    var transport_lod8 := 0
    var transport_batches := 0
    var hidden_enemies := 0
    var player: int = viewer
    # R1 instrumentation: CPU microseconds per logical role in this build.
    var role_us: Dictionary = {}
    var role_count: Dictionary = {}
    var timed_role: String = ""
    var timed_since: int = 0
    for unit in state.get("units",[]):
        if not timed_role.is_empty():
            role_us[timed_role] = int(role_us.get(timed_role,0))+Time.get_ticks_usec()-timed_since
            timed_role = ""
        if not unit is Dictionary or int(unit.get("hp",0))<=0:
            continue
        var cell: Vector2i = unit["pos"]
        var faction: int = int(unit.get("faction",-1))
        if faction != player and (not cells.has(cell) or
                not bool(cells[cell].get("visible",false))):
            hidden_enemies += 1
            continue
        if ReviewVisibility.fog_active(state) and Visibility.submerged(state,player,unit):
            hidden_enemies += 1
            continue
        if not cells.has(cell) or not bool(cells[cell].get("seen",false)):
            continue
        var seat: int = FactionIdentity.seat_of(state,unit,faction)
        var role: String = str(unit.get("role","line"))
        timed_role = role
        timed_since = Time.get_ticks_usec()
        role_count[role] = int(role_count.get(role,0))+1
        var default_art_faction: int = FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
        if default_art_faction < 0:
            default_art_faction = faction
        var model: Node3D = null
        # Looked up only after the fog filter above: a unit that went out of
        # sight never reaches this point and its old model is freed.
        var unit_id: String = str(unit["id"])
        var reusable: bool = transfer != null and role in UnitTransfer.ROLES and not guard_sculpt
        var reuse_key: Array = _reuse_key(unit,role,faction,default_art_faction,
            high_quality,detailed<detail_limit,cells,cell) if reusable else []
        model = transfer.claim(unit_id,reuse_key) if reusable else null
        var adopted: bool = model != null
        if adopted:
            var saved: PackedInt32Array = model.get_meta(UnitTransfer.COUNTS)
            detailed += saved[0]
            apc_lod += saved[1]
            g11_lod += saved[2]
            g13_visible += saved[3]
            g13_lod8 += saved[4]
            g13_lod13 += saved[5]
            family_compatibility_models += saved[6]
        var counts_before := PackedInt32Array([detailed,apc_lod,g11_lod,g13_visible,
            g13_lod8,g13_lod13,family_compatibility_models])
        if adopted:
            pass
        elif role=="apc":
            # Every visible P06 keeps its authentic 6x6 silhouette even
            # beyond the eight high-detail slots. Six tires are two GPU
            # batches and do not expand into hundreds of individual meshes.
            model = _finished_or_reduced("apc",default_art_faction,high_quality)
            if model!=null:
                apc_lod+=1
        elif role=="fighter":
            # A07 uses the same native factory as Studio; the eight detailed
            # slots are bounded, but additional aircraft never become discs.
            var fighter_faction: int=FactionIdentity.index_for(
                FactionIdentity.key_for(state,seat))
            if fighter_faction<0:
                fighter_faction=faction
            var fighter_level: int = native_quality_lod(high_quality,fighter_lod8,detail_limit)
            model=Models.build("fighter",fighter_faction,true,fighter_level)
            if model!=null:
                fighter_visible+=1
                if fighter_level==8:
                    fighter_lod8+=1
                model.set_meta("tarvoka_fighter_visual_faction",fighter_faction)
                model.scale=Vector3.ONE*0.50
                # Living HP maps to D0-D3 only; dead units were filtered above.
                var hp_a07: int=int(unit.get("hp",0))
                var damage_a07: int=0 if hp_a07>=8 else (1 if hp_a07>=5 else (2 if hp_a07>=3 else 3))
                Models.set_fighter_damage(model,damage_a07)
        elif role=="loitering":
            var art_faction:int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
            if art_faction<0:
                art_faction=faction
            var level: int = native_quality_lod(high_quality,a03_lod8,detail_limit)
            model=Models.build(role,art_faction,true,level)
            if A03Art.has_model(model):
                a03_visible+=1
                if level==8:
                    a03_lod8+=1
                # Art-space scale; existing aerial layer and public visibility.
                model.scale=Vector3.ONE*0.42
                model.set_meta("tarvoka_a03_visual_faction",art_faction)
                # A03 has two base HP. Damage never represents consumption
                # before the authoritative unit has actually left the map.
                var hp:int=int(unit.get("hp",0))
                A03Art.pose(model,"idle",0.0,0 if hp>=2 else 3)
        elif role=="ucav":
            var art_faction:int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
            if art_faction<0:
                art_faction=faction
            var level: int = native_quality_lod(high_quality,a04_lod8,detail_limit)
            model=Models.build(role,art_faction,true,level)
            if A04Art.has_model(model):
                a04_visible+=1
                if level==8:
                    a04_lod8+=1
                # Art-space only: scaled wing envelope inside 2.4-unit cell.
                model.scale=Vector3.ONE*0.40
                model.set_meta("tarvoka_a04_visual_faction",art_faction)
                var hp:int=int(unit.get("hp",0))
                var stage:int=0 if hp>=8 else (1 if hp>=6 else (2 if hp>=3 else 3))
                A04Art.pose(model,"idle",0.0,stage)
        elif role=="bomber":
            var bomber_faction: int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
            if bomber_faction<0:
                bomber_faction=faction
            var bomber_lod: int = native_quality_lod(high_quality,bomber_lod8,detail_limit)
            model=Models.build("bomber",bomber_faction,true,bomber_lod)
            if model!=null:
                bomber_visible+=1
                if bomber_lod==8:
                    bomber_lod8+=1
                model.scale=Vector3.ONE*0.50
                var bomber_hp: int=int(unit.get("hp",0))
                var bomber_stage: int=0 if bomber_hp>=9 else (1 if bomber_hp>=6 else (2 if bomber_hp>=3 else 3))
                Models.A08Art.pose(model,"idle",0.0,bomber_stage)
                if bomber_lod<13:
                    Models.A08Art.batch_tactical(model)
        elif role=="missile_boat":
            var art_faction: int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
            if art_faction<0:
                art_faction=faction
            var level: int = native_quality_lod(high_quality,m02_lod8,detail_limit)
            model=Models.build(role,art_faction,true,level)
            if M02Art.has_model(model):
                m02_visible+=1
                if level==8:
                    m02_lod8+=1
                # 4.66-unit hull stays within the 2.40-unit tactical cell.
                model.scale=Vector3.ONE*0.46
                model.set_meta("tarvoka_m02_visual_faction",art_faction)
                var hp: int=int(unit.get("hp",0))
                var stage: int=0 if hp>=7 else (1 if hp>=5 else (2 if hp>=3 else 3))
                M02Art.pose(model,"idle",0.0,stage)
                # Keep the stylized surface FX above the water plane.
                var fx := model.get_node("WaterFX") as Node3D
                fx.position.y=0.08
        elif role=="submarine":
            var art_faction: int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
            if art_faction<0:
                art_faction=faction
            var level: int = native_quality_lod(high_quality,m06_lod8,detail_limit)
            model=Models.build(role,art_faction,true,level)
            if M06Art.has_model(model):
                m06_visible+=1
                if level==8:
                    m06_lod8+=1
                # Surface-visible naval role; no new concealment or gameplay mechanics.
                model.scale=Vector3.ONE*0.39
                model.set_meta("tarvoka_m06_visual_faction",art_faction)
                var hp: int=int(unit.get("hp",0))
                var stage: int=0 if hp>=10 else (1 if hp>=7 else (2 if hp>=4 else 3))
                M06Art.pose(model,"idle",0.0,stage)
                var fx:=model.get_node("WaterFX") as Node3D
                fx.position.y=-M06Art.WATER_Y+0.06/0.39
        elif role=="transport_heli":
            # Existing A06 gameplay role; the authored aircraft must not
            # consume generic detailed slots or become a fallback disk.
            var transport_faction:int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
            if transport_faction<0:
                transport_faction=faction
            var transport_level: int = native_quality_lod(high_quality,transport_lod8,detail_limit)
            model=Models.build("transport_heli",transport_faction,true,transport_level)
            if model!=null:
                transport_visible+=1
                if transport_level==8:
                    transport_lod8+=1
                model.set_meta("tarvoka_a06_game_role","transport_heli")
                model.set_meta("tarvoka_a06_visual_faction",transport_faction)
                # The full 3.1-unit radial swept envelope fits half a 2.4
                # tile at this scale, including arbitrary rotor orientation.
                model.scale=Vector3.ONE*0.38
                var transport_hp:int=int(unit.get("hp",0))
                var transport_stage:int=0 if transport_hp>=7 else (1 if transport_hp>=5 else (2 if transport_hp>=3 else 3))
                Models.A06Transport.pose(model,"idle",0.0,transport_stage)
                if transport_level<13:
                    transport_batches+=A06Batch.apply(model)
        elif role=="patrol":
            var patrol_faction: int = FactionIdentity.index_for(
                FactionIdentity.key_for(state,seat))
            if patrol_faction < 0:
                patrol_faction = faction
            var patrol_level: int = native_quality_lod(high_quality,patrol_lod8,detail_limit)
            model = Models.build("patrol",patrol_faction,true,patrol_level)
            if model != null:
                patrol_visible += 1
                if patrol_level == 8:
                    patrol_lod8 += 1
                model.set_meta("tarvoka_patrol_visual_faction",patrol_faction)
                model.scale = Vector3.ONE*0.64
                # Cosmetic mapping only; a living unit never enters D4.
                var hp: int = int(unit.get("hp",0))
                var visual_stage: int = 0 if hp >= 8 else (1 if hp >= 5 else (2 if hp >= 3 else 3))
                Models.set_patrol_damage(model,visual_stage)
                var shared: Vector2i=_share_patrol_primitives(model,patrol_primitives)
                patrol_primitive_instances+=shared.x
                patrol_primitive_reused+=shared.y
        elif role=="corvette":
            # Visual representation of the existing M03 role only. The
            # public visibility filter above runs before any model allocation.
            var visual_faction: int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
            if visual_faction<0:
                visual_faction=faction
            var level: int = native_quality_lod(high_quality,corvette_lod8,detail_limit)
            model=CorvetteArt.build_tactical(visual_faction,level)
            if model!=null:
                corvette_visible+=1
                if level==8:
                    corvette_lod8+=1
                model.set_meta("tarvoka_m03_game_role","corvette")
                model.set_meta("tarvoka_m03_visual_faction",visual_faction)
                model.scale=Vector3.ONE*0.60
                # The root sits 0.04 below the water. Keep foam above
                # the actual water and tactical overlay without lifting hull.
                var foam:Node3D=model.get_node("Estela") as Node3D
                foam.position.y=0.06
                var hp: int=int(unit.get("hp",0))
                var stage: int=0 if hp>=9 else (1 if hp>=6 else (2 if hp>=3 else 3))
                CorvetteArt.set_damage(model,stage)
        elif role=="usv":
            # Visual-only replacement for the existing USV fallback disc.
            # Visibility and positive HP are checked before model allocation.
            var drone_faction:int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
            if drone_faction<0:
                drone_faction=faction
            var drone_level: int = native_quality_lod(high_quality,usv_lod8,detail_limit)
            model=SurfaceDroneArt.build(drone_faction,drone_level)
            if model!=null:
                usv_visible+=1
                if drone_level==8:
                    usv_lod8+=1
                model.set_meta("tarvoka_m08_game_role","usv")
                model.set_meta("tarvoka_m08_visual_faction",drone_faction)
                # Compact silhouette is smaller than the patrol/landing ships.
                model.scale=Vector3.ONE*.72
                var drone_hp:int=int(unit.get("hp",0))
                SurfaceDroneArt.set_damage(model,0 if drone_hp>=3 else (1 if drone_hp==2 else 3))
                # The root is on WATER_LEVEL; raise only the foam meshes.
                # Art.pose changes the wake parent Z/scale, so child Y must
                # own the offset to survive navigation and damage resets.
                for item in model.get_node("Estela").get_children():
                    var foam:=item as MeshInstance3D
                    if foam!=null and foam.mesh!=null:
                        foam.position.y=.025/model.scale.y-foam.get_aabb().position.y
        elif role=="frigate":
            # Existing playable M04; fog filtering precedes model creation.
            var frigate_faction:int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
            if frigate_faction<0:
                frigate_faction=faction
            var frigate_level: int = native_quality_lod(high_quality,frigate_lod8,detail_limit)
            model=FrigateArt.build(frigate_faction,frigate_level)
            if model!=null:
                frigate_visible+=1
                if frigate_level==8:
                    frigate_lod8+=1
                model.set_meta("tarvoka_m04_game_role","frigate")
                model.set_meta("tarvoka_m04_visual_faction",frigate_faction)
                model.scale=Vector3.ONE*0.56
                var hp_m04:int=int(unit.get("hp",0))
                var stage_m04:int=0 if hp_m04>=13 else (1 if hp_m04>=9 else (2 if hp_m04>=5 else 3))
                FrigateArt.set_damage(model,stage_m04)
        elif role=="landing_ship":
            # Existing M07 game role, not a new unit or a cargo implementation.
            # Preserve the same authored ship at both tactical detail levels.
            var landing_faction: int=FactionIdentity.index_for(
                FactionIdentity.key_for(state,seat))
            if landing_faction<0:
                landing_faction=faction
            var landing_level: int = native_quality_lod(high_quality,landing_lod8,detail_limit)
            model=LandingArt.build(landing_faction,landing_level)
            if model!=null:
                landing_visible+=1
                if landing_level==8:
                    landing_lod8+=1
                model.set_meta("tarvoka_m07_game_role","landing_ship")
                model.set_meta("tarvoka_m07_visual_faction",landing_faction)
                # 3.12-unit hull fits the 2.40-unit tile without changing occupancy.
                model.scale=Vector3.ONE*0.60
                # Visual quartiles of the existing 14 HP profile. D4 is not a
                # living unit state; dead and hidden units are filtered above.
                var landing_hp: int=int(unit.get("hp",0))
                var landing_stage: int=0 if landing_hp>=11 else (1 if landing_hp>=7 else (2 if landing_hp>=4 else 3))
                LandingArt.set_damage(model,landing_stage)
        elif role=="mobile_aa":
            # The playable G13 shares the approved V69 studio sculpt.
            # Convert the logical team to one of eight selected art factions.
            var art_faction: int = FactionIdentity.index_for(
                FactionIdentity.key_for(state,seat))
            if art_faction < 0:
                art_faction = faction
            # Eight premium Android LOD8 models per battle; further G13s
            # retain their authentic four-wheel LOD6 chassis.
            var g13_level: int = native_quality_lod(high_quality,g13_lod8,detail_limit)
            model = TemplateCache.build(role,art_faction,true,g13_level)
            if model != null:
                model.set_meta("tarvoka_g13_game_role","mobile_aa")
                model.set_meta("tarvoka_g13_visual_faction",art_faction)
                g13_visible += 1
                if g13_level == 8:
                    g13_lod8 += 1
                elif g13_level == 13:
                    g13_lod13 += 1
        elif role=="mlrs":
            # V25: the actual 3D battle camera must use the corrected V24
            # rounded tracks rather than a legacy G11 LOD6 box silhouette.
            # One logical unit, no hero art and never a gameplay mutation.
            model = _finished_or_reduced("mlrs",default_art_faction,high_quality)
            if _is_launcher(model):
                g11_lod+=1
        elif role=="engineer":
            # The playable G05 role is `engineer`; its approved 3D identity
            # in the shared art roster is `infantry_engineer`. The map
            # previously drew an anonymous fallback disc because Models
            # does not expose a logical "engineer" art role.
            # Keep the same Android 8-detailed-unit budget and LOD8 meshes.
            # Neither state nor combat profile nor capture rules change.
            var engineer_faction: int = FactionIdentity.index_for(
                FactionIdentity.key_for(state,seat))
            if engineer_faction<0:
                engineer_faction=faction
            var engineer_level: int = 8 if high_quality or detailed < detail_limit else 6
            model=Models.build("infantry_engineer",engineer_faction,true,engineer_level)
            if model!=null:
                model.set_meta("tarvoka_engineer_game_role","engineer")
                model.set_meta("tarvoka_engineer_visual_faction",engineer_faction)
                if engineer_level == 8:
                    detailed+=1
        elif Models.supports(role) and detailed < detail_limit:
            if role=="line" and guard_sculpt:
                var guard_faction: int=FactionIdentity.index_for(FactionIdentity.key_for(state,seat))
                if guard_faction<0:
                    guard_faction=faction
                model=Models.build("line",guard_faction,true,8)
                if model!=null and (not bool(model.get_meta("tarvoka_infantry_sculpt_finish_v2",false)) or not GuardLod8Review.seat_damage(model)):
                    model.free()
                    model=null
                if model!=null:
                    guard_sculpt_count+=1
                    if guard_grip and GuardGripReview.apply(model):
                        guard_grip_count+=1
                        if guard_finish and GuardShoulderReview.apply(model):
                            guard_finish_count+=1
                            if guard_equipment and GuardEquipmentReview.apply(model):
                                guard_equipment_count+=1
                                # Review only; keep every existing caller and fallback unchanged.
                                if guard_face and GuardFaceReview.apply(model):
                                    guard_face_count+=1
                    model.set_meta("tarvoka_guard_visual_faction",guard_faction)
                    if share_guard_primitives:
                        var array_result: Dictionary=GuardLod8Review.share_arrays(model,guard_arrays)
                        guard_array_selected+=int(array_result.get("selected",0))
            if model==null:
                var level: int = tactical_quality_level(role) if high_quality else 6
                model = TemplateCache.build(role,default_art_faction,high_quality,level)
            if model != null:
                detailed += 1
                # Only the basic Guard tactical factory: V1 default or explicit V2.
                # No specialist, hero, imported mesh or gameplay role change.
                # Its pose/damage code changes nodes, never primitive geometry.
                if share_guard_primitives and role=="line" and bool(model.get_meta("tarvoka_infantry_family_v1",false)) and str(model.get_meta("tarvoka_infantry_role",""))=="line":
                    var guard_shared: Vector2i=_share_patrol_primitives(model,guard_primitives)
                    guard_primitive_instances+=guard_shared.x
                    guard_primitive_reused+=guard_shared.y
        # The detail limit is not a limit on native unit presence. Existing
        # logical/legacy roles also resolve to their authored art families.
        if model == null:
            var art_role: String = tactical_art_role(role)
            if Models.supports(art_role):
                # Named G15/G16 and infantry art aliases use their approved
                # tactical finish when a premium slot is available.
                var alias_finish: bool = art_role != role and art_role in ["infantry_urban","infantry_antitank","infantry_defense","logistics_mobile","ew_mobile"] and detailed < detail_limit
                var use_finish: bool = high_quality or alias_finish
                # Some approved tactical factories use finish=false as a
                # selector for the real optimized mesh, NOT as a quality
                # downgrade. Legacy aliases must enter that same factory.
                match art_role:
                    "apc":
                        model = _finished_or_reduced("apc",default_art_faction,high_quality)
                        if model != null:
                            apc_lod += 1
                    "mlrs":
                        model = _finished_or_reduced("mlrs",default_art_faction,high_quality)
                        if _is_launcher(model):
                            g11_lod += 1
                    "mobile_aa":
                        model = TemplateCache.build("mobile_aa",default_art_faction,true,13 if high_quality else 6)
                        if model!=null:
                            model.set_meta("tarvoka_g13_game_role","mobile_aa")
                            model.set_meta("tarvoka_g13_visual_faction",default_art_faction)
                            g13_visible += 1
                            if high_quality:
                                g13_lod13 += 1
                    _:
                        var level: int = tactical_quality_level(art_role) if high_quality else (8 if alias_finish else 6)
                        model = TemplateCache.build(art_role,default_art_faction,use_finish,level)
                if model != null:
                    if use_finish:
                        detailed += 1
                    if art_role != role:
                        Variants.apply(model,role,default_art_faction)
                        model.set_meta("tarvoka_visual_family_compatibility",art_role)
                        family_compatibility_models += 1
        if model == null:
            fallback_markers += 1
            model = Node3D.new()
            model.set_meta("tarvoka_missing_native_model",true)
            var disc := MeshInstance3D.new()
            var disk := CylinderMesh.new()
            disk.top_radius = 0.42
            disk.bottom_radius = 0.48
            disk.height = 0.42
            disk.radial_segments = 8
            var mat := StandardMaterial3D.new()
            mat.albedo_color = Color("#5d94d8") if faction == 0 else Color("#d76d61")
            disk.material = mat
            disc.mesh = disk
            model.add_child(disc)
        if not bool(model.get_meta("tarvoka_missing_native_model",false)):
            native_models += 1
        model.set_meta("tarvoka_logical_role",role)
        model.set_meta("tarvoka_high_quality_requested",high_quality)
        model.name = "Unidad3D_%s" % str(unit["id"])
        # Distinct layers may share exactly one logical grid coordinate.
        # Air models must be visibly ABOVE ground/naval models rather than
        # clipping through another unit when both occupy the same cell.
        var altitude: float = 2.45 if Domains.layer(unit) == "air" else (-0.07 if role == "patrol" and model.has_meta("patrol_art_revision") else 0.43)
        if (role=="landing_ship" and model.has_meta("m07_art_revision")) or (role=="corvette" and model.has_meta("m03_art_revision")):
            altitude=-0.04
        if role=="frigate" and model.has_meta("m04_art_revision"):
            altitude=0.0
        if role=="missile_boat" and M02Art.has_model(model):
            altitude=-0.02
        if role=="submarine" and M06Art.has_model(model):
            altitude=-0.04
        if role=="usv" and model.has_meta("m08_art_revision"):
            altitude=0.0
        if adopted:
            # Fresh orientation: headings are applied again after the build.
            model.transform = model.get_meta(UnitTransfer.REST)
        if not adopted or role not in UnitTransfer.INFANTRY:
            model.position = world_at(cell)+Vector3(0,model_surface_y(cells,cell)+altitude,0)
        if Domains.layer(unit) == "air" and not adopted:
            _air_ground_shadow(model,altitude)
        if role=="loitering" and A03Art.has_model(model):
            model.set_meta("a03_rest_position",model.position)
        if role=="ucav" and A04Art.has_model(model):
            model.set_meta("a04_rest_position",model.position)
        if role=="missile_boat" and M02Art.has_model(model):
            model.set_meta("m02_rest_position",model.position)
        if role=="submarine" and M06Art.has_model(model):
            model.set_meta("m06_rest_position",model.position)
        # Infantry boots are not centered vehicle proxies. Keep their
        # approved geometry and rig, but align the actual sole triangles
        # to this public terrain fan. Fallbacks and water stay unchanged.
        if not adopted and role in UnitTransfer.INFANTRY and bool(model.get_meta("tarvoka_infantry_family_v1",false)) and str(cells[cell].get("kind","unknown")) not in ["water","unknown"]:
            var ground_center: float=_cell_height(cells[cell])
            var ridge_lift: float=float(cells[cell].get("ridge_center",0.0))
            var ground_corners: PackedFloat32Array=_corners(cells,cell)
            var sampler: Callable=func(x: float,z: float)->float: return SurfaceSampler.height(ground_center,ground_corners,x,z,CELL*0.5)+ridge_lift
            var contact: Dictionary=InfantryGroundContact.align_rest(model,world_at(cell),CELL*0.5,sampler)
            if not contact.is_empty():
                model.set_meta("tarvoka_infantry_ground_contact",true)
                model.set_meta("tarvoka_infantry_ground_offset",contact["correction"])
        if APCTactical.has_model(model):
            APCTactical.rebase(model)
        model.set_meta("visual_layer",Domains.layer(unit))
        model.set_meta("cell",cell)
        model.set_meta("faction",faction)
        model.set_meta("selected",str(unit["id"])==selected_id)
        if reusable and not adopted and not bool(model.get_meta("tarvoka_missing_native_model",false)):
            transfer.register(model,reuse_key,PackedInt32Array([detailed-counts_before[0],
                apc_lod-counts_before[1],g11_lod-counts_before[2],g13_visible-counts_before[3],
                g13_lod8-counts_before[4],g13_lod13-counts_before[5],
                family_compatibility_models-counts_before[6]]))
        parent.add_child(model)
        visible_count += 1
    if not timed_role.is_empty():
        role_us[timed_role] = int(role_us.get(timed_role,0))+Time.get_ticks_usec()-timed_since
    return {"reused_models":transfer.reused if transfer != null else 0,"role_build_us":role_us,"role_count":role_count,"visible":visible_count,"detailed":detailed,
        "native_models":native_models,"family_compatibility_models":family_compatibility_models,
        "fallback_markers":fallback_markers,
        "apc_lod":apc_lod,"g11_lod":g11_lod,
        "g13_visible":g13_visible,"g13_lod8":g13_lod8,"g13_lod13":g13_lod13,
        "patrol_visible":patrol_visible,"patrol_lod8":patrol_lod8,
        "m02_visible":m02_visible,"m02_lod8":m02_lod8,
        "m06_visible":m06_visible,"m06_lod8":m06_lod8,
        "a04_visible":a04_visible,"a04_lod8":a04_lod8,
        "a03_visible":a03_visible,"a03_lod8":a03_lod8,
        "m07_visible":landing_visible,"m07_lod8":landing_lod8,
        "m08_visible":usv_visible,"m08_lod8":usv_lod8,
        "m03_visible":corvette_visible,"m03_lod8":corvette_lod8,
        "m04_visible":frigate_visible,"m04_lod8":frigate_lod8,
        "patrol_primitive_instances":patrol_primitive_instances,
        "patrol_primitive_unique":patrol_primitives.size(),
        "patrol_primitive_reused":patrol_primitive_reused,
        "guard_primitive_instances":guard_primitive_instances,
        "guard_primitive_unique":guard_primitives.size(),
        "guard_primitive_reused":guard_primitive_reused,
        "guard_sculpt_count":guard_sculpt_count,
        "guard_grip_count":guard_grip_count,
        "guard_finish_count":guard_finish_count,
        "guard_equipment_count":guard_equipment_count,
        "guard_face_count":guard_face_count,
        "guard_array_selected":guard_array_selected,
        "guard_array_unique":guard_arrays["entries"],
        "guard_array_reused":guard_arrays["hits"],
        "fighter_visible":fighter_visible,"fighter_lod8":fighter_lod8,
        "bomber_visible":bomber_visible,"bomber_lod8":bomber_lod8,
        "a06_visible":transport_visible,"a06_lod8":transport_lod8,"a06_draw_slots_saved":transport_batches,
        "hidden_enemies":hidden_enemies}

# Build only from already-sanitized public cells. One conforming overlay
# and a bounded set of particle origins; no collision or state mutations.
# Natural asymmetric low dunes. Inner vertices follow the four radial
# edges of the base terrain's triangle fan; the same vertices are shared
# by the weather overlay, so no bright rectangular islands poke through.
const DUNE_WEATHER_LIFT := 0.018

static func _desert_dune_points(cells: Dictionary,cell: Vector2i) -> Array[Vector3]:
    var result: Array[Vector3] = []
    var tile: Dictionary = cells.get(cell,{})
    if not bool(tile.get("details",false)) or str(tile.get("kind",""))!="plain":
        return result
    var seed: int = posmod(cell.x*73+cell.y*137+cell.x*cell.y*17,97)
    if seed%5==0:
        return result
    var at: Vector3 = world_at(cell)
    var half: float = CELL*0.5
    var offsets: Array[Vector2] = [Vector2(-half,-half),Vector2(half,-half),Vector2(half,half),Vector2(-half,half)]
    for i in range(4):
        var fraction: float = 0.28+float(posmod(seed*19+i*23,53))/100.0
        var offset: Vector2 = offsets[i]*fraction
        result.append(Vector3(at.x+offset.x,height_at(cells,cell,offset.x,offset.y)+0.012,at.z+offset.y))
    var crest: float = 0.055+float(seed%9)*0.012
    result.append(Vector3(at.x,height_at(cells,cell)+crest,at.z))
    return result

# How far over the ground the wet or snowy layer lies at a corner of the grid.
# It has to clear the asphalt; both tiles of a border use the same height, or
# a line of bare ground appears along every road.
static func _weather_lift(cells: Dictionary, at: Vector2i) -> float:
    for dy in [-1,0]:
        for dx in [-1,0]:
            if str(cells.get(at+Vector2i(dx,dy),{}).get("kind",""))=="road":
                return ROAD_LIFT+0.024
    return 0.052

static func weather_geometry(cells: Dictionary,biome: String = Biomes.TEMPERATE) -> Dictionary:
    var origins: Array[Vector3] = []
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var land: int = 0
    var dunes: int = 0
    for cell in cells:
        var tile: Dictionary = cells[cell]
        if not bool(tile.get("details",false)):
            continue
        var at: Vector3 = world_at(cell)
        var kind: String = str(tile.get("kind","unknown"))
        if kind=="unknown":
            continue
        at.y = WATER_LEVEL if kind=="water" else _cell_height(tile)
        origins.append(at)
        if kind=="water":
            continue
        var corners: PackedFloat32Array = _corners(cells,cell)
        var h: float = CELL*0.5
        var lift: float = ROAD_LIFT+0.024 if kind=="road" else 0.052
        var axis: int = Roads.bridge(cells,cell)
        if axis >= 0:
            # Only the bridge gets wet, not the air on both sides of it.
            var place: Dictionary = {"top":_cell_height(tile),"corners":corners,"half":h}
            var deck: Array = Array(Roads.outline(5 << axis,0,Roads.DECK-0.07)).map(func(point): return Roads._point(world_at(cell),place,point,lift))
            for i in range(deck.size()):
                _tri(surface,deck[(i+1)%deck.size()],at+Vector3.UP*lift,deck[i],Color.WHITE)
            land += 1
            continue
        var nw: Vector3 = Vector3(at.x-h,corners[0]+_weather_lift(cells,cell),at.z-h)
        var ne: Vector3 = Vector3(at.x+h,corners[1]+_weather_lift(cells,cell+Vector2i(1,0)),at.z-h)
        var se: Vector3 = Vector3(at.x+h,corners[2]+_weather_lift(cells,cell+Vector2i(1,1)),at.z+h)
        var sw: Vector3 = Vector3(at.x-h,corners[3]+_weather_lift(cells,cell+Vector2i(0,1)),at.z+h)
        var center: Vector3 = at+Vector3.UP*lift
        var dune: Array[Vector3] = []
        if biome==Biomes.DESERT:
            dune = _desert_dune_points(cells,cell)
        if not dune.is_empty():
            var outer: Array[Vector3] = [nw,ne,se,sw]
            var inner: Array[Vector3] = []
            for point in dune:
                inner.append(point+Vector3.UP*DUNE_WEATHER_LIFT)
            # A non-overlapping ring plus four crest triangles, rather than
            # two translucent layers competing at the edge of a dune.
            for i in range(4):
                var j: int = (i+1)%4
                _tri(surface,outer[i],outer[j],inner[i],Color.WHITE)
                _tri(surface,outer[j],inner[j],inner[i],Color.WHITE)
                _tri(surface,inner[i],inner[j],inner[4],Color.WHITE)
            dunes += 1
        else:
            _tri(surface,nw,ne,center,Color.WHITE)
            _tri(surface,ne,se,center,Color.WHITE)
            _tri(surface,se,sw,center,Color.WHITE)
            _tri(surface,sw,nw,center,Color.WHITE)
        land += 1
    var mesh: ArrayMesh
    if land>0:
        surface.generate_normals()
        mesh = surface.commit()
    return {"origins":origins,"surface":mesh,"dune_tiles":dunes}

# Ground-level decoration, never new tactical sites or collision. One
# batch for dunes/ripple crests or street paving, visible tiles only.
static func _make_new_biome_details(parent: Node3D,cells: Dictionary,biome: String, high_quality: bool = false) -> int:
    if biome not in [Biomes.DESERT,Biomes.URBAN]:
        return 0
    var ground: Array = _ground_key(cells,biome,high_quality)
    var known: Dictionary = _ground_cache.get(ground,{})
    if known.has("details"):
        if known["details"][0] != null:
            var again := MeshInstance3D.new()
            again.name = "DunasArena3D" if biome==Biomes.DESERT else "PavimentoUrbano3D"
            again.mesh = known["details"][0]
            again.material_override = known["details"][1]
            parent.add_child(again)
        return known["details"][2]
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var count: int = 0
    for cell in cells:
        var tile: Dictionary = cells[cell]
        if not bool(tile.get("details",false)) or str(tile.get("kind",""))!="plain" or tile.has("building"):
            continue
        if biome==Biomes.DESERT:
            var dune: Array[Vector3] = _desert_dune_points(cells,cell)
            if dune.is_empty():
                continue
            var sand: Color = _sunlit(Biomes.tile_color("plain",cell.x,cell.y,biome))
            _tri_tinted(tool,dune[0],dune[4],dune[1],sand,sand.lightened(0.10),sand)
            _tri_tinted(tool,dune[1],dune[4],dune[2],sand,sand.lightened(0.07),sand.darkened(0.04))
            _tri_tinted(tool,dune[2],dune[4],dune[3],sand,sand.darkened(0.09),sand)
            _tri_tinted(tool,dune[3],dune[4],dune[0],sand,sand.lightened(0.04),sand)
        else:
            var at: Vector3 = world_at(cell)
            var offsets: Array[Vector2] = [Vector2(-0.72,-0.32),Vector2(0.72,-0.32),Vector2(0.72,0.32),Vector2(-0.72,0.32)]
            var points: Array[Vector3] = []
            for offset in offsets:
                points.append(Vector3(at.x+offset.x,height_at(cells,cell,offset.x,offset.y)+0.038,at.z+offset.y))
            var concrete: Color = Biomes.tile_color("plain",cell.x,cell.y,biome).lightened(0.12)
            _panel(tool,points[0],points[1],points[2],points[3],concrete)
        count += 1
    _finish(parent,"DunasArena3D" if biome==Biomes.DESERT else "PavimentoUrbano3D",tool,count,"sand" if biome==Biomes.DESERT else "pavement",high_quality)
    var laid := parent.get_child(parent.get_child_count()-1) as MeshInstance3D if count > 0 else null
    _remember_ground(ground,"details",[laid.mesh if laid != null else null,laid.material_override if laid != null else null,count])
    return count

# A final M07 defeat may leave no living landing ships. Attach a
# visual-only controller on demand in the rebuilt scene, not a unit.
# First opening of a battle (21-dic): most of the wait is building the first
# model of each role and side, the tank above all. These two let the caller do
# that one model at a time, drawing a progress screen in between, before the
# real build finds the templates ready. Only units the viewer can already see
# are considered, through the same fog data as build(): neither the work nor
# its progress says anything about hidden enemies.
static func pending_models(state: Dictionary, viewer: int, high_quality: bool) -> Array[Dictionary]:
    var out: Array[Dictionary] = []
    var terrain: Array = state.get("terrain",[])
    if not Rules.valid_terrain(terrain):
        return out
    var use_fog: bool = ReviewVisibility.fog_active(state)
    var visible: Dictionary = Visibility.visible_cells(state,viewer) if use_fog else {}
    var listed: Dictionary = {}
    for unit in state.get("units",[]):
        if not unit is Dictionary or int(unit.get("hp",0))<=0:
            continue
        var faction: int = int(unit.get("faction",-1))
        if use_fog and not Visibility.sees(state,viewer,visible,unit):
            continue
        var role: String = str(unit.get("role","line"))
        var art: String = tactical_art_role(role)
        if not TemplateCache.supports(art) or (art in TemplateCache.FINISHED_ONLY and not high_quality):
            continue # Nothing would be kept: no reason to make anyone wait.
        # The rival art of the viewer's OWN roles too: meeting the first enemy
        # tank must not stop the battle. It follows from the viewer's army
        # alone, whatever the enemy really has.
        var looks: Array = [[faction,FactionIdentity.Commands.of(unit)]]
        if faction == viewer and viewer in [0,1]:
            if FactionIdentity.Commands.present(state.get("economy")):
                for command in range(FactionIdentity.Commands.count(state["economy"])):
                    looks.append([FactionIdentity.Commands.side_of(state["economy"],command),command])
            else:
                looks.append([1-faction,-1])
        for look in looks:
            var side: int = look[0]
            var key: Array = [role,FactionIdentity.key_for(state,FactionIdentity.SEAT+look[1] if look[1] >= 0 else side),high_quality]
            if _prepared_models.has(key) or listed.has(key):
                continue
            listed[key] = true
            var sample: Dictionary = unit.duplicate()
            sample["faction"] = side
            if look[1] >= 0:
                sample[FactionIdentity.Commands.TAG] = look[1]
            out.append({"unit":sample,"key":key})
    return out

static var _prepared_models: Dictionary = {}

# The same code path as the real build, for one unit, thrown away: what stays
# is the shared template.
static func prepare_model(state: Dictionary, viewer: int, high_quality: bool, item: Dictionary) -> void:
    _prepared_models[item["key"]] = true
    var single: Dictionary = state.duplicate()
    single["units"] = [item["unit"]]
    var cells: Dictionary = {}
    var dims: Vector2i = Rules.map_size(state["terrain"])
    for y in range(0,dims.y,Adapter.CHUNK_SIDE):
        for x in range(0,dims.x,Adapter.CHUNK_SIDE):
            for tile in Adapter.collect(state["terrain"],Vector2i(x,y),
                    Vector2i(Adapter.CHUNK_SIDE,Adapter.CHUNK_SIDE),{},{},false).get("cells",[]):
                cells[tile["cell"]] = tile
    var bench := Node3D.new()
    _make_units(bench,single,cells,"",viewer,true,false,false,false,false,false,high_quality)
    bench.free()

static func ensure_landing_actions(scene: Node3D) -> LandingActions:
    if not is_instance_valid(scene) or not bool(scene.get_meta("visual_only",false)):
        return null
    var existing: Node=scene.get_node_or_null("M07_AccionesBatalla")
    if existing!=null:
        return existing as LandingActions
    var actions:=LandingActions.new()
    actions.name="M07_AccionesBatalla"
    actions.cell_span=CELL
    scene.add_child(actions)
    return actions

# Ground nobody has explored yet: mist, the same whatever lies under it. In
# plain black the map seemed to end there.
static var _mist: StandardMaterial3D

static func _mist_material() -> StandardMaterial3D:
    if _mist != null:
        return _mist
    var noise := FastNoiseLite.new()
    noise.seed = 43
    noise.frequency = 0.012
    noise.fractal_octaves = 4
    var picture: Image = noise.get_seamless_image(256,256)
    picture.convert(Image.FORMAT_RGB8)
    for y in 256:
        for x in 256:
            picture.set_pixel(x,y,Color("#1D2F40").lerp(Color("#48617A"),picture.get_pixel(x,y).r))
    picture.generate_mipmaps()
    _mist = StandardMaterial3D.new()
    _mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _mist.cull_mode = BaseMaterial3D.CULL_DISABLED
    _mist.albedo_texture = ImageTexture.create_from_image(picture)
    # Placed by position on the map, so sectors join without a seam.
    _mist.uv1_triplanar = true
    _mist.uv1_world_triplanar = true
    _mist.uv1_scale = Vector3.ONE*(1.0/(CELL*7.0))
    return _mist
static func build(state: Dictionary, selected_id: String = "", viewer: int = 0, guard_sculpt: bool = false, guard_grip: bool = false, guard_finish: bool = false, guard_equipment: bool = false, guard_face: bool = false, high_quality: bool = false, public_sight: Dictionary = {}, transfer: UnitTransfer = null) -> Node3D:
    var biome: String = Biomes.from_state(state)
    var terrain: Array = state.get("terrain",[])
    if not Rules.valid_terrain(terrain):
        return null
    var scene := Node3D.new()
    scene.name = "MapaTactico3DReal"
    var dims: Vector2i = Rules.map_size(terrain)
    # Match the existing classic/isometric terminal review, without changing fog in the save.
    var phase_start := Time.get_ticks_usec()
    var use_fog: bool = not public_sight.is_empty() or ReviewVisibility.fog_active(state)
    var explored: Dictionary = {}
    var visible: Dictionary = {}
    # Campaign controllers supply already-authorized public sight. Never
    # reconstruct it from masked terrain or reintroduce an unseen unit.
    if not public_sight.is_empty():
        explored = public_sight.get("explored",{})
        visible = public_sight.get("visible",{})
    elif use_fog:
        var sight := Visibility.sight_snapshot(state, viewer)
        explored = sight["explored"]
        visible = sight["visible"]
    # Visibility is part of the rebuild cost on large maps.
    var timings := {"sight": Time.get_ticks_usec() - phase_start}
    phase_start = Time.get_ticks_usec()
    var cells: Dictionary = {}
    var chunks: Array[Dictionary] = []
    for y in range(0,dims.y,Adapter.CHUNK_SIDE):
        for x in range(0,dims.x,Adapter.CHUNK_SIDE):
            var chunk: Dictionary = Adapter.collect(terrain,Vector2i(x,y),
                Vector2i(Adapter.CHUNK_SIDE,Adapter.CHUNK_SIDE),
                explored,visible,use_fog)
            if chunk.is_empty():
                scene.free()
                return null
            for tile in chunk["cells"]:
                cells[tile["cell"]] = tile
            chunks.append(chunk)
    var counters: Dictionary = {"land":0,"water":0,"unknown":0,
        "roads":0,"shore_edges":0,"blended_tiles":0}
    # A building stands on level ground and clears its own tile of trees and
    # dunes. Same condition that draws the building itself, so the ground
    # never reveals an unexplored site.
    if state.get("economy") is Dictionary and state["economy"].get("sites") is Array:
        for site in state["economy"]["sites"]:
            if site is Dictionary and cells.has(site.get("pos")) and bool(cells[site["pos"]].get("seen",false)):
                cells[site["pos"]]["building"] = true
    # One palette sample per global grid corner, reused by up to four
    # tiles and across 8x8 sectors. Cache only for this render build.
    var corner_cache: Dictionary = {}
    timings["collect"] = Time.get_ticks_usec()-phase_start
    phase_start = Time.get_ticks_usec()
    var water_cache: Dictionary = {}
    # Both animation and ownership are per battle; reuse exactly one
    # material across chunks, never mutate a shared resource or a save.
    var water_material := StandardMaterial3D.new()
    SurfaceFinish.apply(water_material,"water",high_quality)
    water_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    for chunk in chunks:
        var stats: Dictionary = _build_chunk_cached(scene,chunk,cells,corner_cache,biome,high_quality,water_material,water_cache)
        for key in counters:
            counters[key] = int(counters[key])+int(stats[key])
    if int(counters["water"])>0:
        scene.set_meta("water_material_v40",water_material)
    timings["chunks"] = Time.get_ticks_usec()-phase_start
    phase_start = Time.get_ticks_usec()
    counters["trees"] = _make_cone_trees(scene,cells,biome,high_quality)
    counters["mountain_ridges"] = _make_mountain_ridges(scene,cells,biome,high_quality)
    counters["biome_detail_tiles"] = _make_new_biome_details(scene,cells,biome,high_quality)
    timings["decor"] = Time.get_ticks_usec()-phase_start
    phase_start = Time.get_ticks_usec()
    counters["sites"] = _make_sites(scene,state,cells,high_quality)
    counters["site_build_us"] = last_site_build_us.duplicate()
    var missing_sites := 0
    for placed in scene.get_children():
        if bool(placed.get_meta("tarvoka_missing_site_model",false)):
            missing_sites += 1
    counters["missing_site_models"] = missing_sites
    counters["camps"] = _make_camps(scene,state,cells,viewer,high_quality)
    # Automatic workshop LOD runs only on already instantiated public sites,
    # at 4 Hz, and never changes a tile/root or any gameplay object.
    var workshop_lod:Node=ArmoredWorkshopLOD.new()
    workshop_lod.name="TallerBlindadosLOD_Camara"
    var workshop_count:int=0
    for placed in scene.get_children():
        if placed is Node3D and ArmoredWorkshop.supports_site_kind(str(placed.get_meta("site_kind",""))):
            if workshop_lod.register(placed as Node3D):
                workshop_count+=1
    if workshop_count>0 and not high_quality:
        scene.add_child(workshop_lod)
    else:
        workshop_lod.free()
    counters["workshop_lod_models"]=workshop_count
    # Only already-visible, pre-existing airbase producer sites are managed.
    # Camera detail changes are strictly visual, never persisted to a save.
    var airbase_lod:Node=AirbaseLOD.new()
    airbase_lod.name="BaseAereaLOD_Camara"
    var airbase_count:int=0
    for placed in scene.get_children():
        if placed is Node3D and str(placed.get_meta(
                "site_kind",""))=="airbase":
            if airbase_lod.register(placed as Node3D):
                airbase_count+=1
    if airbase_count>0 and not high_quality:
        scene.add_child(airbase_lod)
    else:
        airbase_lod.free()
    counters["airbase_lod_models"]=airbase_count
    var naval_lod:Node=NavalBaseLOD.new()
    naval_lod.name="BaseNavalLOD_Camara"
    var naval_count:int=0
    for placed in scene.get_children():
        if placed is Node3D and str(placed.get_meta(
                "site_kind",""))=="shipyard":
            if naval_lod.register(placed as Node3D):
                naval_count+=1
    if naval_count>0 and not high_quality:
        scene.add_child(naval_lod)
    else:
        naval_lod.free()
    counters["naval_lod_models"]=naval_count
    var drone_lod:Node=DroneCenterLOD.new()
    drone_lod.name="CentroDronesLOD_Camara"
    var drone_count:int=0
    for placed in scene.get_children():
        if placed is Node3D and str(placed.get_meta(
                "site_kind",""))=="drone_center":
            if drone_lod.register(placed as Node3D):
                drone_count+=1
    if drone_count>0 and not high_quality:
        scene.add_child(drone_lod)
    else:
        drone_lod.free()
    counters["drone_center_lod_models"]=drone_count
    timings["sites_camps_lod"] = Time.get_ticks_usec()-phase_start
    phase_start = Time.get_ticks_usec()
    counters["units"] = _make_units(scene,state,cells,selected_id,viewer,true,guard_sculpt,guard_grip,guard_finish,guard_equipment,guard_face,high_quality,transfer)
    timings["units"] = Time.get_ticks_usec()-phase_start
    counters["build_timings_us"] = timings
    counters["high_quality"] = high_quality
    counters["terrain_texture_pixels"] = SurfaceFinish.HIGH_TILE_SIZE if high_quality else SurfaceFinish.TILE_SIZE
    # Android-safe, 4 Hz dynamic LOD: only cities already visible to the
    # public viewer are registered. Model roots and selection cells persist.
    var city_lod: Node=CityDistance.new()
    city_lod.name="CiudadesCivilesV6_LOD_Camara"
    var city_count: int=0
    for placed in scene.get_children():
        if placed is Node3D and str(placed.get_meta("site_kind",""))=="city":
            city_lod.register(placed as Node3D)
            city_count+=1
    if city_count>0 and not high_quality:
        scene.add_child(city_lod)
    else:
        city_lod.free()
    counters["city_lod_models"]=city_count
    counters["city_dynamic_lod"]=city_count>0 and not high_quality
    # Camera-based LOD runs at 4 Hz AFTER the scene enters the viewport.
    # Headless battle/test scenes without a camera keep their stable V8 mesh.
    if int(counters["units"].get("apc_lod",0))>0:
        var lod_driver: Node=APCCameraLOD.new()
        lod_driver.name="P06V9_LOD_Camara"
        scene.add_child(lod_driver)
        for child in scene.get_children():
            if child is Node3D and bool(child.get_meta(
                    "tarvoka_apc_tactical_lod_v8",false)):
                lod_driver.register(child as Node3D)
                if high_quality:
                    APCTactical.set_detail(child as Node3D,APCTactical.LOD_NEAR)
        if high_quality:
            lod_driver.process_mode = Node.PROCESS_MODE_DISABLED
        counters["apc_distance_lod"]=not high_quality
    else:
        counters["apc_distance_lod"]=false
    if int(counters["units"].get("g11_lod",0))>0:
        var g11_driver: Node=G11BattleLOD.new()
        g11_driver.name="G11V25_LOD_Camara"
        scene.add_child(g11_driver)
        for child in scene.get_children():
            if child is Node3D and bool(child.get_meta(
                    G11Tactical.FLAG,false)):
                if high_quality:
                    G11Tactical.set_level(child as Node3D,G11Tactical.LOD_NEAR)
                g11_driver.register(child as Node3D)
        if high_quality:
            g11_driver.process_mode = Node.PROCESS_MODE_DISABLED
        # Visual post-confirmation animation runs on the SAME visible model.
        # No extra units, BattleSession calls or changes to fog filtering.
        var g11_actions: Node=G11ActionsV29.new()
        g11_actions.name="G11V29_AccionesBatalla"
        scene.add_child(g11_actions)
        counters["g11_v29_visual_actions"]=true
        counters["g11_camera_lod"]=not high_quality
    else:
        counters["g11_camera_lod"]=false
        counters["g11_v29_visual_actions"]=false
    if int(counters["units"].get("g13_visible",0))>0:
        # Visual-only playback on visible models; never touches combat rules.
        var g13_actions: Node = G13ActionsV70.new()
        g13_actions.name = "G13V70_AccionesBatalla"
        scene.add_child(g13_actions)
        counters["g13_v70_visual_actions"] = true
    else:
        counters["g13_v70_visual_actions"] = false
    if int(counters["units"].get("a04_visible",0))>0:
        var a04_actions:=A04Actions.new()
        a04_actions.name=A04Actions.DRIVER
        scene.add_child(a04_actions)
        counters["a04_visual_actions"]=true
    else:
        counters["a04_visual_actions"]=false
    if int(counters["units"].get("a06_visible",0))>0:
        var transport_actions:=A06Motion.new()
        transport_actions.cell_span=CELL
        transport_actions.name="A06_AccionesBatalla"
        scene.add_child(transport_actions)
        counters["a06_visual_actions"]=true
    else:
        counters["a06_visual_actions"]=false
    if int(counters["units"].get("a03_visible",0))>0:
        var a03_actions:=A03Actions.new()
        a03_actions.name=A03Actions.DRIVER
        scene.add_child(a03_actions)
        counters["a03_visual_actions"]=true
    else:
        counters["a03_visual_actions"]=false
    if int(counters["units"].get("bomber_visible",0))>0:
        var bomber_actions:=BomberActions.new()
        bomber_actions.cell_span=CELL
        bomber_actions.name="A08_AccionesBatalla"
        scene.add_child(bomber_actions)
        counters["a08_visual_actions"]=true
    else:
        counters["a08_visual_actions"]=false
    if int(counters["units"].get("fighter_visible",0))>0:
        var fighter_actions:=FighterActions.new()
        fighter_actions.name="A07_AccionesBatalla"
        scene.add_child(fighter_actions)
        counters["a07_visual_actions"]=true
    else:
        counters["a07_visual_actions"]=false
    if int(counters["units"].get("m02_visible",0))>0:
        var m02_actions := M02Actions.new()
        m02_actions.name="M02_AccionesBatalla"
        scene.add_child(m02_actions)
        counters["m02_visual_actions"]=true
    else:
        counters["m02_visual_actions"]=false
    if int(counters["units"].get("m06_visible",0))>0:
        var m06_actions := M06Actions.new()
        m06_actions.name="M06_AccionesBatalla"
        scene.add_child(m06_actions)
        counters["m06_visual_actions"]=true
    else:
        counters["m06_visual_actions"]=false
    if int(counters["units"].get("patrol_visible",0))>0:
        var patrol_actions: Node=PatrolActions.new()
        patrol_actions.name="M01_AccionesBatalla"
        scene.add_child(patrol_actions)
        counters["m01_visual_actions"]=true
    else:
        counters["m01_visual_actions"]=false
    if int(counters["units"].get("m07_visible",0))>0:
        var landing_actions:=LandingActions.new()
        landing_actions.name="M07_AccionesBatalla"
        landing_actions.cell_span=CELL
        scene.add_child(landing_actions)
        counters["m07_visual_actions"]=true
    else:
        counters["m07_visual_actions"]=false
    counters["chunks"] = chunks.size()
    # A shared vertex palette reuses the existing ground mesh/material;
    # no extra render batches for 24x18 or 40x30 mobile boards.
    counters["terrain_blend_extra_batches"] = 0
    var studio_ridge_stats: Dictionary = scene.get_meta("studio_mountains_v18b",{})
    counters["biome_extra_batches"] = int(studio_ridge_stats.get("draw_batches",0)) + (
        1 if biome==Biomes.WINTER and counters["trees"]>0 else 0) + (
        1 if counters["biome_detail_tiles"]>0 else 0)
    counters["studio_forest_batches"] = int(scene.get_meta("studio_forest_batches",0))
    counters["terrain_blend_palette_samples"] = corner_cache.size()
    scene.set_meta("board_size",dims)
    scene.set_meta("viewer",viewer)
    scene.set_meta("visual_only",true)
    scene.set_meta("visual_biome",biome)
    scene.set_meta("public_cells",cells)
    scene.set_meta("render_stats",counters)
    scene.set_meta("selected_unit_id",selected_id)
    return scene
