extends SceneTree

const Catalog = preload("res://scripts/ui/ModelCatalog3D.gd")
const Terrain = Catalog.Terrain
const Roles = Terrain.Variants.ROLES
# Mesh of each ready-made one: no two may share it.
var meshes := {}

func _initialize() -> void:
    _test.call_deferred()

# A ready-made one (UnitArtShelf.gd): its equipment is part of its only mesh, as
# its factory mounted it (tests/test_finished_units.gd compares both).
func _check_ready(model: Node3D, role: String) -> void:
    var body := model.find_child("CuerpoUnido",true,false) as MeshInstance3D
    assert(body and body.is_visible_in_tree(),role)
    assert(not meshes.has(body.mesh) or meshes[body.mesh]==role,role+" has the mesh of "+str(meshes.get(body.mesh)))
    meshes[body.mesh] = role
    var family := Terrain.tactical_art_role(role)
    for pose in ["move","attack","hit"]:
        Catalog.Models.pose_model(family,model,pose,0.46)
        assert(body.is_visible_in_tree(),role+" "+pose)
        Catalog.Models.restore_model_pose(family,model)
    # Nothing is mounted again on top of it.
    Terrain.Variants.apply(model,role,0)
    assert(model.find_children("Equipo_*","Node3D",true,false).is_empty(),role)

func _check(model: Node3D, role: String) -> void:
    assert(model.get_meta("equipment_role","")==role,role)
    if model.has_meta("unit_art"):
        _check_ready(model,role)
        return
    var equipment := model.find_child("Equipo_"+role+"*",true,false) as Node3D
    assert(equipment and equipment.is_visible_in_tree(),role)
    var parts := equipment.find_children("*","GeometryInstance3D",true,false)
    assert(not parts.is_empty() and parts.size()<=8,role+" batches "+str(parts.size()))
    var family := Terrain.tactical_art_role(role)
    for pose in ["move","attack","hit"]:
        Catalog.Models.pose_model(family,model,pose,0.46)
        assert(equipment.is_visible_in_tree(),role+" "+pose)
        Catalog.Models.restore_model_pose(family,model)
    # Reuse must not duplicate equipment or shrink the tank barrel twice.
    Terrain.Variants.apply(model,role,0)
    assert(model.find_children("Equipo_"+role+"*","Node3D",true,false).size()==1,role)

func _test() -> void:
    var cells := {}
    var state := {"units":[]}
    for i in range(Roles.size()):
        var role: String = Roles[i]
        var model := Catalog.build(role,0)
        root.add_child(model)
        _check(model,role)
        model.free()
        # The one that is made piece by piece.
        model = Terrain.finished_model(role,0)
        root.add_child(model)
        assert(not model.has_meta("unit_art"),role)
        _check(model,role)
        model.free()
        var pos := Vector2i(i,0)
        cells[pos]={"seen":true,"visible":true,"kind":"plain","height":0.0}
        state.units.append({"id":role,"role":role,"hp":10,"pos":pos,"faction":0})
    var original: Dictionary = state.duplicate(true)
    for high in [false,true]:
        var board := Node3D.new()
        root.add_child(board)
        Terrain._make_units(board,state,cells,"",0,true,false,false,false,false,false,high)
        for role in Roles:
            _check(board.get_node("Unidad3D_"+role),role)
        assert(state==original)
        board.free()
    # Nor is it the mesh of the family that lends the chassis.
    for family in ["apc","mlrs","mobile_aa"]:
        var plain := Terrain.Shelf.take(family,0)
        assert(plain==null or not meshes.has((plain.find_child("CuerpoUnido",true,false) as MeshInstance3D).mesh),family)
        if plain!=null:
            plain.free()
    Terrain.TemplateCache.clear()
    print("PASS 5 distinct equipment sets in Arsenal and both battle profiles")
    quit()
