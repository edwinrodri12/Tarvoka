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
            check(model.get_meta("m04_faction")==faction and model.get_meta("m04_lod")==lod and model.get_meta("m04_art_revision")==("1.3" if lod==13 else "1.2"),"metadata")
            var count:=inventory(model)
            if faction==-1:
                budgets[lod]=count
                for label in ["Buque/ClosedHull","Buque/ContinuousDeck","Buque/Bridge","Buque/AftServiceBlock","Buque/Damage/Flame/Outer","Buque/Damage/Smoke/Lower","Wake/Trail"]:
                    closed((model.get_node(label) as MeshInstance3D).mesh,label)
            else:
                check(count==budgets[lod],"faction budget parity")
            var current:Mesh=(model.get_node("Buque/ClosedHull") as MeshInstance3D).mesh
            if hull==null:
                hull=current
            check(current==hull,"cached hull")
            if lod==13:
                for prefix in ["UpperRim","FactionHullPanel","LowerHullPanel"]:
                    var skin_parts:=model.find_children(prefix+"*","MeshInstance3D",true,false)
                    check(skin_parts.size()==10,"ten unique hero panels "+prefix)
                    if faction==-1:
                        for part in skin_parts:
                            closed((part as MeshInstance3D).mesh,"hero flank panel")
                var sprites:=model.find_children("*","Sprite3D",true,false)
                check(sprites.size()==4,"intentional smoke billboards")
                if sprites.size()==4:
                    var texture:Texture2D=(sprites[0] as Sprite3D).texture
                    for sprite in sprites:
                        check((sprite as Sprite3D).texture==texture,"shared smoke texture")
            else:
                check(model.find_children("*","Sprite3D",true,false).is_empty(),"no tactical alpha effects added")
            var team:StandardMaterial3D=(model.get_node("Buque/FactionBridge") as MeshInstance3D).material_override
            check(team.albedo_color.is_equal_approx(Style.faction_color(faction) if faction>=0 else Color("#9da7ad")),"faction pigment")
            var body:=model.get_node("Buque") as Node3D
            var damage:=body.get_node("Damage") as Node3D
            var wake:=model.get_node("Wake") as Node3D
            var impact:=body.get_node("Impact") as Node3D
            model.position=Vector3(2.5,0.7,-3.0)
            model.rotation.y=0.82
            var placement:Transform3D=model.transform
            var child_count:int=model.find_children("*","MeshInstance3D",true,false).size()
            check(Art.animate(model,1.4),"sensor motion")
            check((body.get_node("Sensor") as Node3D).rotation.y>0.0,"sensor moved")
            for stage in range(5):
                check(Art.set_damage(model,stage) and model.get_meta("m04_damage")==stage,"damage stage")
                check(damage.visible==(stage>=1),"damage visibility")
                check((damage.get_node("Fragments") as Node3D).visible==(stage>=2),"fragments visibility")
                check((damage.get_node("Flame") as Node3D).visible==(stage>=3),"flame visibility")
                check((damage.get_node("Smoke") as Node3D).visible==(stage>=3),"smoke visibility")
                check(model.transform==placement,"authoritative root transform")
                check(Art.animate(model,0.75),"damage animation")
                check(Art.animate_motion(model,0.6,true) and wake.visible==(stage<4),"wake policy")
                check(Art.animate_impact(model,0.2,true) and impact.visible==(stage<4),"impact policy")
                check(Art.animate_impact(model,1.0,false) and not impact.visible,"impact expiry")
                check(model.transform==placement,"FX preserve placement")
            check(body.position.y<0.0 and body.rotation.z>0.0,"local sinking")
            check(Art.set_damage(model,0) and model.transform==placement and body.transform==Transform3D.IDENTITY,"exact repair")
            check(not wake.visible and not impact.visible and not damage.visible,"clean repair effects")
            check((damage.get_node("Flame") as Node3D).scale==Vector3.ONE and (damage.get_node("Smoke") as Node3D).scale==Vector3.ONE,"repair FX scale")
            check(not Art.set_damage(model,5) and not Art.animate_motion(model,NAN,true) and not Art.animate_impact(model,-0.1,true),"reject invalid inputs")
            check(model.find_children("*","MeshInstance3D",true,false).size()==child_count,"no new FX nodes")
            model.free()
    check(variants==27,"variant count")
    check(budgets.get(6,0)==820 and budgets.get(8,0)==1028 and budgets.get(13,0)>1644 and budgets.get(13,99999)<3300,"exact tactical budget and bounded hero")
    check(Art.build(-2,8)==null and Art.build(8,8)==null and Art.build(0,7)==null,"invalid inputs")
    print("M04 initial budgets: ",budgets)
    if failures==0:
        print("PASS M04 V1.3: 27 variants, exact tactical budgets, closed lofts and isolated reversible lifecycle")
    quit(0 if failures==0 else 1)
