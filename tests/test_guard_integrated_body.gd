extends "res://tests/test_guard_full_body_budget.gd"
const Knee=preload("res://scripts/ui/InfantryGuardKneeBadgeReview.gd")
const INT_OUT:String="res://build/qa/guard-integrated-body"

func _set_layer(actor:Node3D,index:int,enabled:bool)->bool:
    if index==7:return Knee.select(actor,enabled)
    return super._set_layer(actor,index,enabled)

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(INT_OUT))==OK,"output")
    var groups:Array=[
        Panels.PIECES,Soles.PIECES,Exterior.PIECES+[Exterior.CONTACT],
        [Chest.PLATE],[Textile.BODY],LegsPBR.PIECES,ClothPBR.PIECES,Knee.PIECES]
    var labels:Array[String]=[]
    for i in range(7):
        for label in groups[i]:labels.append(label)
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not Lower.select(actor,true):
            check(false,"base");actor.free();continue
        var baseline:Dictionary=_state(actor)
        var tris:int=_visible_triangles(actor)
        var keys:Dictionary={}
        for i in range(groups.size()):
            for label in groups[i]:
                var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
                keys[str(actor.get_path_to(p))]=i
        var ready:bool=true
        for i in range(8):ready=_set_layer(actor,i,true) and ready
        if not ready:
            check(false,"all integrated layers");actor.free();continue
        var active:Dictionary=_state(actor)
        var budget:Dictionary=_budget(actor,labels,baseline)
        if budget.is_empty():
            check(false,"budget");actor.free();continue
        var refs:Array=budget["weak"]
        for label in Knee.PIECES:
            var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            refs.append(weakref(p.mesh))
        check(budget["bytes"]==1529150 and budget["atlases"].size()==10 and budget["textures"].size()==30 and budget["meshes"]==17 and budget["materials"]==15 and refs.size()==64,"exact integrated resource budget")
        for i in range(8):check(_set_layer(actor,i,false),"initial restore")
        check(_state(actor)==baseline,"baseline")
        var last:int=0
        var states:int=1
        for n in range(1,256):
            var mask:int=n^(n>>1)
            var bit:int=mask^last
            var index:int=0
            while (1<<index)!=bit:index+=1
            check(_set_layer(actor,index,(mask&bit)!=0),"gray transition "+str(mask))
            var live:Dictionary=_state(actor)
            check(live.size()==baseline.size(),"unchanged node inventory")
            for key in baseline:
                var on:bool=keys.has(key) and (mask&(1<<int(keys.get(key,0))))!=0
                check(live.get(key)==(active[key] if on else baseline[key]),"exact per-state identity "+str(mask)+" "+str(key))
            check(_visible_triangles(actor)==tris+(Exterior.EXTRA_TRIANGLES if (mask&4)!=0 else 0),"exact state triangles")
            last=mask
            states+=1
        check(last==128 and _set_layer(actor,7,false) and _state(actor)==baseline,"closed gray cycle")
        for i in range(8):check(_set_layer(actor,i,true),"final activation")
        check(_state(actor)==active,"warm full restore")
        actor.free()
        await process_frame
        await process_frame
        var retained:int=0
        for item in refs:
            if item.get_ref()!=null:retained+=1
        check(retained==0,"all candidate resources released")
        rows.append({"faction":faction,"states":states,"transitions":256,"layers":8,"tracked":refs.size(),"retained":retained,"texture_bytes":budget["bytes"]})
    var file:FileAccess=FileAccess.open(INT_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"all 256 combinations of seven body material layers and knee insignia; no head layers; decoded texture payload, not GPU allocation"},"  "))
        file.close()
    if failures==0:print("PASS GUARD INTEGRATED BODY")
    quit(0 if failures==0 else 1)
