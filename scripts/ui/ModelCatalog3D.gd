extends RefCounted
# Game IDs are stable save keys. Studio IDs also include specialist variants
# and comparison models. Use the battle resolver for shared families.
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const SITES := ["city","factory","armor_plant","artillery_depot","drone_center","airbase","shipyard"]
static var IDS: Array = Roles.ORDER + Arsenal.ORDER + SITES
const NAVAL := {
    "corvette": Terrain.CorvetteArt, "frigate": Terrain.FrigateArt,
    "landing_ship": Terrain.LandingArt, "usv": Terrain.SurfaceDroneArt
}
const CELL := 128
const COLUMNS := 7

static func level(role: String) -> int:
    match Terrain.tactical_art_role(role):
        "tank": return 31
        "apc": return 14
    return 13

static func build(key: String, faction: int) -> Node3D:
    if key not in IDS or (faction < 0 and not (key in SITES and faction == -1)) or faction >= Style.FACTIONS.size():
        return null
    if key in SITES:
        var pos := Vector2i(4,3)
        var state := {"terrain":Scenarios.terrain(0),
            "visual_factions":{"0":Style.FACTIONS[faction].key,"1":Style.FACTIONS[(faction+1)%8].key},
            "economy":{"sites":[{"kind":key,"pos":pos,"owner":-1 if faction == -1 else 0,"visual_level":3}]}}
        var holder := Node3D.new()
        Terrain._make_sites(holder,state,{pos:{"seen":true,"visible":true,"kind":"plain"}},true)
        var site := holder.get_child(0) as Node3D
        holder.remove_child(site)
        holder.free()
        site.position = Vector3.ZERO
        return site
    var made: Node3D = Terrain.Shelf.take(key,faction)
    if made != null:
        # The one of the battle. Its mesh follows whatever pose it is given.
        Terrain.condition(made,key,99)
        made.set_meta("tarvoka_model_touched",true)
        return made
    if key in NAVAL:
        return NAVAL[key].build(faction,level(key))
    var art := Terrain.tactical_art_role(key)
    var model := Models.build(art,faction,true,level(key))
    return Terrain.Variants.apply(Terrain.TemplateCache.battle_art(art,model),key,faction)

static func light_world(parent: Node) -> Camera3D:
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.near = 0.01
    camera.far = 500.0
    parent.add_child(camera)
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color.TRANSPARENT
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("e4efff")
    env.ambient_light_energy = 0.68
    camera.environment = env
    # The second one faces the camera and only skims the roofs: any higher, and
    # the varnish of every flat one threw it back as a sheet of white.
    for rotation in [Vector3(-52,26,0),Vector3(-2,-139,0)]:
        var light := DirectionalLight3D.new()
        light.rotation_degrees = rotation
        light.light_energy = 1.12 if rotation.y>0 else 0.75
        parent.add_child(light)
    return camera

static func frame(camera: Camera3D, model: Node3D, yaw: float, zoom: float=1.0) -> void:
    var basis := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,deg_to_rad(-24.0))
    var view := Transform3D(basis.transposed(),Vector3.ZERO)
    var bounds := AABB()
    var meshes := model.find_children("*","GeometryInstance3D",true,false)
    if model is MeshInstance3D:
        meshes.append(model)
    for child in meshes:
        var mesh := child as GeometryInstance3D
        if not (mesh is MeshInstance3D or mesh is MultiMeshInstance3D) or not mesh.is_visible_in_tree() or mesh.layers == 0:
            continue
        if mesh.get("mesh") == null and mesh.get("multimesh") == null or mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
            continue
        # The box of a whole unit, turned round, would leave it far away.
        var box: AABB = mesh.call("outline",view) if mesh.has_method("outline") else view * mesh.global_transform * mesh.get_aabb()
        bounds = bounds.merge(box) if bounds.has_surface() else box
    camera.transform = Transform3D(basis,basis*(bounds.get_center()+Vector3.BACK*(bounds.size.z+10.0)))
    camera.size = maxf(0.01,maxf(bounds.size.x,bounds.size.y)*1.09/zoom)

# Share a single sheet per requested palette. No models, scenes or live
# viewports are instantiated by a production row or dossier.
static var _thumbnails := {}
static var _sheets := {}

# A list shows them at a third of their size: without smaller versions of the
# sheet they came out jagged.
static func _sheet(faction: int) -> Texture2D:
    if not _sheets.has(faction):
        var path := "res://assets/catalog/faction_%d.png"%faction
        var out: Texture2D = null
        if ResourceLoader.exists(path):
            var image: Image = load(path).get_image()
            if image != null and image.generate_mipmaps() == OK:
                out = ImageTexture.create_from_image(image)
        _sheets[faction] = out
    return _sheets[faction]

static func thumbnail(key: String, tint: Color) -> AtlasTexture:
    var faction := -1
    for i in range(Style.FACTIONS.size()):
        if tint == Style.faction_color(i):
            faction = i
            break
    var slot := SITES.find(key) if faction == -1 else IDS.find(key)
    if slot < 0:
        return null
    var cache_key := Vector2i(faction,slot)
    if not _thumbnails.has(cache_key):
        if _sheet(faction) == null:
            return null
        var tile := AtlasTexture.new()
        tile.atlas = _sheet(faction)
        tile.filter_clip = true
        tile.region = Rect2(slot%COLUMNS*CELL, floori(float(slot)/COLUMNS)*CELL,CELL,CELL)
        _thumbnails[cache_key] = tile
    return _thumbnails[cache_key]
