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
const NativeFramebuffer = preload("res://scripts/ui/NativeFramebuffer3D.gd")
var _native_framebuffer = NativeFramebuffer.new()

var holder: SubViewportContainer
var preview: SubViewport
var camera: Camera3D
var scene: Node3D
var annotations: Node3D
var cells: Dictionary = {}
var dimensions := Vector2i.ZERO
var zoom_factor := 1.0
var focus := Vector3.ZERO
var interactive := false
var _saved_field: Dictionary = {}
var _saved_sight: Dictionary = {}
var _saved_faction := -1
var _battery_saver := false
var _night := false
var _overlay_key: Array = []
var _pressed := false
var _dragged := false
var _press := Vector2.ZERO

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
    preview.msaa_3d = Viewport.MSAA_DISABLED if _battery_saver else Viewport.MSAA_2X
    preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
    holder.add_child(preview)
    var world := WorldEnvironment.new()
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
    _pressed = false
    if preview != null:
        preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
        _native_framebuffer.disable(holder,preview)
    if is_instance_valid(scene):
        scene.free()
    scene = null
    annotations = null
    _saved_field.clear()
    _saved_sight.clear()
    _overlay_key.clear()
    cells.clear()
    dimensions = Vector2i.ZERO

func _resize_target() -> void:
    if not visible or holder == null or preview == null or not is_instance_valid(scene):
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
        enabled: bool, player_faction: int, sight: Dictionary = {}, night: bool = false) -> bool:
    if not is_instance_valid(preview) or not Rules.valid_terrain(field.get("terrain",[])):
        hide_board()
        return false
    var rebuild: bool = not is_instance_valid(scene) or field != _saved_field or sight != _saved_sight or player_faction != _saved_faction or night != _night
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
        sun.light_energy = 0.45 if night else 1.06
        annotations = null
        _overlay_key.clear()
        if old_size != dimensions:
            frame_map()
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

func _draw_annotations(selected: String, pending: Vector2i, moves: Dictionary, attacks: Dictionary, labels: Dictionary) -> void:
    if is_instance_valid(annotations):
        annotations.free()
    annotations = Node3D.new()
    annotations.name = "CampaignPublicAnnotations"
    scene.add_child(annotations)
    var tiles := SurfaceTool.new()
    tiles.begin(Mesh.PRIMITIVE_TRIANGLES)
    var count := 0
    for pos in moves:
        if cells.has(pos) and bool(cells[pos].get("seen",false)) and pos != pending and not attacks.has(pos):
            Ranges._quad(tiles,cells,pos,Ranges.MOVEMENT)
            count += 1
    for pos in attacks:
        if cells.has(pos) and bool(cells[pos].get("visible",false)) and pos != pending:
            Ranges._quad(tiles,cells,pos,Ranges.TARGET)
            count += 1
    if cells.has(pending):
        Ranges._quad(tiles,cells,pending,Color(1.0,0.8,0.22,0.55))
        count += 1
    Ranges._surface(annotations,tiles,count,"CampaignLegalTiles")
    for pos in labels:
        if not cells.has(pos):
            continue
        var point: Vector3 = Terrain.world_at(pos)+Vector3(0,Terrain.height_at(cells,pos)+1.2,0)
        _label(annotations,point,str(labels[pos]),Color("#FFD875"),32)
    # Only label actually instantiated public units. Never iterate the
    # authoritative hidden roster to create a label or reveal a position.
    for unit in _saved_field.get("units",[]):
        var model: Node3D = scene.find_child("Unidad3D_%s"%str(unit.get("id","")),true,false) as Node3D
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
    zoom_factor = clampf(value,1.0,3.5)
    _update_camera()

func _update_camera() -> void:
    if not is_instance_valid(camera) or dimensions.x <= 0:
        return
    var aspect: float = maxf(0.5,holder.size.x/maxf(1.0,holder.size.y))
    var diagonal: float = float(dimensions.x+dimensions.y)*Terrain.CELL*0.7071
    camera.size = maxf(diagonal*0.9,diagonal*1.12/aspect)/zoom_factor
    camera.position = focus+Vector3(0.65,0.94,0.65)*maxf(camera.size,20.0)
    camera.look_at(focus,Vector3.UP)

func pick_cell(point: Vector2) -> Vector2i:
    if not is_instance_valid(scene) or holder.size.x <= 0.0 or holder.size.y <= 0.0 or preview.size.x <= 0 or preview.size.y <= 0:
        return Vector2i(-1,-1)
    var pixel: Vector2 = point*Vector2(preview.size)/holder.size
    var hit: Dictionary = Picker.cast(cells,camera.project_ray_origin(pixel),camera.project_ray_normal(pixel))
    return hit.get("cell",Vector2i(-1,-1))

func _process(_delta: float) -> void:
    if not visible or not is_instance_valid(preview):
        return
    if _native_framebuffer.active:
        _native_framebuffer.sync(holder,preview)
        return
    var cap := Vector2i(640,400) if _battery_saver else Vector2i(2560,1440)
    if preview.size.x>cap.x or preview.size.y>cap.y:
        holder.stretch_shrink = mini(8,holder.stretch_shrink+1)

func _on_input(event: InputEvent) -> void:
    # One mouse stream (Android already synthesizes mouse from touch).
    # Camera drags and wheel gestures never emit tactical actions.
    if event is InputEventMouseButton:
        if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
            set_zoom_factor(zoom_factor*(1.2 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.2))
            holder.accept_event()
        elif event.button_index == MOUSE_BUTTON_LEFT:
            if event.pressed:
                _pressed = true
                _dragged = false
                _press = event.position
            elif _pressed:
                var picked := pick_cell(event.position)
                if interactive and not event.canceled and not _dragged and picked.x >= 0:
                    cell_pressed.emit(picked)
                _pressed = false
            holder.accept_event()
    elif event is InputEventMouseMotion and _pressed:
        if not _dragged and event.position.distance_to(_press) >= 10.0:
            _dragged = true
        if _dragged:
            var step: float = camera.size/maxf(1.0,holder.size.y)
            var right: Vector3 = camera.global_transform.basis.x
            var forward := Vector3(-right.z,0,right.x)
            focus -= (right*event.relative.x+forward*event.relative.y)*step
            focus.x = clampf(focus.x,0,float(dimensions.x-1)*Terrain.CELL)
            focus.z = clampf(focus.z,0,float(dimensions.y-1)*Terrain.CELL)
            _update_camera()
        holder.accept_event()
