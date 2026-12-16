extends SceneTree

const Library = preload("res://scripts/online/WorkshopOfflineLibraryV1.gd")
const State = preload("res://scripts/online/WorkshopClientStateV1.gd")
const Drafts = preload("res://scripts/community/CommunityMapDraftStoreV1.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const ID := "00000000-0000-0000-0000-000000000001"
const OTHER := "00000000-0000-0000-0000-000000000002"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var folder := "user://workshop_download_qa_"+Protocol.new_uuid()
    var library = Library.new(folder)
    var draft_folder := folder+"_drafts"
    var drafts = Drafts.new(draft_folder)
    var map := Maps.blank(Vector2i(40,30))
    map["title"]="Valle del río"
    var raw := Maps.encode(map)
    assert(raw.to_utf8_buffer().size()>4096)
    var digest := raw.sha256_text()
    var receipt := {"ok":true,"id":ID,"map_id":digest,"document":raw}
    assert(library.import_download(OTHER,receipt).is_empty())
    var tampered := receipt.duplicate(true)
    tampered["document"]=raw+" "
    assert(library.import_download(ID,tampered).is_empty())
    var injected := map.duplicate(true)
    injected["units"][0]["hp"]=99999
    var invalid := JSON.stringify(injected)
    assert(library.import_download(ID,{"ok":true,"id":ID,"map_id":invalid.sha256_text(),"document":invalid}).is_empty())
    assert(library.list_documents().is_empty())
    assert(library.import_download(ID,receipt)==digest)
    assert(library.import_download(ID,receipt)==digest)
    assert(library.list_documents().size()==1)
    var reopened = Library.new(folder)
    assert(reopened.load_document(digest)==map)
    assert(not reopened.start_offline(digest,0).is_empty())
    assert(not reopened.start_offline(digest,1).is_empty())
    assert(reopened.start_offline(digest,2).is_empty())
    assert(reopened.load_document("../secret").is_empty())
    var draft_id: String=reopened.copy_to_drafts(digest,drafts)
    assert(Drafts.valid_id(draft_id) and drafts.load_document(draft_id)==map)
    var edited := Maps.paint(drafts.load_document(draft_id),Vector2i(3,3),"forest")
    assert(not drafts.save_document(edited).is_empty())
    assert(reopened.load_document(digest)==map)

    # Valid staged file is recovered by a repeated verified download.
    var path := folder.path_join(digest+".json")
    assert(DirAccess.rename_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path(path+".tmp"))==OK)
    assert(reopened.list_documents().is_empty())
    assert(reopened.import_download(ID,receipt)==digest)
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file!=null)
    file.store_string("corrupt")
    file.close()
    assert(reopened.load_document(digest).is_empty())
    assert(reopened.import_download(ID,receipt).is_empty())
    assert(reopened.remove_document(digest))
    assert(reopened.import_download(ID,receipt)==digest)
    assert(reopened.remove_document(digest) and reopened.list_documents().is_empty())

    var state = State.new()
    var entry := {"id":ID,"map_id":digest,"title":map["title"],"width":40,"height":30}
    var first := {"after":null}
    assert(state.accept_page("catalogue",first,{"ok":true,"items":[entry],"next":null}))
    var own := entry.duplicate(true)
    own["status"]="pending"
    assert(state.accept_page("own",first,{"ok":true,"items":[own],"next":null}))
    assert(not state.accept_page("catalogue",first,{"ok":true,"items":[own],"next":null}))
    assert(not state.accept_page("own",first,{"ok":true,"items":[own,own],"next":null}))
    assert(state.items("own").size()==1)
    assert(state.request_page("own",true).is_empty())
    state.reset()
    assert(state.items("own").is_empty() and state.items("catalogue").is_empty())
    assert(Protocol.build("workshop_submit",{"id":ID,"document":raw})["body"]==raw)
    assert(Protocol.build("workshop_submit",{"id":ID,"document":"x".repeat(65537)}).is_empty())
    assert(Protocol.build("workshop_download",{"id":ID})["path"]=="/v1/workshop/maps/"+ID)
    assert(Protocol.build("workshop_own",{"after":OTHER})["path"]=="/v1/workshop/submissions/after/"+OTHER)
    assert(Protocol.build("workshop_withdraw",{"id":ID})["body"]=="{}")
    assert(Protocol.build("workshop_download",{"id":"../secret"}).is_empty())
    for item in drafts.list_documents():
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(draft_folder.path_join(item["id"]+".json")))==OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))==OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(draft_folder))==OK)
    print("PASS Workshop offline library: digest, isolation, restart, editable copies and safe removal")
    quit(0)
