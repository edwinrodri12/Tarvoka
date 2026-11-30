extends SceneTree
const Art = preload("res://scripts/ui/UnitModels3D.gd")
var failures: int = 0
var workload: Array[Dictionary] = []

# Traverse authored visibility rather than is_visible_in_tree: models are
# deliberately detached while their resource budgets are measured.
func _inventory(node: Node, counts: Dictionary, ancestor_visible: bool = true) -> void:
    var shown: bool = ancestor_visible
    if node is Node3D:
        shown = shown and (node as Node3D).visible
    if node is MeshInstance3D:
        var mesh_node: MeshInstance3D = node as MeshInstance3D
        if mesh_node.mesh != null:
            counts["allocated_meshes"] += 1
            if shown:
                counts["visible_meshes"] += 1
                counts["visible_triangles"] += int(mesh_node.mesh.get_faces().size()/3)
    for child in node.get_children():
        _inventory(child,counts,shown)

func _initialize() -> void:
    call_deferred("_run")

func check(value: bool, label: String) -> void:
    if not value:
        failures += 1
        push_error(label)

# Solid background is deliberately used in the dry studio orbit. Check
# both model coverage and a clear margin, not just a non-empty PNG.
func _check_framed_image(image: Image, label: String) -> void:
    var bg: Color = image.get_pixel(0,0)
    var coverage: int = 0
    var border: int = 0
    for y in range(0,image.get_height(),4):
        for x in range(0,image.get_width(),4):
            var pixel: Color = image.get_pixel(x,y)
            if absf(pixel.r-bg.r)+absf(pixel.g-bg.g)+absf(pixel.b-bg.b)>0.12:
                coverage+=1
                if x<12 or y<12 or x>=image.get_width()-12 or y>=image.get_height()-12:
                    border+=1
    check(coverage>400,label+" contains a visible model")
    check(border==0,label+" has a clear 12-pixel inspection margin")

# Verify actual surface contact at the center of the accessory footprint,
# not merely overlapping world-space bounding boxes.
func _deck_center_contact(cover: MeshInstance3D, deck: MeshInstance3D) -> bool:
    var cover_box: AABB = cover.get_aabb()
    var center: Vector3 = cover_box.get_center()
    var bottom: Vector3 = cover.transform*Vector3(center.x,cover_box.position.y,center.z)
    var top: Vector3 = cover.transform*Vector3(center.x,cover_box.end.y,center.z)
    var faces: PackedVector3Array = deck.mesh.get_faces()
    var to_deck: Transform3D = deck.transform.affine_inverse()
    for i in range(0,faces.size(),3):
        if Geometry3D.segment_intersects_triangle(to_deck*bottom,to_deck*top,faces[i],faces[i+1],faces[i+2])!=null:
            return true
    return false

# Derive the expected pigment from the fixed twelve-vertex station
# topology, independently of the authored shade metadata.
func _expected_hull_pigment(index: int, paint: Color, detail: bool) -> Color:
    if not detail:
        return paint
    var face: int = floori(float(index)/6.0)
    var station: int = floori(float(face)/12.0)
    var side: int = face%12
    var shade: float = 0.40 if side in [4,10] else 0.12
    if side in [3,11] and station in [0,1,5,6,12,13]:
        shade = 0.27
    return paint.lerp(Color("#35434E"),shade)

func _closed(mesh: Mesh) -> bool:
    var edges: Dictionary = {}
    var vertices: PackedVector3Array = mesh.get_faces()
    for i in range(0, vertices.size(), 3):
        for j in range(3):
            var a: String = str(vertices[i + j])
            var b: String = str(vertices[i + (j + 1) % 3])
            var key: String = a + "|" + b if a < b else b + "|" + a
            edges[key] = int(edges.get(key, 0)) + 1
    if edges.is_empty():
        return false
    for n in edges.values():
        if n != 2:
            return false
    return true

# Godot uses clockwise front faces. A closed outward-wound volume
# therefore has negative signed volume under the mathematical convention.
func _outward(mesh: Mesh) -> bool:
    var v: PackedVector3Array = mesh.get_faces()
    var volume: float = 0.0
    for i in range(0,v.size(),3):
        volume += v[i].dot(v[i+1].cross(v[i+2])) / 6.0
    return volume < -0.0000001

func _check_surface(node: Node) -> void:
    if node is MeshInstance3D:
        var part: MeshInstance3D = node as MeshInstance3D
        var mat: StandardMaterial3D = part.material_override as StandardMaterial3D
        check(part.get_meta("destroyer_surface_v15",false), "Naval surface finish: " + str(part.name))
        var smoke_fx: bool = part.get_meta("destroyer_soft_smoke_v136",false)
        if smoke_fx:
            check(str(part.name).begins_with("Humo_") and str(part.get_parent().name)=="DanoNavalVisual","Transparency restricted to intended smoke")
            check(mat != null and mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA and mat.depth_draw_mode==BaseMaterial3D.DEPTH_DRAW_DISABLED and mat.cull_mode==BaseMaterial3D.CULL_BACK,"Controlled smoke transparency")
        else:
            check(mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.cull_mode == BaseMaterial3D.CULL_BACK, "Opaque solid material: " + str(part.name))
    for child in node.get_children():
        _check_surface(child)

# Verify finish identities and palette switching on independent instances.
func _check_material_families(model: Node3D, lod: int) -> void:
    var families: Dictionary = {
        "CascoNaval":"hull", "Cubierta":"deck", "Superestructura/TechoPuente":"enamel",
        "Superestructura/MarcoFrontal_0":"gasket", "Superestructura/CristalFrontal_0":"optics",
        "Superestructura/TiradorPosterior":"hardware","ConjuntoPopa/Helipuerto":"deck",
        "ConjuntoPopa/MarcaHelipuertoCentro":"marking","DanoNavalVisual/Humo_0":"smoke"
    }
    for path in families:
        var node: MeshInstance3D = model.get_node_or_null(path) as MeshInstance3D
        check(node!=null,"Material family part "+path)
        if node==null:
            continue
        check(node.get_meta("destroyer_finish_family","")==families[path],"Correct material family "+path)
    var deck: StandardMaterial3D = (model.get_node("Cubierta") as MeshInstance3D).material_override as StandardMaterial3D
    var glass: StandardMaterial3D = (model.get_node("Superestructura/CristalFrontal_0") as MeshInstance3D).material_override as StandardMaterial3D
    var gasket: StandardMaterial3D = (model.get_node("Superestructura/MarcoFrontal_0") as MeshInstance3D).material_override as StandardMaterial3D
    check(deck.roughness>glass.roughness and gasket.metallic==0.0,"Non-slip deck and matte gasket contrast with optics")
    var glazing_paths: Array = ["CristalFrontal_0","CristalFrontal_1","CristalFrontal_2"]
    for side in [-1,1]:
        for i in range(2):
            glazing_paths.append("CristalLateral_%d_%d" % [side,i])
    for name in glazing_paths:
        var pane: MeshInstance3D = model.get_node("Superestructura/"+str(name)) as MeshInstance3D
        var frame: MeshInstance3D = model.get_node("Superestructura/"+str(name).replace("Cristal","Marco")) as MeshInstance3D
        var pane_mat: StandardMaterial3D = pane.material_override as StandardMaterial3D
        var frame_mat: StandardMaterial3D = frame.material_override as StandardMaterial3D
        check(pane.get_meta("destroyer_glass_sheet_v127",false)==(lod>=13),"Glazing detail tier")
        check(frame.get_meta("destroyer_glass_frame_v127",false)==(lod>=13),"Window frame detail tier")
        check(pane_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and frame_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"Glazing remains opaque")
        if lod>=13:
            check(pane_mat.albedo_texture!=null and pane_mat.albedo_texture==glass.albedo_texture,"Shared optical pigment")
            check(pane_mat.albedo_color.is_equal_approx(Color("#547C91")) and is_equal_approx(pane_mat.roughness,0.20),"Refined optical tone")
            check(frame_mat.albedo_color.is_equal_approx(Color("#303C46")) and frame_mat.roughness>pane_mat.roughness,"Contrasting matte frame")
            var pane_bounds: AABB = pane.get_aabb()
            check((pane_bounds.size*pane_mat.uv1_scale).is_equal_approx(Vector3(0.94,0.94,0.94)),"Optical projection covers actual bounds")
            check((pane_bounds.get_center()*pane_mat.uv1_scale+pane_mat.uv1_offset).is_equal_approx(Vector3(0.5,0.5,0.5)),"Optical projection centered")
        else:
            check(pane_mat.albedo_texture==null and is_equal_approx(pane_mat.roughness,0.24),"Tactical glazing unchanged")
    if lod>=13 and glass.albedo_texture!=null:
        var optical_sheet: Image = glass.albedo_texture.get_image()
        check(optical_sheet.get_width()==64 and optical_sheet.get_height()==64 and optical_sheet.has_mipmaps(),"Compact mipmapped glazing pigment")
        check(optical_sheet.get_pixel(32,49).r>optical_sheet.get_pixel(32,12).r+0.20,"Visible gradient and reflection accent")
        check(optical_sheet.get_pixel(0,32).r<optical_sheet.get_pixel(32,32).r,"Dark optical rim")
        for yy in [0,12,32,49,63]:
            for xx in [0,16,32,48,63]:
                check(is_equal_approx(optical_sheet.get_pixel(xx,yy).a,1.0),"Optical pigment fully opaque")

    check(deck.albedo_color.is_equal_approx(Color("#657481")),"Mid-value non-slip deck")
    check((deck.normal_texture!=null)==(lod>=13),"Deck microrelief inspection tier")
    if lod>=13:
        check(deck.normal_scale>0.40,"Deck relief differentiated from hull")
    var hull_mat: StandardMaterial3D = (model.get_node("CascoNaval") as MeshInstance3D).material_override as StandardMaterial3D
    check((hull_mat.roughness_texture!=null)==(lod>=13),"Inspection roughness map tier")
    if lod>=13:
        check(hull_mat.normal_scale<=0.25 and deck.normal_scale>hull_mat.normal_scale,"Restrained hull grain; stronger deck relief")
    check(deck.roughness_texture==hull_mat.roughness_texture,"Deck and hull reuse one roughness resource")
    var deck_node: MeshInstance3D = model.get_node("Cubierta") as MeshInstance3D
    var landing_node: MeshInstance3D = model.get_node("ConjuntoPopa/Helipuerto") as MeshInstance3D
    var landing_mat: StandardMaterial3D = landing_node.material_override as StandardMaterial3D
    check(deck_node.get_meta("destroyer_deck_sheet_v126",false)==(lod>=13),"Decorative deck sheet inspection tier")
    check(not landing_node.has_meta("destroyer_deck_sheet_v126"),"Landing marks remain independent")
    if lod>=13:
        check(deck.albedo_texture!=null and deck.albedo_texture!=landing_mat.albedo_texture,"Deck and landing pigments distinct")
        check(deck.normal_texture==landing_mat.normal_texture and deck.roughness_texture==landing_mat.roughness_texture,"Deck retains shared material resources")
        var deck_bounds: AABB = deck_node.get_aabb()
        check((deck_bounds.size*deck.uv1_scale).is_equal_approx(Vector3(0.90,0.90,0.90)),"Deck projection covers its actual bounds")
        check((deck_bounds.get_center()*deck.uv1_scale+deck.uv1_offset).is_equal_approx(Vector3(0.5,0.5,0.5)),"Deck projection centered")
        if deck.albedo_texture!=null:
            var deck_sheet: Image = deck.albedo_texture.get_image()
            check(deck_sheet.get_width()==256 and deck_sheet.get_height()==256 and deck_sheet.has_mipmaps(),"Bounded deck sheet with mipmaps")
            check(deck_sheet.get_pixel(128,30).r+0.05<deck_sheet.get_pixel(128,128).r,"Distinct dark decorative region")
            check(deck_sheet.get_pixel(128,54).r>deck_sheet.get_pixel(128,30).r+0.08,"Contrasting decorative border")
            for yy in [0,30,54,128,255]:
                for xx in [0,30,54,128,255]:
                    check(is_equal_approx(deck_sheet.get_pixel(xx,yy).a,1.0),"Deck pigment opaque")

    var hull_node: MeshInstance3D = model.get_node("CascoNaval") as MeshInstance3D
    check(hull_node.get_meta("destroyer_hull_normals_v131",false)==(lod>=13),"Hull normal separation inspection tier")
    check(hull_node.get_meta("destroyer_hull_satin_v131",false)==(lod>=13),"Hull satin inspection tier")
    if lod>=13:
        check(is_equal_approx(hull_mat.roughness,0.80) and is_equal_approx(hull_mat.metallic,0.14) and is_equal_approx(hull_mat.metallic_specular,0.30),"Restrained hull glare")
        var normals: PackedVector3Array = hull_node.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
        var top_min: float = 1.0
        for station in range(14):
            for vertex in range(6):
                top_min = minf(top_min,normals[station*72+6+vertex].y)
        check(top_min>0.99,"Top face normals do not blend into flanks")
        check(_closed(hull_node.mesh) and _outward(hull_node.mesh),"Hull remains closed after normal separation")
    else:
        check(is_equal_approx(hull_mat.roughness,0.62) and is_equal_approx(hull_mat.metallic,0.28),"Original tactical hull material")

    check(hull_node.get_meta("destroyer_hull_sheet_v124",false)==(lod>=13),"V1.24 hull sheet inspection tier")
    check(hull_node.get_meta("destroyer_hull_graphic_v133",false)==(lod>=13),"V1.33 hull graphic detail tier")
    check(hull_node.get_meta("destroyer_hull_uv_v134",false)==(lod>=13) and hull_node.get_meta("destroyer_hull_atlas_v134",false)==(lod>=13),"Authored hull UV inspection tier")
    if lod>=13:
        check(hull_mat.albedo_texture!=null and hull_mat.albedo_texture!=deck.albedo_texture,"Distinct hull pigment, separate from deck")
        check(hull_mat.vertex_color_use_as_albedo and not hull_mat.uv1_triplanar,"Integral faction pigment with explicit UV")
        check(hull_mat.uv1_scale.is_equal_approx(Vector3.ONE) and hull_mat.uv1_offset.is_zero_approx(),"Authored UV atlas not distorted by material projection")
        var hull_arrays: Array = hull_node.mesh.surface_get_arrays(0)
        var uvs: PackedVector2Array = hull_arrays[Mesh.ARRAY_TEX_UV]
        var tangents: PackedFloat32Array = hull_arrays[Mesh.ARRAY_TANGENT]
        var hull_verts: PackedVector3Array = hull_arrays[Mesh.ARRAY_VERTEX]
        var hull_bounds: AABB = hull_node.get_aabb()
        check(uvs.size()==hull_verts.size() and tangents.size()==4*hull_verts.size(),"Complete UV and normal-map tangent arrays")
        for i in range(uvs.size()):
            var uv: Vector2 = uvs[i]
            var vertex: Vector3 = hull_verts[i]
            var normalized: Vector3 = (vertex-hull_bounds.position)/hull_bounds.size
            var face: int = floori(float(i)/6.0)
            var side: int = face%12
            var expected_uv: Vector2
            if i>=1008:
                expected_uv = Vector2(0.02+0.96*normalized.x,0.77+0.21*normalized.y)
            elif side in [3,4,5,9,10,11]:
                expected_uv = Vector2(0.02+0.96*normalized.z,0.02+0.58*normalized.y)
            else:
                expected_uv = Vector2(0.02+0.96*normalized.z,0.63+0.11*normalized.x)
            check(uv.is_equal_approx(expected_uv),"Stable side/top/end atlas island")
        for i in range(0,uvs.size(),3):
            check(absf((uvs[i+1]-uvs[i]).cross(uvs[i+2]-uvs[i]))>0.00000001,"Every hull triangle has nondegenerate UVs")
        for value in tangents:
            check(is_finite(value),"Finite normal-map tangents")
        if hull_mat.albedo_texture!=null:
            var hull_sheet: Image = hull_mat.albedo_texture.get_image()
            check(hull_sheet.get_width()==256 and hull_sheet.get_height()==256 and hull_sheet.has_mipmaps(),"Opaque mipmapped hull sheet size")
            check(hull_sheet.get_pixel(44,125).r+0.15<hull_sheet.get_pixel(44,50).r,"Staggered upper divisions")
            check(hull_sheet.get_pixel(67,50).r+0.10<hull_sheet.get_pixel(67,125).r,"Distinct lower divisions")
            check(hull_sheet.get_pixel(44,125).r+0.20<hull_sheet.get_pixel(50,125).r,"Crisp side graphic divisions")
            check(hull_sheet.get_pixel(72,125).r+0.10<hull_sheet.get_pixel(72,95).r,"Decorative field contrast")
            check(hull_sheet.get_pixel(44,175).r>0.93 and hull_sheet.get_pixel(67,220).r>0.93,"Neutral top and end islands avoid smeared side graphics")
            for yy in [0,64,128,192,255]:
                for xx in [0,64,128,192,255]:
                    check(is_equal_approx(hull_sheet.get_pixel(xx,yy).a,1.0),"Hull sheet fully opaque")

    var atlas: Texture2D
    var atlas_rough: Texture2D
    for path in ["Superestructura/CarcasaInferior","Superestructura/Puente","Superestructura/TechoPuente","TorreMastil/CarcasaMastil"]:
        var plate: MeshInstance3D = model.get_node(path) as MeshInstance3D
        var material: StandardMaterial3D = plate.material_override as StandardMaterial3D
        check(plate.get_meta("destroyer_panel_atlas_v123",false)==(lod>=13),"Panel atlas detail tier")
        if lod>=13:
            check(material.albedo_texture!=null and material.roughness_texture!=null and material.uv1_triplanar,"Opaque authored panel maps")
            if atlas==null:
                atlas=material.albedo_texture
                atlas_rough=material.roughness_texture
            check(material.albedo_texture==atlas and material.roughness_texture==atlas_rough,"Shared panel atlas resources")
            var extent: Vector3 = plate.get_aabb().size
            check((extent*material.uv1_scale).is_equal_approx(Vector3(0.90,0.90,0.90)),"One local atlas across shell bounds")
            check((plate.get_aabb().get_center()*material.uv1_scale+material.uv1_offset).is_equal_approx(Vector3(0.5,0.5,0.5)),"Atlas centered on actual shell")
    if atlas!=null:
        var image: Image = atlas.get_image()
        check(image.get_width()==128 and image.get_height()==128 and image.has_mipmaps(),"Bounded mipmapped atlas")
        check(image.get_pixel(43,64).r+0.15<image.get_pixel(20,64).r,"Panel joint readable")
        for yy in [0,32,64,96,127]:
            for xx in [0,32,64,96,127]:
                check(is_equal_approx(image.get_pixel(xx,yy).a,1.0),"Panel atlas fully opaque")
    var left_badge: MeshInstance3D = model.get_node("Superestructura/FaccionPuente_-1") as MeshInstance3D
    var right_badge: MeshInstance3D = model.get_node("Superestructura/FaccionPuente_1") as MeshInstance3D
    var left_mat: StandardMaterial3D = left_badge.material_override as StandardMaterial3D
    var right_mat: StandardMaterial3D = right_badge.material_override as StandardMaterial3D
    check(left_badge.get_meta("destroyer_integrated_livery",false)==(lod>=13),"Livery inspection tier")
    check(right_badge.get_meta("destroyer_integrated_livery",false)==(lod>=13),"Mirrored livery inspection tier")
    if lod>=13:
        check(_closed(left_badge.mesh) and _outward(left_badge.mesh) and _closed(right_badge.mesh) and _outward(right_badge.mesh),"Closed livery inserts")
        check(left_mat.albedo_texture!=null and left_mat.albedo_texture==right_mat.albedo_texture and not left_mat.uv1_triplanar,"Both faction panels share planar pigment mask")
        if left_mat.albedo_texture!=null:
            var mask: Image = left_mat.albedo_texture.get_image()
            check(mask!=null and mask.get_width()==128 and mask.get_height()==48,"Livery mask dimensions")
            if mask!=null:
                var shade: Color = mask.get_pixel(55,24)
                var background: Color = mask.get_pixel(18,24)
                check(background.r-shade.r>0.35 and is_equal_approx(shade.r,shade.g) and is_equal_approx(shade.g,shade.b),"Neutral high-contrast graphic")
        var bridge: Node3D = model.get_node("Superestructura") as Node3D
        for side in [-1,1]:
            var badge: MeshInstance3D = bridge.get_node("FaccionPuente_%d" % side) as MeshInstance3D
            var door: MeshInstance3D = bridge.get_node("PuertaServicio_%d" % side) as MeshInstance3D
            var vent: MeshInstance3D = bridge.get_node("MarcoVentilacion_%d" % side) as MeshInstance3D
            var wall: MeshInstance3D = bridge.get_node("CarcasaInferior") as MeshInstance3D
            var bounds: AABB = badge.transform*badge.get_aabb()
            check(not bounds.intersects(door.transform*door.get_aabb()) and not bounds.intersects(vent.transform*vent.get_aabb()),"Badge avoids door and vent")
            check(bounds.intersects(wall.transform*wall.get_aabb()),"Badge mounted to bridge wall")
    var fx: Node3D = model.get_node("DanoNavalVisual") as Node3D
    var cloud: MeshInstance3D = fx.get_node("Humo_0") as MeshInstance3D
    check(cloud.get_meta("destroyer_irregular_cloud",false)==(lod>=13),"Irregular plume only in inspection LOD")
    if lod>=13:
        check(cloud.mesh is ArrayMesh and (fx.get_node("Humo_4") as MeshInstance3D).mesh==cloud.mesh,"Shared irregular plume geometry")
        var verts: PackedVector3Array = cloud.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var low_radius: float = 1.0
        var high_radius: float = 0.0
        for vertex in verts:
            low_radius = minf(low_radius,vertex.length())
            high_radius = maxf(high_radius,vertex.length())
        check(high_radius-low_radius>0.05,"Cloud silhouette is not a perfect sphere")
        var soot_colors: PackedColorArray = cloud.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
        var soot_min: float = 1.0
        var soot_max: float = 0.0
        var density_min: float = 1.0
        var density_max: float = 0.0
        check(soot_colors.size()==verts.size(),"Soot pigment per vertex")
        for tint in soot_colors:
            soot_min = minf(soot_min,tint.r)
            soot_max = maxf(soot_max,tint.r)
            density_min = minf(density_min,tint.a)
            density_max = maxf(density_max,tint.a)
            check(tint.a>=0.515 and tint.a<=0.965,"Bounded smoke vertex density")
        check(density_max-density_min>0.20,"Density varies across lobes")
        check(soot_max-soot_min>0.20,"Visible soot pigment hierarchy")
        var previous: MeshInstance3D = cloud
        for i in range(5):
            var lobe: MeshInstance3D = fx.get_node("Humo_%d" % i) as MeshInstance3D
            var soot: StandardMaterial3D = lobe.material_override as StandardMaterial3D
            check(lobe.get_meta("destroyer_organic_plume_v135",false),"Organic inspection plume")
            check(soot.vertex_color_use_as_albedo and soot.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA and is_equal_approx(soot.metallic_specular,0.12),"Matte translucent smoke only")
            check(lobe.get_meta("destroyer_soft_smoke_v136",false) and is_equal_approx(soot.albedo_color.a,0.96-float(i)*0.075),"Lobe density falls with height")
            check(lobe.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Smoke does not cast solid shadows")
            if i>0:
                check((previous.transform*previous.get_aabb()).intersects(lobe.transform*lobe.get_aabb()),"Adjacent authored plume bounds overlap")
                check(lobe.position.y>previous.position.y and lobe.position.x>previous.position.x,"Ascending spreading plume")
            previous = lobe
    else:
        check(not cloud.has_meta("destroyer_organic_plume_v135") and not cloud.has_meta("destroyer_soft_smoke_v136"),"Tactical smoke unchanged")
        var tactical_soot: StandardMaterial3D = cloud.material_override as StandardMaterial3D
        check(tactical_soot.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"No alpha blending in tactical smoke")
    var flame: MeshInstance3D = fx.get_node("Fuego_0") as MeshInstance3D
    check(flame.get_meta("destroyer_tapered_flame",false)==(lod>=13),"Tapered fire only in inspection LOD")
    if lod>=13:
        check(flame.mesh is ArrayMesh and (fx.get_node("Fuego_3") as MeshInstance3D).mesh==flame.mesh,"Shared flame geometry")
        var fire_colors: PackedColorArray = flame.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
        var min_green: float = 1.0
        var max_green: float = 0.0
        for tint in fire_colors:
            min_green = minf(min_green,tint.g)
            max_green = maxf(max_green,tint.g)
        check(fire_colors.size()>0 and max_green-min_green>0.25,"Integrated fire gradient")
        check((flame.material_override as StandardMaterial3D).vertex_color_use_as_albedo,"Flame gradient visible")
    for i in range(4 if lod>=13 else 2):
        var item: MeshInstance3D = fx.get_node("Fuego_%d" % i) as MeshInstance3D
        var lower_y: float = (item.transform*item.get_aabb()).position.y
        check(absf(lower_y-0.830)<0.002,"Fire touches aft deck")
    var scar: MeshInstance3D = fx.get_node("Marca_0") as MeshInstance3D
    check(scar.position.z<-1.50 and scar.get_meta("destroyer_finish_family","")=="scar","D1 marks exposed and matte")

func _check_palette_isolation() -> void:
    var first: Node3D = Art.build("destroyer",0,true,13)
    var second: Node3D = Art.build("destroyer",0,true,13)
    check(first!=null and second!=null,"Independent palette models")
    if first==null or second==null:
        if first!=null:
            first.free()
        if second!=null:
            second.free()
        return
    var panel: MeshInstance3D = first.get_node("Superestructura/TechoPuente") as MeshInstance3D
    var other: MeshInstance3D = second.get_node("Superestructura/TechoPuente") as MeshInstance3D
    var original: StandardMaterial3D = panel.material_override as StandardMaterial3D
    var other_mat: StandardMaterial3D = other.material_override as StandardMaterial3D
    var initial_color: Color = original.albedo_color
    var badge: MeshInstance3D = first.get_node("Superestructura/FaccionPuente_1") as MeshInstance3D
    var other_badge: MeshInstance3D = second.get_node("Superestructura/FaccionPuente_1") as MeshInstance3D
    var badge_mask: Texture2D = (badge.material_override as StandardMaterial3D).albedo_texture
    var other_badge_mat: StandardMaterial3D = other_badge.material_override as StandardMaterial3D
    var secondary: MeshInstance3D = first.get_node("Superestructura/Puente") as MeshInstance3D
    var other_secondary: MeshInstance3D = second.get_node("Superestructura/Puente") as MeshInstance3D
    var secondary_original: StandardMaterial3D = secondary.material_override as StandardMaterial3D
    var other_secondary_original: StandardMaterial3D = other_secondary.material_override as StandardMaterial3D
    var secondary_mask: Texture2D = secondary_original.albedo_texture
    var secondary_rough: Texture2D = secondary_original.roughness_texture
    var initial_normal: Texture2D = original.normal_texture
    var initial_grain: Texture2D = original.albedo_texture
    var initial_rough_map: Texture2D = original.roughness_texture
    var initial_roughness: float = original.roughness
    var initial_metallic: float = original.metallic
    var hull: MeshInstance3D = first.get_node("CascoNaval") as MeshInstance3D
    var other_hull: MeshInstance3D = second.get_node("CascoNaval") as MeshInstance3D
    var indices: PackedInt32Array = hull.get_meta("destroyer_stripe_vertices")
    var unchanged: PackedColorArray = other_hull.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
    for faction in [1,7,-1,0]:
        var naval_paint: Color = Color("#4F626A") if faction<0 else Art.faction_paint_color(faction)
        check(Art.apply_faction_palette(first,faction)>0,"Repaint finished destroyer")
        var current: StandardMaterial3D = panel.material_override as StandardMaterial3D
        check(current.albedo_color.is_equal_approx(naval_paint),"Swapped enamel")
        var secondary_current: StandardMaterial3D = secondary.material_override as StandardMaterial3D
        check(secondary_current.albedo_color.is_equal_approx(Color("#596773").lerp(naval_paint,0.46)),"Secondary pigment follows palette")
        var lower_current: MeshInstance3D = first.get_node("Superestructura/CarcasaInferior") as MeshInstance3D
        var lower_current_mat: StandardMaterial3D = lower_current.material_override as StandardMaterial3D
        check(lower_current_mat.albedo_color.is_equal_approx(Color("#394754").lerp(naval_paint,0.52)),"Lower pigment follows repaint")

        check(secondary_current.albedo_texture==secondary_mask and secondary_current.roughness_texture==secondary_rough,"Secondary pigment preserves atlas")
        check(other_secondary.material_override==other_secondary_original,"Independent secondary material untouched")

        var badge_material: StandardMaterial3D = badge.material_override as StandardMaterial3D
        check(badge_material.albedo_texture==badge_mask and badge_material.albedo_color.is_equal_approx(naval_paint),"Graphic survives faction repaint")
        check(other_badge.material_override==other_badge_mat and other_badge_mat.albedo_color.is_equal_approx(initial_color),"Other faction graphic unaffected")
        check(is_equal_approx(current.roughness,initial_roughness) and is_equal_approx(current.metallic,initial_metallic),"Repaint retains naval finish")
        check(current.normal_texture==initial_normal and current.albedo_texture==initial_grain and current.roughness_texture==initial_rough_map,"Repaint shares texture resources")
        check(other_mat.albedo_color.is_equal_approx(initial_color) and other.material_override==other_mat,"Independent enamel unchanged")
        var colors: PackedColorArray = hull.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
        for index in indices:
            var expected: Color = _expected_hull_pigment(index,naval_paint,true)
            var actual: Color = colors[index]
            check(absf(actual.r-expected.r)<0.006 and absf(actual.g-expected.g)<0.006 and absf(actual.b-expected.b)<0.006,"Repainted hull continuous")
        check(other_hull.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]==unchanged,"Other hull unchanged")
    first.free()
    second.free()

func _run() -> void:
    for faction in range(-1, 8):
        for lod in [8, 13]:
            var model: Node3D = Art.build("destroyer", faction, true, lod)
            check(model != null, "Destroyer builds")
            if model == null:
                continue
            check(model.get_meta("destroyer_art_revision", "") == "1.36", "V1.36 controlled smoke active")
            for key in ["CascoNaval", "Cubierta", "Superestructura/ZocaloNaval", "Superestructura/CarcasaInferior", "Superestructura/Puente", "Superestructura/TechoPuente", "TorretaNavalPivot/CarcasaTorreta", "TorreMastil/CarcasaMastil", "TorreMastil/RadarPivot/Radar", "ConjuntoPopa/Helipuerto", "ConjuntoPopa/Propulsion_-1/TimonPivot/TimonVisual", "ConjuntoPopa/Propulsion_1/TimonPivot/TimonVisual"]:
                var part: MeshInstance3D = model.get_node_or_null(key) as MeshInstance3D
                check(part != null, "Native " + key)
                if part != null:
                    check(_closed(part.mesh), "Closed shell " + key)
                    check(_outward(part.mesh), "Outward winding " + key)
                    if key != "CascoNaval":
                        check(part.get_meta("destroyer_hard_panels",false), "Independent chamfer normals " + key)
                    var mat: StandardMaterial3D = part.material_override as StandardMaterial3D
                    check(mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.cull_mode == BaseMaterial3D.CULL_BACK, "Opaque outward shell")
            _check_surface(model)
            _check_material_families(model,lod)
            var lower_skin: MeshInstance3D = model.get_node("Superestructura/CarcasaInferior") as MeshInstance3D
            var roof_skin: MeshInstance3D = model.get_node("Superestructura/TechoPuente") as MeshInstance3D
            var lower_mat: StandardMaterial3D = lower_skin.material_override as StandardMaterial3D
            check(lower_skin.get_meta("destroyer_bridge_lower_v130",false)==(lod>=13),"Lower enamel detail tier")
            check(roof_skin.get_meta("destroyer_roof_sculpt_v130",false)==(lod>=13),"Roof sculpt detail tier")
            check(roof_skin.mesh.get_faces().size()==(140 if lod>=13 else 92)*3,"Bounded roof sculpt triangles")
            var roof_bounds: AABB = roof_skin.get_aabb()
            check(is_equal_approx(roof_bounds.position.z,0.115) and is_equal_approx(roof_bounds.end.z,0.68),"Roof footprint retained")
            check(is_equal_approx(roof_bounds.position.y,1.465) and is_equal_approx(roof_bounds.end.y,1.54),"Roof support height retained")
            var roof_mount: MeshInstance3D = model.get_node("Superestructura/ApoyoMastil") as MeshInstance3D
            check(_deck_center_contact(roof_mount,roof_skin),"Mast support intersects actual roof surface")
            var mast_shell: MeshInstance3D = model.get_node("TorreMastil/CarcasaMastil") as MeshInstance3D
            var mast_cap: MeshInstance3D = model.get_node("TorreMastil/PlataformaSuperior") as MeshInstance3D
            var mast_base: MeshInstance3D = model.get_node("TorreMastil/BaseSensor") as MeshInstance3D
            check(mast_shell.get_meta("destroyer_mast_contour_v132",false)==(lod>=13),"Decorative mast contour detail tier")
            check(mast_shell.mesh.get_faces().size()==(140 if lod>=13 else 92)*3,"Bounded mast contour mesh")
            check(_deck_center_contact(mast_cap,mast_shell),"Decorative cap seated on actual mast surface")
            check(_deck_center_contact(mast_base,mast_cap),"Existing attachment remains seated on cap")
            for trim_part in [roof_mount,mast_cap]:
                var trim_mesh: MeshInstance3D = trim_part as MeshInstance3D
                check(trim_mesh.get_meta("destroyer_mast_trim_v132",false)==(lod>=13),"Decorative trim detail tier")
                if lod>=13:
                    check(_closed(trim_mesh.mesh) and _outward(trim_mesh.mesh),"Decorative trim sealed and outward")
                    check(trim_mesh.mesh.get_faces().size()==92*3,"Bounded trim mesh")
                    var trim_mat: StandardMaterial3D = trim_mesh.material_override as StandardMaterial3D
                    check(trim_mat.albedo_color.is_equal_approx(Color("#495864")) and is_equal_approx(trim_mat.roughness,0.72),"Decorative trim material")
                else:
                    check(trim_mesh.mesh is BoxMesh,"Original tactical trim retained")

            if lod>=13:
                var lower_pigment: Color = Color("#4F626A") if faction<0 else Art.faction_paint_color(faction)
                check(lower_mat.albedo_color.is_equal_approx(Color("#394754").lerp(lower_pigment,0.52)),"Deep lower faction enamel")
                check(lower_mat.albedo_texture!=null and lower_mat.roughness_texture!=null,"Lower enamel retains authored atlas")
                var roof_verts: PackedVector3Array = roof_skin.mesh.get_faces()
                var end_height: float = 0.0
                for v in roof_verts:
                    if is_equal_approx(v.z,0.115):
                        end_height = maxf(end_height,v.y)
                check(is_equal_approx(end_height,1.505),"Sculpted roof end lower than central crown")
            else:
                check(not lower_skin.has_meta("tarvoka_paint_zone"),"Tactical lower shell remains unpainted")

            var bridge_skin: MeshInstance3D = model.get_node("Superestructura/Puente") as MeshInstance3D
            var bridge_material: StandardMaterial3D = bridge_skin.material_override as StandardMaterial3D
            check(bridge_skin.get_meta("destroyer_chromatic_hierarchy_v125",false)==(lod>=13),"Secondary pigment only in inspection LOD")
            if lod>=13:
                var faction_pigment: Color = Color("#4F626A") if faction<0 else Art.faction_paint_color(faction)
                check(bridge_material.albedo_color.is_equal_approx(Color("#596773").lerp(faction_pigment,0.46)),"Secondary enamel matches faction at restrained saturation")
                check(bridge_material.albedo_texture!=null and bridge_material.roughness_texture!=null,"Bridge panel finish retained")
                check(bridge_skin.get_meta("destroyer_finish_family","")=="enamel","Secondary pigment uses naval enamel")
            else:
                check(not bridge_skin.has_meta("tarvoka_paint_zone"),"Tactical bridge has no added livery zone")

            var hull: MeshInstance3D = model.get_node_or_null("CascoNaval") as MeshInstance3D
            if hull != null:
                var station_count: int = 15 if lod>=13 else 8
                var expected_triangles: int = (station_count-1)*24+20
                check(int(model.get_meta("destroyer_profile_stations",0))==station_count,"Refined inspection profile; unchanged tactical profile")
                check(hull.mesh.get_faces().size()==expected_triangles*3,"Twelve-point chamfered hull profile")
                var deck: MeshInstance3D = model.get_node("Cubierta") as MeshInstance3D
                check(deck.mesh.get_faces().size()==expected_triangles*3,"Deck follows identical station profile")
                var box: AABB = hull.get_aabb()
                check(is_equal_approx(box.position.z,-2.46) and is_equal_approx(box.end.z,1.72),"Same bow and stern limits")
                check(is_equal_approx(box.position.y,0.14) and is_equal_approx(box.end.y,0.76),"Same hull vertical limits")
                check(is_equal_approx(box.position.x,-box.end.x),"Symmetric hull width")
                check(is_equal_approx(deck.get_aabb().position.z,box.position.z) and is_equal_approx(deck.get_aabb().end.z,box.end.z),"Hull and deck longitudinal endpoints align")
                check(deck.get_aabb().position.y<box.end.y,"Deck overlaps hull vertically")
            check(not model.has_node("FaccionFranjaNaval"), "No overlapping stripe shell")
            if hull != null:
                var hull_mat: StandardMaterial3D = hull.material_override as StandardMaterial3D
                check(hull_mat.vertex_color_use_as_albedo, "Paint integrated into one hull")
                check((hull_mat.albedo_texture != null) == (lod >= 13), "Surface grain detail tier")
                check(not hull_mat.uv1_triplanar, "No blended projection on authored hull")
                check(hull.get_meta("destroyer_hull_uv_v134",false)==(lod>=13),"Authored hull coordinates only in inspection")
                check(hull_mat.uv1_scale.is_equal_approx(Vector3.ONE) and hull_mat.uv1_offset.is_zero_approx(),"Hull atlas uses unscaled UV coordinates")
                check(hull_mat.normal_enabled == (lod >= 13), "Satin relief inspection tier")
                check((hull_mat.normal_texture != null) == (lod >= 13), "Satin relief texture")
                check(model.get_meta("destroyer_finish_v113",false), "Refined finish active")
                for side in [-1,1]:
                    var cover_path: String = "AcabadoNavalV18/RelieveServicio_%d/TapaBiselada" % side
                    var cover: MeshInstance3D = model.get_node_or_null(cover_path) as MeshInstance3D
                    check((cover != null) == (lod >= 13), "Closed service covers inspection only")
                    if cover != null:
                        check(_closed(cover.mesh) and _outward(cover.mesh), "Service cover closed and outward")
                if faction >= 0:
                    for panel_path in ["Superestructura/TechoPuente","TapaServicioCubierta_-1","TapaServicioCubierta_1","ConjuntoPopa/BordeHelipuerto_-1","ConjuntoPopa/BordeHelipuerto_1"]:
                        var panel: MeshInstance3D = model.get_node_or_null(panel_path) as MeshInstance3D
                        check(panel != null, "Expanded faction panel " + panel_path)
                        if panel != null:
                            var panel_mat: StandardMaterial3D = panel.material_override as StandardMaterial3D
                            check(panel_mat.albedo_color.is_equal_approx(Art.faction_paint_color(faction)), "Official enamel on " + panel_path)
                check(model.has_node("ConjuntoPopa/AnclajeCubierta_1_0") == (lod >= 13), "Aft deck relief detail tier")
                var indices: PackedInt32Array = hull.get_meta("destroyer_stripe_vertices")
                var colors: PackedColorArray = hull.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
                check(indices.size() == (336 if lod>=13 else 168), "Four continuous painted upper hull faces")
                var shades: PackedFloat32Array = hull.get_meta("destroyer_stripe_shades_v133",PackedFloat32Array())
                check(shades.size()==(indices.size() if lod>=13 else 0),"Independent decorative stripe detail tier")
                if lod>=13:
                    var shade_counts: Dictionary = {12:0,27:0,40:0}
                    for value in shades:
                        var key: int = roundi(value*100.0)
                        check(shade_counts.has(key),"Approved three-tone pigment weights")
                        if shade_counts.has(key):
                            shade_counts[key] += 1
                    check(shade_counts[12]==96 and shade_counts[27]==72 and shade_counts[40]==168,"Balanced mirrored longitudinal color fields")

                for index in indices:
                    var paint: Color = Color("#4F626A") if faction<0 else Art.faction_paint_color(faction)
                    var expected: Color = _expected_hull_pigment(index,paint,lod>=13)
                    var actual: Color = colors[index]
                    check(absf(actual.r-expected.r)<0.006 and absf(actual.g-expected.g)<0.006 and absf(actual.b-expected.b)<0.006, "Faction paint within 8-bit color precision")
            var bridge: Node3D = model.get_node_or_null("Superestructura") as Node3D
            check(bridge != null, "Bridge present")
            if bridge != null:
                check(bridge.has_node("PuertaPosterior"), "Aft service details")
                for key in ["Posterior","Servicio_-1","Servicio_1"]:
                    var door: MeshInstance3D = bridge.get_node_or_null("Puerta"+key) as MeshInstance3D
                    var handle: MeshInstance3D = bridge.get_node_or_null("Tirador"+key) as MeshInstance3D
                    check(door!=null and handle!=null,"Service door and handle "+key)
                    if door!=null and handle!=null:
                        check(door.get_meta("destroyer_beveled_insert",false)==(lod>=13),"Beveled service door LOD")
                        check((door.transform*door.get_aabb()).intersects(handle.transform*handle.get_aabb()),"Handle overlaps service door")
                        if lod>=13:
                            check(_closed(door.mesh) and _outward(door.mesh),"Closed outward service door")
                            check((door.material_override as StandardMaterial3D).roughness_texture!=null,"Service door shared metal finish")
                check(bridge.has_node("LamaVentilacion_1_0") == (lod >= 13), "Service detail tier")
            if bridge != null:
                for i in range(3):
                    var pane: MeshInstance3D = bridge.get_node_or_null("CristalFrontal_%d" % i) as MeshInstance3D
                    check(pane != null, "Front opaque window")
                    if pane != null:
                        check((pane.material_override as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "No alpha glass")
                        check(pane.get_meta("destroyer_beveled_insert",false) == (lod >= 13), "Beveled glass only at inspection LOD")
                        if lod >= 13:
                            check(_closed(pane.mesh) and _outward(pane.mesh),"Closed front glass insert")
                            var frame: MeshInstance3D = bridge.get_node("MarcoFrontal_%d" % i) as MeshInstance3D
                            check(_closed(frame.mesh) and _outward(frame.mesh),"Closed front frame")
                            var front_box: AABB = pane.transform*pane.get_aabb()
                            var frame_box: AABB = frame.transform*frame.get_aabb()
                            check(front_box.intersects(frame_box),"Front pane seated in frame")
                for side in [-1, 1]:
                    check(bridge.has_node("CristalLateral_%d_0" % side) and bridge.has_node("CristalLateral_%d_1" % side), "Both lateral panes")
                    check(bridge.has_node("FaccionPuente_%d" % side), "Bridge faction panel")
                    for i in range(2):
                        var pane: MeshInstance3D = bridge.get_node("CristalLateral_%d_%d" % [side,i]) as MeshInstance3D
                        var frame: MeshInstance3D = bridge.get_node("MarcoLateral_%d_%d" % [side,i]) as MeshInstance3D
                        check(pane.get_meta("destroyer_beveled_insert",false) == (lod >= 13), "Lateral insert detail tier")
                        if lod >= 13:
                            check(_closed(pane.mesh) and _outward(pane.mesh) and _closed(frame.mesh),"Closed lateral inserts")
                            check((pane.transform*pane.get_aabb()).intersects(frame.transform*frame.get_aabb()),"Lateral pane seated in frame")
                    check(model.has_node("AcabadoNavalV18/BasePostePasillo_%d_0" % side) == (lod >= 13),"Rail mounting detail tier")
            var turret: Node3D = model.get_node_or_null("TorretaNavalPivot") as Node3D
            var base: MeshInstance3D = model.get_node_or_null("BaseTorreProa") as MeshInstance3D
            var collar: MeshInstance3D = model.get_node_or_null("AnilloTorreProa") as MeshInstance3D
            check(turret != null and base != null and collar != null, "Turret seated on deck mount")
            if base != null and collar != null and turret != null:
                check(base.position.y - (base.mesh as CylinderMesh).height * 0.5 <= 0.802, "Base meets deck")
                check(collar.position.y - (collar.mesh as CylinderMesh).height * 0.5 <= base.position.y + (base.mesh as CylinderMesh).height * 0.5, "Collar meets base")
                var pivot: Node3D = turret.get_node_or_null("CanonNavalPivot") as Node3D
                check(pivot != null, "Dedicated visual articulation")
                if pivot != null:
                    var shape: MeshInstance3D = pivot.get_node_or_null("CanonNaval") as MeshInstance3D
                    check(shape != null, "Visual attachment")
                    if shape != null:
                        var local: Transform3D = shape.transform
                        turret.rotation_degrees.y = 45.0
                        pivot.rotation_degrees.x = 10.0
                        check(shape.transform == local and turret.scale == Vector3.ONE and pivot.scale == Vector3.ONE, "Rigid transforms preserve local shape")
                        pivot.rotation_degrees.x = 0.0
                        turret.rotation_degrees.y = 0.0
            var module: Node3D = model.get_node_or_null("ModuloCubierta") as Node3D
            check(module != null, "Deck module")
            if module != null:
                for x in range(4):
                    for z in range(3):
                        var cover: MeshInstance3D = module.get_node_or_null("TapaModulo_%d_%d" % [x,z]) as MeshInstance3D
                        var hinge: MeshInstance3D = module.get_node_or_null("BisagraTapa_%d_%d" % [x,z]) as MeshInstance3D
                        check(cover!=null, "Closed module lid")
                        check((hinge!=null) == (lod >= 13), "Hinge LOD")
                        if cover!=null:
                            check(cover.get_meta("destroyer_beveled_insert",false)==(lod>=13),"Chamfered lid inspection tier")
                            var frame: MeshInstance3D = module.get_node("MarcoModulo") as MeshInstance3D
                            check((cover.transform*cover.get_aabb()).intersects(frame.transform*frame.get_aabb()),"Lid mounted in module frame")
                            if lod>=13 and hinge!=null:
                                check(_closed(cover.mesh) and _outward(cover.mesh),"Closed outward beveled lid")
                                check(_deck_center_contact(hinge,cover),"Hinge center intersects actual lid triangles")
                                check(hinge.get_meta("destroyer_finish_family","")=="hardware","Hinge material differentiated")
                                check((cover.material_override as StandardMaterial3D).roughness_texture!=null,"Inspection lid metal texture")
            var mast: Node3D = model.get_node_or_null("TorreMastil") as Node3D
            var radar: Node3D = model.get_node_or_null("TorreMastil/RadarPivot") as Node3D
            check(mast != null and radar != null, "Native mast and navigation pivot")
            if mast != null and radar != null:
                var panel: MeshInstance3D = radar.get_node("Radar") as MeshInstance3D
                var local: Transform3D = panel.transform
                var fixed: Transform3D = mast.transform
                for phase in [0.0, 0.25, 0.5, 0.75, 1.0]:
                    check(Art.pose_destroyer_radar(model, phase), "Visual sensor rotation")
                    check(radar.basis.is_equal_approx(Basis(Vector3.UP, fposmod(phase,1.0)*TAU)), "Deterministic radar phase")
                    check(panel.transform == local and mast.transform == fixed and radar.scale.is_equal_approx(Vector3.ONE), "Rigid sensor, fixed mast")
                check(radar.has_node("DetalleSensor_0") == (lod >= 13), "Sensor LOD")
                for side in [-1,1]:
                    check(model.has_node("LenteNavegacion_%d" % side) and model.has_node("BaseAntena_%d" % side), "Both navigation sides")
            var aft: Node3D = model.get_node_or_null("ConjuntoPopa") as Node3D
            check(aft != null, "Aft assembly")
            if aft != null:
                for side in [-1,1]:
                    var group: Node3D = aft.get_node_or_null("Propulsion_%d" % side) as Node3D
                    check(group != null, "Mirrored visual propulsion")
                    if group == null:
                        continue
                    var rotor: Node3D = group.get_node("HelicePivot") as Node3D
                    var rudder: Node3D = group.get_node("TimonPivot") as Node3D
                    var fixed: Transform3D = group.transform
                    var blade: Node3D = rotor.get_node("Lobulo_0") as Node3D
                    var local: Transform3D = blade.transform
                    var hub: MeshInstance3D = rotor.get_node("Cubo") as MeshInstance3D
                    for index in range(3):
                        var lobe: Node3D = rotor.get_node("Lobulo_%d" % index) as Node3D
                        var paddle: MeshInstance3D = lobe.get_node("PalaVisual") as MeshInstance3D
                        check(paddle.get_meta("destroyer_propulsion_finish",false)==(lod>=13),"Propulsion detail tier")
                        check((lobe.transform*paddle.transform*paddle.get_aabb()).intersects(hub.transform*hub.get_aabb()),"Visual paddle overlaps hub")
                        if lod>=13:
                            check(_closed(paddle.mesh) and _outward(paddle.mesh),"Closed outward propulsion insert")
                            check(paddle.get_meta("destroyer_finish_family","")=="propulsion","Differentiated propulsion material")
                            check((paddle.material_override as StandardMaterial3D).roughness_texture!=null,"Shared propulsion surface texture")
                    var landing: MeshInstance3D = aft.get_node("Helipuerto") as MeshInstance3D
                    var edge: MeshInstance3D = aft.get_node("BordeHelipuerto_%d" % side) as MeshInstance3D
                    check(_deck_center_contact(edge,landing),"Aft faction strip intersects actual landing surface")
                    for phase in [0.0,0.25,0.5,0.75,1.0]:
                        check(Art.pose_destroyer_aft(model,phase,phase*2.0-1.0), "Aft visual pose")
                        check(rotor.basis.is_equal_approx(Basis(Vector3.BACK,float(side)*fposmod(phase,1.0)*TAU)), "Independent rotor phase")
                        check(rudder.basis.is_equal_approx(Basis(Vector3.UP,deg_to_rad((phase*2.0-1.0)*25.0))), "Visual rudder pose")
                        check(group.transform == fixed and blade.transform == local and rotor.scale.is_equal_approx(Vector3.ONE), "Rigid aft assemblies")
                    check(aft.has_node("PasamanosPopa_%d" % side) == (lod >= 13), "Aft LOD")
                Art.pose_destroyer_aft(model,0.0,0.0)
            var motion_turret: Node3D = model.get_node("TorretaNavalPivot") as Node3D
            var motion_barrel: Node3D = motion_turret.get_node("CanonNavalPivot/CanonNaval") as Node3D
            var flash: Node3D = motion_turret.get_node("CanonNavalPivot/DestelloVisual") as Node3D
            var wake: Node3D = model.get_node("EstelaEspuma") as Node3D
            var base_position: Vector3 = model.position
            var base_scale: Vector3 = model.scale
            model.rotation_degrees.y = 30.0
            check(Art.pose_model("destroyer",model,"attack",0.10,Vector2i(1,0)), "Action pose dispatch")
            check(flash.visible and motion_barrel.position.z > -0.30, "Temporary visual action")
            check(Art.pose_model("destroyer",model,"move",0.25), "Navigation pose dispatch")
            check(not flash.visible and is_equal_approx(motion_barrel.position.z,-0.30), "Action cleared during navigation")
            check(not wake is MeshInstance3D, "No rectangular solid wake")
            check(model.has_node("AcabadoNavalV18/BordeCubierta_1_0"), "Fitted deck edge")
            check(model.has_node("AcabadoNavalV18/BarandaPasillo_1") == (lod >= 13), "Deck detail LOD")
            for side in [-1,1]:
                var aft_edge: MeshInstance3D = model.get_node("ConjuntoPopa/BordeHelipuerto_%d" % side) as MeshInstance3D
                check(is_equal_approx(aft_edge.get_aabb().size.x,0.055 if lod>=13 else 0.035),"Aft accent width follows detail tier")
                for group in ["ConjuntoPopa","AcabadoNavalV18"]:
                    var is_aft: bool = group=="ConjuntoPopa"
                    var rail_path: String = group+("/PasamanosPopa_%d" if is_aft else "/BarandaPasillo_%d") % side
                    check(model.has_node(rail_path)==(lod>=13),"Round rail only in inspection")
                    if lod<13:
                        continue
                    var rail: MeshInstance3D = model.get_node(rail_path) as MeshInstance3D
                    var rail_mesh: CylinderMesh = rail.mesh as CylinderMesh
                    check(rail.get_meta("destroyer_round_rail_v129",false) and rail_mesh!=null,"Round handrail mesh")
                    if rail_mesh!=null:
                        check(rail_mesh.radial_segments==8 and rail_mesh.rings==0 and rail_mesh.cap_top and rail_mesh.cap_bottom,"Bounded capped handrail")
                    var rail_mat: StandardMaterial3D = rail.material_override as StandardMaterial3D
                    check(rail_mat.albedo_color.is_equal_approx(Color("#81929E")) and rail.get_meta("destroyer_finish_family","")=="hardware","Distinct rail hardware finish")
                    for i in range(3):
                        var post_path: String = group+("/PostePopa_%d_%d" if is_aft else "/PostePasillo_%d_%d") % [side,i]
                        var foot_path: String = group+("/BasePostePopa_%d_%d" if is_aft else "/BasePostePasillo_%d_%d") % [side,i]
                        var post: MeshInstance3D = model.get_node(post_path) as MeshInstance3D
                        var foot: MeshInstance3D = model.get_node(foot_path) as MeshInstance3D
                        var post_mesh: CylinderMesh = post.mesh as CylinderMesh
                        check(post.get_meta("destroyer_round_rail_v129",false) and post_mesh!=null,"Rounded support")
                        if post_mesh!=null:
                            check(post_mesh.radial_segments==8 and post_mesh.rings==0 and post_mesh.cap_top and post_mesh.cap_bottom,"Bounded capped support")
                        check((rail.transform*rail.get_aabb()).intersects(post.transform*post.get_aabb()),"Handrail intersects each support")
                        check((foot.transform*foot.get_aabb()).intersects(post.transform*post.get_aabb()),"Support remains seated in original base")

            var contact_deck: MeshInstance3D = model.get_node("Cubierta") as MeshInstance3D
            for side in [-1,1]:
                for index in range(5):
                    var edge: MeshInstance3D = model.get_node("AcabadoNavalV18/BordeCubierta_%d_%d" % [side,index]) as MeshInstance3D
                    check(_deck_center_contact(edge,contact_deck),"Deck perimeter center intersects actual closed surface")
                for i in range(3 if lod>=13 else 1):
                    var service: MeshInstance3D = model.get_node("AcabadoNavalV18/RegistroServicio_%d_%d" % [side,i]) as MeshInstance3D
                    check(_deck_center_contact(service,contact_deck),"Service cover center intersects actual deck surface")
                    check(service.get_meta("destroyer_cover_sculpt_v128",false)==(lod>=13),"Service sculpt detail tier")
                    if lod>=13:
                        check(_closed(service.mesh) and _outward(service.mesh),"Service cover closed outward mesh")
                        check(service.mesh.get_faces().size()==92*3,"Bounded decorative cover triangle count")
                var service_lid: MeshInstance3D = model.get_node("TapaServicioCubierta_%d" % side) as MeshInstance3D
                var service_case: MeshInstance3D = model.get_node("CajaServicioCubierta_%d" % side) as MeshInstance3D
                check(_deck_center_contact(service_lid,service_case),"Service lid intersects its original case surface")
                check(service_lid.get_meta("destroyer_cover_sculpt_v128",false)==(lod>=13),"Case lid detail tier")
                if lod>=13:
                    check(_closed(service_lid.mesh) and _outward(service_lid.mesh),"Case lid closed outward mesh")
                    check(service_lid.mesh.get_faces().size()==92*3,"Bounded case lid triangle count")
                    var lid_mat: StandardMaterial3D = service_lid.material_override as StandardMaterial3D
                    check(lid_mat.albedo_texture!=null and lid_mat.normal_texture!=null,"Lid retains detailed enamel material")
                else:
                    check(service_lid.mesh is BoxMesh,"Tactical lid remains original box")

            var bow: MeshInstance3D = model.get_node("AcabadoNavalV18/RegistroProa") as MeshInstance3D
            check(bow.get_meta("destroyer_beveled_insert",false) == (lod>=13),"Bow cover detail tier")
            if lod>=13:
                check(_closed(bow.mesh) and _outward(bow.mesh),"Closed bow cover")
                for side in [-1,1]:
                    var cover: MeshInstance3D = model.get_node("ConjuntoPopa/RegistroPopa_%d" % side) as MeshInstance3D
                    check(_closed(cover.mesh) and _outward(cover.mesh),"Closed aft cover")
                    for i in range(3):
                        var foot: MeshInstance3D = model.get_node("ConjuntoPopa/BasePostePopa_%d_%d" % [side,i]) as MeshInstance3D
                        var post: MeshInstance3D = model.get_node("ConjuntoPopa/PostePopa_%d_%d" % [side,i]) as MeshInstance3D
                        check((foot.transform*foot.get_aabb()).intersects(post.transform*post.get_aabb()),"Aft post seated in base")
            else:
                check(not model.has_node("ConjuntoPopa/BasePostePopa_1_0"),"No added tactical mesh")
            check(wake.get_child_count() == (5 if lod >= 13 else 2), "Wake detail tier")
            for patch in wake.get_children():
                check(patch.visible, "Dynamic wake visible")
            check(model.position == base_position and model.scale.is_equal_approx(base_scale) and absf(model.rotation_degrees.y-30.0)<0.01, "World position, scale and heading preserved")
            Art.restore_model_pose("destroyer",model)
            check(not flash.visible and motion_turret.rotation.is_zero_approx(), "Restored turret and effect")
            check(absf(model.rotation_degrees.x)<0.01 and absf(model.rotation_degrees.z)<0.01, "Restored hull attitude")
            for patch in wake.get_children():
                check(not patch.visible, "Restored wake")
            var fx: Node3D = model.get_node("DanoNavalVisual") as Node3D
            var hull_rest: Transform3D = hull.transform
            var mast_rest: Transform3D = mast.transform
            var bridge_root: Node3D = model.get_node("Superestructura") as Node3D
            var bridge_rest: Transform3D = bridge_root.transform
            var roof_attachments: Array[Node3D] = []
            for child in model.get_children():
                if child is Node3D and child.get_meta("destroyer_bridge_attachment",false):
                    roof_attachments.append(child as Node3D)
            check(roof_attachments.size()==10,"Ten roof-mounted accessories identified")
            var lid: Node3D = model.get_node("ModuloCubierta/TapaModulo_3_2") as Node3D
            var lid_rest: Transform3D = lid.transform
            for hit_kind in ["damage","damaged","hit","hit_bullet","hit_blast"]:
                check(Art.pose_model("destroyer",model,hit_kind,0.5), "Temporary hit reaction")
                check(int(model.get_meta("destroyer_damage_stage",-1)) == 0, "Hits never manufacture persistent damage")
                Art.restore_model_pose("destroyer",model)
            check(Art.pose_model("destroyer",model,"hit_blast",0.2), "Distinct transient blast")
            check((fx.get_node("ImpactoAmplio") as Node3D).visible, "Blast effect appears")
            Art.restore_model_pose("destroyer",model)
            check(not (fx.get_node("ImpactoAmplio") as Node3D).visible, "Blast effect clears")
            for damage in range(5):
                check(Art.set_destroyer_damage(model,damage,0.50), "Damage stage applied")
                check(int(model.get_meta("destroyer_damage_stage",-1)) == damage, "Damage revision")
                # The same whole-hull sinking transform cancels in bridge-local space.
                for attachment in roof_attachments:
                    var rest: Transform3D = attachment.get_meta("naval_rest_transform")
                    check((bridge_root.transform.affine_inverse()*attachment.transform).is_equal_approx(bridge_rest.affine_inverse()*rest),"Roof accessories remain attached through damage and sinking")
                check((bridge_root.transform.affine_inverse()*mast.position).is_equal_approx(bridge_rest.affine_inverse()*mast_rest.origin),"Mast base follows bridge roof")
                var counts: Dictionary = {"faction":faction,"lod":lod,"damage":damage,"allocated_meshes":0,"visible_meshes":0,"visible_triangles":0}
                _inventory(model,counts)
                check(counts["visible_meshes"]>0 and counts["visible_triangles"]>0 and counts["visible_meshes"]<=counts["allocated_meshes"],"Sane visible workload")
                workload.append(counts)
                check((fx.get_node("Marca_0") as Node3D).visible == (damage>=1), "Surface wear")
                check((fx.get_node("Humo_0") as Node3D).visible == (damage>=2), "Smoke stage")
                check((fx.get_node("Fuego_0") as Node3D).visible == (damage>=3), "Fire stage")
                check((fx.get_node("FragmentoCubierta") as Node3D).visible == (damage>=3), "Physical deck fragment")
                if lod>=13:
                    var hinge: Node3D = module.get_node("BisagraTapa_3_2") as Node3D
                    var hinge_rest: Transform3D = hinge.get_meta("naval_rest_transform")
                    check((lid.transform.affine_inverse()*hinge.transform).is_equal_approx(lid_rest.affine_inverse()*hinge_rest),"Damaged lid hinge remains attached")
                if damage in [2,3]:
                    if lod>=13:
                        check((fx.get_node("Humo_4") as Node3D).visible == (damage==3),"Critical smoke has larger visible plume")
                    var smoke: Node3D = fx.get_node("Humo_0") as Node3D
                    var authored: Transform3D = smoke.get_meta("destroyer_fx_rest")
                    check(smoke.scale.is_equal_approx(authored.basis.get_scale()*(0.78 if damage==2 else 1.0)),"Graded plume scale from authored rest")
                    var smoke_rest: Transform3D = smoke.transform
                    check(Art.animate_destroyer_damage(model,0.25), "Animated persistent smoke")
                    var animated: Transform3D = smoke.transform
                    check(not animated.is_equal_approx(smoke_rest), "Smoke visibly changes")
                    Art.animate_destroyer_damage(model,0.25)
                    check(smoke.transform.is_equal_approx(animated), "Smoke has no accumulated drift")
                    if lod>=13:
                        Art.animate_destroyer_damage(model,0.0)
                        var cycle_start: Transform3D = smoke.transform
                        Art.animate_destroyer_damage(model,1.0)
                        check(smoke.transform.is_equal_approx(cycle_start),"Organic plume loops continuously")
                    if damage==3:
                        if lod>=13:
                            for frame in range(17):
                                check(Art.animate_destroyer_damage(model,float(frame)/16.0),"Sample complete damage loop")
                                var previous: MeshInstance3D = fx.get_node("Humo_0") as MeshInstance3D
                                for i in range(1,5):
                                    var current: MeshInstance3D = fx.get_node("Humo_%d" % i) as MeshInstance3D
                                    check((previous.transform*previous.get_aabb()).intersects(current.transform*current.get_aabb()),"Animated plume AABB continuity")
                                    previous = current
                                for i in range(4):
                                    var anchored: MeshInstance3D = fx.get_node("Fuego_%d" % i) as MeshInstance3D
                                    check(absf((anchored.transform*anchored.get_aabb()).position.y-0.830)<0.002,"Every animated flame stays attached")
                        var fire: MeshInstance3D = fx.get_node("Fuego_0") as MeshInstance3D
                        for phase in [0.0,0.25,0.5,0.75,1.0]:
                            check(Art.animate_destroyer_damage(model,phase),"Flicker animation")
                            check(absf((fire.transform*fire.get_aabb()).position.y-0.830)<0.002,"Animated flame stays attached")
                        var fire_pose: Transform3D = fire.transform
                        Art.animate_destroyer_damage(model,1.0)
                        check(fire.transform.is_equal_approx(fire_pose),"Deterministic flame pose")
                    check(absf(mast.rotation_degrees.z)>10.0, "Visible mast damage")
                    check(absf(lid.rotation_degrees.z)>10.0, "Visible displaced deck lid")
                if damage == 4:
                    check(hull.position.y < -0.9, "Visual sinking")
                    var sunk: Transform3D = hull.transform
                    check(not Art.pose_model("destroyer",model,"move",0.25), "Destroyed model rejects navigation")
                    Art.restore_model_pose("destroyer",model)
                    check(hull.transform.is_equal_approx(sunk), "Restore cannot resurrect")
                    Art.set_destroyer_damage(model,4,0.5)
                    check(hull.transform.is_equal_approx(sunk), "No accumulated sinking")
                check(model.position == base_position and model.scale.is_equal_approx(base_scale), "Damage preserves tactical transform")
            check(Art.set_destroyer_damage(model,0), "Reset damage")
            check(hull.transform.is_equal_approx(hull_rest) and mast.transform.is_equal_approx(mast_rest), "Original geometry restored")
            check(lid.transform.is_equal_approx(lid_rest), "Deck detail restored")
            for attachment in roof_attachments:
                check(attachment.transform.is_equal_approx(attachment.get_meta("naval_rest_transform")),"Roof accessory restored")
            if lod>=13:
                var hinge: Node3D = module.get_node("BisagraTapa_3_2") as Node3D
                check(hinge.transform.is_equal_approx(hinge.get_meta("naval_rest_transform")),"Hinge restored")
            check(not Art.animate_destroyer_damage(model,0.25), "Repaired model has no damage animation")
            var repaired_smoke: Node3D = fx.get_node("Humo_0") as Node3D
            var authored_smoke: Transform3D = repaired_smoke.get_meta("destroyer_fx_rest")
            check(repaired_smoke.transform.is_equal_approx(authored_smoke) and not repaired_smoke.visible,"Smoke resets exactly on repair")
            var repaired_fire: Node3D = fx.get_node("Fuego_0") as Node3D
            check(repaired_fire.transform.is_equal_approx(repaired_fire.get_meta("destroyer_fx_rest")) and not repaired_fire.visible,"Fire resets exactly on repair")
            model.free()
    _check_palette_isolation()
    check(workload.size()==90,"Complete faction/LOD/damage workload")
    for faction in range(-1,8):
        for damage in range(5):
            var low: Dictionary = workload[(faction+1)*10+damage]
            var high: Dictionary = workload[(faction+1)*10+5+damage]
            check(low["allocated_meshes"]<high["allocated_meshes"] and low["visible_triangles"]<high["visible_triangles"],"Tactical model lighter than hero")
    await _render()
    if failures != 0:
        quit(1)
        return
    print("PASS DESTROYER HULL V1.36: 18 variants, 62 PNGs")
    quit(0)

func _render() -> void:
    var output: String = ProjectSettings.globalize_path("res://build/qa/destroyer-v1")
    check(DirAccess.make_dir_recursive_absolute(output) == OK, "Render directory")
    var report: FileAccess = FileAccess.open(output+"/workload.json",FileAccess.WRITE)
    check(report!=null,"Workload report writable")
    if report!=null:
        report.store_string(JSON.stringify(workload,"  "))
        report.close()
    var view := SubViewport.new()
    view.size = Vector2i(900, 650)
    view.own_world_3d = true
    view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var stage := Node3D.new()
    view.add_child(stage)
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color("#263A48")
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color("#DDE9EF")
    env.environment.ambient_light_energy = 0.75
    stage.add_child(env)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-50,-35,0)
    light.light_energy = 1.4
    stage.add_child(light)
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.current = true
    stage.add_child(camera)
    var model: Node3D = Art.build("destroyer", 0, true, 13)
    check(model != null, "Render model")
    if model == null:
        view.queue_free()
        return
    stage.add_child(model)
    var angles: Array[Vector3] = [Vector3(5,4,-6),Vector3(-5,4,6),Vector3(3,2,-3),Vector3(-3,2,3),Vector3(2.6,2.8,-3.8),Vector3(-2.4,3.0,-2.0),Vector3(2.4,2.6,-1.7),Vector3(-2.4,2.5,2.1),Vector3(2.8,2.7,3.8),Vector3(-2.2,-1.4,3.2),Vector3(3.0,0.45,-0.8),Vector3(-3.0,0.55,0.9),Vector3(5.0,3.6,6.0),Vector3(2.4,2.2,-3.5),Vector3(2.1,2.0,0.3),Vector3(-2.1,1.2,3.1)]
    for i in range(16):
        camera.size = 3.6 if i < 2 else (2.0 if i < 4 else (1.85 if i < 6 else 1.4))
        camera.position = angles[i]
        camera.look_at(Vector3(0,0.7,0.15) if i < 2 else (Vector3(0,0.96,0.3) if i < 4 else (Vector3(0,0.82,-0.78) if i < 6 else Vector3(0,1.45,0.22))),Vector3.UP)
        if i >= 14:
            Art.restore_model_pose("destroyer",model)
            camera.size = 1.7
            camera.look_at(Vector3(0.39,0.63,0.28) if i == 14 else Vector3(0,0.3,1.30),Vector3.UP)
        elif i >= 12:
            model.get_node("EstelaEspuma").show()
            camera.size = 3.8 if i == 12 else 2.0
            camera.look_at(Vector3(0,0.65,0.2) if i == 12 else Vector3(0,0.85,-1.0),Vector3.UP)
            Art.pose_model("destroyer",model,"move" if i == 12 else "attack",0.25 if i == 12 else 0.10)
        elif i >= 10:
            camera.size = 2.1
            camera.look_at(Vector3(0,0.44,0.02),Vector3.UP)
        elif i >= 8:
            camera.look_at(Vector3(0,0.55 if i == 8 else 0.04,1.03),Vector3.UP)
            model.get_node("EstelaEspuma").hide()
            Art.pose_destroyer_aft(model,0.25*float(i-8),0.5)
        elif i >= 6:
            Art.pose_destroyer_radar(model, 0.25 * float(i - 6))
        await process_frame
        await process_frame
        await process_frame
        var img: Image = view.get_texture().get_image()
        check(img != null and not img.is_empty(), "Real Godot image")
        if img != null and not img.is_empty():
            check(img.save_png(output + "/destroyer_v136_%d.png" % i) == OK, "Capture saved")
    Art.restore_model_pose("destroyer",model)
    for d in range(5):
        Art.set_destroyer_damage(model,d,0.52 if d == 4 else 0.0)
        camera.position = Vector3(5,3.5,-6)
        camera.size = 3.8
        camera.look_at(Vector3(0,0.4 if d < 4 else -0.35,0),Vector3.UP)
        await process_frame
        await process_frame
        await process_frame
        var img: Image = view.get_texture().get_image()
        check(img != null and not img.is_empty(), "Damage image")
        if img != null and not img.is_empty():
            check(img.save_png(output + "/destroyer_v136_D%d.png" % d) == OK, "Damage capture saved")
    for d in [2,3]:
        Art.set_destroyer_damage(model,d)
        camera.position = Vector3(3.0,2.7,3.1)
        camera.size = 2.3
        camera.look_at(Vector3(0,1.0,0.45),Vector3.UP)
        await process_frame
        await process_frame
        await process_frame
        var img: Image = view.get_texture().get_image()
        check(img != null and not img.is_empty(), "Close damage image")
        if img != null and not img.is_empty():
            check(img.save_png(output + "/destroyer_v136_detail_D%d.png" % d) == OK, "Close damage capture")
    # Fixed camera, opaque water, and a complete visual sinking sequence.
    var sea := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(14,14)
    sea.mesh = plane
    var water := StandardMaterial3D.new()
    water.albedo_color = Color("#244C5F")
    water.roughness = 0.58
    sea.material_override = water
    sea.position.y = 0.03
    stage.add_child(sea)
    camera.position = Vector3(5,3.5,-6)
    camera.size = 3.7
    camera.look_at(Vector3(0,0.35,0),Vector3.UP)
    model.hide()
    await process_frame
    await process_frame
    await process_frame
    var empty_water: Image = view.get_texture().get_image()
    model.show()
    check(empty_water != null and not empty_water.is_empty(), "Empty water reference")
    for frame in range(4):
        Art.set_destroyer_damage(model,0 if frame == 0 else 4,float(frame)/3.0)
        await process_frame
        await process_frame
        await process_frame
        var img: Image = view.get_texture().get_image()
        check(img != null and not img.is_empty(), "Fixed waterline sequence")
        if img != null and not img.is_empty():
            check(img.save_png(output + "/destroyer_v136_sink_%d.png" % frame) == OK, "Fixed camera sink capture")
            if empty_water != null and not empty_water.is_empty() and img.get_size() == empty_water.get_size():
                var changed: int = 0
                for y in range(0,img.get_height(),8):
                    for x in range(0,img.get_width(),8):
                        var before: Color = empty_water.get_pixel(x,y)
                        var after: Color = img.get_pixel(x,y)
                        if absf(before.r-after.r)+absf(before.g-after.g)+absf(before.b-after.b)>0.12:
                            changed += 1
                if frame == 0:
                    check(changed>100,"Intact ship visibly above water")
                elif frame == 3:
                    check(changed<10,"Complete submersion verified against empty sea")
    # Repeat intact view with directional inspection lighting.
    Art.set_destroyer_damage(model,0)
    sea.hide()
    camera.size = 2.6
    camera.position = Vector3(3.0,2.7,3.1)
    camera.look_at(Vector3(0,0.90,0.4),Vector3.UP)
    light.shadow_enabled = true
    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(-42.0,125.0,0.0)
    fill.light_color = Color("#E5EEFF")
    fill.light_energy = 0.40
    fill.shadow_enabled = true
    stage.add_child(fill)
    for side in range(2):
        camera.position = Vector3(3.0,2.7,3.1) if side == 0 else Vector3(-3.0,2.7,-3.1)
        camera.look_at(Vector3(0,0.90,0.4),Vector3.UP)
        await process_frame
        await process_frame
        await process_frame
        var img: Image = view.get_texture().get_image()
        check(img != null and not img.is_empty(), "Directional relief inspection")
        if img != null and not img.is_empty():
            check(img.save_png(output + "/destroyer_v136_light_%d.png" % side) == OK, "Relief inspection capture")
    # Same lighting and angle for all eight factions plus neutral.
    model.hide()
    light.shadow_enabled = false
    fill.hide()
    camera.size = 3.8
    camera.position = Vector3(5,4,-6)
    camera.look_at(Vector3(0,0.7,0.15),Vector3.UP)
    for faction in range(-1,8):
        var sample: Node3D = Art.build("destroyer",faction,true,13)
        check(sample != null,"Faction comparison model")
        if sample == null:
            continue
        stage.add_child(sample)
        await process_frame
        await process_frame
        await process_frame
        var image: Image = view.get_texture().get_image()
        check(image != null and not image.is_empty(),"Faction comparison image")
        if image != null and not image.is_empty():
            check(image.save_png(output+"/destroyer_v136_faction_%d.png" % faction)==OK,"Faction comparison saved")
        stage.remove_child(sample)
        sample.free()
    # Matched inspection views under identical camera orientation and lighting.
    # The reference is the authored P06 V25 hero, not the older tactical fallback.
    var bastion: Node3D = Art.build("apc",0,true,14)
    check(bastion != null,"Bastion reference builds")
    if bastion != null:
        check(bastion.get_meta("tarvoka_apc_closed_tires_v25",false),"Bastion V25 reference, not prototype")
        stage.add_child(bastion)
        bastion.hide()
        for role in ["destroyer","bastion"]:
            var subject: Node3D = model if role == "destroyer" else bastion
            subject.show()
            for side in range(2):
                camera.size = 4.4
                camera.position = Vector3(5,4,-6) if side == 0 else Vector3(-5,4,6)
                camera.look_at(Vector3(0,0.8,0),Vector3.UP)
                await process_frame
                await process_frame
                await process_frame
                var comparison: Image = view.get_texture().get_image()
                check(comparison != null and not comparison.is_empty(),"Matched reference image")
                if comparison != null and not comparison.is_empty():
                    check(comparison.save_png(output+"/destroyer_v136_compare_%s_%d.png" % [role,side])==OK,"Matched reference capture")
            subject.hide()
        stage.remove_child(bastion)
        bastion.free()
    # Matched D2/D3 evidence at the same phase and camera.
    model.show()
    camera.size = 3.3
    camera.position = Vector3(5,4,-6)
    camera.look_at(Vector3(0,1.05,0.15),Vector3.UP)
    for damage in [2,3]:
        Art.set_destroyer_damage(model,damage)
        Art.animate_destroyer_damage(model,0.25)
        await process_frame
        await process_frame
        await process_frame
        var image: Image = view.get_texture().get_image()
        check(image != null and not image.is_empty(),"Graded damage comparison")
        if image != null and not image.is_empty():
            check(image.save_png(output+"/destroyer_v136_graded_D%d.png" % damage)==OK,"Graded damage capture")
    Art.set_destroyer_damage(model,0)
    # Exact 360-degree orbit and two axial views, unchanged lighting.
    model.show()
    # Centre on the actual asymmetric hull length, not the origin.
    camera.size = 4.8
    var target := Vector3(0,0.75,-0.37)
    # Neutral fill for the single bottom-facing inspection. Preserve all
    # upper comparisons and the contrast threshold; not a hull material change.
    var lower_fill := DirectionalLight3D.new()
    lower_fill.rotation_degrees = Vector3(90,0,0)
    lower_fill.light_color = Color("#F2F5F8")
    lower_fill.light_energy = 0.65
    lower_fill.shadow_enabled = false
    stage.add_child(lower_fill)
    lower_fill.hide()
    for step in range(14):
        lower_fill.visible = step==13
        if step<12:
            var angle: float = TAU*float(step)/12.0
            camera.position = target+Vector3(sin(angle)*6.0,3.4,cos(angle)*6.0)
            camera.look_at(target,Vector3.UP)
        else:
            camera.position = target+Vector3(0,6.0 if step==12 else -6.0,0)
            camera.look_at(target,Vector3.FORWARD)
        await process_frame
        await process_frame
        await process_frame
        var image: Image = view.get_texture().get_image()
        check(image!=null and not image.is_empty(),"Orbit image")
        if image!=null and not image.is_empty():
            _check_framed_image(image,"Orbit %02d" % step)
            check(image.save_png(output+"/destroyer_v136_orbit_%02d.png" % step)==OK,"Orbit image saved")
    lower_fill.hide()
    # Matched silhouette comparison: tactical LOD8 vs inspection LOD13.
    Art.set_destroyer_damage(model,0)
    model.hide()
    var tactical: Node3D = Art.build("destroyer",0,true,8)
    check(tactical!=null,"Tactical silhouette reference builds")
    if tactical!=null:
        stage.add_child(tactical)
        tactical.hide()
        var low_hull: MeshInstance3D = tactical.get_node("CascoNaval") as MeshInstance3D
        var hero_hull: MeshInstance3D = model.get_node("CascoNaval") as MeshInstance3D
        check(low_hull.get_aabb().position.is_equal_approx(hero_hull.get_aabb().position) and low_hull.get_aabb().size.is_equal_approx(hero_hull.get_aabb().size),"Refined silhouette retains exact hull bounding box")
        for lod in [8,13]:
            var subject: Node3D = tactical if lod==8 else model
            subject.show()
            for angle in range(2):
                camera.size = 4.8
                var center := Vector3(0,0.75,-0.37)
                camera.position = center+(Vector3(6,0,0) if angle==0 else Vector3(0,6,0))
                camera.look_at(center,Vector3.UP if angle==0 else Vector3.FORWARD)
                await process_frame
                await process_frame
                await process_frame
                var image: Image = view.get_texture().get_image()
                check(image!=null and not image.is_empty(),"Matched silhouette image")
                if image!=null and not image.is_empty():
                    _check_framed_image(image,"Silhouette LOD%d angle%d" % [lod,angle])
                    check(image.save_png(output+"/destroyer_v136_silhouette_%d_%d.png" % [lod,angle])==OK,"Matched silhouette capture")
            subject.hide()
        stage.remove_child(tactical)
        tactical.free()
    view.queue_free()
