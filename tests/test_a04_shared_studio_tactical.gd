extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/A04CombatDroneV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A04 SHARED: "+label)
func click(studio:Control,action:String)->void:
    var inventory:Control=studio.get("studio_animation_inventory")
    for node in inventory.find_children("*","Button",true,false):
        if node.get_meta("a04_native_action","")==action:
            node.pressed.emit()
            return
    check(false,"missing button "+action)
func unit(id:String,cell:Vector2i,hp:int,faction:int=0)->Dictionary:
    return {"id":id,"role":"ucav","domain":"air","target_domains":["ground","naval"],"pos":cell,"hp":hp,"faction":faction}
func _run()->void:
    check(Models.ROLES.find("missile_boat")==24 and Models.ROLES.find("submarine")==25 and Models.supports("ucav"),"old picker indices unchanged")
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Models.build("ucav",faction,true,lod)
            check(Art.has_model(model),"dedicated factory")
            if Art.has_model(model):
                check(Models.apply_faction_palette(model,7)==1,"factory repaint")
                check(Models.pose_model("ucav",model,"attack_ground",0.4),"visual alias")
                check(Models.pose_model("ucav",model,"hit_explosive",0.4),"impact alias")
                check(Models.pose_model("ucav",model,"destroy",0.8),"destroy alias")
                check(not Models.pose_model("ucav",model,"move",0.5),"wreck move denied")
                Models.restore_model_pose("ucav",model)
                check(int(model.get_meta("a04_damage"))==4,"restore does not repair")
                model.free()
    var cells:Dictionary={}
    for x in range(14):
        for y in range(2):
            cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
    cells[Vector2i(13,1)]={"kind":"plain","seen":true,"visible":false}
    var fleet:Array=[]
    for i in range(10):
        fleet.append(unit("a04_%d"%i,Vector2i(i,0),[8,6,3,1][mini(i,3)]))
    fleet.append(unit("hidden",Vector2i(13,1),8,1))
    fleet.append(unit("dead",Vector2i(12,1),0,1))
    var board:=Node3D.new()
    root.add_child(board)
    var state:Dictionary={"units":fleet}
    var prior:Dictionary=state.duplicate(true)
    var counters:Dictionary=Terrain._make_units(board,state,cells,"a04_0",0)
    check(counters.get("a04_visible")==10 and counters.get("a04_lod8")==8,"bounded detailed visible slots")
    for i in range(10):
        var actor:=board.get_node_or_null("Unidad3D_a04_%d"%i) as Node3D
        check(Art.has_model(actor),"dedicated tactical actor")
        if Art.has_model(actor):
            check(actor.get_meta("a04_lod")== (8 if i<8 else 6),"tactical LOD")
            check(actor.get_meta("a04_damage")==mini(i,3),"living damage stage")
            check(actor.get_meta("visual_layer")=="air" and actor.scale.is_equal_approx(Vector3.ONE*0.4),"air layer and scale")
            check(actor.get_meta("cell")==Vector2i(i,0) and actor.get_meta("selected")== (i==0),"board metadata")
    check(not board.has_node("Unidad3D_hidden") and not board.has_node("Unidad3D_dead"),"fog/dead allocation forbidden")
    check(state==prior,"no tactical state mutation")
    board.free()
    root.size=Vector2i(1280,720)
    var studio:Control=(load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene).instantiate()
    root.add_child(studio)
    await process_frame
    await process_frame
    var picker:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find("ucav")
    check(index>=0 and index<picker.item_count and picker.get_item_text(index).contains("A04"),"common selector")
    for alias in ["a04","ucav","dron_combate"]:
        check(studio.call("_studio_role_from_link_key",alias)=="ucav","allowlisted alias "+alias)
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    var actor:=studio.get("model_root") as Node3D
    check(Art.has_model(actor),"real common viewport actor")
    if not Art.has_model(actor):
        studio.free()
        quit(1)
        return
    check(actor.get_meta("a04_lod")==13,"hero default")
    var controller=studio.get("_a04_control")
    var inventory:Control=studio.get("studio_animation_inventory")
    for action in ["a04_move","a04_attack","a04_impact","a04_lod6","a04_lod8","a04_lod13","damage_0","damage_1","damage_2","damage_3","damage_4","stop"]:
        var found:bool=false
        for node in inventory.find_children("*","Button",true,false):
            if node.get_meta("a04_native_action","")==action:
                found=true
        check(found,"native option "+action)
    for faction in range(8):
        studio.call("_on_faction",faction)
        check(studio.get("model_root")==actor and actor.get_meta("a04_faction")==faction,"same actor paint")
    for action in ["a04_move","a04_attack","a04_impact"]:
        click(studio,action)
        controller.advance(0.31)
        click(studio,action)
        var before:Dictionary=controller.snapshot()
        var transform:Transform3D=actor.get_node("Airframe").transform
        check(before.get("paused")==true and float(before.get("progress"))>0.0,"paused actual pose")
        await process_frame
        check(controller.snapshot()==before,"paused frame stays stationary")
        click(studio,"a04_lod6")
        actor=studio.get("model_root")
        var swapped:Dictionary=controller.snapshot()
        check(swapped.get("playback_id")==before.get("playback_id") and swapped.get("progress")==before.get("progress") and swapped.get("paused")==true,"LOD keeps identity and phase")
        check((actor.get_node("Airframe") as Node3D).transform.is_equal_approx(transform),"LOD keeps pose")
        studio.call("_on_faction",3)
        check(controller.snapshot()==swapped,"repaint keeps playback")
        click(studio,action)
        controller.advance(100.0)
        var done:Dictionary=controller.snapshot()
        check(done.get("completed_id")==before.get("playback_id") and not done.get("playing"),"natural completion")
        click(studio,"a04_lod13")
        actor=studio.get("model_root")
    for stage in range(5):
        click(studio,"damage_%d"%stage)
        check(actor.get_meta("a04_damage")==stage,"studio damage")
    click(studio,"a04_attack")
    check(not controller.snapshot().get("playing"),"wreck cannot attack")
    click(studio,"damage_0")
    check(actor.get_meta("a04_damage")==0,"studio repair")
    click(studio,"a04_move")
    click(studio,"stop")
    check(not controller.snapshot().get("playing"),"stop")
    picker.select(25)
    picker.item_selected.emit(25)
    await process_frame
    check(controller.snapshot().get("actor_id")==0,"role change releases control")
    check(studio.get("_role")=="submarine","old selector still works")
    studio.free()
    if failures==0:
        print("PASS A04 SHARED STUDIO AND TACTICAL FACTORY")
    quit(0 if failures==0 else 1)
