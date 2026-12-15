extends SceneTree

const Art=preload("res://scripts/ui/M04FrigateV1.gd")
const Controls=preload("res://scripts/ui/M04StudioControlsV1.gd")
const Frame=preload("res://scripts/ui/M04StudioFrameV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Retirement=preload("res://tests/helpers/NativePlaybackRetirement.gd")
var retirement:=Retirement.new()
var cue_counts:Dictionary={}
var retirement_timeout:=false
var failures:int=0
var fits:int=0
var poses:int=0
var requests:Array=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M04 studio: "+label)

func _record_native_playback(cue:String,player:Node)->void:
    var count:int=0
    for voice in player._voices:
        if is_instance_valid(voice) and voice.get_meta("cue","")==cue and voice.playing:
            if retirement.remember(voice,cue):count+=1
    check(count==1,"one actual playback object for "+cue)
    cue_counts[cue]=int(cue_counts.get(cue,0))+1

func _settle_native_retirement(label:String)->void:
    check(Mixer.managed_voice_count()==0,"zero reservations at "+label)
    # Once a timeout has been recorded, retain the failed evidence and
    # continue the visual matrix rather than spend its entire budget waiting.
    if retirement_timeout:return
    var pending:Array[String]=await retirement.drain(self)
    if not pending.is_empty():
        retirement_timeout=true
        check(false,"native playback not released at "+label+": "+str(pending))

func within(model:Node3D,cam:Camera3D,view:SubViewport)->bool:
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        var box:AABB=part.get_aabb()
        for i in range(8):
            var p:Vector3=part.to_global(box.get_endpoint(i))
            var xy:Vector2=cam.unproject_position(p)
            var depth:float=-cam.to_local(p).z
            if not xy.is_finite() or xy.x<0.0 or xy.y<0.0 or xy.x>view.size.x or xy.y>view.size.y or depth<=cam.near or depth>=cam.far:
                return false
    for item in model.find_children("*","Sprite3D",true,false):
        var sprite:=item as Sprite3D
        if not sprite.is_visible_in_tree() or sprite.texture==null:
            continue
        var dim:Vector2=Vector2(sprite.texture.get_size())*sprite.pixel_size
        var basis:Basis=sprite.global_transform.basis
        var radius:float=dim.length()*0.5*maxf(basis.x.length(),maxf(basis.y.length(),basis.z.length()))
        for i in range(8):
            var p:Vector3=sprite.global_position+Vector3(1 if (i & 1)!=0 else -1,1 if (i & 2)!=0 else -1,1 if (i & 4)!=0 else -1)*radius
            var xy:Vector2=cam.unproject_position(p)
            var depth:float=-cam.to_local(p).z
            if not xy.is_finite() or xy.x<0.0 or xy.y<0.0 or xy.x>view.size.x or xy.y>view.size.y or depth<=cam.near or depth>=cam.far:
                return false
    return true

func _run()->void:
    var panel:=Controls.new()
    root.add_child(panel)
    panel.set_process(false)
    panel._sfx.cue_started.connect(_record_native_playback.bind(panel._sfx))
    panel.rebuild_requested.connect(func(faction:int,lod:int):requests.append(Vector2i(faction,lod)))
    check(panel.faction_picker.item_count==9 and panel.lod_picker.item_count==3 and panel.damage_picker.item_count==5,"all selectors")
    var buttons:=panel.find_children("*","BaseButton",true,false)
    check(buttons.size()==11,"all eleven native controls")
    for button in buttons:
        check((button as BaseButton).custom_minimum_size.y>=44.0,"44px minimum touch")
    panel.faction_picker.select(6)
    panel.lod_picker.select(1)
    panel.lod_picker.item_selected.emit(1)
    check(requests==[Vector2i(5,8)],"selector emits exact request")
    var view:=SubViewport.new()
    view.size=Vector2i(1000,750)
    view.own_world_3d=true
    root.add_child(view)
    var cam:=Camera3D.new()
    cam.near=0.5
    cam.far=24.0
    view.add_child(cam)
    cam.current=true
    for lod in [6,8,13]:
        panel.select_damage(0)
        var model:=Art.build(5,lod)
        view.add_child(model)
        var before:Transform3D=model.transform
        var points:PackedVector3Array=Frame.capture_new_model(model)
        check(points.size()>100 and model.transform==before and model.get_meta("m04_damage")==0,"read-only fresh envelope")
        check(panel.attach_model(model,5),"actual faction attach")
        check(not panel.attach_model(model,4),"wrong faction rejected")
        for size in [Vector2i(1000,750),Vector2i(1280,720),Vector2i(844,390)]:
            view.size=size
            for yaw in [-0.55,0.6,2.4]:
                model.rotation.y=yaw
                var placement:Transform3D=model.transform
                for aspect in [Camera3D.KEEP_WIDTH,Camera3D.KEEP_HEIGHT]:
                    cam.keep_aspect=aspect
                    check(Frame.fit(cam,model,view,points,1.0),"shared camera fits")
                    fits+=1
                    panel.select_damage(0)
                    panel.play_action("move")
                    for delta in [0.08,0.25,0.5]:
                        panel.advance_preview(delta)
                        check(within(model,cam,view),"navigating inside frame")
                        poses+=1
                    panel.stop()
                    check(not (model.get_node("Wake") as Node3D).visible,"stop hides wake")
                    await _settle_native_retirement("move %d"%fits)
                    panel.select_damage(3)
                    panel.play_impact(true)
                    for delta in [0.10,0.17,0.20,0.24]:
                        panel.advance_preview(delta)
                        check(within(model,cam,view),"animated damage and impact inside frame")
                        poses+=1
                    check(not (model.get_node("Buque/Impact") as Node3D).visible,"impact expired")
                    panel.play_action("sink")
                    await _settle_native_retirement("impact %d"%fits)
                    panel.advance_preview(3.0)
                    check(is_equal_approx((model.get_node("Buque") as Node3D).position.y,-0.18),"long frame retains intermediate sinking")
                    check(within(model,cam,view),"intermediate sink inside frame")
                    poses+=1
                    panel.advance_preview(3.0)
                    check(is_equal_approx((model.get_node("Buque") as Node3D).position.y,-0.36),"sink end")
                    check(within(model,cam,view),"final sink inside frame")
                    poses+=1
                    check(Frame.capture_new_model(model).is_empty(),"nonfresh model rejected")
                    panel.select_damage(0)
                    check(model.transform==placement and (model.get_node("Buque") as Node3D).transform==Transform3D.IDENTITY,"repair preserves authoritative placement")
                    await _settle_native_retirement("sink %d"%fits)
        panel.detach_model()
        check(not (model.get_node("Wake") as Node3D).visible,"detach stops FX")
        model.free()
    var first:=Art.build(5,13)
    var second:=Art.build(2,8)
    view.add_child(first)
    view.add_child(second)
    check(panel.attach_model(first,5),"replacement initial")
    panel.select_damage(3)
    panel.play_impact(false)
    panel.advance_preview(0.12)
    check(panel.attach_model(second,2) and second.get_meta("m04_damage")==3,"replacement preserves stage")
    check((second.get_node("Buque/Impact") as Node3D).visible and not (first.get_node("Buque/Impact") as Node3D).visible,"replacement transfers live effect")
    panel.detach_model()
    check(not (second.get_node("Wake") as Node3D).visible,"replacement detach clears visual motion")
    await _settle_native_retirement("replacement impact")
    # Destroy the real panel while its motor is active; no pre-stop.
    check(panel.attach_model(second,2),"reattach before live owner destruction")
    panel.select_damage(0)
    panel.play_action("move")
    panel.advance_preview(.2)
    check((second.get_node("Wake") as Node3D).visible,"active wake before panel exit")
    check(Mixer.managed_voice_count()>0,"active native audio before panel exit")
    var retiring_player:WeakRef=weakref(panel._sfx)
    panel.free()
    check(retiring_player.get_ref()==null,"panel frees owned audio player synchronously")
    check(not (second.get_node("Wake") as Node3D).visible,"panel exit clears wake")
    check(Mixer.managed_voice_count()==0,"panel exit releases all mixer reservations synchronously")
    first.free()
    second.free()
    view.free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"no retained mixer reservation after native drain")
    var final_pending:Array[String]=await retirement.drain(self,2000)
    check(final_pending.is_empty() and retirement.observed==retirement.released,"all actual native playback references released: "+str(final_pending))
    check(cue_counts=={"ship_heavy":55,"explosion_heavy":54,"fire_loop":54,"sinking_hull":54,"impact_metal":1} and retirement.observed==218,"all 218 expected native playbacks observed")
    print("M04_NATIVE_RETIREMENT observed=",retirement.observed," released=",retirement.released," timeouts=",int(retirement_timeout))
    check(fits==54 and poses==486,"matrix count")
    if failures==0:
        print("PASS M04 studio: 54 camera fits, 486 animated poses, touch controls and transactional model replacement")
    quit(0 if failures==0 else 1)
