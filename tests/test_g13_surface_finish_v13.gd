extends SceneTree

# G13 V13: inspect real surfaces and mid-body plate clearance on all
# 8 faction hero models while preserving Android LOD8 and V12 cannon rig.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Finish = preload("res://scripts/ui/G13SurfaceFinishV13.gd")
const V12 = preload("res://scripts/ui/G13MechanicalFinishV12.gd")
const BaseG13 = preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const V2 = preload("res://scripts/ui/G13DetailV2.gd")
const V6 = preload("res://scripts/ui/G13UndercarriageV6.gd")
const V8 = preload("res://scripts/ui/G13SurfaceFinishV8.gd")
const V10 = preload("res://scripts/ui/G13SilhouetteV10.gd")
const RoofV11 = preload("res://scripts/ui/G13CabRearFinishV11.gd")
const BodyV11 = preload("res://scripts/ui/G13BodyFinishV11.gd")
const V55 = preload("res://scripts/ui/G13ExteriorMicrofinishV55.gd")
const V59 = preload("res://scripts/ui/G13PremiumSurfaceV59.gd")
const V61 = preload("res://scripts/ui/G13ProductionWheelArmorV61.gd")
var errors: int = 0

func check(ok: bool, why: String) -> void:
    if not ok:
        errors += 1
        push_error("G13 V13: " + why)

func _initialize() -> void:
    call_deferred("_run")

# Real historical prefix, so V13's original equal enamel and shared map
# contracts remain strict without requiring later finishes to be identical.
func _historical_v13(faction:int)->Node3D:
    var model:=Node3D.new()
    model.name="Modelo3D_aa_mobile"
    var paint:Color=Models.faction_paint_color(faction)
    if not (BaseG13.build(model,paint,true) and V2.apply(model,paint) and
            V6.install(model) and V8.apply(model,paint) and V10.apply(model) and
            RoofV11.install(model) and BodyV11.apply(model) and V12.install(model) and
            Finish.apply(model)):
        model.free()
        return null
    return model

func _check_texture_lineage(hero:Node3D)->void:
    var data:Dictionary=hero.get_meta(V61.SAVED,{})
    var before:Dictionary=data.get("before_materials",{})
    var after:Dictionary=data.get("after_materials",{})
    var shared:int=0
    for name in V61.ARMOR:
        var original:=before.get(name) as StandardMaterial3D
        var finish:=after.get(name) as StandardMaterial3D
        if original==null or finish==null:
            continue
        check(not is_same(original,finish),"V61 retains independent scalar material")
        for property in ["albedo_texture","normal_texture","roughness_texture","metallic_texture"]:
            check(is_same(original.get(property),finish.get(property)),
                "V61 shares unchanged texture resource: "+str(name)+"/"+property)
        check(finish.albedo_color.is_equal_approx(original.albedo_color),
            "V61 preserves original armor albedo")
        if original.roughness_texture!=null:
            shared+=1
    check(shared>0,"real textured armor resources verified")
    var micro:Dictionary=hero.get_meta(V55.SAVED,{}).get("finished",{})
    var engine:=hero.find_child("G13_EngineCover",true,false) as MeshInstance3D
    var source:=before.get("G13_EngineCover") as StandardMaterial3D
    var live:=after.get("G13_EngineCover") as StandardMaterial3D
    check(engine!=null and source!=null and live!=null and
        is_same(source,micro.get("G13_EngineCover")) and
        is_same(engine.material_override,live),
        "actual V55 to V61 engine material provenance")

func _run() -> void:
    var enamel_colors: Dictionary = {}
    var historical_colors: Dictionary = {}
    var historical_noise: Texture2D
    var noise_texture: Texture2D
    for faction in range(8):
        var historical:=_historical_v13(faction)
        check(historical!=null,"actual historical V13 factory prefix")
        if historical!=null:
            var historic_engine:=historical.find_child("G13_EngineCover",true,false) as MeshInstance3D
            var historic_top:=historical.find_child("G13_V2_RoofFaction",true,false) as MeshInstance3D
            var historic_side:=historical.find_child("G13_SideEnamel_1",true,false) as MeshInstance3D
            check(historic_engine!=null and historic_top!=null and historic_side!=null,
                "historical engine and both enamel surfaces exist")
            if historic_engine!=null and historic_top!=null and historic_side!=null:
                var engine_material:=historic_engine.material_override as StandardMaterial3D
                var top_material:=historic_top.material_override as StandardMaterial3D
                var side_material:=historic_side.material_override as StandardMaterial3D
                check(engine_material!=null and top_material!=null and side_material!=null,
                    "historical PBR materials exist")
                if engine_material!=null and top_material!=null and side_material!=null:
                    check(engine_material.roughness_texture!=null,"historical V13 wear map exists")
                    if historical_noise==null:
                        historical_noise=engine_material.roughness_texture
                    else:
                        check(is_same(historical_noise,engine_material.roughness_texture),
                            "V13 historical one shared roughness texture avoids duplicating allocations")
                    check(top_material.albedo_color.is_equal_approx(side_material.albedo_color),
                        "V13 retains original faction enamel across roof and flank")
                    historical_colors[side_material.albedo_color.to_html()]=true
            historical.free()
        var hero := Models.build("aa_mobile", faction, true, 13)
        check(hero != null, "hero exists faction %d" % faction)
        if hero == null:
            continue
        _check_texture_lineage(hero)
        check(bool(hero.get_meta(V12.FLAG, false)) and
            bool(hero.get_meta(Finish.FLAG, false)),
            "V12 guns and V13 PBR detailing apply")
        check(int(hero.get_meta("tarvoka_g13_v13_pbr_coats", -1)) == 17,
            "17 existing surfaces received non-destructive coats")
        check(bool(hero.get_meta("tarvoka_g13_v13_visual_only", false)),
            "new finish is explicitly art-only")
        var bolts := hero.find_child(Finish.FASTENERS, true, false) as MultiMeshInstance3D
        check(bolts != null and bolts.multimesh != null and
            bolts.multimesh.instance_count == 8,
            "eight side panel fasteners are one GPU instance batch")
        for side in [-1, 1]:
            var panel := hero.find_child(Finish.SIDE_PLATE % side,
                true, false) as MeshInstance3D
            check(panel != null and panel.mesh is ArrayMesh,
                "beveled physical side plate exists %d" % side)
            if panel != null and panel.mesh is ArrayMesh:
                var bounds: AABB = panel.mesh.get_aabb()
                check(bounds.size.z < 0.80 and
                    bounds.position.y > 0.74 and
                    absf(bounds.position.x) <= 0.717,
                    "side panel stays between fenders, above wheels")
                var mat := panel.material_override as StandardMaterial3D
                check(mat != null and mat.metallic > 0.30 and mat.roughness > 0.60,
                    "physical side panel has authored PBR")
            for i in range(3):
                var vent := hero.find_child(Finish.SLOTS % [side, i],
                    true, false) as MeshInstance3D
                check(vent != null and vent.mesh is BoxMesh,
                    "vent slot %d / %d has real 3D geometry" % [side, i])
        var engine := hero.find_child("G13_EngineCover", true, false) as MeshInstance3D
        check(engine != null, "existing engine top remains")
        if engine != null:
            var mat := engine.material_override as StandardMaterial3D
            check(mat != null and mat.roughness_texture != null,
                "original box UVs hold subtle deterministic wear map")
            if mat != null:
                if noise_texture == null:
                    noise_texture = mat.roughness_texture
                else:
                    check(mat.roughness_texture == noise_texture,
                        "one shared roughness texture avoids duplicating allocations")
        var roof_paint := hero.find_child("G13_V2_RoofFaction",
            true, false) as MeshInstance3D
        var paint := hero.find_child("G13_SideEnamel_1", true, false) as MeshInstance3D
        if paint != null:
            var enamel := paint.material_override as StandardMaterial3D
            if enamel != null:
                enamel_colors[enamel.albedo_color.to_html()] = true
        # The later approved V59 selectively boosts side enamel, not the
        # historical roof. Require its actual archived pre/post material and
        # the exact authored hue-preserving transformation.
        check(roof_paint!=null and paint!=null and bool(hero.get_meta(V59.FLAG,false)),
            "current roof and V59 faction flank exist")
        if paint!=null:
            var lineage:Dictionary=hero.get_meta(V59.KEY,{})
            var before:Dictionary=lineage.get("before_materials",{})
            var after:Dictionary=lineage.get("after_materials",{})
            var source:=before.get("G13_SideEnamel_1") as StandardMaterial3D
            var live:=after.get("G13_SideEnamel_1") as StandardMaterial3D
            check(source!=null and live!=null and is_same(paint.material_override,live),
                "actual selective V59 enamel resource provenance")
            if source!=null and live!=null:
                var c:Color=source.albedo_color
                var expected:=Color.from_hsv(c.h,minf(1.0,c.s*1.15),minf(1.0,c.v*1.10),c.a)
                check(live.albedo_color.is_equal_approx(expected),
                    "current flank retains exact V59 hue-preserving enamel")
        var count: int = Models.inspect_meshes(hero)
        check(not Finish.apply(hero), "reapplying V13 cannot create duplicates")
        check(Models.inspect_meshes(hero) == count, "idempotent geometry")
        for mode in ["move", "scan", "attack_ground", "attack_air"]:
            check(Models.pose_model("aa_mobile", hero, mode, 0.42),
                "G13 dual-domain pose continues: " + mode)
        Models.restore_model_pose("aa_mobile", hero)
        check(Models.inspect_meshes(hero) == count,
            "no meshes appear during shots or reset")
        hero.free()
        var mobile := Models.build("aa_mobile", faction, true, 8)
        check(mobile != null and not bool(mobile.get_meta(Finish.FLAG, false)),
            "Android LOD8 never installs V13")
        if mobile != null:
            check(mobile.find_child(Finish.SIDE_PLATE % 1, true, false) == null,
                "mobile mesh count has no V13 side armor")
            mobile.free()
    check(historical_colors.size()==8,"eight distinct historical V13 enamel colors")
    check(enamel_colors.size() == 8,
        "eight distinct faction colors remain")
    if errors > 0:
        quit(1)
        return
    print("PASS G13 V13/V61 texture lineage: eight historical enamel pairs, eight shared current engine maps, original V59 color transformation")
    print("PASS G13 V13: original faction enamel preserved, 17 PBR coats, physical chamfered mid-body plates, six vents, eight batched fasteners, 8 factions, both attacks and isolated Android LOD8")
    quit(0)
