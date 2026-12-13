extends "res://tests/test_guard_body_resource_budget.gd"
const LegsPBR=preload("res://scripts/ui/InfantryGuardLegPanelReview.gd")
const ClothPBR=preload("res://scripts/ui/InfantryGuardUniformTextileReview.gd")
const Lower=preload("res://scripts/ui/InfantryGuardLowerBodyReview.gd")
const FULL_OUT:String="res://build/qa/guard-full-body-budget"

func _set_layer(actor:Node3D,index:int,enabled:bool)->bool:
    match index:
        0:return Panels.select(actor,enabled)
        1:return Soles.select(actor,enabled)
        2:return Exterior.select(actor,enabled)
        3:return Chest.select(actor,enabled)
        4:return Textile.select(actor,enabled)
        5:return LegsPBR.select(actor,enabled)
        6:return ClothPBR.select(actor,enabled)
    return false

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FULL_OUT))==OK,"output")
    var labels:Array[String]=[]
    labels.append_array(Panels.PIECES)
    labels.append_array(Soles.PIECES)
    labels.append_array(Exterior.PIECES)
    labels.append(Exterior.CONTACT)
    labels.append(Chest.PLATE)
    labels.append(Textile.BODY)
    labels.append_array(LegsPBR.PIECES)
    labels.append_array(ClothPBR.PIECES)
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not Lower.select(actor,true):
            check(false,"certified base");actor.free();continue
        var baseline:Dictionary=_state(actor)
        var triangles:int=_visible_triangles(actor)
        var good:bool=true
        for i in range(7):
            good=_set_layer(actor,i,true) and good
        if not good:
            check(false,"all seven layers");actor.free();continue
        var active:Dictionary=_state(actor)
        var receipt:Dictionary=_budget(actor,labels,baseline)
        if receipt.is_empty():
            check(false,"complete resource accounting");actor.free();continue
        check(receipt["atlases"].size()==10 and receipt["textures"].size()==30 and receipt["bytes"]==1529150,"ten shared atlas ceiling")
        check(receipt["meshes"]==17 and receipt["materials"]<=labels.size(),"bounded mesh and material count")
        check(_visible_triangles(actor)==triangles+Exterior.EXTRA_TRIANGLES,"only existing exterior geometry delta")
        var switches:int=0
        for order in [[6,4,1,5,0,3,2],[5,2,3,0,6,1,4]]:
            for index in order:
                check(_set_layer(actor,index,false),"disable "+str(index))
                switches+=1
            check(_state(actor)==baseline,"all original geometry restored")
            for index in order:
                check(_set_layer(actor,index,true),"enable "+str(index))
                switches+=1
            check(_state(actor)==active,"warm exact full body")
            var warm:Dictionary=_budget(actor,labels,baseline)
            check(not warm.is_empty() and warm.get("textures")==receipt["textures"] and warm.get("atlases")==receipt["atlases"] and warm.get("bytes")==receipt["bytes"],"no allocation drift")
        var refs:Array=receipt["weak"]
        actor.free()
        await process_frame
        await process_frame
        var retained:int=0
        for item in refs:
            if item.get_ref()!=null:retained+=1
        check(retained==0,"all retired finish resources released")
        rows.append({"faction":faction,"layers":7,"atlases":receipt["atlases"].size(),"textures":receipt["textures"].size(),"bytes":receipt["bytes"],"materials":receipt["materials"],"meshes":receipt["meshes"],"retained":retained,"tracked":refs.size(),"switches":switches,"triangle_delta":Exterior.EXTRA_TRIANGLES})
    var file:FileAccess=FileAccess.open(FULL_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"optional body layers; excludes head PBR; decoded texture bytes, not VRAM"}, "  "))
        file.close()
    if failures==0:print("PASS GUARD FULL BODY BUDGET")
    quit(0 if failures==0 else 1)
