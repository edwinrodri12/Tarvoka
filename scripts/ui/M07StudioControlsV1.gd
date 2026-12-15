extends VBoxContainer
class_name TarvokaM07StudioControlsV1

# Mount this panel in the existing unified 3D Studio quick panel.
# The host owns the viewport and model lifetime; no second viewer or scene.
const Art = preload("res://scripts/ui/M07LandingShipV1.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const LEVELS := [6,8,13]
signal rebuild_requested(faction: int, detail: int)

var faction_picker: OptionButton
var lod_picker: OptionButton
var damage_picker: OptionButton
var _model: Node3D
var _stage: int=0
var _action: String="idle"
var _phase: float=0.0
var _ambient: float=0.0
var _playing: bool=false
var _action_started: bool=false
var _queued_action: String=""
var _impact_kind: String=""
var _impact_phase: float=0.0
var _impact_started: bool=false

const SfxPlayer=preload("res://scripts/audio/SfxPlayerV1.gd")
var _sfx: Node

func _ready() -> void:
    if faction_picker!=null:
        return
    _sfx=SfxPlayer.new()
    add_child(_sfx)
    name="M07ControlesNativos"
    add_theme_constant_override("separation",6)
    faction_picker=OptionButton.new()
    faction_picker.fit_to_longest_item=false
    faction_picker.tooltip_text="Facción visual del buque"
    faction_picker.add_item("Neutral")
    for faction in Style.FACTIONS:
        faction_picker.add_item(str(faction["name"]))
    faction_picker.select(1)
    _configure_button(faction_picker)
    add_child(faction_picker)
    faction_picker.item_selected.connect(_selector_changed)
    var row:=HBoxContainer.new()
    add_child(row)
    lod_picker=OptionButton.new()
    for caption in ["LOD6 · Ligero","LOD8 · Táctico","LOD13 · Inspección"]:
        lod_picker.add_item(caption)
    lod_picker.fit_to_longest_item=false
    lod_picker.tooltip_text="Nivel de detalle visual"
    lod_picker.select(2)
    _configure_button(lod_picker)
    lod_picker.size_flags_stretch_ratio=2.0
    row.add_child(lod_picker)
    lod_picker.item_selected.connect(_selector_changed)
    damage_picker=OptionButton.new()
    for i in range(5):
        damage_picker.add_item("D%d"%i)
    damage_picker.fit_to_longest_item=false
    damage_picker.tooltip_text="Estado visual de daño D0–D4"
    damage_picker.select(0)
    _configure_button(damage_picker)
    row.add_child(damage_picker)
    damage_picker.item_selected.connect(select_damage)
    _pair("NAVEGAR",func(): play_action("move"),"DETENER",stop)
    _pair("DESEMBARCO",func(): play_action("deploy"),"RECOGER",func(): play_action("recover"))
    _pair("IMPACTO",func(): play_impact("bullet"),"EXPLOSIÓN",func(): play_impact("explosive"))
    _pair("HUNDIMIENTO",func(): play_action("sink"),"REPARAR",func(): select_damage(0))

func _configure_button(button: BaseButton) -> void:
    button.custom_minimum_size=Vector2(0,44)
    button.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _pair(a: String, first: Callable, b: String, second: Callable) -> void:
    var row:=HBoxContainer.new()
    add_child(row)
    for item in [[a,first],[b,second]]:
        var button:=Button.new()
        button.text=item[0]
        button.clip_text=true
        _configure_button(button)
        row.add_child(button)
        button.pressed.connect(item[1])

func _selector_changed(_index: int) -> void:
    if faction_picker==null or lod_picker==null:
        return
    if faction_picker.selected<0 or faction_picker.selected>=faction_picker.item_count or lod_picker.selected<0 or lod_picker.selected>=LEVELS.size():
        return
    rebuild_requested.emit(faction_picker.selected-1,LEVELS[lod_picker.selected])

func attach_model(model: Node3D) -> bool:
    if not is_instance_valid(model) or not model.has_meta("m07_art_revision"):
        return false
    _model=model
    # Preserve same-state inspection across faction/LOD rebuilds.
    Art.set_damage(_model,_stage,_phase if _stage==4 else 0.0)
    _apply_pose()
    if _stage in [2,3]:
        Art.animate_damage(_model,_ambient)
    if not _impact_kind.is_empty():
        Art.pose_impact(_model,_impact_kind,_impact_phase)
    return true

func detach_model() -> void:
    if is_instance_valid(_sfx):
        _sfx.stop_all()
    _model=null
    _playing=false
    _action_started=false
    _queued_action=""
    _impact_kind=""
    _impact_phase=0.0
    _impact_started=false

func select_damage(stage: int) -> void:
    if stage<0 or stage>4:
        return
    if is_instance_valid(_sfx):
        _sfx.stop_all()
    _stage=stage
    _action="sink" if stage==4 else "idle"
    _phase=0.5 if stage==4 else 0.0
    _ambient=0.0
    _playing=false
    _action_started=false
    _queued_action=""
    _impact_kind=""
    _impact_phase=0.0
    _impact_started=false
    if damage_picker!=null:
        damage_picker.select(stage)
    if is_instance_valid(_model):
        Art.set_damage(_model,stage,_phase if stage==4 else 0.0)

func play_action(action: String) -> void:
    if not is_instance_valid(_model) or action not in ["move","deploy","recover","sink"]:
        return
    # Rejected commands must not reset a running sinking transition.
    if _stage==4 and action!="sink":
        return
    if is_instance_valid(_sfx):
        _sfx.stop_all()
    _queued_action=""
    _action_started=false
    if action=="sink":
        select_damage(4)
        _phase=0.0
    elif action in ["deploy","recover"]:
        var deployed: float=clampf(float(_model.get_meta("m07_ramp_phase",0.0)),0.0,1.0)
        _phase=deployed if action=="deploy" else 1.0-deployed
    else:
        var deployed: float=clampf(float(_model.get_meta("m07_ramp_phase",0.0)),0.0,1.0)
        if deployed>0.0:
            # Navigation starts only after the visible bow gate closes.
            _queued_action="move"
            _action="recover"
            _phase=1.0-deployed
            _playing=true
            _apply_pose()
            if is_instance_valid(_sfx):
                _sfx.play_cue("ramp",-20.0)
            return
        _phase=0.0
    _action=action
    _playing=true
    _apply_pose()
    if is_instance_valid(_sfx):
        if action=="move":
            _sfx.play_cue("ship_heavy",-20.0,-1.0)
        elif action=="sink":
            _sfx.play_cue("sinking_hull",-12.0)
        elif _phase<1.0:
            _sfx.play_cue("ramp",-20.0)

func stop() -> void:
    if is_instance_valid(_sfx):
        _sfx.stop_all()
    _playing=false
    _action_started=false
    _queued_action=""
    if not _impact_kind.is_empty() and is_instance_valid(_model):
        Art.pose_impact(_model,_impact_kind,1.0)
    _impact_kind=""
    _impact_phase=0.0
    _impact_started=false
    if _action=="move":
        _action="idle"
        _phase=0.0
        _apply_pose()

func play_impact(kind: String) -> void:
    if not is_instance_valid(_model) or _stage==4 or kind not in ["bullet","explosive"]:
        return
    _impact_kind=kind
    _impact_phase=0.0
    _impact_started=false
    Art.pose_impact(_model,kind,0.0)

func _apply_pose() -> void:
    if not is_instance_valid(_model):
        return
    if _stage==4:
        Art.set_damage(_model,4,_phase)
    else:
        Art.pose(_model,_action,_phase)

func _process(delta: float) -> void:
    # Camera/technical tabs hide the panel, not its attached preview.
    # The host calls detach_model on an actual unit/category change.
    if not is_instance_valid(_model) or not is_finite(delta) or delta<=0.0:
        return
    if _playing:
        if _action=="move":
            _phase=fposmod(_phase+delta*0.75,1.0)
        else:
            var next_action_phase: float=minf(1.0,_phase+delta*(0.42 if _action=="sink" else 0.75))
            # Every finite transition must present an intermediate pose
            # when its first frame would skip all remaining travel. Preserve
            # reversal continuity by bisecting the actual remaining phase,
            # not restarting the ramp at a hard-coded absolute midpoint.
            if not _action_started and _phase<1.0 and next_action_phase>=1.0:
                next_action_phase=lerpf(_phase,1.0,0.5)
            _action_started=true
            _phase=next_action_phase
            _playing=_phase<1.0
        _apply_pose()
        if not _playing and _action=="recover" and _queued_action=="move":
            _queued_action=""
            _action="move"
            _phase=0.0
            _playing=true
            _apply_pose()
            if is_instance_valid(_sfx):
                _sfx.play_cue("ship_heavy",-20.0,-1.0)
    if _stage in [2,3]:
        _ambient=fposmod(_ambient+delta*0.65,1.0)
        Art.animate_damage(_model,_ambient)
    if not _impact_kind.is_empty():
        var end_phase: float=0.35 if _impact_kind=="bullet" else 1.0
        var next_phase: float=minf(1.0,_impact_phase+delta*(2.0 if _impact_kind=="bullet" else 1.0))
        # A resumed or slow frame must not skip the entire visible impact.
        # Present one representative phase, then allow ordinary expiration.
        if not _impact_started and next_phase>=end_phase:
            next_phase=0.10 if _impact_kind=="bullet" else 0.25
        if not _impact_started and is_instance_valid(_sfx):
            _sfx.play_cue("impact_metal" if _impact_kind=="bullet" else "explosion_heavy",-13.0)
        _impact_started=true
        _impact_phase=next_phase
        Art.pose_impact(_model,_impact_kind,_impact_phase)
        if _impact_phase>=end_phase:
            _impact_kind=""
            _impact_phase=0.0
            _impact_started=false
