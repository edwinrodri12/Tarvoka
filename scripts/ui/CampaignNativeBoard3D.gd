extends Control
class_name TarvokaCampaignNativeBoard3D

# Native presentation only. A picked tile is routed to the campaign's
# original cell handler, never to a parallel BattleSession or a save store.
signal cell_pressed(cell: Vector2i)
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Picker = preload("res://scripts/ui/BattleTerrainPicker3D.gd")
const Ranges = preload("res://scripts/ui/BattleRanges3D.gd")
const Prefs = preload("res://scripts/ui/DisplayPreferences.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Climate = preload("res://scripts/ui/BattleWeather3D.gd")
const GraphicsPrefs = preload("res://scripts/ui/GraphicsPreferences.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const MissionProps = preload("res://scripts/ui/CampaignPublicProps3D.gd")
const NativeFramebuffer = preload("res://scripts/ui/NativeFramebuffer3D.gd")
var _native_framebuffer = NativeFramebuffer.new()

var holder: SubViewportContainer
var preview: SubViewport
var camera: Camera3D
var scene: Node3D
var annotations: Node3D
var mission_props: Node3D
var _prop_key: Array = []
var cells: Dictionary = {}
var dimensions := Vector2i.ZERO
var zoom_factor := 1.0
var focus := Vector3.ZERO
var interactive := false
var _saved_field: Dictionary = {}
var _saved_sight: Dictionary = {}
var _saved_faction := -1
var _last_input_extent := Vector2.ZERO
var _battery_saver := false
var _night := false
var _overlay_key: Array = []
var _pressed := false
var _dragged := false
var _press := Vector2.ZERO
var _mouse_last := Vector2.ZERO
const DRAG_LIMIT := 10.0
var _touch_points: Dictionary = {}
var _touch_origin := Vector2.ZERO
var _touch_suppressed := false
var _pinch_distance := 0.0
var _pinch_midpoint := Vector2.ZERO
var _climate: Climate

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    clip_contents = true
    _battery_saver = bool(Prefs.load_config(OS.has_feature("mobile"))["battery_saver"])
    holder = SubViewportContainer.new()
    holder.stretch = true
    holder.stretch_shrink = 1
    holder.mouse_filter = Control.MOUSE_FILTER_STOP
    add_child(holder)
    holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    holder.gui_input.connect(_on_input)
    preview = SubViewport.new()
    preview.own_world_3d = true
    preview.msaa_3d = Viewport.MSAA_DISABLED if _battery_saver or not GraphicsPrefs.enabled("antialiasing") else Viewport.MSAA_2X
    preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
    holder.add_child(preview)
    var world := WorldEnvironment.new()
    world.name = "CampaignWorld"
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#263f50")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#dce8ef")
    env.ambient_light_energy = 0.55
    world.environment = env
    preview.add_child(world)
    var sun := DirectionalLight3D.new()
    sun.name = "CampaignSun"
    sun.rotation_degrees = Vector3(-56,-36,0)
    sun.light_energy = 1.06
    sun.shadow_enabled = true
    preview.add_child(sun)
    camera = Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    preview.add_child(camera)
    camera.current = true
    holder.resized.connect(_resize_target)
    hide()

static func _cell_set(source: Variant) -> Dictionary:
    var result: Dictionary = {}
    if source is Dictionary or source is Array:
        for cell in source:
            if cell is Vector2i:
                result[cell] = true
    return result

static func public_sight(snapshot: Dictionary) -> Dictionary:
    var visible: Dictionary = _cell_set(snapshot.get("visible",[]))
    var explored: Dictionary = _cell_set(snapshot.get("explored",[]))
    explored.merge(visible,true)
    return {"visible":visible,"explored":explored}

func hide_board() -> void:
    hide()
    interactive = false
    _reset_input()
    if preview != null:
        preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
        _native_framebuffer.disable(holder,preview)
    if is_instance_valid(scene):
        scene.free()
    scene = null
    annotations = null
    mission_props = null
    _prop_key.clear()
    _climate = null
    _saved_field.clear()
    _saved_sight.clear()
    _overlay_key.clear()
    cells.clear()
    dimensions = Vector2i.ZERO

func _resize_target() -> void:
    if not visible or holder == null or preview == null or not is_instance_valid(scene):
        return
    if holder.size!=_last_input_extent:
        _last_input_extent=holder.size
        _reset_input()
    if not NativeFramebuffer.valid_logical_extent(holder.size):
        return
    if not _battery_saver:
        _native_framebuffer.enable(holder,preview)
    else:
        _native_framebuffer.disable(holder,preview)
        var cap := Vector2(640,400)
        holder.stretch_shrink = clampi(ceili(maxf(holder.size.x/cap.x,holder.size.y/cap.y)),1,8)
    _update_camera()

func sync_board(field: Dictionary, selected: String, pending: Vector2i,
        moves: Dictionary, attacks: Dictionary, labels: Dictionary,
        enabled: bool, player_faction: int, sight: Dictionary = {}, night: bool = false, props: Array = []) -> bool:
    if not is_instance_valid(preview) or not Rules.valid_terrain(field.get("terrain",[])):
        hide_board()
        return false
    var old_props: Dictionary = MissionProps.public_positions(mission_props)
    var rebuild: bool = not is_instance_valid(scene) or field != _saved_field or sight != _saved_sight or player_faction != _saved_faction or night != _night
    if rebuild or interactive!=enabled:
        # A release from the previous mission state must never issue an
        # order after a turn, checkpoint, or input-ownership transition.
        _reset_input()
    if rebuild:
        var visual: Dictionary = field.duplicate(true)
        # Explicit public mask comes from the mission, not from reconstructed
        # visibility after stripping hidden actors. Do not retain raw actors.
        if not sight.is_empty():
            var public_units: Array = []
            for unit in visual.get("units",[]):
                if int(unit.get("faction",-1)) == 0 or sight["visible"].has(unit.get("pos")):
                    public_units.append(unit)
            visual["units"] = public_units
        var faction: int = clampi(player_faction,0,Style.FACTIONS.size()-1)
        var rival: int = 1 if faction != 1 else 0
        visual["visual_factions"] = {"0":Style.FACTIONS[faction]["key"],"1":Style.FACTIONS[rival]["key"]}
        var fresh: Node3D = Terrain.build(visual,"",0,false,false,false,false,false,not _battery_saver,sight)
        if fresh == null:
            hide_board()
            return false
        var old_size := dimensions
        var weather_mode: String = Weather.from_state(visual)
        var initial: Vector2 = _climate.weights() if is_instance_valid(_climate) else Vector2(1.0 if weather_mode==Weather.RAIN else 0.0,1.0 if weather_mode==Weather.SNOW else 0.0)
        if is_instance_valid(scene):
            scene.free()
        scene = fresh
        preview.add_child(scene)
        cells = scene.get_meta("public_cells")
        dimensions = scene.get_meta("board_size")
        _saved_field = field.duplicate(true)
        _saved_sight = sight.duplicate(true)
        _saved_faction = player_faction
        _night = night
        var sun: DirectionalLight3D = preview.get_node("CampaignSun") as DirectionalLight3D
        var world: WorldEnvironment = preview.get_node("CampaignWorld") as WorldEnvironment
        var biome: String = Biomes.from_state(visual)
        var background: Color = Color("#394d5b")
        match biome:
            Biomes.WINTER: background = Color("#9fb6c2")
            Biomes.CANYON: background = Color("#8d8377")
            Biomes.COASTAL: background = Color("#4d7d89")
            Biomes.DESERT: background = Color("#aa967a")
            Biomes.URBAN: background = Color("#687782")
        _climate = Climate.new()
        _climate.name = "CampaignClimate3D"
        scene.add_child(_climate)
        var no_origins: Array[Vector3] = []
        var geometry: Dictionary = {"origins":no_origins,"surface":null}
        if weather_mode!=Weather.CLEAR or visual.has("weather_cycle") or initial.length_squared()>0.0:
            geometry = Terrain.weather_geometry(cells,biome)
        _climate.configure(geometry["origins"],geometry["surface"],world.environment,sun,background,weather_mode,initial,night)
        _climate.advance(0.0,_battery_saver,GraphicsPrefs.enabled("shadows"),GraphicsPrefs.enabled("weather_effects"))
        annotations = null
        mission_props = null
        _prop_key.clear()
        _overlay_key.clear()
        if old_size != dimensions:
            old_props.clear()
            frame_map()
    # Mission objects depend only on public positions and quality; a
    # selection/preview changes the overlay, not the convoy or civilians.
    if not is_instance_valid(mission_props) or props != _prop_key:
        _sync_props(props,old_props if enabled else {})
    var next_key: Array = [selected,pending,moves.duplicate(),attacks.duplicate(),labels.duplicate()]
    if next_key != _overlay_key:
        _overlay_key = next_key
        _draw_annotations(selected,pending,moves,attacks,labels)
    interactive = enabled
    show()
    preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    _resize_target()
    return true

func _label(parent: Node3D, at: Vector3, value: String, tint: Color, pixels: int) -> void:
    var label := Label3D.new()
    label.text = value
    label.font_size = pixels
    label.pixel_size = 0.012
    label.outline_size = 7
    label.modulate = tint
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.no_depth_test = true
    label.position = at
    parent.add_child(label)

func _sync_props(props: Array, previous: Dictionary) -> void:
    if is_instance_valid(mission_props):
        mission_props.free()
    mission_props = Node3D.new()
    mission_props.name = "CampaignPublicProps"
    scene.add_child(mission_props)
    mission_props.set_meta("mission_prop_count",MissionProps.build(mission_props,cells,props,not _battery_saver))
    MissionProps.animate_public_steps(mission_props,cells,previous,_battery_saver)
    _prop_key = props.duplicate(true)

func _draw_annotations(selected: String, pending: Vector2i, moves: Dictionary, attacks: Dictionary, labels: Dictionary) -> void:
    if is_instance_valid(annotations):
        annotations.free()
    annotations = Node3D.new()
    annotations.name = "CampaignPublicAnnotations"
    scene.add_child(annotations)
    var reach: Array[Vector2i] = []
    var targets: Array[Vector2i] = []
    var chosen: Array[Vector2i] = []
    for pos in moves:
        if cells.has(pos) and bool(cells[pos].get("seen",false)) and pos != pending and not attacks.has(pos):
            reach.append(pos)
    for pos in attacks:
        if cells.has(pos) and bool(cells[pos].get("visible",false)) and pos != pending:
            targets.append(pos)
    if cells.has(pending):
        chosen.append(pending)
    Ranges.paint(annotations,reach,cells,scene,Ranges.MOVEMENT,"CampaignLegalTiles")
    Ranges.paint(annotations,targets,cells,scene,Ranges.TARGET,"CampaignTargetTiles")
    Ranges.paint(annotations,chosen,cells,scene,Color(1.0,0.8,0.22,0.55),"CampaignPendingTile")
    for pos in labels:
        if not cells.has(pos):
            continue
        var point: Vector3 = Terrain.world_at(pos)+Vector3(0,Terrain.height_at(cells,pos)+1.2,0)
        _label(annotations,point,str(labels[pos]),Color("#FFD875"),32)
    # Only label actually instantiated public units. Never iterate the
    # authoritative hidden roster to create a label or reveal a position.
    var public_roots: Dictionary = {}
    for child in scene.get_children():
        if child is Node3D and str(child.name).begins_with("Unidad3D_") and child.has_meta("tarvoka_logical_role"):
            public_roots[str(child.name).trim_prefix("Unidad3D_")] = child
    for unit in _saved_field.get("units",[]):
        var model: Node3D = public_roots.get(str(unit.get("id",""))) as Node3D
        if model == null:
            continue
        var text: String = "%s · %s" % [unit["id"],unit["hp"]] if int(unit.get("faction",-1)) == 0 else "RIVAL"
        var tint := Color("#FFD875") if str(unit["id"]) == selected else Color.WHITE
        _label(annotations,model.position+Vector3(0,2.1,0),text,tint,30)

func frame_map() -> void:
    if dimensions.x <= 0:
        return
    focus = Terrain.world_at(Vector2i.ZERO)+Vector3(float(dimensions.x-1)*Terrain.CELL*0.5,0,float(dimensions.y-1)*Terrain.CELL*0.5)
    zoom_factor = 1.0
    _update_camera()

func set_zoom_factor(value: float) -> void:
    if not is_finite(value) or value<=0.0 or not NativeFramebuffer.projection_ready(holder,preview,camera):
        return
    zoom_factor = clampf(value,1.0,3.5)
    _update_camera()

func _update_camera() -> void:
    if dimensions.x<=0 or dimensions.y<=0 or not is_instance_valid(camera) or not is_instance_valid(holder) or not NativeFramebuffer.valid_logical_extent(holder.size):
        return
    var aspect: float = maxf(0.5,holder.size.x/holder.size.y)
    var diagonal: float = float(dimensions.x+dimensions.y)*Terrain.CELL*0.7071
    camera.size = maxf(diagonal*0.9,diagonal*1.12/aspect)/zoom_factor
    camera.position = focus+Vector3(0.65,0.94,0.65)*maxf(camera.size,20.0)
    camera.look_at(focus,Vector3.UP)

func pick_cell(point: Vector2) -> Vector2i:
    if not is_instance_valid(scene) or not NativeFramebuffer.projection_ready(holder,preview,camera):
        return Vector2i(-1,-1)
    if not point.is_finite() or not Rect2(Vector2.ZERO,holder.size).has_point(point):
        return Vector2i(-1,-1)
    var pixel: Vector2 = point*(Vector2(preview.size)/holder.size)
    if not pixel.is_finite():
        return Vector2i(-1,-1)
    var origin: Vector3 = camera.project_ray_origin(pixel)
    var direction: Vector3 = camera.project_ray_normal(pixel)
    if not origin.is_finite() or not direction.is_finite():
        return Vector2i(-1,-1)
    var hit: Dictionary = Picker.cast(cells,origin,direction)
    return hit.get("cell",Vector2i(-1,-1))

func _process(_delta: float) -> void:
    if not visible or not is_instance_valid(preview):
        return
    if not NativeFramebuffer.projection_ready(holder,preview,camera):
        _reset_input()
    if is_instance_valid(_climate):
        _climate.advance(_delta,_battery_saver,GraphicsPrefs.enabled("shadows"),GraphicsPrefs.enabled("weather_effects"))
    if _native_framebuffer.active:
        _native_framebuffer.sync(holder,preview)
        return
    var cap := Vector2i(640,400) if _battery_saver else Vector2i(2560,1440)
    if preview.size.x>cap.x or preview.size.y>cap.y:
        holder.stretch_shrink = mini(8,holder.stretch_shrink+1)

func _reset_input() -> void:
    _pressed = false
    _dragged = false
    _touch_points.clear()
    _touch_suppressed = false
    _pinch_distance = 0.0

func _notification(what: int) -> void:
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT or (what==NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
        _reset_input()

func _pan_by(relative: Vector2) -> void:
    if not relative.is_finite() or dimensions.x<=0 or dimensions.y<=0 or not NativeFramebuffer.projection_ready(holder,preview,camera):
        return
    var step: float = camera.size/holder.size.y
    var right: Vector3 = camera.global_transform.basis.x
    var forward := Vector3(-right.z,0,right.x)
    var candidate: Vector3 = focus-(right*relative.x+forward*relative.y)*step
    if not candidate.is_finite():
        return
    candidate.x = clampf(candidate.x,0,float(dimensions.x-1)*Terrain.CELL)
    candidate.z = clampf(candidate.z,0,float(dimensions.y-1)*Terrain.CELL)
    focus = candidate
    _update_camera()

func _tap_at(point: Vector2) -> void:
    if not interactive or not Rect2(Vector2.ZERO,holder.size).has_point(point):
        return
    var picked: Vector2i = pick_cell(point)
    if picked.x>=0:
        cell_pressed.emit(picked)

func _begin_pinch() -> void:
    _touch_suppressed = true
    _pinch_distance = 0.0
    if _touch_points.size()!=2:
        return
    var points: Array = _touch_points.values()
    _pinch_distance = points[0].distance_to(points[1])
    _pinch_midpoint = (points[0]+points[1])*0.5

func _on_input(event: InputEvent) -> void:
    if not visible or not is_instance_valid(scene):
        return
    if not NativeFramebuffer.projection_ready(holder,preview,camera):
        _reset_input()
        return
    if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
        if not event.position.is_finite():
            _reset_input()
            return
    # Real touch owns the gesture; its emulated mouse events are ignored.
    # Once a second finger appears, no release in that gesture can order.
    if event is InputEventScreenTouch:
        if event.pressed and not event.canceled:
            _pressed = false
            _dragged = false
            if _touch_points.has(event.index):
                _touch_suppressed = true
                holder.accept_event()
                return
            if _touch_points.is_empty() and not Rect2(Vector2.ZERO,holder.size).has_point(event.position):
                holder.accept_event()
                return
            _touch_points[event.index] = event.position
            if _touch_points.size()==1:
                _touch_origin = event.position
                _touch_suppressed = false
            else:
                _begin_pinch()
        elif _touch_points.has(event.index):
            var tap: bool = _touch_points.size()==1 and not _touch_suppressed and not event.canceled and _touch_origin.distance_to(event.position)<=DRAG_LIMIT
            _touch_points.erase(event.index)
            if _touch_points.is_empty():
                _touch_suppressed = false
                _pinch_distance = 0.0
                if tap:
                    _tap_at(event.position)
            else:
                _begin_pinch()
        holder.accept_event()
    elif event is InputEventScreenDrag:
        if not _touch_points.has(event.index):
            return
        var previous: Vector2 = _touch_points[event.index]
        _touch_points[event.index] = event.position
        if _touch_points.size()==2:
            var points: Array = _touch_points.values()
            var distance: float = points[0].distance_to(points[1])
            var middle: Vector2 = (points[0]+points[1])*0.5
            if not is_finite(distance) or not middle.is_finite() or distance<7.0:
                _pinch_distance=0.0
            else:
                if is_finite(_pinch_distance) and _pinch_distance>7.0:
                    _pan_by(middle-_pinch_midpoint)
                    set_zoom_factor(zoom_factor*distance/_pinch_distance)
                _pinch_distance = distance
                _pinch_midpoint = middle
        elif _touch_points.size()==1:
            if event.position.distance_to(_touch_origin)>DRAG_LIMIT:
                _touch_suppressed = true
            if _touch_suppressed:
                _pan_by(event.position-previous)
        holder.accept_event()
    elif event is InputEventMouseButton:
        if event.device==InputEvent.DEVICE_ID_EMULATION or not _touch_points.is_empty():
            holder.accept_event()
            return
        if event.pressed and not event.canceled and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
            set_zoom_factor(zoom_factor*(1.2 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.2))
            holder.accept_event()
        elif event.button_index==MOUSE_BUTTON_LEFT:
            if event.pressed and not event.canceled:
                if _pressed:
                    _dragged = true
                    holder.accept_event()
                    return
                if not Rect2(Vector2.ZERO,holder.size).has_point(event.position):
                    holder.accept_event()
                    return
                _pressed = true
                _dragged = false
                _press = event.position
                _mouse_last = event.position
            elif _pressed:
                _pressed = false
                if not event.canceled and not _dragged and _press.distance_to(event.position)<=DRAG_LIMIT:
                    _tap_at(event.position)
            holder.accept_event()
    elif event is InputEventMouseMotion and _pressed:
        if event.device==InputEvent.DEVICE_ID_EMULATION:
            holder.accept_event()
            return
        if not _dragged and event.position.distance_to(_press)>DRAG_LIMIT:
            _dragged = true
        if _dragged:
            # Use the same validated local coordinates as the touch path;
            # an invalid OS relative delta cannot poison camera focus.
            _pan_by(event.position-_mouse_last)
        _mouse_last = event.position
        holder.accept_event()
