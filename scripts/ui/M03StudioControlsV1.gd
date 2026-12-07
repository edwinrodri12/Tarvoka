extends VBoxContainer
class_name TarvokaM03StudioControlsV1

# Host-owned quick panel; no private viewport, scene, gameplay or transport.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const Frame=preload("res://scripts/ui/M03StudioFrameV1.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const LEVELS:=[6,8,13]
# Studio preview only: give the short impact readable screen time even
# on a low-frame-rate WebGL device. The battle animation is unchanged.
const BULLET_PREVIEW_RATE:float=0.75
signal rebuild_requested(faction:int,lod:int)

var faction_picker:OptionButton
var lod_picker:OptionButton
var damage_picker:OptionButton
var _model:Node3D
var _stage:int=0
var _action:String="idle"
var _phase:float=0.0
var _ambient:float=0.0
var _playing:bool=false
var _started:bool=false
var _attack_flash_seen:bool=false
var _impact_wave_seen:bool=false
var _impact_bullet_seen:bool=false
var _impact:String=""
var _impact_phase:float=0.0
var _impact_started:bool=false

func _ready()->void:
    if faction_picker!=null:
        return
    name="M03ControlesNativos"
    add_theme_constant_override("separation",6)
    faction_picker=OptionButton.new()
    faction_picker.name="Faccion"
    faction_picker.add_item("Neutral")
    for faction in Style.FACTIONS:
        faction_picker.add_item(str(faction["name"]))
    faction_picker.select(1)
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
    lod_picker.select(2)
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
    _pair("NAVEGAR",func():play_action("move"),"DETENER",stop)
    _pair("ATACAR",func():play_action("attack"),"HUNDIMIENTO",func():play_action("sink"))
    _pair("IMPACTO",func():play_impact("bullet"),"EXPLOSIÓN",func():play_impact("explosive"))
    _pair("REPARAR",func():select_damage(0),"REINICIAR",reset_preview)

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

func attach_model(model:Node3D)->bool:
    if not is_instance_valid(model) or not model.has_meta("m03_art_revision") or not model.has_node("Buque/TorreProa/DestelloProa"):
        return false
    _model=model
    if faction_picker!=null:
        faction_picker.select(int(model.get_meta("m03_faction",-1))+1)
    if lod_picker!=null:
        lod_picker.select(LEVELS.find(int(model.get_meta("m03_lod",13))))
    Art.set_damage(_model,_stage,_phase if _stage==4 else 0.0)
    _apply()
    if _stage in [2,3]:
        Art.animate_damage(_model,_ambient)
    if not _impact.is_empty():
        _orient_impact()
        Art.pose_impact(_model,_impact,_impact_phase)
    return true

func detach_model()->void:
    stop()
    _model=null
    _playing=false
    _started=false
    _impact=""
    _impact_phase=0.0
    _impact_started=false
    _action="sink" if _stage==4 else "idle"
    if _stage!=4:
        _phase=0.0

func _orient_impact()->void:
    if not is_instance_valid(_model) or not _model.is_inside_tree():
        return
    var camera:Camera3D=_model.get_viewport().get_camera_3d()
    Frame.set_preview_impact_side(_model,Frame.preview_impact_side(_model,camera))

func _clear_impact()->void:
    if not _impact.is_empty() and is_instance_valid(_model):
        Art.pose_impact(_model,_impact,1.0)
        Frame.set_preview_impact_side(_model,1)
    _impact=""
    _impact_phase=0.0
    _impact_started=false
    _impact_wave_seen=false
    _impact_bullet_seen=false

func select_damage(stage:int)->void:
    if stage<0 or stage>4:
        return
    _clear_impact()
    _stage=stage
    _action="sink" if stage==4 else "idle"
    _phase=0.5 if stage==4 else 0.0
    _ambient=0.0
    _playing=false
    _started=false
    _attack_flash_seen=false
    if damage_picker!=null:
        damage_picker.select(stage)
    if is_instance_valid(_model):
        Art.set_damage(_model,stage,_phase if stage==4 else 0.0)

func reset_preview()->void:
    select_damage(0)
    stop()

func play_action(action:String)->void:
    if not is_instance_valid(_model) or action not in ["move","attack","sink"] or (_stage==4 and action!="sink"):
        return
    if action=="sink":
        select_damage(4)
    _action=action
    _phase=0.0
    _started=false
    _attack_flash_seen=false
    _playing=true
    _apply()

func play_impact(kind:String)->void:
    if not is_instance_valid(_model) or _stage==4 or kind not in ["bullet","explosive"]:
        return
    _impact=kind
    _impact_phase=0.0
    _impact_started=false
    _impact_wave_seen=false
    _impact_bullet_seen=false
    _orient_impact()
    Art.pose_impact(_model,kind,0.0)

func stop()->void:
    _playing=false
    _started=false
    _clear_impact()
    if _stage!=4:
        _action="idle"
        _phase=0.0
        _apply()

func _apply()->void:
    if not is_instance_valid(_model):
        return
    if _stage==4:
        Art.set_damage(_model,4,_phase)
    else:
        Art.pose(_model,_action,_phase)

func _process(delta:float)->void:
    if not is_instance_valid(_model) or not is_finite(delta) or delta<=0.0:
        return
    if _playing:
        if _action=="move":
            _phase=fposmod(_phase+delta*0.75,1.0)
        else:
            var next:float=minf(1.0,_phase+delta*(0.42 if _action=="sink" else 1.0))
            # Preserve one visible phase even after a delayed frame.
            if _action=="attack" and not _attack_flash_seen and next>=0.42:
                next=0.25
            elif _action=="sink" and not _started and next>=1.0:
                next=0.5
            if _action=="attack" and next>0.12 and next<0.42:
                _attack_flash_seen=true
            _started=true
            _phase=next
            _playing=_phase<1.0
        _apply()
        if not _playing and _action=="attack":
            _action="idle"
            _phase=0.0
            _apply()
    if _stage in [2,3]:
        _ambient=fposmod(_ambient+delta*0.65,1.0)
        Art.animate_damage(_model,_ambient)
    if not _impact.is_empty():
        var end:float=0.35 if _impact=="bullet" else 1.0
        var next:float=minf(1.0,_impact_phase+delta*(BULLET_PREVIEW_RATE if _impact=="bullet" else 1.0))
        # An early near-zero frame must not consume the visible-phase
        # guarantee. Preserve the substantive hit even after later stalls.
        if _impact=="bullet" and not _impact_bullet_seen and next>=end:
            next=0.14
        elif _impact=="explosive" and not _impact_wave_seen and next>=1.0:
            next=0.25
        if _impact=="bullet" and next>=0.08 and next<end:
            _impact_bullet_seen=true
        if _impact=="explosive" and next>0.05 and next<1.0:
            _impact_wave_seen=true
        _impact_started=true
        _impact_phase=next
        Art.pose_impact(_model,_impact,_impact_phase)
        if _impact_phase>=end:
            _clear_impact()
