extends VBoxContainer
class_name TarvokaM04StudioControlsV1

# Native host-owned inspector; never creates a model, camera or battle order.
const Art=preload("res://scripts/ui/M04FrigateV1.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const SfxPlayer=preload("res://scripts/audio/SfxPlayerV1.gd")
const SfxMixer=preload("res://scripts/audio/SfxMixerV1.gd")
const LEVELS:=[6,8,13]
signal rebuild_requested(faction:int,lod:int)
var faction_picker:OptionButton
var lod_picker:OptionButton
var damage_picker:OptionButton
var _model:Node3D
var _faction:int=0
var _stage:int=0
var _action:String="idle"
var _phase:float=0.0
var _ambient:float=0.0
var _playing:bool=false
var _sink_started:bool=false
var _impact:bool=false
var _impact_started:bool=false
var _impact_phase:float=0.0
var _heavy:bool=false
var _sfx:SfxPlayer
var _action_scope:Dictionary={}
var _impact_scope:Dictionary={}
var _impact_audio:Dictionary={}
var _sink_fire:Dictionary={}
var _sink_fired:bool=false
var _sink_fire_started:bool=false
var _scan_fired:bool=false
var _qa_web:bool=false
var _qa_elapsed:float=0.0
var _qa_last:String=""
var _qa_serial:int=0
var _qa_action:String=""
var _qa_peak_impact:bool=false
var _qa_cues:Array[String]=[]

func _ready()->void:
    if faction_picker!=null:
        return
    _sfx=SfxPlayer.new()
    _sfx.prewarm_enabled=false
    add_child(_sfx)
    visibility_changed.connect(_audio_visibility_changed)
    if OS.has_feature("web"):
        _qa_web=bool(JavaScriptBridge.eval("new URLSearchParams(location.search).get('audio_qa')==='1' && /^[a-f0-9]{40}$/.test(new URLSearchParams(location.search).get('rev') || '')",true))
    if _qa_web:_sfx.cue_started.connect(_qa_on_cue)
    name="M04ControlesNativos"
    add_theme_constant_override("separation",6)
    faction_picker=OptionButton.new()
    faction_picker.name="Faccion"
    faction_picker.add_item("Neutral")
    for faction in Style.FACTIONS:
        faction_picker.add_item(str(faction["name"]))
    faction_picker.select(_faction+1)
    faction_picker.fit_to_longest_item=false
    _button(faction_picker)
    add_child(faction_picker)
    faction_picker.item_selected.connect(_selector_changed)
    var row:=HBoxContainer.new()
    add_child(row)
    lod_picker=OptionButton.new()
    lod_picker.name="LOD"
    for caption in ["LOD6 · Ligero","LOD8 · Táctico","LOD13 · Inspección"]:
        lod_picker.add_item(caption)
    lod_picker.select(LEVELS.find(int(_model.get_meta("m04_lod",13))) if _valid(_model) else 2)
    lod_picker.fit_to_longest_item=false
    _button(lod_picker)
    lod_picker.size_flags_stretch_ratio=2.0
    row.add_child(lod_picker)
    lod_picker.item_selected.connect(_selector_changed)
    damage_picker=OptionButton.new()
    damage_picker.name="Dano"
    for i in range(5):
        damage_picker.add_item("D%d"%i)
    damage_picker.select(_stage)
    damage_picker.fit_to_longest_item=false
    _button(damage_picker)
    row.add_child(damage_picker)
    damage_picker.item_selected.connect(select_damage)
    _pair("Navegar",func():play_action("move"),"Detener",stop)
    _pair("Radar",func():play_action("scan"),"Impacto ligero",func():play_impact(false))
    _pair("Impacto pesado",func():play_impact(true),"Hundimiento",func():play_action("sink"))
    _pair("Reparar",func():select_damage(0),"Daño crítico",func():select_damage(3))

func _button(button:BaseButton)->void:
    button.custom_minimum_size=Vector2(0,44)
    button.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _pair(a:String,first:Callable,b:String,second:Callable)->void:
    var row:=HBoxContainer.new()
    add_child(row)
    for item in [[a,first],[b,second]]:
        var button:=Button.new()
        button.name=item[0]
        button.text=item[0]
        button.clip_text=true
        _button(button)
        row.add_child(button)
        button.pressed.connect(item[1])

func _selector_changed(_index:int)->void:
    if faction_picker.selected>=0 and faction_picker.selected<faction_picker.item_count and lod_picker.selected>=0 and lod_picker.selected<LEVELS.size():
        rebuild_requested.emit(faction_picker.selected-1,LEVELS[lod_picker.selected])

func _valid(model:Node3D)->bool:
    if not is_instance_valid(model) or model.get_meta("m04_art_revision","")!=("1.3" if int(model.get_meta("m04_lod",-1))==13 else "1.2") or int(model.get_meta("m04_lod",-1)) not in LEVELS:
        return false
    for path in ["Buque","Buque/Sensor","Buque/Impact","Buque/Damage","Buque/Damage/Smoke","Buque/Damage/Flame","Wake"]:
        if not model.get_node_or_null(path) is Node3D:
            return false
    return true

func attach_model(model:Node3D,faction:int=-1)->bool:
    if not _valid(model) or faction< -1 or faction>=Style.FACTIONS.size() or int(model.get_meta("m04_faction",-2))!=faction:
        return false
    if is_instance_valid(_model) and _model!=model:
        _release(_model)
    _model=model
    _faction=faction
    if faction_picker!=null:
        faction_picker.select(faction+1)
        lod_picker.select(LEVELS.find(int(model.get_meta("m04_lod"))))
        damage_picker.select(_stage)
    Art.set_damage(_model,_stage)
    _apply()
    if _impact:
        Art.animate_impact(_model,_impact_phase,_heavy)
    return true

func _release(model:Node3D)->void:
    if _valid(model):
        Art.set_damage(model,int(model.get_meta("m04_damage",0)))

# Independent inspector owner. No tactical cue or static damage is emitted.
func _audio_actor_current()->bool:
    return SfxPlayer.tree_accepts_audio(_model) and _model.is_visible_in_tree() and _valid(_model)

func _audio_scope()->Dictionary:
    if not _audio_actor_current() or not SfxPlayer.tree_accepts_audio(_sfx) or not is_visible_in_tree() or SfxMixer.bus_muted(SfxMixer.SFX):
        return {}
    return {"epoch":_sfx.scope_epoch(),"generation":SfxMixer.mute_generation(SfxMixer.SFX)}

func _audio_current(scope:Dictionary)->bool:
    return not scope.is_empty() and _audio_actor_current() and SfxPlayer.tree_accepts_audio(_sfx) and is_visible_in_tree() and not SfxMixer.bus_muted(SfxMixer.SFX) and scope["epoch"]==_sfx.scope_epoch() and scope["generation"]==SfxMixer.mute_generation(SfxMixer.SFX)

func _cancel_audio()->void:
    if is_instance_valid(_sfx):
        _sfx.stop_all()
    _action_scope={}
    _impact_scope={}
    _impact_audio={}
    _sink_fire={}
    _sink_fired=false
    _sink_fire_started=false
    _scan_fired=false

func _audio_visibility_changed()->void:
    if not is_visible_in_tree():
        _cancel_audio()

func detach_model()->void:
    _cancel_audio()
    if is_instance_valid(_model):
        _release(_model)
    _model=null
    _reset(0)
    if damage_picker!=null:
        damage_picker.select(0)

func _exit_tree()->void:
    detach_model()

func _reset(stage:int)->void:
    _stage=stage
    _phase=1.0 if stage==4 else 0.0
    _action="sink" if stage==4 else "idle"
    _playing=false
    _sink_started=false
    _ambient=0.0
    _impact=false
    _impact_started=false
    _impact_phase=0.0
    _heavy=false

func select_damage(stage:int,record_action:bool=true)->void:
    if stage<0 or stage>4:
        return
    _cancel_audio()
    _reset(stage)
    if damage_picker!=null:
        damage_picker.select(stage)
    if _valid(_model):
        Art.set_damage(_model,stage)
        _apply()
    if record_action:_qa_note("damage_%d"%stage)

func play_action(action:String)->void:
    if not _valid(_model) or action not in ["move","scan","sink"] or (_stage==4 and action!="sink"):
        return
    _cancel_audio()
    if action=="sink":
        select_damage(4,false)
    _action=action
    _phase=0.0
    _playing=true
    _sink_started=false
    _apply()
    _action_scope=_audio_scope()
    _qa_note(action)
    if action=="move" and _audio_current(_action_scope) and (_model.get_node("Wake") as Node3D).is_visible_in_tree():
        _sfx.play_cue("ship_heavy",-20.0,-1.0)

func stop()->void:
    _cancel_audio()
    _qa_note("stop")
    _playing=false
    _impact=false
    _impact_phase=1.0
    if _valid(_model):
        Art.animate_impact(_model,1.0,_heavy)
        if _stage<4:
            _action="idle"
            _phase=0.0
        _apply()

func play_impact(heavy:bool=false)->void:
    if not _valid(_model) or _stage==4:
        return
    if is_instance_valid(_sfx):
        _sfx.stop_cue(_impact_audio)
    _impact_audio={}
    _impact_scope=_audio_scope()
    _heavy=heavy
    _impact=true
    _impact_started=false
    _impact_phase=0.0
    Art.animate_impact(_model,0.0,heavy)
    _qa_note("impact_heavy" if heavy else "impact_light")
    if _qa_web:
        _qa_peak_impact=(_model.get_node("Buque/Impact/Flash") as Node3D).is_visible_in_tree()

func _apply()->void:
    if not _valid(_model):
        return
    if _stage==4:
        var body:=_model.get_node("Buque") as Node3D
        body.rotation.z=0.25*_phase
        body.position.y=-0.36*_phase
    else:
        Art.animate(_model,_ambient+(_phase if _action=="scan" else 0.0))
        Art.animate_motion(_model,_phase,_action=="move" and _playing)

func _process(delta:float)->void:
    advance_preview(delta)
    _qa_tick(delta)

func advance_preview(delta:float)->void:
    if not _valid(_model):
        if not _action_scope.is_empty() or not _impact_scope.is_empty():
            _cancel_audio()
        return
    # Stop indefinite motor/fire and invalidate pending markers if the model
    # was removed or hidden independently of its controls. A later attach or
    # show cannot resurrect that retired sound scope.
    if (not _action_scope.is_empty() or not _impact_scope.is_empty()) and not _audio_actor_current():
        _cancel_audio()
    if not is_finite(delta) or delta<=0.0:
        return
    if _playing:
        if _action=="sink":
            var next:float=minf(1.0,_phase+minf(delta,3.0)*0.65)
            if not _sink_started and next>=1.0:
                next=0.5
            _sink_started=true
            _phase=next
            _playing=_phase<1.0
        else:
            _phase=fposmod(_phase+minf(delta,1.0)*2.0,TAU)
    if _stage<4 and (_playing or _stage>=3):
        _ambient=fposmod(_ambient+minf(delta,1.0)*1.8,TAU)
    _apply()
    if _action=="scan" and _playing and not _scan_fired and _phase>0.0:
        _scan_fired=true
        if _audio_current(_action_scope):
            _sfx.play_cue("radar",-22.0)
    if _action=="sink" and is_instance_valid(_sfx):
        var flame:=_model.get_node("Buque/Damage/Flame") as Node3D
        if not _sink_fire_started and _playing and _phase>0.0 and _phase<0.75 and flame.is_visible_in_tree() and _audio_current(_action_scope):
            _sink_fire_started=true
            _sink_fire=_sfx.play_cue("fire_loop",-30.0,-1.0)
        if not _sink_fired and _phase>=0.24:
            _sink_fired=true
            if _audio_current(_action_scope):
                _sfx.play_cue("sinking_hull",-15.0)
        if not _audio_current(_action_scope) or _phase>=0.75 or not _playing or not flame.is_visible_in_tree():
            _sfx.stop_cue(_sink_fire)
            _sink_fire={}
    if _impact:
        var next:float=minf(1.0,_impact_phase+minf(delta,2.0)*2.0)
        if not _impact_started and next>=1.0:
            next=0.3
        var first:bool=not _impact_started
        _impact_started=true
        _impact_phase=next
        Art.animate_impact(_model,_impact_phase,_heavy)
        if _qa_web:
            _qa_peak_impact=_qa_peak_impact or (_model.get_node("Buque/Impact/Flash") as Node3D).is_visible_in_tree()
        if first and (_model.get_node("Buque/Impact") as Node3D).is_visible_in_tree() and _audio_current(_impact_scope):
            _impact_audio=_sfx.play_cue("explosion_heavy" if _heavy else "impact_metal",-13.0)
        if _impact_phase>=1.0:
            _impact=false

# Read-only receipt for the real composed Web Studio. Coordinates refer to
# actual native Control rectangles, including clipping; no browser action API.
func _qa_note(kind:String)->void:
    if not _qa_web:return
    _qa_serial+=1
    _qa_action=kind
    _qa_peak_impact=false
    _qa_cues.clear()

func _qa_on_cue(cue:String)->void:
    if _qa_web and _qa_cues.size()<32:_qa_cues.append(cue)

func _qa_rect(control:Control,clipped:bool)->Array:
    if not is_instance_valid(control) or not control.is_visible_in_tree():return []
    var screen:Rect2=get_viewport().get_visible_rect()
    var bounds:Rect2=control.get_global_rect()
    if clipped:
        bounds=bounds.intersection(screen)
        var parent:Node=control.get_parent()
        while parent!=null:
            if parent is Control and (parent as Control).clip_contents:
                bounds=bounds.intersection((parent as Control).get_global_rect())
            parent=parent.get_parent()
    if not screen.has_area() or not bounds.has_area():return []
    var a:Vector2=(bounds.position-screen.position)/screen.size
    var b:Vector2=(bounds.end-screen.position)/screen.size
    return [a.x,a.y,b.x,b.y]

func _qa_snapshot()->Dictionary:
    if not is_visible_in_tree() or not _audio_actor_current():return {}
    var buttons:Dictionary={}
    var keys:Dictionary={"Navegar":"move","Detener":"stop","Radar":"scan","Impacto ligero":"impact_light","Impacto pesado":"impact_heavy","Hundimiento":"sink","Reparar":"damage_0","Daño crítico":"damage_3"}
    for node in find_children("*","Button",true,false):
        var button:=node as Button
        var key:String=str(keys.get(button.text,""))
        if not key.is_empty() and not button.disabled:
            var width:float=button.get_theme_font("font").get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
            var padding:float=button.get_theme_stylebox("normal").get_minimum_size().x
            buttons[key]={"full":_qa_rect(button,false),"visible":_qa_rect(button,true),"label_fits":button.size.x>=width+padding}
    var info:Dictionary={"role":"m04_frigate","buttons":buttons,"scroll":[],"scrollbar":{}}
    var parent:Node=get_parent()
    while parent!=null:
        if parent is ScrollContainer:
            var scroll:=parent as ScrollContainer
            info["scroll"]=_qa_rect(scroll,true)
            var bar:VScrollBar=scroll.get_v_scroll_bar()
            if is_instance_valid(bar) and bar.is_visible_in_tree():
                info["scrollbar"]={"rect":_qa_rect(bar,true),"value":bar.value,"min":bar.min_value,"max":bar.max_value,"page":bar.page}
            break
        parent=parent.get_parent()
    info["state"]={"actor":str(_model.get_instance_id()),"lod":int(_model.get_meta("m04_lod")),"stage":_stage,
        "playing":_playing,"pose_kind":_action,"progress":_phase,"impact":_impact,"impact_phase":_impact_phase,
        "wake":(_model.get_node("Wake") as Node3D).is_visible_in_tree(),
        "sensor":(_model.get_node("Buque/Sensor") as Node3D).rotation.y,
        "fire":(_model.get_node("Buque/Damage/Flame") as Node3D).is_visible_in_tree()}
    info["last"]={"serial":_qa_serial,"action":_qa_action,"peak_impact":_qa_peak_impact,"cues":_qa_cues.duplicate()}
    return info

func _qa_tick(delta:float)->void:
    if not _qa_web:return
    _qa_elapsed+=maxf(delta,0.0)
    if _qa_elapsed<0.10:return
    _qa_elapsed=0.0
    var encoded:String=JSON.stringify(_qa_snapshot())
    if encoded!=_qa_last:
        JavaScriptBridge.eval("window.__tarvokaM04Audio="+encoded,true)
        _qa_last=encoded
