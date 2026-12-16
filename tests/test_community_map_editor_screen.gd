extends SceneTree

const Scene = preload("res://scenes/CommunityMapEditorPrototype.tscn")
const Store = preload("res://scripts/community/CommunityMapDraftStoreV1.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Gateway = preload("res://scripts/online/LocalMatchGatewayV1.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var folder := "user://workshop_qa_"+Gateway.new_token()
    var library = Store.new(folder)
    var original := Maps.blank(Vector2i(10,8))
    var first: String = library.save_document(original)
    assert(Store.valid_id(first))
    assert(library.save_document(original)==first)
    assert(library.load_document(first)==original)
    assert(library.load_document("../other").is_empty())
    var changed := Maps.paint(original,Vector2i(3,3),"forest")
    var second: String = library.save_document(changed)
    assert(Store.valid_id(second) and first!=second)
    assert(library.load_document(first)==original)
    assert(library.list_documents().size()==2)
    var screen = Scene.instantiate()
    screen._library = library
    root.add_child(screen)
    await process_frame
    await process_frame
    assert(screen._canvas.size.x>0 and screen._canvas.size.y>0)
    var board: Rect2 = screen._canvas._board_rect()
    var pos := board.position+board.size/Vector2(20,16)
    assert(screen._canvas.cell_at(pos)==Vector2i.ZERO)
    assert(screen._canvas.cell_at(Vector2(-1,-1))==Vector2i(-1,-1))
    screen._terrain.select(1)
    screen._canvas.cell_tapped.emit(Vector2i(2,2))
    assert(screen._editor.document()["terrain"][2][2]=="forest")
    screen._mode.select(1)
    screen._canvas.cell_tapped.emit(Vector2i(1,0))
    assert(screen._editor.document()["units"].size()==3)
    screen._mode.select(2)
    screen._canvas.cell_tapped.emit(Vector2i(1,0))
    assert(screen._editor.document()["units"].size()==2)
    screen._rename("Mapa de prueba")
    screen._save()
    assert(library.list_documents().size()==3)
    screen._preview()
    assert(screen._status.text.begins_with("Estado táctico válido"))
    screen.queue_free()
    await process_frame
    for entry in library.list_documents():
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(entry["id"]+".json")))==OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))==OK)
    print("PASS community map editor: screen, tile targeting, units and immutable drafts")
    quit(0)
