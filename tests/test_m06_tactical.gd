extends SceneTree
const Art = preload("res://scripts/ui/M06SubmarineV1.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
var failures: int=0

func _initialize() -> void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("M06 TACTICAL: "+label)

func unit(id: String,cell: Vector2i,hp: int,faction: int=0) -> Dictionary:
    return {"id":id,"role":"submarine","domain":"naval","target_domains":["naval"],"pos":cell,"hp":hp,"faction":faction}

func _run() -> void:
    check(Models.ROLES[24]=="missile_boat" and Models.ROLES[25]=="submarine","preserve existing role index")
    for lod in [6,8,13]:
        var a:=Models.build("submarine",0,true,lod)
        var b:=Models.build("submarine",0,true,lod)
        var c:=Models.build("submarine",7,true,lod)
        check(Art.has_model(a) and Art.has_model(b) and Art.has_model(c),"real factory models")
        if Art.has_model(a) and Art.has_model(b) and Art.has_model(c):
            var mat_a: StandardMaterial3D=a.get_node("Body/Hull").material_override
            var mat_b: StandardMaterial3D=b.get_node("Body/Hull").material_override
            var mat_c: StandardMaterial3D=c.get_node("Body/Hull").material_override
            var original:=mat_b.albedo_color
            check(mat_a!=mat_b,"instance materials")
            check(Models.apply_faction_palette(a,7)==1,"shared repaint")
            check(mat_a.albedo_color==mat_c.albedo_color and mat_b.albedo_color==original,"repaint isolation")
            check(Models.apply_faction_palette(a,99)==0 and int(a.get_meta("m06_faction"))==7,"invalid repaint rejected")
            check(Models.pose_model("submarine",a,"attack_naval",0.5),"attack alias")
            check(Models.pose_model("submarine",a,"hit_explosive",0.5),"impact alias")
            Models.restore_model_pose("submarine",a)
            check(int(a.get_meta("m06_damage"))==0,"restored damage")
        for model in [a,b,c]:
            if is_instance_valid(model):
                model.free()
    var cells: Dictionary={}
    for x in range(14):
        for y in range(2):
            cells[Vector2i(x,y)]={"kind":"water","seen":true,"visible":true}
    cells[Vector2i(13,1)]={"kind":"water","seen":true,"visible":false}
    var fleet: Array=[]
    for i in range(10):
        fleet.append(unit("sub%d"%i,Vector2i(i,0),12 if i==0 else (8 if i==1 else (5 if i==2 else 2))))
    fleet.append(unit("hidden",Vector2i(13,1),12,1))
    fleet.append(unit("dead",Vector2i(12,1),0,1))
    var scene:=Node3D.new()
    root.add_child(scene)
    var state: Dictionary={"units":fleet}
    var snapshot: Dictionary=state.duplicate(true)
    var counters:=Terrain._make_units(scene,state,cells,"sub0",0)
    check(counters.get("m06_visible")==10 and counters.get("m06_lod8")==8,"ten actual models, bounded detailed slots")
    for i in range(10):
        var model:=scene.get_node_or_null("Unidad3D_sub%d"%i) as Node3D
        check(Art.has_model(model),"real tactical model %d"%i)
        if Art.has_model(model):
            check(int(model.get_meta("m06_lod"))==(8 if i<8 else 6),"bounded LOD")
            check(int(model.get_meta("m06_damage"))==mini(i,3),"living stage")
            check(model.scale.is_equal_approx(Vector3.ONE*0.39),"cell-safe scale")
            check(model.get_meta("cell")==Vector2i(i,0),"canonical cell")
            check(bool(model.get_meta("selected"))==(i==0),"selection metadata")
            var fx:=model.get_node("WaterFX") as Node3D
            var water_y: float=fx.to_global(Vector3(0,Art.WATER_Y,0)).y
            check(absf(water_y-(Terrain.WATER_LEVEL+0.02))<0.001,"surface effect alignment")
    check(scene.get_node_or_null("Unidad3D_hidden")==null and scene.get_node_or_null("Unidad3D_dead")==null,"no hidden/dead allocation")
    check(state==snapshot,"no state mutation")
    scene.free()
    if failures==0:
        print("PASS M06 TACTICAL")
    quit(0 if failures==0 else 1)
