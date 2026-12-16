extends SceneTree
const Scene = preload("res://scenes/WorkshopPrototype.tscn")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Drafts = preload("res://scripts/community/CommunityMapDraftStoreV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const A := "00000000-0000-0000-0000-000000000001"
const B := "00000000-0000-0000-0000-000000000002"
const ID := "00000000-0000-0000-0000-000000000003"
var _battle: Dictionary={}
var _copy := ""
var _back := false

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var folder := "user://workshop_screen_qa_"+Protocol.new_uuid()
    var drafts_folder := folder.path_join("drafts")
    var downloads_folder := folder.path_join("downloads")
    var drafts = Drafts.new(drafts_folder)
    var session = Controller.new()
    root.add_child(session)
    assert(session.configure_test_downloads(downloads_folder))
    assert(session.configure_test_journal(folder.path_join("journal")))
    var map := Maps.blank(Vector2i(10,8))
    map["title"]="Valle QA"
    var raw := Maps.encode(map)
    var digest := raw.sha256_text()
    assert(session._downloads.import_download(ID,{"ok":true,"id":ID,"map_id":digest,"document":raw})==digest)
    var screen = Scene.instantiate()
    assert(screen.bind_session(session,drafts))
    screen.offline_battle_ready.connect(func(state: Dictionary): _battle=state)
    screen.edit_draft_requested.connect(func(id: String): _copy=id)
    screen.back_requested.connect(func(): _back=true)
    root.add_child(screen)
    await process_frame
    await process_frame
    assert(screen.size.x>0 and screen.size.y>0)
    assert(screen._refresh_button.disabled and screen._download.disabled)
    assert(screen._session_label.text=="Modo local")
    screen._tabs.current_tab=2
    await process_frame
    assert(screen._kind=="offline" and screen._list.item_count==1)
    screen._select(0)
    assert(screen._canvas.visible and not screen._play.disabled)
    screen._starter.select(1)
    screen._play.pressed.emit()
    assert(not _battle.is_empty())
    screen._copy.pressed.emit()
    assert(Drafts.valid_id(_copy) and drafts.load_document(_copy)==map)
    assert(session.offline_map(digest)==map)
    screen._search.text="no existe"
    screen._search.text_changed.emit("no existe")
    assert(screen._list.item_count==0 and screen._play.disabled)
    screen._search.text="valle"
    screen._search.text_changed.emit("valle")
    assert(screen._list.item_count==1)
    screen._select(0)
    screen._remove.pressed.emit()
    assert(screen._pending["action"]=="remove")
    screen._confirm.canceled.emit()
    screen._confirm.hide()
    assert(screen._pending.is_empty() and session.offline_maps().size()==1)
    screen._remove.pressed.emit()
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    assert(session.offline_maps().is_empty())
    assert(drafts.load_document(_copy)==map)

    # Controlled account metadata, no fake network acceptance.
    assert(session.attach_session("https://online.example.invalid",A,"a.b.c"))
    var item := {"id":ID,"map_id":digest,"title":"Valle QA","width":10,"height":8,"status":"pending"}
    assert(session._workshop.accept_page("own",{"after":null},{"ok":true,"items":[item],"next":null}))
    screen._tabs.current_tab=1
    await process_frame
    assert(screen._list.item_count==1)
    screen._select(0)
    assert(not screen._withdraw.disabled)
    screen._withdraw.pressed.emit()
    assert(screen._pending["action"]=="withdraw")
    assert(session.attach_session("https://online.example.invalid",B,"d.e.f"))
    assert(screen._pending.is_empty() and screen._list.item_count==0)
    screen._confirm.confirmed.emit()
    assert(not session.busy())
    assert(not screen._submit.disabled)
    screen._submit.pressed.emit()
    assert(screen._pending["action"]=="submit")
    screen._tabs.current_tab=0
    await process_frame
    assert(screen._pending.is_empty())
    screen._confirm.confirmed.emit()
    assert(not session.busy())
    screen._tabs.current_tab=1
    await process_frame
    session.logout()
    assert(screen._submit.disabled and screen._refresh_button.disabled)
    screen._tabs.current_tab=2
    await process_frame
    assert(screen._list.item_count==0)
    screen.back_requested.emit()
    assert(_back)
    screen.queue_free()
    session.queue_free()
    await process_frame
    for entry in drafts.list_documents():
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(drafts_folder.path_join(entry["id"]+".json")))==OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(drafts_folder))==OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(downloads_folder))==OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))==OK)
    print("PASS Workshop screen: tabs, filter, preview, offline state, editable copy and session-safe confirmation")
    quit(0)
