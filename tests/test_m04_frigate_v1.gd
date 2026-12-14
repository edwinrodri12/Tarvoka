extends SceneTree

const Art=preload("res://scripts/ui/M04FrigateV1.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M04 "+label)

func inventory(n:Node)->int:
    var tris:int=0
    if n is MeshInstance3D:
        var mesh:Mesh=(n as MeshInstance3D).mesh
        for s in range(mesh.get_surface_count()):
            var arrays:Array=mesh.surface_get_arrays(s)
            var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            var indices=arrays[Mesh.ARRAY_INDEX]
            tris+=int((indices.size() if indices!=null and indices.size()>0 else verts.size())/3.0)
        var mat=(n as MeshInstance3D).material_override as StandardMaterial3D
        check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque material")
    for c in n.get_children():
        tris+=inventory(c)
    return tris

func closed(mesh:Mesh,label:String)->void:
    var a:Array=mesh.surface_get_arrays(0)
    var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var idx=a[Mesh.ARRAY_INDEX]
    var edges:Dictionary={}
    var count:int=idx.size() if idx!=null and idx.size()>0 else v.size()
    var volume:float=0.0
    for i in range(0,count,3):
        var p:Vector3=v[idx[i]] if idx!=null and idx.size()>0 else v[i]
        var q:Vector3=v[idx[i+1]] if idx!=null and idx.size()>0 else v[i+1]
        var r:Vector3=v[idx[i+2]] if idx!=null and idx.size()>0 else v[i+2]
        check(p.is_finite() and q.is_finite() and r.is_finite() and (q-p).cross(r-p).length()>0.0000001,label+" triangle")
        volume+=p.dot(q.cross(r))/6.0
        for pair in [[p,q],[q,r],[r,p]]:
            var u:String=str(pair[0])
            var w:String=str(pair[1])
            var key:String=u+"|"+w if u<w else w+"|"+u
            var item:Vector2i=edges.get(key,Vector2i.ZERO)
            item.x+=1
            item.y+=1 if u<w else -1
            edges[key]=item
    for e in edges.values():
        check(e==Vector2i(2,0),label+" closed oriented edge")
    check(volume< -0.000001,label+" clockwise volume")

func _run()->void:
    var budgets:Dictionary={}
    var variants:int=0
    var hull:Mesh
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var model:=Art.build(faction,lod)
            check(model!=null,"variant")
            if model==null:
                continue
            variants+=1
            check(model.get_meta("m04_faction")==faction and model.get_meta("m04_lod")==lod,"metadata")
            var count:=inventory(model)
            if faction==-1:
                budgets[lod]=count
                for label in ["ClosedHull","ContinuousDeck","Bridge","AftServiceBlock"]:
                    closed((model.get_node(label) as MeshInstance3D).mesh,label)
            else:
                check(count==budgets[lod],"faction budget parity")
            var current:Mesh=(model.get_node("ClosedHull") as MeshInstance3D).mesh
            if hull==null:
                hull=current
            check(current==hull,"cached hull")
            var team:StandardMaterial3D=(model.get_node("FactionBridge") as MeshInstance3D).material_override
            check(team.albedo_color.is_equal_approx(Style.faction_color(faction) if faction>=0 else Color("#9da7ad")),"faction pigment")
            check(Art.animate(model,1.4),"sensor motion")
            for stage in range(5):
                check(Art.set_damage(model,stage) and model.get_meta("m04_damage")==stage,"damage stage")
                check((model.get_node("Damage") as Node3D).visible==(stage>=2),"damage visibility")
            check(Art.set_damage(model,0) and model.position==Vector3.ZERO and model.rotation==Vector3.ZERO,"exact repair")
            check(not Art.set_damage(model,5),"reject damage")
            model.free()
    check(variants==27,"variant count")
    check(budgets.get(6,0)>0 and budgets.get(6,0)<budgets.get(8,0) and budgets.get(8,0)<budgets.get(13,0) and budgets.get(13,99999)<2200,"LOD budget")
    check(Art.build(-2,8)==null and Art.build(8,8)==null and Art.build(0,7)==null,"invalid inputs")
    print("M04 initial budgets: ",budgets)
    if failures==0:
        print("PASS M04 V1.0: 27 variants, closed lofts, LOD, faction and reversible damage")
    quit(0 if failures==0 else 1)
