extends SceneTree
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const ACTOR := "00000000-0000-0000-0000-000000000001"
const OTHER := "00000000-0000-0000-0000-000000000002"
const ID := "00000000-0000-0000-0000-000000000003"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    assert(args.size()==3)
    var controller = Controller.new()
    root.add_child(controller)
    assert(controller.configure_test_downloads(args[1]))
    assert(controller.configure_test_journal(args[2]))
    assert(controller.attach_session(args[0],ACTOR,"qa.token.one",true))
    var map := Maps.blank(Vector2i(40,30))
    map["title"]="Valle del río"
    assert(controller.submit_workshop_map(ID,map))
    var result: Array=await controller.operation_result
    assert(result[0]=="workshop_submit" and result[1]["ok"] and result[1]["status"]=="pending")
    assert(controller.refresh_workshop("own"))
    result=await controller.operation_result
    assert(result[1]["ok"] and controller.workshop_items("own").size()==1)
    assert(controller.refresh_workshop("catalogue"))
    result=await controller.operation_result
    assert(result[1]["ok"] and controller.workshop_items("catalogue").size()==1)
    assert(controller.download_workshop_map(ID))
    result=await controller.operation_result
    assert(result[1]["ok"] and not result[1].has("document"))
    var id: String=result[1]["map_id"]
    assert(controller.offline_map(id)==map)
    assert(controller.attach_session(args[0],OTHER,"qa.token.two",true))
    assert(controller.workshop_items("own").is_empty())
    assert(controller.workshop_items("catalogue").is_empty())
    assert(controller.refresh_workshop("own"))
    result=await controller.operation_result
    assert(result[1]["ok"] and controller.workshop_items("own").is_empty())
    assert(controller.download_workshop_map(ID))
    result=await controller.operation_result
    assert(not result[1]["ok"])
    controller.logout()
    assert(controller.offline_maps().size()==1)
    assert(not controller.start_offline_map(id).is_empty())
    assert(controller.remove_offline_map(id))
    assert(controller.offline_maps().is_empty())
    controller.queue_free()
    await process_frame
    print("PASS Workshop client HTTP: large upload, scoped history, verified download and offline play state")
    quit(0)
