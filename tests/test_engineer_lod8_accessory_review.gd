extends "res://tests/test_engineer_v17_outer_armor.gd"

const Review=preload("res://scripts/ui/InfantryEngineerLod8AccessoryReview.gd")
const Battle=preload("res://scripts/ui/BattleTerrain3D.gd")
const REVIEW_OUT: String="res://build/qa/engineer-lod8-accessory"
var records: Array[Dictionary]=[]
var captures: Array[Dictionary]=[]

func _visible_snapshot(model: Node3D)->Dictionary:
    var rows: Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        rows[str(model.get_path_to(part))]={"part":part,"mesh":part.mesh,
            "transform":part.transform,"material":part.get_active_material(0),
            "faces":int(part.mesh.get_faces().size()/3)}
    return rows

func _triangles(rows: Dictionary)->int:
    var sum: int=0
    for row in rows.values():
        sum+=int(row["faces"])
    return sum

# Built-in SphereMesh has degenerate pole faces; ignore only zero-area
# triangles and require every remaining geometric edge exactly twice.
func _closed_sphere(mesh: Mesh)->bool:
    var faces: PackedVector3Array=mesh.get_faces()
    var edges: Dictionary={}
    var volume: float=0.0
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        if (b-a).cross(c-a).length_squared()<1e-16:
            continue
        var keys: Array[String]=[_key(a),_key(b),_key(c)]
        if keys[0]==keys[1] or keys[1]==keys[2] or keys[2]==keys[0]:
            continue
        volume-=a.dot(b.cross(c))/6.0
        for j in range(3):
            var edge: Array[String]=[keys[j],keys[(j+1)%3]]
            edge.sort()
            var key: String=edge[0]+"|"+edge[1]
            edges[key]=int(edges.get(key,0))+1
    if volume<=0.0 or edges.is_empty():
        return false
    for count in edges.values():
        if int(count)!=2:
            return false
    return true

func _rects(plan: Dictionary,camera: Camera3D)->Array[Dictionary]:
    var result: Array[Dictionary]=[]
    for label in Review.PARTS:
        var entry: Dictionary=plan[label]
        var part: MeshInstance3D=entry["part"] as MeshInstance3D
        var low:=Vector2(INF,INF)
        var high:=Vector2(-INF,-INF)
        for key in ["before","after"]:
            var mesh: Mesh=entry[key] as Mesh
            for i in range(8):
                var p: Vector2=camera.unproject_position(part.global_transform*mesh.get_aabb().get_endpoint(i))
                low=low.min(p)
                high=high.max(p)
        result.append({"part":label,"rect":[low.x,low.y,high.x,high.y]})
    return result

func _photo(view: SubViewport,label: String)->Image:
    await process_frame
    await process_frame
    var image: Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"real candidate frame "+label)
    if image!=null and not image.is_empty():
        check(image.save_png(REVIEW_OUT+"/"+label+".png")==OK,"write "+label)
        photos+=1
    return image

# Exercise the actual playable map factory and its existing fog/LOD cap.
# No gameplay state, faction mapping or detailed-unit budget may change.
func _battle_factory()->void:
    preload("res://tests/reduced_models.gd").units()
    var parent:=Node3D.new()
    root.add_child(parent)
    var units: Array[Dictionary]=[]
    var cells: Dictionary={}
    for i in range(9):
        var cell:=Vector2i(i,0)
        units.append({"id":"g05_%d"%i,"role":"engineer","faction":0,"hp":10,"pos":cell})
        cells[cell]={"kind":"plain","visible":true,"seen":true,"details":true}
    var hidden_cell:=Vector2i(0,1)
    cells[hidden_cell]={"kind":"plain","visible":false,"seen":true,"details":false}
    units.append({"id":"hidden","role":"engineer","faction":1,"hp":10,"pos":hidden_cell})
    var dead_cell:=Vector2i(1,1)
    cells[dead_cell]={"kind":"plain","visible":true,"seen":true,"details":true}
    units.append({"id":"dead","role":"engineer","faction":1,"hp":0,"pos":dead_cell})
    var state: Dictionary={"units":units,"visual_factions":{"0":"legion_ambar","1":"pacto_escarlata"}}
    var saved: Dictionary=state.duplicate(true)
    var saved_cells: Dictionary=cells.duplicate(true)
    var report: Dictionary=Battle._make_units(parent,state,cells,"g05_0",0)
    check(state==saved and cells==saved_cells,"real map render is read-only")
    check(int(report.get("visible",-1))==9 and int(report.get("detailed",-1))==Battle.MAX_DETAILED_UNITS and int(report.get("hidden_enemies",-1))==1,"existing fog and detailed cap preserved")
    var total: int=0
    var optimized_mesh_ids: Dictionary={}
    var first_meshes: Dictionary={}
    for i in range(8):
        var art: Node3D=parent.get_node_or_null("Unidad3D_g05_%d"%i) as Node3D
        check(art!=null and int(art.get_meta(Review.INSTALLED,0))==480,"actual battle G05 optimized "+str(i))
        if art==null:
            continue
        check(str(art.get_meta("tarvoka_engineer_game_role",""))=="engineer" and int(art.get_meta("tarvoka_engineer_visual_faction",-1))==5,"real battle identity and faction")
        check(bool(art.get_meta("selected",false))==(i==0),"existing selection marker")
        var n: int=_triangles(_visible_snapshot(art))
        check(n==33068,"actual battle G05 measured geometry")
        total+=n
        for label in Review.PARTS:
            var part: MeshInstance3D=art.find_child(label,true,false) as MeshInstance3D
            check(part!=null and part.material_override!=null,"faction materials remain per-instance "+label)
            if part==null:
                continue
            optimized_mesh_ids[part.mesh.get_instance_id()]=true
            if i==0:
                first_meshes[label]=part.mesh
            else:
                check(part.mesh==first_meshes[label],"identical LOD8 mesh shared across real battle units "+label)
    check(total==8*33068,"3840 fewer triangles across the existing eight detailed slots")
    var cache: Dictionary=Review.cache_stats()
    check(optimized_mesh_ids.size()<=8 and int(cache["entries"])<=int(cache["limit"]) and int(cache["hits"])>=56,"bounded resource cache reduces 64 accessory instances to at most eight meshes")
    var fallback: Node3D=parent.get_node_or_null("Unidad3D_g05_8") as Node3D
    check(fallback!=null and not fallback.has_meta(Review.INSTALLED),"existing ninth-unit fallback unchanged")
    check(not parent.has_node("Unidad3D_hidden") and not parent.has_node("Unidad3D_dead"),"no hidden/dead model leaked")
    parent.free()

# Exercise cross-faction cache reuse while the second unit is alive.
# Damage, pose, historical finish and destruction of A may not mutate B.
func _cache_unit_state(model: Node3D)->Dictionary:
    var result: Dictionary={}
    for label in Review.PARTS:
        var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
        if part==null or part.mesh==null or part.material_override==null:
            continue
        var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
        if mat==null:
            continue
        result[label]={"mesh":part.mesh.get_instance_id(),"faces":part.mesh.get_faces(),
            "material":mat.get_instance_id(),"color":mat.albedo_color,
            "roughness":mat.roughness,"metallic":mat.metallic,"transform":part.transform,
            "visible":part.visible}
    return result

func _cache_cross_faction()->Dictionary:
    var parent:=Node3D.new()
    root.add_child(parent)
    var a: Node3D=Models.build("infantry_engineer",0,true,8)
    var b: Node3D=Models.build("infantry_engineer",5,true,8)
    if a==null or b==null:
        if a!=null:
            a.free()
        if b!=null:
            b.free()
        parent.free()
        check(false,"both real cache isolation units built")
        return {}
    parent.add_child(a)
    parent.add_child(b)
    Models.restore_model_pose("infantry_engineer",a)
    Models.restore_model_pose("infantry_engineer",b)
    var first: Dictionary=_cache_unit_state(a)
    var second: Dictionary=_cache_unit_state(b)
    check(first.size()==8 and second.size()==8,"eight cached parts per faction")
    var shared: int=0
    for label in Review.PARTS:
        if not first.has(label) or not second.has(label):
            continue
        check(first[label]["mesh"]==second[label]["mesh"],"cross-faction geometry shared "+label)
        if first[label]["mesh"]==second[label]["mesh"]:
            shared+=1
    var exact: int=0
    for stage in range(1,5):
        check(DamageFamily.set_damage(a,stage),"first unit damage D%d"%stage)
        check(Models.pose_model("infantry_engineer",a,"move",0.375),"first unit damaged pose")
        check(DamageFamily.damage_stage(a)==stage and DamageFamily.damage_stage(b)==0,"damage stays on first soldier")
        var same: bool=_cache_unit_state(b)==second
        check(same,"second unit unchanged at D%d"%stage)
        if same:
            exact+=1
    Models.restore_model_pose("infantry_engineer",a)
    check(V17.show_finish(a,false),"first unit historical finish off")
    check(_cache_unit_state(b)==second,"second unit unaffected by historical finish off")
    check(V17.show_finish(a,true),"first unit historical finish on")
    check(_cache_unit_state(a)==first and _cache_unit_state(b)==second,"both units retain exact resource state")
    a.free()
    check(_cache_unit_state(b)==second,"second unit survives first unit free")
    check(_triangles(_visible_snapshot(b))==33068,"second unit retains optimized geometry")
    var receipt: Dictionary={"factions":[0,5],"shared_accessories":shared,
        "damage_isolation_checks":exact,"historical_toggle":true,"surviving_triangles":_triangles(_visible_snapshot(b))}
    parent.free()
    return receipt

func _run()->void:
    _battle_factory()
    var cross_faction: Dictionary=_cache_cross_faction()
    check(not cross_faction.is_empty(),"cross-faction receipt")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REVIEW_OUT))==OK,"candidate output directory")
    var view:=SubViewport.new()
    view.size=Vector2i(840,700)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#182a39")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#e7eff4")
    env.ambient_light_energy=0.83
    world.environment=env
    view.add_child(world)
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-50,-38,0)
    sun.light_energy=2.45
    view.add_child(sun)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=3.6
    view.add_child(camera)
    camera.current=true
    for role in ["line","infantry_logistic","infantry_medic","infantry_sniper","infantry_commando"]:
        var other: Node3D=Models.build(role,0,true,8)
        check(other!=null and Review.prepare(other).is_empty(),"reject other infantry "+role)
        if other!=null:
            other.free()
    var hero: Node3D=Models.build("infantry_engineer",0,true,13)
    check(hero!=null and Review.prepare(hero).is_empty() and not hero.has_meta(Review.INSTALLED),"reject hero detail")
    if hero!=null:
        hero.free()
    for faction in range(8):
        var model: Node3D=Models.build("infantry_engineer",faction,true,8,false)
        check(model!=null,"build real engineer")
        if model==null:
            continue
        view.add_child(model)
        Models.restore_model_pose("infantry_engineer",model)
        var before: Dictionary=_visible_snapshot(model)
        var plan: Dictionary=Review.prepare(model)
        check(plan.size()==8,"exact eight approved secondary parts F%d"%faction)
        if plan.size()!=8:
            model.free()
            continue
        for label in Review.PARTS:
            var entry: Dictionary=plan[label]
            var replacement: Mesh=entry["after"] as Mesh
            check(closed_outward(replacement) if replacement is ArrayMesh else _closed_sphere(replacement),"closed outward replacement "+label)
            check((entry["before"] as Mesh).get_aabb().size.distance_to(replacement.get_aabb().size)<0.02,"local envelope remains close "+label)
        # One invalid entry must not leave the other seven changed.
        var invalid: Dictionary=plan.duplicate()
        invalid.erase(Review.PARTS[0])
        check(not Review.switch(invalid,true),"reject incomplete atomic plan")
        check(_triangles(_visible_snapshot(model))==_triangles(before),"invalid plan did not modify geometry")
        check(Review.switch(plan,true),"enable candidate")
        var after: Dictionary=_visible_snapshot(model)
        check(before.size()==after.size() and before.size()==226,"same visible mesh count")
        check(_triangles(before)==33548 and _triangles(after)==33068,"exact measured baseline and 480 saved triangles")
        var changed: int=0
        for path in before:
            check(after.has(path),"same hierarchy "+str(path))
            if not after.has(path):
                continue
            var b: Dictionary=before[path]
            var a: Dictionary=after[path]
            check(b["part"]==a["part"] and b["transform"]==a["transform"] and b["material"]==a["material"],"same instance, transform and active material "+str(path))
            if b["mesh"]!=a["mesh"]:
                changed+=1
                check(str((a["part"] as MeshInstance3D).name) in Review.PARTS,"only named accessory changes")
        check(changed==8,"exact eight changed mesh resources")
        for spec in [["move",0.375],["aim",0.8],["attack",0.22],["repair",0.25],["capture",0.5]]:
            check(Models.pose_model("infantry_engineer",model,str(spec[0]),float(spec[1])),"same native pose "+str(spec[0]))
            for label in Review.PARTS:
                check((plan[label]["part"] as MeshInstance3D).mesh==plan[label]["after"],"pose retains candidate mesh "+label)
        check(DamageFamily.set_damage(model,3) and Models.pose_model("infantry_engineer",model,"idle",0.0),"existing damage path")
        Models.restore_model_pose("infantry_engineer",model)
        check(Review.switch(plan,false),"restore exact baseline")
        var cache_pixel_checks: int=0
        if faction in [0,5]:
            var shared_plan: Dictionary=Review.prepare(model,true)
            check(shared_plan.size()==8,"cached and private A/B plans available")
            for spec in [["front",Vector3(0,2.2,-4.7),3.6],["side",Vector3(-4.1,2.25,-2.6),3.6],["rear",Vector3(0,2.25,4.8),3.6],["tactical",Vector3(-4.1,2.25,-2.6),8.4]]:
                camera.position=spec[1]
                camera.size=float(spec[2])
                camera.look_at(Vector3(0,1.40,0),Vector3.UP)
                var label: String="f%d_%s"%[faction,str(spec[0])]
                var rects: Array[Dictionary]=_rects(plan,camera)
                await _photo(view,"before_"+label)
                check(Review.switch(plan,true),"candidate frame "+label)
                var private_image: Image=await _photo(view,"after_"+label)
                check(Review.switch(plan,false),"baseline frame restored "+label)
                if shared_plan.size()==8:
                    check(Review.switch(shared_plan,true),"real cached mesh swap "+label)
                    await process_frame
                    await process_frame
                    var shared_image: Image=view.get_texture().get_image()
                    var same: bool=private_image!=null and shared_image!=null and private_image.get_data()==shared_image.get_data()
                    check(same,"cached/private same-camera native pixels "+label)
                    if same:
                        cache_pixel_checks+=1
                    check(Review.switch(shared_plan,false),"restore cached comparison "+label)
                captures.append({"name":label,"rects":rects})
            check(cache_pixel_checks==4,"four exact cached/private image pairs per test faction")
        var restored: Dictionary=_visible_snapshot(model)
        check(restored.size()==before.size() and _triangles(restored)==_triangles(before),"baseline triangles restored")
        for label in Review.PARTS:
            check((plan[label]["part"] as MeshInstance3D).mesh==plan[label]["before"],"exact original resource restored "+label)
        # Test the actual default factory and Studio path, not only the
        # manually swapped disposable A/B model used for raster evidence.
        var production: Node3D=Models.build("infantry_engineer",faction,true,8)
        check(production!=null and int(production.get_meta(Review.INSTALLED,0))==480,"default game factory installed measured LOD8")
        if production!=null:
            view.add_child(production)
            Models.restore_model_pose("infantry_engineer",production)
            var prod: Dictionary=_visible_snapshot(production)
            check(prod.size()==226 and _triangles(prod)==33068,"production geometry matches candidate count")
            for label in Review.PARTS:
                var part: MeshInstance3D=production.find_child(label,true,false) as MeshInstance3D
                var expected: Mesh=plan[label]["after"] as Mesh
                check(part!=null and part.mesh.surface_get_arrays(0)==expected.surface_get_arrays(0),"production mesh equals reviewed candidate "+label)
            check(V17.show_finish(production,false) and V17.show_finish(production,true),"historical V17 comparison remains reversible")
            check(_triangles(_visible_snapshot(production))==33068,"V17 restoration retains measured LOD8")
            check(not Review.install(production),"duplicate installation refused")
            for spec in [["move",0.375],["aim",0.8],["repair",0.25],["capture",0.5]]:
                check(Models.pose_model("infantry_engineer",production,str(spec[0]),float(spec[1])),"production pose "+str(spec[0]))
            Models.restore_model_pose("infantry_engineer",production)
            check(_triangles(_visible_snapshot(production))==33068,"production pose reset retains LOD8")
            production.free()
        if faction==0:
            var studio: Node3D=Models.build_studio_infantry("infantry_engineer",faction,8)
            check(studio!=null and int(studio.get_meta(Review.INSTALLED,0))==480,"shared Studio LOD8 uses same production candidate")
            if studio!=null:
                studio.free()
            for level in [6,10,13]:
                var untouched: Node3D=Models.build("infantry_engineer",faction,true,level)
                check(untouched!=null and not untouched.has_meta(Review.INSTALLED),"historical/non-LOD8 factory unchanged %d"%level)
                if untouched!=null:
                    untouched.free()
        records.append({"faction":faction,"before":_triangles(before),"after":_triangles(after),"changed":changed,"cached_pixel_checks":cache_pixel_checks})
        model.free()
    check(records.size()==8 and photos==16 and captures.size()==8,"complete faction and camera evidence")
    var file: FileAccess=FileAccess.open(REVIEW_OUT+"/native-receipt.json",FileAccess.WRITE)
    check(file!=null,"write native receipt")
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"records":records,"captures":captures,"cache_cross_faction":cross_faction,"size":[840,700],"source_commit":OS.get_environment("TARVOKA_QA_SOURCE")},"  "))
        file.close()
    if failed>0:
        push_error("FAIL ENGINEER LOD8 ACCESSORY: %d"%failed)
        quit(1)
    else:
        print("PASS ENGINEER LOD8 ACCESSORY: 8 factions; 16 native PNG; 480 fewer triangles")
        quit(0)
