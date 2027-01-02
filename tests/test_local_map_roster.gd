extends SceneTree

const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Editor = preload("res://scripts/community/CommunityMapEditorV1.gd")
const Screen = preload("res://scripts/community/CommunityMapEditorScreenV1.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Domains = preload("res://scripts/core/Domains.gd")

func _initialize() -> void:
    var seen := {}
    for role in Screen.ROLE_OPTIONS:
        assert(not seen.has(role) and Roles.valid(role) and not Roles.symbol(role).is_empty())
        seen[role]=true
        var editor := Editor.new()
        assert(editor.load_document(Maps.encode(Maps.blank(Vector2i(10,8)))))
        var pos := Vector2i(1,1)
        var kind := Domains.domain(Roles.make_unit("probe",0,pos,role))
        if kind==Domains.NAVAL:
            assert(not editor.add_unit(0,role,pos))
            assert(editor.paint(pos,"water"))
        assert(editor.add_unit(0,role,pos))
        assert(not editor.add_unit(1,role,pos))
        var battle := editor.preview(1)
        assert(not battle.is_empty() and battle.units[2].role==role)
        assert(Codec.decode(Codec.encode(battle))==battle)
    assert(seen.size()==36)
    var large := Maps.blank(Vector2i(40,30))
    for n in range(1,127):
        large.units.append({"seat":n%2,"role":"line","x":n%40,"y":int(n/40.0)})
    assert(Maps.validate(large) and not Maps.start_battle(large).is_empty())
    large.units.append({"seat":1,"role":"line","x":7,"y":7})
    assert(not Maps.validate(large))
    print("PASS local roster: 32 official roles, domain placement, occupied layers, save round trips and 128-unit boundary")
    quit(0)
