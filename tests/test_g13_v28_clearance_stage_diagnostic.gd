extends SceneTree
# Diagnostic only, exact tactical factory prefix from blob 002cefd7689e3ba819bcb64ce6228e32bc8a163f.
# Preserve the legacy 25mm gate; compare historical AABBs to real projected
# visible vertices clipped to the mast's vertical slab. This conservative
# radial bound is NOT a collision/clearance certification for animations.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const G13AA = preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const G13TacticalV25 = preload("res://scripts/ui/G13TacticalSilhouetteV25.gd")
const G13ArmorV26 = preload("res://scripts/ui/G13TacticalArmorV26.gd")
const G13RadarV27 = preload("res://scripts/ui/G13ElevatedRadarV27.gd")
const G13DeckV28 = preload("res://scripts/ui/G13RadarDeckMountV28.gd")
const G13FoldV29 = preload("res://scripts/ui/G13FoldingRadarV29.gd")
const G13StowageV30 = preload("res://scripts/ui/G13RadarStowageV30.gd")
const G13GunMountV31 = preload("res://scripts/ui/G13GunMountFinishV31.gd")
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
var failures:=0

func _initialize()->void:
    call_deferred("_run")

func _legacy(turret:Node3D,radar:Node3D,visible_only:bool)->Dictionary:
    var best:float=100.0
    var culprit:=""
    var at:=0
    for yaw in range(0,360,5):
        var axis:Vector3=Basis(Vector3.UP,-deg_to_rad(float(yaw)))*(radar.position-turret.position)
        for child in turret.get_children():
            if not child is MeshInstance3D or (visible_only and not child.visible):
                continue
            var piece:=child as MeshInstance3D
            if piece.mesh==null:
                return {}
            var relative:Vector3=piece.transform.affine_inverse()*axis
            var gap:float
            if piece.mesh is CylinderMesh:
                var ring:=piece.mesh as CylinderMesh
                gap=Vector2(relative.x,relative.z).length()-maxf(ring.top_radius,ring.bottom_radius)
            else:
                var bounds:AABB=piece.mesh.get_aabb()
                var dx:float=relative.x-clampf(relative.x,bounds.position.x,bounds.end.x)
                var dz:float=relative.z-clampf(relative.z,bounds.position.z,bounds.end.z)
                gap=Vector2(dx,dz).length()
            gap-=G13DeckV28.PROFILE[0].y
            if gap<best:
                best=gap
                culprit=str(piece.name)
                at=yaw
    return {"clearance":best,"part":culprit,"yaw":at}

func _clip(points:Array[Vector3],limit:float,above:bool)->Array[Vector3]:
    var out:Array[Vector3]=[]
    if points.is_empty():
        return out
    var prev:Vector3=points[-1]
    var was_inside:bool=prev.y>=limit if above else prev.y<=limit
    for point in points:
        var inside:bool=point.y>=limit if above else point.y<=limit
        if inside!=was_inside:
            var t:float=(limit-prev.y)/(point.y-prev.y)
            out.append(prev.lerp(point,t))
        if inside:
            out.append(point)
        prev=point
        was_inside=inside
    return out

func _part_radius(mesh:Mesh,pose:Transform3D,low:float,high:float)->float:
    if mesh==null:
        return -1.0
    var largest:float=-1.0
    var faces:PackedVector3Array=mesh.get_faces()
    for i in range(0,faces.size(),3):
        if i+2>=faces.size():
            return -1.0
        var triangle:Array[Vector3]=[pose*faces[i],pose*faces[i+1],pose*faces[i+2]]
        var clipped:Array[Vector3]=_clip(_clip(triangle,low,true),high,false)
        for point in clipped:
            largest=maxf(largest,Vector2(point.x,point.z).length())
    return largest

func _vertex_bound(turret:Node3D,radar:Node3D,mast:MeshInstance3D)->Dictionary:
    var mast_bounds:AABB=mast.mesh.get_aabb()
    var low:float=radar.position.y+mast.position.y+mast_bounds.position.y-turret.position.y
    var high:float=radar.position.y+mast.position.y+mast_bounds.end.y-turret.position.y
    var largest:float=-1.0
    var culprit:=""
    var parts:=0
    for child in turret.get_children():
        if not child is GeometryInstance3D or not child.visible:
            continue
        var radius:float=-1.0
        if child is MeshInstance3D:
            radius=_part_radius(child.mesh,child.transform,low,high)
        elif child is MultiMeshInstance3D:
            var mm:MultiMesh=child.multimesh
            if mm==null:
                continue
            for index in range(mm.instance_count):
                radius=maxf(radius,_part_radius(mm.mesh,child.transform*mm.get_instance_transform(index),low,high))
        if radius>=0.0:
            parts+=1
        if radius>largest:
            largest=radius
            culprit=str(child.name)
    var axis:Vector3=radar.position-turret.position
    var distance:float=Vector2(axis.x,axis.z).length()
    return {"clearance_lower_bound":distance-largest-G13DeckV28.PROFILE[0].y,
        "part":culprit,"radial_extent":largest,"axis_distance":distance,
        "parts_with_vertical_overlap":parts,"low":low,"high":high}

# Exact horizontal radial envelope over each real mast loft interval.
# For a clipped triangle, radial norm + linearly interpolated radius is
# convex, so its maximum occurs at a clipped polygon vertex. This removes
# the previous assumption that every mast height has its widest radius.
# Only the neutral upright mast and direct visible rigid turret geometry
# are measured; gun pitch, folded radar and other hull contacts are not
# certified here. Witness is a real point, not an AABB corner.
func _profile_witness(mesh:Mesh,pose:Transform3D,rings:Array[Vector2])->Dictionary:
    var best:float=-1.0
    var result:Dictionary={}
    if mesh==null:
        return result
    var faces:PackedVector3Array=mesh.get_faces()
    for i in range(0,faces.size(),3):
        if i+2>=faces.size():
            return {}
        var triangle:Array[Vector3]=[pose*faces[i],pose*faces[i+1],pose*faces[i+2]]
        var ymin:float=minf(triangle[0].y,minf(triangle[1].y,triangle[2].y))
        var ymax:float=maxf(triangle[0].y,maxf(triangle[1].y,triangle[2].y))
        for ring in range(rings.size()-1):
            var lower:Vector2=rings[ring]
            var upper:Vector2=rings[ring+1]
            if ymin>upper.x or ymax<lower.x:
                continue
            var clipped:Array[Vector3]=_clip(_clip(triangle,lower.x,true),upper.x,false)
            for point in clipped:
                var radius:float=lerpf(lower.y,upper.y,clampf((point.y-lower.x)/(upper.x-lower.x),0.0,1.0))
                var radial:float=Vector2(point.x,point.z).length()
                var extent:float=radial+radius
                if extent>best:
                    best=extent
                    result={"sum":extent,"radial":radial,"mast_radius":radius,
                        "vertex":[point.x,point.y,point.z],"ring_interval":ring}
    return result

func _profile_bound(turret:Node3D,radar:Node3D,mast:MeshInstance3D)->Dictionary:
    # Read the radii from the actual rendered ArrayMesh, never from a
    # presumed profile. No mutation of any resource or transform.
    if not mast.mesh is ArrayMesh or not mast.scale.is_equal_approx(Vector3.ONE) or not mast.rotation.is_zero_approx():
        return {}
    var rings_by_y:Dictionary={}
    for point in mast.mesh.get_faces():
        var y:float=point.y
        var radius:float=Vector2(point.x,point.z).length()
        rings_by_y[y]=maxf(float(rings_by_y.get(y,0.0)),radius)
    var keys:Array=rings_by_y.keys()
    keys.sort()
    var rings:Array[Vector2]=[]
    var y_offset:float=radar.position.y+mast.position.y-turret.position.y
    for y in keys:
        rings.append(Vector2(float(y)+y_offset,float(rings_by_y[y])))
    if rings.size()!=4:
        return {}
    var best:Dictionary={}
    var parts:=0
    for child in turret.get_children():
        if not child is GeometryInstance3D or not child.visible:
            continue
        var witnesses:Array[Dictionary]=[]
        if child is MeshInstance3D:
            witnesses.append(_profile_witness(child.mesh,child.transform,rings))
        elif child is MultiMeshInstance3D:
            var mm:MultiMesh=child.multimesh
            if mm==null:
                continue
            for index in range(mm.instance_count):
                var w:Dictionary=_profile_witness(mm.mesh,child.transform*mm.get_instance_transform(index),rings)
                if not w.is_empty():
                    w["instance"]=index
                witnesses.append(w)
        var found:bool=false
        for w in witnesses:
            if w.is_empty():
                continue
            found=true
            if best.is_empty() or float(w["sum"])>float(best["sum"]):
                best=w
                best["part"]=str(child.name)
        if found:
            parts+=1
    if best.is_empty():
        return {}
    var axis:Vector3=radar.position-turret.position
    var distance:float=Vector2(axis.x,axis.z).length()
    best["clearance_lower_bound"]=distance-float(best["sum"])
    best["axis_distance"]=distance
    best["parts"]=parts
    best["required_clearance"]=G13DeckV28.MIN_TURRET_CLEARANCE
    best["additional_axis_distance_needed"]=maxf(0.0,G13DeckV28.MIN_TURRET_CLEARANCE-float(best["clearance_lower_bound"]))
    return best

func _measure(model:Node3D)->Dictionary:
    var turret:=model.find_child(G13AA.TURRET,true,false) as Node3D
    var radar:=model.find_child(G13AA.RADAR,true,false) as Node3D
    var mast:=model.find_child(G13DeckV28.MAST,true,false) as MeshInstance3D
    if turret==null or radar==null or mast==null or mast.mesh==null or radar.get_parent()!=turret.get_parent():
        return {}
    return {"all_aabb":_legacy(turret,radar,false),"visible_aabb":_legacy(turret,radar,true),
        "visible_vertices":_vertex_bound(turret,radar,mast),
        "profile_bound":_profile_bound(turret,radar,mast)}

func _record(model:Node3D,stage:String,rows:Array[Dictionary])->void:
    var data:=_measure(model)
    if data.is_empty():
        return
    data["stage"]=stage
    rows.append(data)

func _trace()->Dictionary:
    var model:=Node3D.new()
    model.name="Modelo3D_aa_mobile"
    var paint:Color=Models.faction_paint_color(0)
    if not G13AA.build(model,paint,false):
        model.free()
        return {}
    var rows:Array[Dictionary]=[]
    if not G13TacticalV25.apply(model):
        push_error("G13 V28 trace stage failed: G13TacticalV25")
        model.free()
        return {}

    if not G13ArmorV26.apply(model):
        push_error("G13 V28 trace stage failed: G13ArmorV26")
        model.free()
        return {}

    if not G13RadarV27.apply(model):
        push_error("G13 V28 trace stage failed: G13RadarV27")
        model.free()
        return {}

    if not G13DeckV28.apply(model):
        push_error("G13 V28 trace stage failed: G13DeckV28")
        model.free()
        return {}
    _record(model,"G13DeckV28",rows)
    if not G13FoldV29.install(model):
        push_error("G13 V28 trace stage failed: G13FoldV29")
        model.free()
        return {}
    _record(model,"G13FoldV29",rows)
    if not G13StowageV30.apply(model):
        push_error("G13 V28 trace stage failed: G13StowageV30")
        model.free()
        return {}
    _record(model,"G13StowageV30",rows)
    if not G13GunMountV31.apply(model):
        push_error("G13 V28 trace stage failed: G13GunMountV31")
        model.free()
        return {}
    _record(model,"G13GunMountV31",rows)
    if not G13FactionV32.apply(model):
        push_error("G13 V28 trace stage failed: G13FactionV32")
        model.free()
        return {}
    _record(model,"G13FactionV32",rows)
    if not G13ChassisV33.apply(model):
        push_error("G13 V28 trace stage failed: G13ChassisV33")
        model.free()
        return {}
    _record(model,"G13ChassisV33",rows)
    if not G13ClosureV34.apply(model):
        push_error("G13 V28 trace stage failed: G13ClosureV34")
        model.free()
        return {}
    _record(model,"G13ClosureV34",rows)
    if not G13RearV35.apply(model):
        push_error("G13 V28 trace stage failed: G13RearV35")
        model.free()
        return {}
    _record(model,"G13RearV35",rows)
    if not G13ProportionsV36.apply(model):
        push_error("G13 V28 trace stage failed: G13ProportionsV36")
        model.free()
        return {}
    _record(model,"G13ProportionsV36",rows)
    if not G13RoofRadarV37.apply(model):
        push_error("G13 V28 trace stage failed: G13RoofRadarV37")
        model.free()
        return {}
    _record(model,"G13RoofRadarV37",rows)
    if not G13JoineryV38.apply(model):
        push_error("G13 V28 trace stage failed: G13JoineryV38")
        model.free()
        return {}
    _record(model,"G13JoineryV38",rows)
    if not G13UndersealV39.apply(model):
        push_error("G13 V28 trace stage failed: G13UndersealV39")
        model.free()
        return {}
    _record(model,"G13UndersealV39",rows)
    if not G13SilhouetteV40.apply(model):
        push_error("G13 V28 trace stage failed: G13SilhouetteV40")
        model.free()
        return {}
    _record(model,"G13SilhouetteV40",rows)
    if not G13ContourV41.apply(model):
        push_error("G13 V28 trace stage failed: G13ContourV41")
        model.free()
        return {}
    _record(model,"G13ContourV41",rows)
    if not G13ArcEndsV42.apply(model):
        push_error("G13 V28 trace stage failed: G13ArcEndsV42")
        model.free()
        return {}
    _record(model,"G13ArcEndsV42",rows)
    if not G13ExteriorV44.apply(model):
        push_error("G13 V28 trace stage failed: G13ExteriorV44")
        model.free()
        return {}
    _record(model,"G13ExteriorV44",rows)
    if not G13CabV45.apply(model):
        push_error("G13 V28 trace stage failed: G13CabV45")
        model.free()
        return {}
    _record(model,"G13CabV45",rows)
    if not G13WheelV46.apply(model):
        push_error("G13 V28 trace stage failed: G13WheelV46")
        model.free()
        return {}
    _record(model,"G13WheelV46",rows)
    if not G13SurfaceV47.apply(model):
        push_error("G13 V28 trace stage failed: G13SurfaceV47")
        model.free()
        return {}
    _record(model,"G13SurfaceV47",rows)
    if not G13SculptV48.apply(model):
        push_error("G13 V28 trace stage failed: G13SculptV48")
        model.free()
        return {}
    _record(model,"G13SculptV48",rows)
    if not G13SeamsV49.apply(model):
        push_error("G13 V28 trace stage failed: G13SeamsV49")
        model.free()
        return {}
    _record(model,"G13SeamsV49",rows)
    if not G13GlazingV50.apply(model):
        push_error("G13 V28 trace stage failed: G13GlazingV50")
        model.free()
        return {}
    _record(model,"G13GlazingV50",rows)
    if not G13RoofV51.apply(model):
        push_error("G13 V28 trace stage failed: G13RoofV51")
        model.free()
        return {}
    _record(model,"G13RoofV51",rows)
    if not G13RoofRailsV52.apply(model):
        push_error("G13 V28 trace stage failed: G13RoofRailsV52")
        model.free()
        return {}
    _record(model,"G13RoofRailsV52",rows)
    if not G13RealismV53.apply(model):
        push_error("G13 V28 trace stage failed: G13RealismV53")
        model.free()
        return {}
    _record(model,"G13RealismV53",rows)
    if not G13VisibleV57.apply(model):
        push_error("G13 V28 trace stage failed: G13VisibleV57")
        model.free()
        return {}
    _record(model,"G13VisibleV57",rows)
    if not G13VisibleV58.apply(model):
        push_error("G13 V28 trace stage failed: G13VisibleV58")
        model.free()
        return {}
    _record(model,"G13VisibleV58",rows)
    if not G13PremiumV59.apply(model):
        push_error("G13 V28 trace stage failed: G13PremiumV59")
        model.free()
        return {}
    _record(model,"G13PremiumV59",rows)
    if not G13TreadV60.apply(model):
        push_error("G13 V28 trace stage failed: G13TreadV60")
        model.free()
        return {}
    _record(model,"G13TreadV60",rows)
    if not G13WheelArmorV61.apply(model):
        push_error("G13 V28 trace stage failed: G13WheelArmorV61")
        model.free()
        return {}
    _record(model,"G13WheelArmorV61",rows)
    if not G13GlassV62.apply(model):
        push_error("G13 V28 trace stage failed: G13GlassV62")
        model.free()
        return {}
    _record(model,"G13GlassV62",rows)
    if not G13FactionV63.apply(model):
        push_error("G13 V28 trace stage failed: G13FactionV63")
        model.free()
        return {}
    _record(model,"G13FactionV63",rows)
    if not G13EdgesV64.apply(model):
        push_error("G13 V28 trace stage failed: G13EdgesV64")
        model.free()
        return {}
    _record(model,"G13EdgesV64",rows)
    if not G13RingV65.apply(model):
        push_error("G13 V28 trace stage failed: G13RingV65")
        model.free()
        return {}
    _record(model,"G13RingV65",rows)
    if not G13MountV66.apply(model):
        push_error("G13 V28 trace stage failed: G13MountV66")
        model.free()
        return {}
    _record(model,"G13MountV66",rows)
    if not G13FeedV67.apply(model):
        push_error("G13 V28 trace stage failed: G13FeedV67")
        model.free()
        return {}
    _record(model,"G13FeedV67",rows)
    if not G13EjectorV68.apply(model):
        push_error("G13 V28 trace stage failed: G13EjectorV68")
        model.free()
        return {}
    _record(model,"G13EjectorV68",rows)
    if not G13MuzzleV69.apply(model):
        push_error("G13 V28 trace stage failed: G13MuzzleV69")
        model.free()
        return {}
    _record(model,"G13MuzzleV69",rows)
    var final:=_measure(model)
    model.free()
    return {"rows":rows,"final":final}

func _check(ok:bool,why:String)->void:
    if not ok:
        failures+=1
        push_error("G13 clearance diagnostic: "+why)

func _run()->void:
    var trace:=_trace()
    _check(not trace.is_empty(),"exact mobile prefix completed")
    if trace.is_empty():
        quit(1)
        return
    var first_legacy:=""
    var previous:Dictionary={}
    for row:Dictionary in trace["rows"]:
        var legacy:Dictionary=row["all_aabb"]
        var bound:Dictionary=row["visible_vertices"]
        var profile:Dictionary=row["profile_bound"]
        _check(not legacy.is_empty() and not bound.is_empty() and not profile.is_empty(),"complete measurement "+str(row["stage"]))
        if not profile.is_empty():
            _check(float(profile["clearance_lower_bound"])+0.00001>=float(bound["clearance_lower_bound"]),"profile bound cannot be worse than global radius")
        if legacy.is_empty() or bound.is_empty():
            continue
        if row["stage"]=="G13DeckV28":
            _check(float(legacy["clearance"])>G13DeckV28.MIN_TURRET_CLEARANCE,
                "original V28 25mm criterion still holds")
        if first_legacy.is_empty() and float(legacy["clearance"])<=G13DeckV28.MIN_TURRET_CLEARANCE:
            first_legacy=str(row["stage"])
        var signature:Dictionary={"all":legacy,"visible":row["visible_aabb"],"vertices":bound,"profile":profile}
        if signature!=previous:
            print("G13_CLEARANCE_STAGE "+JSON.stringify(row))
        previous=signature
    var matched:=0
    var final:Dictionary=trace["final"]
    for faction in range(8):
        var actual:=Models.build("aa_mobile",faction,true,8)
        _check(actual!=null,"actual mobile faction exists")
        if actual==null:
            continue
        var data:=_measure(actual)
        var same:bool=not data.is_empty() and data==final
        _check(same,"final traced static geometry matches factory faction "+str(faction))
        if same:
            matched+=1
        print("G13_CLEARANCE_FINAL "+JSON.stringify({"faction":faction,"first_legacy_violation":first_legacy,
            "same_as_trace":same,"metrics":data}))
        actual.free()
    _check(matched==8 and not first_legacy.is_empty(),"eight exact factory comparisons and first violation located")
    if failures==0:
        print("PASS G13 V28 exact profile diagnostic: real loft intervals, visible rigid meshes, eight factory witnesses")
        print("PASS G13 V28 stage clearance diagnostic: original 25mm gate and eight final factory comparisons; no animated collision certification")
    quit(1 if failures>0 else 0)
