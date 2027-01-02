extends Control

const Catalog = preload("res://scripts/ui/ModelCatalog3D.gd")
const TankDamage = preload("res://scripts/ui/TankDamage3D.gd")
const FramePace = preload("res://scripts/ui/FramePace.gd")
var role := ""
var faction_tint := Color.WHITE
var pose := "idle"
var heading := Vector2.ZERO
var _faction := 0
var _view: SubViewport
var _camera: Camera3D
var _model: Node3D
var _loaded := ""
var _pending := false
var _yaw := 0.0
var _zoom := 1.0
var _elapsed := 0.0
var _framed := Transform3D.IDENTITY
var _touches := {}

func _ready() -> void:
    set_process(false)
    visibility_changed.connect(_schedule)
    resized.connect(_fit_view)
    mouse_filter = Control.MOUSE_FILTER_STOP
    mouse_default_cursor_shape = Control.CURSOR_DRAG
    tooltip_text = "Arrastra para girar · Pellizca para acercar"

func display(key: String, faction: int, action: String, direction: Vector2) -> void:
    if role != key or heading != direction:
        _zoom = 1.0
        _yaw = deg_to_rad(42.0) if direction.is_zero_approx() else Vector2.UP.angle_to(direction)
    role = key
    _faction = faction
    faction_tint = Catalog.Style.faction_color(faction)
    pose = action
    heading = direction
    _schedule()

func _schedule() -> void:
    set_process(false)
    if not is_visible_in_tree():
        _touches.clear()
        if _view != null:
            # The renderer may still have these waiting for their first
            # update; let go of each mesh before it dies with its node.
            for piece in _view.find_children("*","MeshInstance3D",true,false):
                (piece as MeshInstance3D).mesh = null
            _view.free()
            _view = null
            _loaded = ""
        return
    if not _pending:
        _pending = true
        _refresh.call_deferred()

func _refresh() -> void:
    _pending = false
    if not is_visible_in_tree() or role.is_empty():
        return
    if _view == null:
        _view = SubViewport.new()
        _view.msaa_3d = Viewport.MSAA_4X
        _view.own_world_3d = true
        _view.transparent_bg = true
        _view.render_target_update_mode = SubViewport.UPDATE_DISABLED
        add_child(_view)
        _camera = Catalog.light_world(_view)
        _fit_view()
    # Damage can replace persistent parts. Rebuild once when changing
    # stages, never per animation frame, pinch or drag.
    var identity := "%s/%d/%s"%[role,_faction,pose=="damaged"]
    if identity != _loaded:
        if is_instance_valid(_model):
            _model.free()
        _model = Catalog.build(role,_faction)
        if _model == null:
            _loaded = ""
            queue_redraw()
            return
        _loaded = identity
        _view.add_child(_model)
    elif role in Catalog.NAVAL and pose == "idle":
        if role == "frigate":
            Catalog.NAVAL[role].animate_motion(_model,0.0,false)
        else:
            Catalog.NAVAL[role].pose(_model,"idle",0.0)
    elif role not in Catalog.SITES and role not in Catalog.NAVAL:
        Catalog.Models.restore_model_pose(Catalog.Terrain.tactical_art_role(role),_model)
    _elapsed = 0.0
    if pose == "damaged":
        if role in Catalog.NAVAL:
            Catalog.NAVAL[role].set_damage(_model,2)
        else:
            var art := Catalog.Terrain.tactical_art_role(role)
            match art:
                "tank": TankDamage.apply_stage(_model,2)
                "fighter": Catalog.Models.set_fighter_damage(_model,2)
                "patrol": Catalog.Models.set_patrol_damage(_model,2)
                "destroyer": Catalog.Models.set_destroyer_damage(_model,2)
                _: Catalog.Models.pose_model(art,_model,"hit",0.48)
    var body := _model.find_child("CuerpoUnido",true,false)
    if body != null:
        body.follow()
    set_process(pose in ["move","attack"])
    _frame()
    queue_redraw()
    # A model drawn in the very frame that built it can come out without its
    # colours or its place. Draw it once more when that frame is over.
    if not RenderingServer.frame_post_draw.is_connected(_redraw_model):
        RenderingServer.frame_post_draw.connect(_redraw_model,CONNECT_ONE_SHOT)

# As many dots as the screen uses for the picture. With a fixed size the models
# came out blurred on phones with a fine screen.
func _fit_view() -> void:
    if _view == null:
        return
    var dots: float = size.x*get_viewport().get_final_transform().get_scale().x
    var side: int = clampi(ceili(dots/64.0)*64,256,768)
    if _view.size.x != side:
        _view.size = Vector2i(side,side)
        _view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _redraw_model() -> void:
    if is_instance_valid(_view):
        _view.render_target_update_mode = SubViewport.UPDATE_ONCE

# A slow turn around the model, for the story. Only the camera moves.
func turn(angle: float) -> void:
    FramePace.stir()
    if is_instance_valid(_model) and _view != null:
        _camera.transform = Transform3D(Basis(Vector3.UP,angle),Vector3.ZERO)*_framed
        _view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _frame() -> void:
    if is_instance_valid(_model):
        Catalog.frame(_camera,_model,_yaw,_zoom)
        _framed = _camera.transform
        _view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _process(delta: float) -> void:
    _elapsed += minf(delta,0.08)
    var t := minf(_elapsed/1.6,1.0)
    match role:
        "frigate":
            if pose=="move":
                Catalog.NAVAL[role].animate_motion(_model,t,t<1.0)
            else:
                Catalog.NAVAL[role].animate_impact(_model,t,true)
        "corvette","landing_ship","usv":
            var action := pose
            if pose == "attack" and role != "corvette":
                action = "deploy" if role == "landing_ship" else "scan"
            Catalog.NAVAL[role].pose(_model,action,t)
        _:
            Catalog.Models.pose_model(Catalog.Terrain.tactical_art_role(role),_model,pose,t)
    _view.render_target_update_mode = SubViewport.UPDATE_ONCE
    if t>=1.0:
        set_process(false)

func _draw() -> void:
    if is_instance_valid(_model):
        draw_texture_rect(_view.get_texture(),Rect2(Vector2.ZERO,size),false)

func _gui_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            _touches[event.index] = event.position
        else:
            _touches.erase(event.index)
    elif event is InputEventScreenDrag and _touches.has(event.index):
        if _touches.size() == 2:
            var other: Vector2 = _touches.values()[1 if _touches.keys()[0]==event.index else 0]
            var before := other.distance_to(_touches[event.index])
            _zoom = clampf(_zoom*other.distance_to(event.position)/maxf(before,1.0),0.7,2.5)
        else:
            _yaw -= event.relative.x*TAU/size.x
        _touches[event.index] = event.position
        _frame()
    elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and _touches.is_empty():
        _yaw -= event.relative.x*TAU/size.x
        _frame()
    elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
        _zoom = clampf(_zoom*(1.15 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.15),0.7,2.5)
        _frame()
    accept_event()
