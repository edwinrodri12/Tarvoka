extends VBoxContainer
class_name TarvokaM08StudioControlsV1

# Host-owned inspector panel. Does not create a model, viewport or battle order.
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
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
var _sfx: SfxPlayer
var _impact_audio: Dictionary={}
var _sink_audio_started: bool=false
var _sink_fire: Dictionary={}
var _sink_fire_started: bool=false
var _sink_scope: Dictionary={}
var _impact_scope: Dictionary={}
var _action_scope: Dictionary={}

func _ready()->void:
    if faction_picker!=null:
        return
    _sfx=SfxPlayer.new()
    _sfx.prewarm_enabled=false
    add_child(_sfx)
    visibility_changed.connect(_audio_visibility_changed)
    name="M08ControlesNativos"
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
    lod_picker.select(LEVELS.find(int(_model.get_meta("m08_lod",13))) if _valid(_model) else 2)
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
    _pair("Explorar",func():play_action("scan"),"Impacto",play_impact)
    _pair("Hundimiento",func():play_action("sink"),"Reparar",func():select_damage(0))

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
    if faction_picker==null or lod_picker==null:
        return
    if faction_picker.selected>=0 and faction_picker.selected<faction_picker.item_count and lod_picker.selected>=0 and lod_picker.selected<LEVELS.size():
        rebuild_requested.emit(faction_picker.selected-1,LEVELS[lod_picker.selected])

func _valid(model:Node3D)->bool:
    if not is_instance_valid(model) or not model.has_meta("m08_art_revision") or int(model.get_meta("m08_lod",-1)) not in LEVELS:
        return false
    for path in ["Buque","Buque/SensorGiratorio","Buque/Impacto","Buque/Dano","Buque/Dano/Marca","Buque/Dano/Humo","Buque/Dano/Fuego","Buque/Propulsor_-1/Rotor","Buque/Propulsor_1/Rotor","Estela"]:
        if not model.get_node_or_null(path) is Node3D:
            return false
    return true

func attach_model(model:Node3D,faction:int=-1)->bool:
    if not _valid(model) or faction< -1 or faction>=Style.FACTIONS.size():
        return false
    if not is_instance_valid(_model) or _model!=model:
        _disconnect_model_audio_signals()
        if is_instance_valid(_model):
            _release(_model)
        _model=model
        _model.visibility_changed.connect(_audio_visibility_changed)
        _model.tree_exiting.connect(_audio_model_exiting)
    _faction=faction
    if faction_picker!=null:
        faction_picker.select(faction+1)
        lod_picker.select(LEVELS.find(int(model.get_meta("m08_lod"))))
        damage_picker.select(_stage)
    Art.set_damage(_model,_stage,_phase if _stage==4 else 0.0)
    _apply()
    if _stage in [2,3]:
        Art.animate_damage(_model,_ambient)
    if _impact:
        Art.pose_impact(_model,_impact_phase)
    _audio_visibility_changed()
    return true

func _release(model:Node3D)->void:
    if _valid(model) and int(model.get_meta("m08_damage",0))<4:
        Art.pose(model,"idle",0.0)
        Art.pose_impact(model,1.0)

# Audio follows the actual visible actor, not a detached art resource.
# Model signals are rebound on replacement; old models cannot stop new audio.
func _audio_actor_current()->bool:
    return is_instance_valid(_model) and is_instance_valid(_sfx) and SfxPlayer.tree_accepts_audio(self) and is_visible_in_tree() and SfxPlayer.tree_accepts_audio(_model) and _model.is_visible_in_tree() and SfxPlayer.tree_accepts_audio(_sfx)

func _disconnect_model_audio_signals()->void:
    if not is_instance_valid(_model):
        return
    if _model.visibility_changed.is_connected(_audio_visibility_changed):
        _model.visibility_changed.disconnect(_audio_visibility_changed)
    if _model.tree_exiting.is_connected(_audio_model_exiting):
        _model.tree_exiting.disconnect(_audio_model_exiting)

func _audio_model_exiting()->void:
    _cancel_preview_audio()

func _audio_visibility_changed()->void:
    if not _audio_actor_current():
        _cancel_preview_audio()

func _preview_audio_scope()->Dictionary:
    if not _audio_actor_current() or not _sfx.accepts_scope() or SfxMixer.bus_muted(SfxMixer.SFX):
        return {}
    return {"epoch":_sfx.scope_epoch(),"generation":SfxMixer.mute_generation(SfxMixer.SFX)}

func _preview_audio_current(scope:Dictionary)->bool:
    return not scope.is_empty() and _audio_actor_current() and _sfx.accepts_scope() and not SfxMixer.bus_muted(SfxMixer.SFX) and scope["epoch"]==_sfx.scope_epoch() and scope["generation"]==SfxMixer.mute_generation(SfxMixer.SFX)

func _cancel_preview_audio()->void:
    if is_instance_valid(_sfx):
        _sfx.stop_all()
    _impact_audio={}
    _sink_audio_started=false
    _sink_fire={}
    _sink_fire_started=false
    _sink_scope={}
    _impact_scope={}
    _action_scope={}

func detach_model()->void:
    _cancel_preview_audio()
    _disconnect_model_audio_signals()
    if is_instance_valid(_model):
        _release(_model)
    _model=null
    _reset(0,0.0)
    if damage_picker!=null:
        damage_picker.select(0)

func _exit_tree()->void:
    detach_model()

func _reset(stage:int,phase:float)->void:
    _stage=stage
    _phase=phase
    _action="sink" if stage==4 else "idle"
    _playing=false
    _sink_started=false
    _ambient=0.0
    _impact=false
    _impact_started=false
    _impact_phase=0.0

func select_damage(stage:int)->void:
    if stage<0 or stage>4:
        return
    _cancel_preview_audio()
    _reset(stage,.5 if stage==4 else 0.0)
    if damage_picker!=null:
        damage_picker.select(stage)
    if _valid(_model):
        Art.set_damage(_model,_stage,_phase if stage==4 else 0.0)

func play_action(action:String)->void:
    if not _valid(_model) or action not in ["move","scan","sink"]:
        return
    if _stage==4 and action!="sink":
        return
    _cancel_preview_audio()
    if action=="sink":
        select_damage(4)
    _action=action
    _phase=0.0
    _playing=true
    _sink_started=false
    _apply()
    _action_scope=_preview_audio_scope()
    if _preview_audio_current(_action_scope):
        if action=="move" and (_model.get_node("Estela") as Node3D).is_visible_in_tree():
            _sfx.play_cue("boat_light",-20.0,-1.0)
        elif action=="scan":
            _sfx.play_cue("radar",-20.0)
        elif action=="sink":
            _sink_scope=_action_scope.duplicate()

func stop()->void:
    _cancel_preview_audio()
    _playing=false
    _sink_started=false
    _impact=false
    _impact_started=false
    _impact_phase=0.0
    if _valid(_model) and _stage<4:
        _action="idle"
        _phase=0.0
        Art.pose_impact(_model,1.0)
        _apply()

func play_impact()->void:
    if not _valid(_model) or _stage==4:
        return
    if is_instance_valid(_sfx):
        _sfx.stop_cue(_impact_audio)
    _impact_audio={}
    _impact_scope=_preview_audio_scope()
    _impact=true
    _impact_started=false
    _impact_phase=0.0
    Art.pose_impact(_model,0.0)

func _apply()->void:
    if not _valid(_model):
        return
    if _stage==4:
        Art.set_damage(_model,4,_phase)
    else:
        Art.pose(_model,_action,_phase)

func _process(delta:float)->void:
    advance_preview(delta)

func advance_preview(delta:float)->void:
    if not _valid(_model):
        _disconnect_model_audio_signals()
        # An unused hidden inspector must not poll or clear all voices every frame.
        if _playing or _impact or _stage!=0 or _action!="idle":
            _cancel_preview_audio()
            _reset(0,0.0)
        _model=null
        return
    if (not _action_scope.is_empty() or not _impact_scope.is_empty() or not _sink_scope.is_empty()) and not _audio_actor_current():
        _cancel_preview_audio()
    if not is_finite(delta) or delta<=0.0:
        return
    if _playing:
        if _action=="sink":
            var next:float=minf(1.0,_phase+minf(delta,3.0)*.65)
            if not _sink_started and next>=1.0:
                next=.5
            _sink_started=true
            _phase=next
            _playing=_phase<1.0
        else:
            _phase=fposmod(_phase+minf(delta,1.0)*.5,1.0)
        _apply()
        if _action=="sink" and is_instance_valid(_sfx):
            # Only an animated, visibly burning hull may start these cues.
            # Static damage selection and a same-phase LOD rebuild stay silent.
            var flame:=_model.get_node_or_null("Buque/Dano/Fuego") as Node3D
            if not _sink_fire_started and _phase<0.75 and flame!=null and flame.is_visible_in_tree() and _preview_audio_current(_sink_scope):
                _sink_fire_started=true
                _sink_fire=_sfx.play_cue("fire_loop",-30.0,-1.0)
            if not _sink_audio_started and _phase>=0.20:
                _sink_audio_started=true
                if _preview_audio_current(_sink_scope):
                    _sfx.play_cue("sinking_hull",-14.0)
            if not _preview_audio_current(_sink_scope) or _phase>=0.75 or not _playing or flame==null or not flame.is_visible_in_tree():
                _sfx.stop_cue(_sink_fire)
                _sink_fire={}
    if _stage in [2,3]:
        _ambient=fposmod(_ambient+minf(delta,1.0)*.8,1.0)
        Art.animate_damage(_model,_ambient)
    if _impact:
        var next:float=minf(1.0,_impact_phase+minf(delta,2.0)*2.0)
        if not _impact_started and next>=1.0:
            next=.4
        _impact_phase=next
        Art.pose_impact(_model,_impact_phase)
        # First visible impact frame, never the command or a static pose.
        if not _impact_started and _preview_audio_current(_impact_scope) and (_model.get_node("Buque/Impacto") as Node3D).is_visible_in_tree():
            _impact_audio=_sfx.play_cue("impact_water",-13.0)
        _impact_started=true
        if _impact_phase>=1.0:
            _impact=false
