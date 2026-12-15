extends VBoxContainer
class_name TarvokaM04StudioControlsV1

# Native host-owned inspector; never creates a model, camera or battle order.
const Art=preload("res://scripts/ui/M04FrigateV1.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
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

func _ready()->void:
    if faction_picker!=null:
        return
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

func detach_model()->void:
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

func select_damage(stage:int)->void:
    if stage<0 or stage>4:
        return
    _reset(stage)
    if damage_picker!=null:
        damage_picker.select(stage)
    if _valid(_model):
        Art.set_damage(_model,stage)
        _apply()

func play_action(action:String)->void:
    if not _valid(_model) or action not in ["move","scan","sink"] or (_stage==4 and action!="sink"):
        return
    if action=="sink":
        select_damage(4)
    _action=action
    _phase=0.0
    _playing=true
    _sink_started=false
    _apply()

func stop()->void:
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
    _heavy=heavy
    _impact=true
    _impact_started=false
    _impact_phase=0.0
    Art.animate_impact(_model,0.0,heavy)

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

func advance_preview(delta:float)->void:
    if not _valid(_model) or not is_finite(delta) or delta<=0.0:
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
    if _impact:
        var next:float=minf(1.0,_impact_phase+minf(delta,2.0)*2.0)
        if not _impact_started and next>=1.0:
            next=0.3
        _impact_started=true
        _impact_phase=next
        Art.animate_impact(_model,_impact_phase,_heavy)
        if _impact_phase>=1.0:
            _impact=false
