extends SceneTree

const Catalog = preload("res://scripts/ui/ModelCatalog3D.gd")
const Terrain = Catalog.Terrain
const Roles = Terrain.Variants.ROLES

func _initialize() -> void:
    _test.call_deferred()

func _check(model: Node3D, role: String) -> void:
    assert(model.get_meta("equipment_role","")==role,role)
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
    Terrain.TemplateCache.clear()
    print("PASS 5 distinct equipment sets in Arsenal and both battle profiles")
    quit()
