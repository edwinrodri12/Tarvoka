extends "res://tests/test_guard_equipment_shell_review.gd"
const INTEGRITY_OUT:String="res://build/qa/guard-body-bank-integrity"

func _rejected(actor:Node3D,helper:Script,flag:String,expected:Dictionary)->bool:
    return not helper.select(actor,false) and not helper.select(actor,true) and actor.get_meta(flag,false)==true and _state(actor)==expected

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(INTEGRITY_OUT))==OK,"output")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
            check(false,"certified base");actor.free();continue
        var baseline:Dictionary=_state(actor)
        var cases:Array=[
            [Chest,Chest.FLAG,Chest.BANK,Chest.PLATE],
            [Textile,Textile.FLAG,Textile.BANK,Textile.BODY],
            [Soles,Soles.FLAG,Soles.BANK,Soles.PIECES[0]]]
        if not Chest.select(actor,true) or not Textile.select(actor,true) or not Soles.select(actor,true):
            check(false,"three PBR layers");actor.free();continue
        var active:Dictionary=_state(actor)
        var faults:int=0
        for item in cases:
            var helper:Script=item[0]
            var flag:String=item[1]
            var bank_key:String=item[2]
            var part:MeshInstance3D=actor.find_child(item[3],true,false) as MeshInstance3D
            var bank:Dictionary=actor.get_meta(bank_key)
            var entry:Dictionary=bank["rows"][0] if bank.has("rows") else bank
            var source:StandardMaterial3D=entry["material"]
            var coat:StandardMaterial3D=part.material_override as StandardMaterial3D
            var scale:float=coat.normal_scale
            coat.normal_scale=.5
            check(_rejected(actor,helper,flag,active),"reject changed normal strength")
            coat.normal_scale=scale
            faults+=1
            var rough:Texture2D=coat.roughness_texture
            coat.roughness_texture=coat.albedo_texture
            check(_rejected(actor,helper,flag,active),"reject swapped texture")
            coat.roughness_texture=rough
            faults+=1
            var original_channel:BaseMaterial3D.TextureChannel=coat.roughness_texture_channel
            coat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
            check(_rejected(actor,helper,flag,active),"reject changed roughness channel")
            coat.roughness_texture_channel=original_channel
            faults+=1
            var source_roughness:float=source.roughness
            source.roughness=.17 if source_roughness!=.17 else .34
            check(_rejected(actor,helper,flag,active),"reject changed source roughness")
            source.roughness=source_roughness
            faults+=1
            actor.set_meta(flag,false)
            check(not helper.select(actor,false) and not helper.select(actor,true) and actor.get_meta(flag)==false and _state(actor)==active,"reject false active marker")
            actor.set_meta(flag,true)
            faults+=1
            actor.set_meta(bank_key,{"malformed":true})
            check(_rejected(actor,helper,flag,active),"reject malformed bank")
            actor.set_meta(bank_key,bank)
            faults+=1
            check(helper.select(actor,true) and _state(actor)==active,"valid no-op after recovery")
            check(helper.select(actor,false) and not actor.has_meta(flag),"restore one layer")
            check(helper.select(actor,true) and _state(actor)==active,"exact warm recovery")
        check(Soles.select(actor,false) and Textile.select(actor,false) and Chest.select(actor,false) and _state(actor)==baseline,"all three original layers restored")
        rows.append({"faction":faction,"faults":faults,"layers":3,"restored":_state(actor)==baseline})
        actor.free()
    var file:FileAccess=FileAccess.open(INTEGRITY_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS GUARD BODY PBR BANK INTEGRITY")
    quit(0 if failures==0 else 1)
