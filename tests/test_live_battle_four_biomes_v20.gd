extends SceneTree

# V20 acceptance: all four biomes in real 3D tactical battles, not a demo.
# Rendered mesh geometry, chunk LOD budgets, fog secrecy, playable touch
# orders, saved weather-independent visual biomes and Android UI entrypoints.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

const BattleView = preload("res://scripts/ui/Battle3DMapView.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Framebuffer = preload("res://scripts/ui/NativeFramebuffer3D.gd")
const SurfaceFinish = preload("res://scripts/ui/TerrainSurfaceFinish3D.gd")

func _initialize() -> void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func _check_native_presence_and_resolution() -> void:
    assert(Framebuffer.fit_pixels(Vector2(1520,720)*1.5)==Vector2i(2280,1080))
    assert(Framebuffer.fit_pixels(Vector2(3840,2160))==Vector2i(2560,1440))
    assert(Framebuffer.fit_pixels(Vector2(3000,1000))==Vector2i(2560,853))
    assert(Framebuffer.fit_pixels(Vector2(900,1600))==Vector2i(810,1440))
    for invalid in [Vector2.ZERO,Vector2(-1,720),Vector2(720,-1),Vector2(NAN,720),Vector2(720,INF)]:
        assert(Framebuffer.fit_pixels(invalid)==Vector2i(2,2))
    assert(Framebuffer.fit_pixels(Vector2(1520,720),Vector2i(0,1440))==Vector2i(2,2))
    for invalid in [Vector2.ZERO,Vector2(1,720),Vector2(1280,1),Vector2(NAN,720),Vector2(720,INF)]:
        assert(not Framebuffer.valid_logical_extent(invalid))
        assert(BattleView.tactical_render_shrink(invalid,true)==1)
    assert(Framebuffer.valid_logical_extent(Vector2(2,2)))
    assert(not Framebuffer.projection_ready(null,null,null))
    assert(BattleView.tactical_render_shrink(Vector2(1280,720))==1)
    assert(BattleView.tactical_render_shrink(Vector2(1280,720),true)==2)
    assert(BattleView.tactical_render_shrink(Vector2(2560,1600))==2)
    assert(BattleView.tactical_render_shrink(Vector2(2280,1080),false,true)==1)
    assert(BattleView.tactical_render_shrink(Vector2(2280,1080),true,true)==4)
    assert(Terrain.tactical_quality_level("tank")==31)
    assert(Terrain.tactical_quality_level("fighter")==13)
    assert(Terrain.native_quality_lod(true,400,8)==13)
    assert(Terrain.native_quality_lod(false,8,8)==6)
    assert(SurfaceFinish.texture("soil").get_size()==Vector2(64,64))
    assert(SurfaceFinish.texture("soil",true).get_size()==Vector2(256,256))
    assert(SurfaceFinish.texture("soil",true)==SurfaceFinish.texture("soil",true))
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units: Array = []
    for i in range(12):
        units.append({"id":"native_%d"%i,"role":"line","faction":0,"hp":10,
            "pos":Vector2i(i%10,i/10),"move_points":3,"attack":4,"acted":false})
    var state: Dictionary = Session.start(units,terrain,0,false,true,false,false,false)
    var model: Node3D = Terrain.build(state,"")
    assert(model!=null)
    var stats: Dictionary = model.get_meta("render_stats")["units"]
    assert(stats["visible"]==12 and stats["native_models"]==12)
    assert(stats["fallback_markers"]==0 and stats["detailed"]<=Terrain.MAX_DETAILED_UNITS)
    for i in range(12):
        var unit: Node3D = model.find_child("Unidad3D_native_%d"%i,true,false) as Node3D
        assert(unit!=null and not unit.has_meta("tarvoka_missing_native_model"))
    model.free()
    model = Terrain.build(state,"",0,false,false,false,false,false,true)
    assert(model!=null)
    assert(model.get_meta("render_stats")["high_quality"])
    stats = model.get_meta("render_stats")["units"]
    assert(stats["native_models"]==12 and stats["detailed"]==12 and stats["fallback_markers"]==0)
    model.free()

    # Every legacy role previously missing from the art lookup has a real
    # family representation. Keep the logical ID distinct from the art ID.
    var aliases: Dictionary = {"assault":"infantry_urban","piercer":"infantry_antitank",
        "bulwark":"infantry_defense","ifv":"apc","artillery":"mlrs","spg":"mlrs",
        "sam":"mobile_aa","ew":"ew_mobile","logistics":"logistics_mobile"}
    for role in aliases:
        assert(Terrain.tactical_art_role(role)==aliases[role])
    assert(Terrain.tactical_art_role("engineer")=="infantry_engineer")
    assert(Terrain.tactical_art_role("fighter")=="fighter")
    # All 32 playable IDs resolve to an authored factory or a dedicated
    # naval factory; a new unregistered role must fail this contract.
    for role in Roles.ORDER+Arsenal.ORDER:
        assert(Models.supports(Terrain.tactical_art_role(role)) or role in ["corvette","frigate","landing_ship","usv"],role)
    var alias_units: Array = []
    for role in ["ifv","artillery","spg","sam"]:
        alias_units.append(Roles.make_unit(role,0,Vector2i(alias_units.size()+1,2),role))
    var alias_state: Dictionary = Session.start(alias_units,terrain,0,false,true,false,false,false)
    var alias_map: Node3D = Terrain.build(alias_state,"",0,false,false,false,false,false,true)
    assert(alias_map!=null)
    var alias_stats: Dictionary = alias_map.get_meta("render_stats")["units"]
    assert(alias_stats["native_models"]==4 and alias_stats["fallback_markers"]==0)
    assert(alias_stats["apc_lod"]==1 and alias_stats["g11_lod"]==2 and alias_stats["g13_lod13"]==1)
    alias_map.free()

    # Construct the entire real rules roster on a valid coast in BOTH
    # profiles. Check actual rendered roots, domain and logical identity,
    # not just membership in an art-name list.
    var coast: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("water" if y>=6 else "plain")
        coast.append(row)
    coast[4][4] = "forest"
    var roster: Array = []
    var ground_index := 0
    var naval_index := 0
    for role in Roles.ORDER+Arsenal.ORDER:
        var unit: Dictionary = Roles.make_unit(role,0,Vector2i.ZERO,role)
        if Domains.domain(unit)==Domains.NAVAL:
            unit["pos"] = Vector2i(naval_index,6)
            naval_index += 1
        else:
            unit["pos"] = Vector2i(ground_index%10,ground_index/10)
            ground_index += 1
        roster.append(unit)
    var fleet_state: Dictionary = Session.start(roster,coast,0)
    var before: Dictionary = fleet_state.duplicate(true)
    var low_tree_vertices := 0
    for quality in [false,true]:
        var rendered: Node3D = Terrain.build(fleet_state,"",0,false,false,false,false,false,quality)
        assert(rendered!=null)
        var counts: Dictionary = rendered.get_meta("render_stats")["units"]
        assert(counts["visible"]==roster.size() and counts["native_models"]==roster.size())
        assert(counts["fallback_markers"]==0)
        var tree: MultiMeshInstance3D = rendered.get_node_or_null("BosqueInstanciado3D") as MultiMeshInstance3D
        assert(tree!=null)
        var instances := 0
        var species: Dictionary = {}
        for child in rendered.get_children():
            if child is MultiMeshInstance3D and child.has_meta("species"):
                instances+=child.multimesh.instance_count
                species[child.get_meta("species")]=true
        # One tile of temperate wood: tall trees at the back, bushes in front.
        assert(instances==Terrain.Woods.PLACES.size() and species.has("bush") and (species.has("fir") or species.has("oak")))
        assert(rendered.get_meta("render_stats")["wood_batches"]==species.size())
        var tree_mesh: ArrayMesh = tree.multimesh.mesh as ArrayMesh
        assert(tree_mesh!=null)
        var vertices: int = tree_mesh.surface_get_array_len(0)
        if quality:
            assert(vertices>low_tree_vertices)
            assert(rendered.get_meta("render_stats")["terrain_texture_pixels"]==256)
        else:
            low_tree_vertices=vertices
            assert(rendered.get_meta("render_stats")["terrain_texture_pixels"]==64)
        for unit in roster:
            var model_root: Node3D = rendered.get_node_or_null("Unidad3D_"+str(unit["id"])) as Node3D
            assert(model_root!=null and model_root.get_meta("tarvoka_logical_role")==unit["role"])
            assert(model_root.get_meta("visual_layer")==Domains.layer(unit))
            if quality:
                var role: String = unit["role"]
                var lod_keys: Dictionary = {"loitering":"a03_lod","ucav":"a04_lod","transport_heli":"a06_lod",
                    "bomber":"a08_lod","missile_boat":"m02_lod","corvette":"m03_lod","frigate":"m04_lod",
                    "submarine":"m06_lod","landing_ship":"m07_lod","usv":"m08_lod"}
                if lod_keys.has(role):
                    assert(int(model_root.get_meta(lod_keys[role],0))==13,role)
                if role=="bomber":
                    assert(model_root.has_meta("a08_production_version"))
                if role=="usv":
                    assert(model_root.get_meta("m08_art_revision")=="1.7")
            assert(not model_root.find_children("*","MeshInstance3D",true,false).is_empty() or
                not model_root.find_children("*","MultiMeshInstance3D",true,false).is_empty(),str(unit["role"]))
        assert(fleet_state==before)
        rendered.free()

func _check_biome(value: String,dims: Vector2i,
        fog: bool = false) -> Dictionary:
    var map: Array = Scenarios.seeded_terrain(22435,dims)
    var units: Array = [
        {"id":"F","role":"line","faction":0,"hp":10,
            "pos":Vector2i(1,1),"move_points":3,"attack":4,"acted":false},
        {"id":"E","role":"tank","faction":1,"hp":10,
            "pos":Vector2i(dims.x-2,dims.y-2),"move_points":3,
            "attack":4,"acted":false}
    ]
    var state: Dictionary = Session.start(
        units,map,0,fog,true,false,false,false)
    if value != Biomes.TEMPERATE:
        state[Biomes.FIELD] = value
    var original: Dictionary = state.duplicate(true)
    # Minimal Session.start fixtures omit actual roster defaults. Their
    # legacy codec validity is exercised below on real TouchBoard state.
    var model: Node3D = Terrain.build(state,"F")
    assert(model!=null and model.get_meta("visual_only"))
    assert(model.get_meta("board_size")==dims)
    assert(model.get_meta("visual_biome")==value)
    var stats: Dictionary = model.get_meta("render_stats")
    assert(stats["chunks"]==int(ceili(float(dims.x)/8.0))*int(
        ceili(float(dims.y)/8.0)))
    assert(int(stats["land"])+int(stats["water"])+int(stats["unknown"])
        ==dims.x*dims.y)
    assert(int(stats["terrain_blend_extra_batches"])==0)
    var ridge_stats: Dictionary = model.get_meta("studio_mountains_v18b",{})
    var ridge_batches: int = int(ridge_stats.get("draw_batches",0))
    assert(ridge_batches<=2)
    assert(int(stats["biome_extra_batches"])==ridge_batches+
        int(int(stats["biome_detail_tiles"])>0))
    assert(int(stats["terrain_blend_palette_samples"])<=(dims.x+1)*(dims.y+1))
    assert(model.get_meta("public_cells").size()==dims.x*dims.y)
    var public: Dictionary = model.get_meta("public_cells")
    var weather_geometry: Dictionary = Terrain.weather_geometry(public,value)
    var observed: int = 0
    for tile in public.values():
        if bool(tile.get("details",false)):
            observed += 1
    assert(weather_geometry["origins"].size()==observed)
    if value==Biomes.DESERT:
        assert(weather_geometry["dune_tiles"]==stats["biome_detail_tiles"])
        var detail: MeshInstance3D = model.get_node_or_null("DunasArena3D") as MeshInstance3D
        if detail!=null:
            var cover: ArrayMesh = weather_geometry["surface"]
            assert(cover!=null)
            var vertices: PackedVector3Array = cover.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
            var lookup: Dictionary = {}
            for vertex in vertices:
                lookup[Vector3i((vertex*10000.0).round())]=true
            var dune_vertices: PackedVector3Array = detail.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
            for vertex in dune_vertices:
                var expected: Vector3 = vertex+Vector3.UP*Terrain.DUNE_WEATHER_LIFT
                assert(lookup.has(Vector3i((expected*10000.0).round())))
            var visible_land: int = 0
            for tile in public.values():
                if bool(tile.get("details",false)) and str(tile["kind"])!="water":
                    visible_land += 1
            assert(vertices.size()==visible_land*12+int(weather_geometry["dune_tiles"])*24)
    if value in [Biomes.DESERT,Biomes.URBAN] and not fog:
        assert(int(stats["biome_detail_tiles"])>0)
        assert(model.get_node_or_null("DunasArena3D" if value==Biomes.DESERT else "PavimentoUrbano3D")!=null)
    assert(model.find_child("Unidad3D_F",true,false)!=null)
    if fog:
        for cell in public:
            var exposed: Dictionary = public[cell]
            if not bool(exposed["seen"]):
                assert(exposed["kind"]=="unknown")
                assert(not exposed["details"])
        assert(int(stats["units"]["hidden_enemies"])>=1)
        assert(model.find_child("Unidad3D_E",true,false)==null)
    else:
        var ridges := model.get_node_or_null("MacizosErosionadosContinuosV7") as MeshInstance3D
        var mountain_tiles: int = int(stats["mountain_ridges"])
        assert(mountain_tiles>0 and ridges!=null and ridges.mesh!=null)
        assert(ridge_stats["tiles"]==mountain_tiles and ridge_stats["divisions"]==6)
        assert(ridge_stats["triangles"]>0 and ridge_stats["triangles"]<=mountain_tiles*72)
        assert(ridges.mesh.surface_get_array_index_len(0)==ridge_stats["triangles"]*3)
        var slope_mesh := model.get_node_or_null("TaludesTransicionV11") as MeshInstance3D
        assert((slope_mesh!=null)==(int(ridge_stats["foothill_triangles"])>0))
        assert(ridge_batches==1+int(slope_mesh!=null))
        var woods: MultiMeshInstance3D = model.find_child(
            "BosqueInstanciado3D",true,false) as MultiMeshInstance3D
        assert(int(stats["trees"])>0 and woods!=null)
        # The snow of the winter woods is painted on the leaves themselves.
        var snowy: float = (woods.material_override as ShaderMaterial).get_shader_parameter("frost")
        assert(snowy>0.8 if value==Biomes.WINTER else snowy==0.0)
        for draw in model.get_children():
            if draw is MultiMeshInstance3D and draw.has_meta("species"):
                assert(draw.material_override==woods.material_override and draw.get_meta("biome_vegetation")==value)
    assert(state==original)
    # Small-map coverage across every biome: premium rendering must retain
    # the exact same public cells and native unit presence as optimized.
    if dims==Vector2i(10,8):
        var premium: Node3D = Terrain.build(state,"F",0,false,false,false,false,false,true)
        assert(premium!=null and premium.get_meta("visual_biome")==value)
        assert(premium.get_meta("public_cells")==public)
        var detail_ridges: Dictionary = premium.get_meta("studio_mountains_v18b",{})
        if not detail_ridges.is_empty():
            assert(detail_ridges["divisions"]==12 and detail_ridges["triangles"]<=
                int(stats["mountain_ridges"])*288)
        var high_stats: Dictionary = premium.get_meta("render_stats")
        assert(high_stats["high_quality"] and high_stats["terrain_texture_pixels"]==256)
        assert(not stats["high_quality"] and stats["terrain_texture_pixels"]==64)
        for key in ["land","water","unknown","sites","camps","trees","mountain_ridges","biome_detail_tiles"]:
            assert(high_stats[key]==stats[key],"Profile changed public geometry count: "+key)
        assert(high_stats["units"]["native_models"]==stats["units"]["native_models"])
        assert(high_stats["units"]["fallback_markers"]==0)
        premium.free()
        assert(state==original)
    model.free()
    return stats

func _check_outside_picks(viewer: Control) -> void:
    var extent: Vector2 = viewer.holder.size
    assert(extent.x>0.0 and extent.y>0.0)
    var center: Vector2 = extent*0.5
    for point in [Vector2(-0.01,center.y),Vector2(extent.x,center.y),
            Vector2(center.x,-0.01),Vector2(center.x,extent.y),
            Vector2(NAN,center.y),Vector2(center.x,INF)]:
        assert(viewer.pick_hit_from_preview(point).is_empty())
        assert(viewer.pick_from_preview(point)==Vector2i(-1,-1))

func _check_focus_lost(viewer: Control) -> void:
    var board: Control = viewer._live_board
    var before: Dictionary = board.state.duplicate(true)
    var selected: String = board.selected_id
    var quote: Dictionary = board.pending_order.duplicate(true)
    var point: Vector2 = viewer.holder.size*0.5
    var touch := InputEventScreenTouch.new()
    touch.index = 0
    touch.position = point
    touch.pressed = true
    viewer._on_viewport_input(touch)
    assert(viewer._touch_points.size()==1)
    viewer._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    touch.pressed = false
    viewer._on_viewport_input(touch)
    assert(viewer._touch_points.is_empty() and not viewer._mouse_down)
    touch.pressed = true
    viewer._on_viewport_input(touch)
    touch.position = Vector2(NAN,point.y)
    touch.pressed = false
    viewer._on_viewport_input(touch)
    assert(viewer._touch_points.is_empty())
    # A duplicate press cannot revive an order or replace the first origin.
    touch.position = point
    touch.pressed = true
    viewer._on_viewport_input(touch)
    touch.position = point+Vector2(1,0)
    viewer._on_viewport_input(touch)
    assert(viewer._touch_suppressed and viewer._touch_origin==point)
    touch.pressed = false
    viewer._on_viewport_input(touch)
    assert(viewer._touch_points.is_empty())
    # Mouse cancellation and mouse-to-touch takeover both retire capture.
    var mouse := InputEventMouseButton.new()
    mouse.button_index = MOUSE_BUTTON_LEFT
    mouse.position = point
    mouse.pressed = true
    viewer._on_viewport_input(mouse)
    assert(viewer._mouse_down)
    mouse.pressed = false
    mouse.canceled = true
    viewer._on_viewport_input(mouse)
    assert(not viewer._mouse_down)
    mouse.canceled = false
    mouse.pressed = true
    viewer._on_viewport_input(mouse)
    touch.position = point
    touch.pressed = true
    viewer._on_viewport_input(touch)
    assert(not viewer._mouse_down)
    touch.pressed = false
    touch.canceled = true
    viewer._on_viewport_input(touch)
    mouse.pressed = false
    viewer._on_viewport_input(mouse)
    assert(viewer._touch_points.is_empty() and not viewer._mouse_down)
    # A press from outside cannot become a tap just inside the edge.
    touch.canceled = false
    touch.position = Vector2(-0.01,point.y)
    touch.pressed = true
    viewer._on_viewport_input(touch)
    assert(viewer._touch_points.is_empty())
    touch.position = Vector2(0.01,point.y)
    touch.pressed = false
    viewer._on_viewport_input(touch)
    assert(board.state==before and board.selected_id==selected and board.pending_order==quote)

func _check_camera_input_guard(viewer: Control) -> void:
    var board: Control = viewer._live_board
    var state: Dictionary = board.state.duplicate(true)
    var selected: String = board.selected_id
    var quote: Dictionary = board.pending_order.duplicate(true)
    var focus: Vector3 = viewer._look_at
    var zoom: float = viewer._camera_size
    var yaw: float = viewer._yaw
    var point: Vector2 = viewer.holder.size*0.5
    var initial_pick: Vector2i = viewer.pick_from_preview(point)
    assert(Framebuffer.projection_ready(viewer.holder,viewer.preview,viewer.camera))
    var radar: Control = viewer.immersive_hud.radar
    viewer._sync_3d_radar_footprint()
    var footprint: PackedVector2Array = radar._projected_viewport.duplicate()
    assert(footprint.size()==4)
    for factor in [NAN,INF,-1.0,0.0]:
        viewer._zoom_anchored(factor,point)
    viewer._zoom_anchored(0.8,Vector2(NAN,point.y))
    viewer._pan_between(point,Vector2(INF,point.y))
    var wheel := InputEventMouseButton.new()
    wheel.button_index = MOUSE_BUTTON_WHEEL_UP
    wheel.position = point
    wheel.pressed = true
    wheel.canceled = true
    viewer._on_viewport_input(wheel)
    assert(viewer._look_at==focus and viewer._camera_size==zoom and viewer._yaw==yaw)
    # Camera ownership may temporarily change during render-target reparenting.
    var touch := InputEventScreenTouch.new()
    touch.index = 0
    touch.position = point
    touch.pressed = true
    viewer._on_viewport_input(touch)
    assert(viewer._touch_points.size()==1)
    var substitute := Camera3D.new()
    viewer.preview.add_child(substitute)
    substitute.make_current()
    assert(not Framebuffer.projection_ready(viewer.holder,viewer.preview,viewer.camera))
    assert(viewer.pick_from_preview(point)==Vector2i(-1,-1))
    viewer._sync_3d_radar_footprint()
    assert(radar._projected_viewport.is_empty())
    viewer._zoom_anchored(0.8,point)
    viewer._pan_between(point,point+Vector2(50,0))
    touch.pressed = false
    viewer._on_viewport_input(touch)
    assert(viewer._touch_points.is_empty())
    viewer.camera.make_current()
    substitute.free()
    assert(Framebuffer.projection_ready(viewer.holder,viewer.preview,viewer.camera))
    assert(viewer.pick_from_preview(point)==initial_pick)
    viewer._sync_3d_radar_footprint()
    assert(radar._projected_viewport==footprint)
    # Model a size callback arriving after the press, before the release.
    touch.pressed = true
    viewer._on_viewport_input(touch)
    assert(viewer._touch_points.size()==1)
    viewer._last_input_extent=Vector2.ZERO
    viewer._sync_viewport_size()
    touch.pressed = false
    viewer._on_viewport_input(touch)
    assert(viewer._touch_points.is_empty())
    assert(viewer._look_at==focus and viewer._camera_size==zoom and viewer._yaw==yaw)
    assert(board.state==state and board.selected_id==selected and board.pending_order==quote)

func _check_physical_framebuffer() -> void:
    # Independent measurement against the window's real pixel size. The
    # previous assertion used the same helper for actual AND expected,
    # so could pass even if a 1.5x Android canvas were still undersampled.
    var previous_size: Vector2i = root.size
    var previous_content_size: Vector2i = root.content_scale_size
    var previous_mode := root.content_scale_mode
    var previous_aspect := root.content_scale_aspect
    root.content_scale_size = Vector2i(1520,720)
    root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
    root.size = Vector2i(2280,1080)
    var layout := Control.new()
    root.add_child(layout)
    layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var holder := SubViewportContainer.new()
    holder.stretch = true
    layout.add_child(holder)
    holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var target := SubViewport.new()
    target.own_world_3d = true
    holder.add_child(target)
    var physical_camera := Camera3D.new()
    target.add_child(physical_camera)
    physical_camera.current = true
    for i in range(4):
        await process_frame
    var logical: Vector2 = root.get_visible_rect().size
    assert(holder.size.is_equal_approx(logical))
    # Window resize can be constrained by the desktop QA display; compare
    # with its effective real dimensions rather than assuming the request
    # was honored. Android itself remains a separate emulator acceptance.
    var actual: Vector2i = root.size
    assert(actual.x>0 and actual.y>0)
    var renderer = Framebuffer.new()
    renderer.enable(holder,target)
    assert(target.get_parent()==layout and target.own_world_3d)
    assert(target.get_camera_3d()==physical_camera)
    assert(renderer.surface.size.is_equal_approx(holder.size))
    assert(renderer.surface.mouse_filter==Control.MOUSE_FILTER_IGNORE)
    assert(target.size==Framebuffer.fit_pixels(Vector2(actual)))
    if actual==Vector2i(2280,1080):
        assert(target.size==Vector2i(2280,1080))
        assert(target.size.x>int(holder.size.x))
    # Change only the logical rectangle: the physical framebuffer must
    # follow its actual pixel area and keep the display aligned with input.
    holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    holder.position = logical*0.125
    holder.size = logical*0.5
    await process_frame
    renderer.sync(holder,target)
    assert(renderer.surface.position.is_equal_approx(holder.position))
    assert(renderer.surface.size.is_equal_approx(holder.size))
    assert(target.size==Framebuffer.fit_pixels(Vector2(actual)*0.5))
    # Keep the valid texture AND its display rectangle when a layout
    # becomes too small during an Android surface transition.
    var stable_target: Vector2i = target.size
    var stable_size: Vector2 = renderer.surface.size
    var stable_position: Vector2 = renderer.surface.position
    holder.size = Vector2.ONE
    holder.position = Vector2.ZERO
    renderer.sync(holder,target)
    assert(not Framebuffer.projection_ready(holder,target,physical_camera))
    assert(target.size==stable_target and renderer.surface.size==stable_size)
    assert(renderer.surface.position==stable_position)
    holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await process_frame
    renderer.sync(holder,target)
    assert(target.size==Framebuffer.fit_pixels(Vector2(actual)))
    var first_surface: TextureRect = renderer.surface
    renderer.disable(holder,target)
    assert(target.get_parent()==holder and not renderer.active)
    assert(target.own_world_3d and renderer.surface.texture==null)
    # Repeated switches must reuse the same display node, without adding
    # another full-screen texture or changing the viewport's world.
    for i in range(3):
        renderer.enable(holder,target)
        assert(renderer.surface==first_surface and target.get_parent()==layout)
        assert(target.get_camera_3d()==physical_camera)
        assert(target.size==Framebuffer.fit_pixels(Vector2(actual)))
        renderer.disable(holder,target)
        assert(renderer.surface==first_surface and target.get_parent()==holder)
        assert(target.get_camera_3d()==physical_camera)
        assert(target.own_world_3d and renderer.surface.texture==null)
    assert(layout.get_child_count()==2)
    layout.free()
    root.content_scale_mode = previous_mode
    root.content_scale_aspect = previous_aspect
    root.content_scale_size = previous_content_size
    root.size = previous_size
    await process_frame
    print("V20_FRAMEBUFFER_SCALE physical=",actual," logical=",logical)

func _run() -> void:
    _check_native_presence_and_resolution()
    await _check_physical_framebuffer()
    root.content_scale_size = Vector2i(1280,800)
    assert(Biomes.CHOICES.size()==9)
    assert(Biomes.from_index(0)==Biomes.TEMPERATE)
    assert(Biomes.from_index(1)==Biomes.WINTER)
    assert(Biomes.from_index(2)==Biomes.CANYON)
    assert(Biomes.from_index(3)==Biomes.COASTAL)
    assert(Biomes.from_index(4)==Biomes.DESERT)
    assert(Biomes.from_index(5)==Biomes.URBAN)
    assert(Biomes.from_index(6)==Biomes.TROPICAL)
    assert(Biomes.from_index(7)==Biomes.WETLAND)
    assert(Biomes.from_index(8)==Biomes.ARCHIPELAGO)
    assert(Biomes.index_for({})==0)
    assert(Biomes.index_for({Biomes.FIELD:Biomes.WINTER})==1)
    assert(not Biomes.valid("unknown"))
    var different_colors: Dictionary = {}
    for value in Biomes.CHOICES:
        var c: Color = Terrain._biome_color("mountain",Vector2i(3,3),value)
        different_colors[c.to_html()] = true
        var s: Color = Terrain._biome_color("plain",Vector2i(2,4),value)
        assert(c!=s)
        _check_biome(value,Vector2i(10,8))
    assert(different_colors.size()==9)
    _check_biome(Biomes.COASTAL,Vector2i(24,18))
    _check_biome(Biomes.WINTER,Vector2i(40,30))
    _check_biome(Biomes.CANYON,Vector2i(40,30),true)
    for extra in [Biomes.DESERT,Biomes.URBAN]:
        _check_biome(extra,Vector2i(24,18))
        _check_biome(extra,Vector2i(40,30),true)

    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    for i in range(7):
        await process_frame
    assert(main.biome_picker.item_count==9)
    assert(main.skirmish_setup.biome_picker.item_count==9)
    assert(main.battle_3d_button!=null)
    assert(main.compact_3d!=null)
    assert(main.battle_3d_view==null)
    var board: Control = main.board
    board.ai_enabled=false
    board.autosave_enabled=false
    board.new_game(1,true,false,false,true,false,false,0,0,
        Vector2i(10,8),{},"clear",false,Biomes.COASTAL)
    assert(board.state[Biomes.FIELD]==Biomes.COASTAL)
    main._continue_from_home()
    var original: Dictionary = board.state.duplicate(true)
    main._open_battle_3d()
    var viewer: Control = main.battle_3d_view
    assert(viewer!=null and viewer.visible)
    assert(viewer._live_board==board)
    assert(viewer._scene.get_meta("visual_biome")==Biomes.COASTAL)
    assert(viewer.preview.render_target_update_mode==SubViewport.UPDATE_ALWAYS)
    assert(viewer._cells.size()==80)
    assert(viewer.tap_battle_cell(Vector2i(1,1)))
    assert(board.state==original)
    for i in range(10):
        await process_frame
    print("V20_VIEWPORT_CAP: actual=",viewer.preview.size,
        " holder=",viewer.holder.size,
        " shrink=",viewer.holder.stretch_shrink)
    if viewer.preview.size.x>1600 or viewer.preview.size.y>900: # The view's own limit.
        push_error("V20 unsafe GPU texture size on Android")
        quit(1)
        return
    if DisplayServer.get_name()!="headless":
        DirAccess.make_dir_recursive_absolute(
            ProjectSettings.globalize_path("res://artifacts"))
        var img: Image = viewer.preview.get_texture().get_image()
        assert(img!=null and not img.is_empty())
        assert(img.save_png(
            "res://artifacts/tarvoka_biomes_v20_delta_in_battle.png")==OK)
    viewer.close_view()
    assert(not viewer.visible)
    assert(viewer.preview.render_target_update_mode==SubViewport.UPDATE_DISABLED)
    assert(board.state==original)
    main._set_compact_hud(true)
    # The legacy compact toolbar is hidden; use the actual immersive HUD.
    assert(main.immersive_battle_hud.battle_3d_button.is_visible_in_tree())
    main._open_battle_3d()
    assert(viewer.visible)
    viewer.close_view()
    main._set_compact_hud(false)
    main.biome_picker.select(2)
    main.scenario_picker.select(1)
    main._confirm_new_game()
    assert(Biomes.from_state(board.state)==Biomes.CANYON)
    assert(Codec.decode(Codec.encode(board.state))==board.state)
    main._open_battle_3d()
    assert(viewer._scene.get_meta("visual_biome")==Biomes.CANYON)
    viewer.close_view()
    # Simulate Android's entry policy on the desktop CI runner. The same
    # production entrypoints, not the manual 3D button, must open the view.
    main._default_live_3d = true
    viewer._prefer_high_quality = true
    main._confirm_new_game()
    # The models still missing are prepared first, one per frame.
    for i in range(120):
        await process_frame
        if viewer.visible:
            break
    assert(viewer.visible and viewer._live_board==board)
    assert(viewer._native_framebuffer.active)
    assert(viewer.preview.get_parent()!=viewer.holder)
    assert(viewer.preview.size==Framebuffer.fit_pixels(Framebuffer.physical_extent(viewer.holder)))
    assert(viewer._native_framebuffer.surface.texture==viewer.preview.get_texture())
    # The visual profile switch must be reversible without modifying saves
    # or rebuilding a different camera framing. Verify both live backends.
    var quality_state: Dictionary = board.state.duplicate(true)
    var high_cells: Dictionary = viewer._cells.duplicate(true)
    var high_stats: Dictionary = viewer._scene.get_meta("render_stats")
    assert(high_stats["high_quality"] and high_stats["terrain_texture_pixels"]==256)
    assert(viewer.preview.msaa_3d==Viewport.MSAA_2X)
    _check_outside_picks(viewer)
    _check_focus_lost(viewer)
    _check_camera_input_guard(viewer)
    var focus_before: Vector3 = viewer._look_at
    var zoom_before: float = viewer._camera_size
    # Stage an external order only in its originating view. The profile
    # must not replace that order, and must take effect when it is cleared
    # even when a caller reuses the same summary key.
    var profile_key: int = hash(["performance-profile-test",board.state])
    var temporary_order: Dictionary = {"kind":"move","unit_id":"profile_test","cell":Vector2i(1,1)}
    board.pending_order = temporary_order.duplicate(true)
    board.set_battery_saver(true)
    viewer.sync_live_battle(profile_key)
    assert(viewer.visible and viewer._native_framebuffer.active and board.pending_order==temporary_order)
    board.pending_order.clear()
    viewer.sync_live_battle(profile_key)
    assert(viewer.visible and not viewer._native_framebuffer.active)
    assert(viewer.preview.get_parent()==viewer.holder)
    var low_stats: Dictionary = viewer._scene.get_meta("render_stats")
    assert(not low_stats["high_quality"] and low_stats["terrain_texture_pixels"]==64)
    assert(viewer.preview.msaa_3d==Viewport.MSAA_DISABLED)
    assert(viewer._cells==high_cells)
    assert(low_stats["units"]["native_models"]==high_stats["units"]["native_models"])
    assert(low_stats["units"]["fallback_markers"]==0)
    _check_outside_picks(viewer)
    _check_camera_input_guard(viewer)
    assert(board.state==quality_state and viewer._look_at==focus_before and viewer._camera_size==zoom_before)
    board.set_battery_saver(false)
    viewer.sync_live_battle(hash(["quality-profile-test",board.state]))
    assert(viewer.visible and viewer._native_framebuffer.active)
    assert(viewer._scene.get_meta("render_stats")["high_quality"])
    assert(viewer.preview.msaa_3d==Viewport.MSAA_2X and viewer._cells==high_cells)
    assert(board.state==quality_state and viewer._look_at==focus_before and viewer._camera_size==zoom_before)
    viewer._open_3d_command_center()
    assert(not viewer.visible and main.command_menu.visible)
    assert(not viewer._native_framebuffer.active and viewer.preview.get_parent()==viewer.holder)
    main._close_command_menu()
    for i in range(3):
        await process_frame
    assert(viewer.visible and viewer._live_board==board)
    viewer.close_view()
    for i in range(3):
        await process_frame
    assert(not viewer.visible) # Explicit compatibility exit stays available.
    main._continue_from_home()
    for i in range(3):
        await process_frame
    assert(viewer.visible and viewer._live_board==board)
    viewer.close_view()
    main.queue_free()
    print("PASS TARVOKA_3D_FOUR_BIOMES_V20: 4 true mesh biomes, 10x8/24x18/40x30, fog secrecy, 3D mobile battle controls, main save, bounded GPU resources")
    quit(0)
