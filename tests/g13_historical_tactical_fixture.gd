extends RefCounted

# Exact native tactical prefix independently traced in #1384; no production edits.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Base=preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const V25=preload("res://scripts/ui/G13TacticalSilhouetteV25.gd")
const V26=preload("res://scripts/ui/G13TacticalArmorV26.gd")
const V27=preload("res://scripts/ui/G13ElevatedRadarV27.gd")
const V28=preload("res://scripts/ui/G13RadarDeckMountV28.gd")
const V59=preload("res://scripts/ui/G13PremiumSurfaceV59.gd")
const V69=preload("res://scripts/ui/G13MuzzleMountFinishV69.gd")

static func build(faction:int,with_deck:bool=false)->Node3D:
    var model:=Node3D.new()
    model.name="Modelo3D_aa_mobile"
    if not Base.build(model,Models.faction_paint_color(faction),false) or (
        not V25.apply(model)) or not V26.apply(model) or not V27.apply(model):
        model.free()
        return null
    if with_deck and not V28.apply(model):
        model.free()
        return null
    return model

# Independently audit actual factory resources, without changing their geometry.
static func current_contract(faction:int)->bool:
    var model:=Models.build("aa_mobile",faction,true,8)
    if model==null:
        return false
    var ok:bool=bool(model.get_meta(V25.FLAG,false)) and (
        bool(model.get_meta(V26.FLAG,false))) and bool(model.get_meta(V27.FLAG,false)) and (
        bool(model.get_meta(V59.FLAG,false))) and bool(model.get_meta(V69.FLAG,false))
    var saved:Dictionary=model.get_meta(V26.SOURCES,{})
    var prior:Dictionary=saved.get("old",{})
    var sculpt:Dictionary=saved.get("new",{})
    for spec in V26._shape_spec():
        var name:String=spec["name"]
        var box:=prior.get(name) as BoxMesh
        var mesh:=sculpt.get(name) as ArrayMesh
        var actual:=model.find_child(name,true,false) as MeshInstance3D
        ok=ok and box!=null and mesh!=null and actual!=null
        if box!=null and mesh!=null and actual!=null:
            ok=ok and box.size.is_equal_approx(spec["size"]) and (
                mesh.get_faces().size()==144) and actual.mesh!=null
    var enamel_state:Dictionary=model.get_meta(V59.KEY,{})
    var old_coats:Dictionary=enamel_state.get("before_materials",{})
    var coats:Dictionary=enamel_state.get("after_materials",{})
    for side in [-1,1]:
        var name:String="G13_SideEnamel_%d" % side
        var stripe:=model.find_child(name,true,false) as MeshInstance3D
        var source:=old_coats.get(name) as StandardMaterial3D
        var active:=coats.get(name) as StandardMaterial3D
        ok=ok and stripe!=null and source!=null and active!=null
        if stripe!=null and source!=null and active!=null:
            ok=ok and source.albedo_color.is_equal_approx(
                Models.faction_paint_color(faction).darkened(0.10)) and (
                active.albedo_color.is_equal_approx(V59._color_boost(source.albedo_color))) and (
                stripe.material_override==active)
    var geometry:Dictionary=model.get_meta(V69.SAVED,{})
    var before_meshes:Dictionary=geometry.get("before_meshes",{})
    var after_meshes:Dictionary=geometry.get("after_meshes",{})
    for side in [-1,1]:
        for prefix in ["G13_Autocannon_","G13_RealMuzzle_"]:
            var name:String=prefix+str(side)
            var part:=model.find_child(name,true,false) as MeshInstance3D
            var cylinder:=before_meshes.get(name) as CylinderMesh
            var expected:Mesh=after_meshes.get(name) as Mesh
            ok=ok and part!=null and cylinder!=null and expected!=null
            if part!=null and cylinder!=null and expected!=null:
                var barrel:bool=prefix=="G13_Autocannon_"
                var radius:float=V25.ENLARGED_BARREL_RADIUS if barrel else V25.ENLARGED_MUZZLE_RADIUS
                var triangles:int=28*V69.ANDROID_SECTORS if barrel else 32*V69.ANDROID_SECTORS+8
                ok=ok and is_equal_approx(cylinder.top_radius,radius) and (
                    part.mesh==expected) and expected is ArrayMesh and (
                    expected.get_faces().size()==triangles*3)
    model.free()
    return ok

static func historical_hero_barrel(model:Node3D)->CylinderMesh:
    var state:Dictionary=model.get_meta(V69.SAVED,{})
    var before:Dictionary=state.get("before_meshes",{})
    return before.get("G13_Autocannon_-1") as CylinderMesh
