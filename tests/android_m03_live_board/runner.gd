extends Control
# QA only: the real immersive Battle3DMapView and TouchBoard receive Android ADB input.
# No direct calls to tap_battle_cell, preview/confirm actions or animation _process.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Bridge=preload("res://scripts/ui/M03BattleReceiptsV1.gd")
const OUT:="user://m03-live-board-qa/"
const EXPECTED_REVISION:="CANONICAL_REVISION"
const INPUT_SCOPE:="ADB taps on actual immersive battle map and cancel HUD; natural animation clock; independent Session references only"
const LABELS:Array[String]=["select","preview-move","cancel","preview-move-again","confirm-move","preview-attack","confirm-attack"]
var board:Control
var view:Control
var failures:Array[String]=[]
var events:Array[Dictionary]=[]
var gui_events:Array[Dictionary]=[]
var touches:Array[Dictionary]=[]
var hashes:Dictionary={}
var observations:Dictionary={}
var cancel_count:int=0
var baseline:Dictionary
var move_state:Dictionary
var combat_state:Dictionary

func _ready()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->bool:
    if not ok:
        failures.append(label)
        push_error("M03_ANDROID_QA_CHECK: "+label)
    return ok

func write_json(path:String,data:Dictionary)->bool:
    var f:=FileAccess.open(path+".tmp",FileAccess.WRITE)
    if f==null:
        return false
    f.store_string(JSON.stringify(data))
    f.flush()
    var error:Error=f.get_error()
    f.close()
    return error==OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))==OK

func water()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows

func scene()->Node3D:
    return view.get("_scene") as Node3D

func motion()->Node:
    return scene().get_node_or_null(Bridge.DRIVER)

func snapshot()->Dictionary:
    var d:Node=motion()
    var pending:Dictionary=board.get("pending_order")
    var target:Node=scene().get_node_or_null("Unidad3D_b")
    var model:Node=scene().get_node_or_null("Unidad3D_a")
    var pos:Vector2i=pending.get("cell",Vector2i(-1,-1))
    return {"selected":str(board.get("selected_id")),"pending":str(pending.get("kind","")),
        "pending_cell":[pos.x,pos.y],"pending_target":str(pending.get("target_id","")),
        "baseline":board.get("state")==baseline,"moved":board.get("state")==move_state,
        "combat":board.get("state")==combat_state,
        "moves":d.get("_moves").size() if d!=null else -1,
        "attacks":d.get("_attacks").size() if d!=null else -1,
        "wrecks":d.get("_wrecks").size() if d!=null else -1,
        "target_visible":is_instance_valid(target),
        "hidden_omitted":not scene().has_node("Unidad3D_remote"),
        "revision":str(model.get_meta("m03_art_revision","")) if model!=null else "",
        "wreck_node":scene().has_node("EfectoHundimientoM03_b")}

func _input(event:InputEvent)->void:
    if event is InputEventScreenTouch:
        var e:=event as InputEventScreenTouch
        events.append({"pressed":e.pressed,"index":e.index,"x":e.position.x,"y":e.position.y,"canceled":e.canceled})

func on_map_input(event:InputEvent)->void:
    if event is InputEventScreenTouch:
        var e:=event as InputEventScreenTouch
        var local:Vector2=e.position
        var picked:Vector2i=view.call("pick_from_preview",local)
        var holder:Control=view.get("holder") as Control
        var root_point:Vector2=holder.get_global_transform_with_canvas()*local
        gui_events.append({"pressed":e.pressed,"index":e.index,"canceled":e.canceled,
            "x":root_point.x,"y":root_point.y,"cell":[picked.x,picked.y],"snapshot":snapshot()})

func capture(label:String)->bool:
    var before:Dictionary=(board.get("state") as Dictionary).duplicate(true)
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var viewport:SubViewport=view.get("preview") as SubViewport
    var image:Image=viewport.get_texture().get_image()
    if not check(image!=null and not image.is_empty() and image.get_size()==viewport.size,"real map raster "+label):
        return false
    # Terrain target is opaque RGB; normalize the format, not the pixels.
    image.convert(Image.FORMAT_RGB8)
    var path:String=OUT+label+".png"
    if not check(image.save_png(path)==OK,"save map raster "+label):
        return false
    hashes[label+".png"]={"sha256":FileAccess.get_sha256(path),"size":[image.get_width(),image.get_height()]}
    return check(board.get("state")==before,"raster is read-only "+label)

func wait_tap(index:int,cell:Vector2i)->bool:
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var holder:Control=view.get("holder") as Control
    var area:Rect2=holder.get_global_rect()
    var logical:Vector2
    var is_cancel:bool=LABELS[index]=="cancel"
    if is_cancel:
        var hud:Control=view.get("immersive_hud") as Control
        var cancel:Button=hud.get("order_cancel") as Button
        if not check(cancel!=null and cancel.is_visible_in_tree() and not cancel.disabled,"visible cancel HUD"):
            return false
        area=cancel.get_global_rect()
        logical=area.get_center()
    else:
        var camera:Camera3D=view.get("camera") as Camera3D
        var vp:SubViewport=view.get("preview") as SubViewport
        var local:Vector2=camera.unproject_position(Terrain.world_at(cell)+Vector3(0,0.16,0))*holder.size/Vector2(vp.size)
        logical=holder.get_global_transform_with_canvas()*local
        if not check(view.call("pick_from_preview",local)==cell,"actual camera projection "+LABELS[index]):
            return false
    var vr:Rect2=get_viewport().get_visible_rect()
    var window:Vector2i=DisplayServer.window_get_size()
    var screen:Vector2i=DisplayServer.screen_get_size()
    var factor:Vector2=Vector2(window)/vr.size
    var physical:Vector2=(logical-vr.position)*factor
    if not check(area.has_point(logical) and vr.has_point(logical) and window==screen and factor.is_finite() and factor.x>0.0 and absf(factor.x-factor.y)<0.01,"valid fullscreen coordinate "+LABELS[index]):
        return false
    var request:Dictionary={"index":index,"label":LABELS[index],"cell":[cell.x,cell.y],
        "x":roundi(physical.x),"y":roundi(physical.y),"screen":[screen.x,screen.y],
        "viewport":[vr.position.x,vr.position.y,vr.size.x,vr.size.y],"scale":[factor.x,factor.y],
        "logical":[logical.x,logical.y],"bounds":[area.position.x,area.position.y,area.size.x,area.size.y]}
    var start:int=events.size()
    var gui_start:int=gui_events.size()
    var cancel_start:int=cancel_count
    if not check(write_json(OUT+"step_%02d.json"%index,request),"publish actual screen coordinate"):
        return false
    var deadline:int=Time.get_ticks_msec()+150000
    while Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
        if events.size()>=start+2 and (cancel_count>cancel_start if is_cancel else gui_events.size()>=gui_start+2):
            break
    var observed:Array=events.slice(start)
    var mapped:Array=gui_events.slice(gui_start)
    if not check(observed.size()==2 and (mapped.is_empty() and cancel_count==cancel_start+1 if is_cancel else mapped.size()==2 and cancel_count==cancel_start),"exact Android and GUI delivery "+LABELS[index]):
        return false
    if not check(observed[0]["pressed"]==true and observed[1]["pressed"]==false and observed[0]["index"]==observed[1]["index"],"native down/up "+LABELS[index]):
        return false
    for e in observed:
        var p:Vector2=(Vector2(e["x"],e["y"])-vr.position)*factor
        if not check(not e["canceled"] and absf(p.x-float(request["x"]))<=2.0 and absf(p.y-float(request["y"]))<=2.0,"native physical mapping "+LABELS[index]):
            return false
    if not is_cancel:
        for e in mapped:
            if not check(e["cell"]==request["cell"] and not e["canceled"],"real GUI picked expected tile "+LABELS[index]):
                return false
    request["events"]=observed
    request["gui"]=mapped
    request["cancel_signals"]=cancel_count-cancel_start
    request["after"]=snapshot() if is_cancel else mapped[1]["snapshot"]
    touches.append(request)
    return true

func wait_idle(kind:String)->bool:
    var deadline:int=Time.get_ticks_msec()+20000
    while Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
        var d:Node=motion()
        if d!=null and d.get(kind).is_empty():
            return true
    return check(false,"natural playback completion "+kind)

func finish()->void:
    var report:Dictionary={"schema":1,"revision":EXPECTED_REVISION,"runtime_os":OS.get_name(),"android_feature":OS.has_feature("android"),
        "physical_phone":false,"scope":INPUT_SCOPE,"touches":touches,"frames":hashes,
        "observations":observations,"failures":failures}
    check(write_json(OUT+"receipt.json",report),"write final receipt")
    print("M03_ANDROID_LIVE_BOARD_PASS" if failures.is_empty() else "M03_ANDROID_LIVE_BOARD_FAIL")
    get_tree().quit(0 if failures.is_empty() else 1)

func _run()->void:
    var path:String=ProjectSettings.globalize_path(OUT)
    if not check(DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)==OK,"private output directory"):
        get_tree().quit(1)
        return
    if not check(OS.get_name()=="Android" and OS.has_feature("android"),"actual Android engine"):
        finish()
        return
    board=Board.new()
    add_child(board)
    board.set_process(false)
    board.set("ai_enabled",false)
    board.set("autosave_enabled",false)
    board.set("require_order_confirmation",true)
    view=View.new()
    add_child(view)
    var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),"corvette")
    var b:Dictionary=Roles.make_unit("b",1,Vector2i(4,2),"corvette")
    b["hp"]=1
    var remote:Dictionary=Roles.make_unit("remote",1,Vector2i(9,7),"corvette")
    baseline=Session.start([a,b,remote],water(),0,true)
    var expected_move:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    if not check(expected_move.get("valid",false),"independent move reference"):
        finish()
        return
    move_state=expected_move["state"]
    var expected_attack:Dictionary=Session.attack(move_state,"a","b")
    if not check(expected_attack.get("valid",false),"independent combat reference"):
        finish()
        return
    combat_state=expected_attack["state"]
    board.set("state",baseline.duplicate(true))
    board.set("selected_id","")
    await get_tree().process_frame
    if not check(view.call("open_from_board",board),"real live map"):
        finish()
        return
    # Only choose a QA camera framing; all orders still come through native UI.
    view.set("_look_at",Terrain.world_at(Vector2i(3,2)))
    view.set("_camera_size",12.0)
    view.call("_refresh_camera")
    var holder:Control=view.get("holder") as Control
    holder.gui_input.connect(on_map_input)
    var hud:Control=view.get("immersive_hud") as Control
    var cancel:Button=hud.get("order_cancel") as Button
    cancel.pressed.connect(func():cancel_count+=1)
    if not check(snapshot()["hidden_omitted"] and snapshot()["revision"]==EXPECTED_REVISION,"hidden enemy and authored model") or not await capture("initial"):
        finish()
        return
    var cells:Array[Vector2i]=[Vector2i(2,2),Vector2i(3,2),Vector2i(-1,-1),Vector2i(3,2),Vector2i(3,2),Vector2i(4,2),Vector2i(4,2)]
    for i in range(cells.size()):
        if not await wait_tap(i,cells[i]):
            finish()
            return
        var row:Dictionary=touches.back()["after"]
        match i:
            0:
                check(row["baseline"] and row["selected"]=="a" and row["pending"]=="","actual selection only")
            1,3:
                check(row["baseline"] and row["pending"]=="move" and row["pending_cell"]==[3,2] and row["moves"]==0,"move preview read-only")
                if i==1:
                    await capture("preview")
            2:
                check(row["baseline"] and row["pending"]=="" and row["moves"]==0,"actual cancel without state change")
                await capture("canceled")
            4:
                check(row["moved"] and row["pending"]=="" and row["moves"]==1,"one committed move and live wake")
                if not await wait_idle("_moves"):
                    finish()
                    return
                var ship:Node3D=scene().get_node_or_null("Unidad3D_a") as Node3D
                check(ship!=null and is_equal_approx(ship.position.x,3*Terrain.CELL) and not ship.get_node("Estela").visible and board.get("state")==move_state,"natural movement settles at authoritative tile")
                observations["move_completed"]=true
                await capture("moved")
            5:
                check(row["moved"] and row["pending"]=="attack" and row["pending_cell"]==[4,2] and row["pending_target"]=="b" and row["attacks"]==0,"attack preview read-only")
            6:
                check(row["combat"] and row["pending"]=="" and row["attacks"]==1 and row["wrecks"]==1 and row["wreck_node"] and not row["target_visible"],"one combat and separate confirmed wreck")
                if not await wait_idle("_attacks") or not await wait_idle("_wrecks"):
                    finish()
                    return
                await get_tree().process_frame
                check(not scene().has_node("Unidad3D_b") and not scene().has_node("EfectoHundimientoM03_b") and board.get("state")==combat_state,"natural fatal effect completion and exact final state")
                observations["combat_completed"]=true
                await capture("defeated")
        if not failures.is_empty():
            finish()
            return
    observations["final"]=snapshot()
    view.call("close_view")
    observations["disconnected"]=not board.is_connected("tactical_action_committed",view._record_m03_ai_action)
    check(observations["disconnected"] and touches.size()==7 and hashes.size()==5,"complete live input and disconnect inventory")
    finish()
