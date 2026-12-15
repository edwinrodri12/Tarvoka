extends SceneTree
const Journal = preload("res://scripts/online/OnlinePendingOrderJournalV1.gd")
const State = preload("res://scripts/online/OnlineMatchStateV1.gd")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const A := "00000000-0000-0000-0000-000000000001"
const B := "00000000-0000-0000-0000-000000000002"
const M := "00000000-0000-0000-0000-000000000003"
const ID := "00000000-0000-4000-8000-000000000004"
const ORIGIN := "https://online.example.invalid"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var directory: String="user://pending_qa_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())
    var journal = Journal.new(directory)
    var request := {"id":M,"request_id":ID,"order":{"version":1,"revision":5,"kind":"move","args":{"unit":"map_0","x":1,"y":2}}}
    var entry: Dictionary=Journal.record(request,0)
    assert(not entry.is_empty())
    assert(journal.load_pending(ORIGIN,A)["status"]=="empty")
    assert(journal.save_pending(ORIGIN,A,entry))
    assert(journal.save_pending(ORIGIN,A,entry))
    assert(journal.load_pending(ORIGIN,B)["status"]=="empty")
    assert(journal.load_pending("https://other.example.invalid",A)["status"]=="empty")
    var fresh = Journal.new(directory)
    var saved: Dictionary=fresh.load_pending(ORIGIN,A)
    assert(saved["status"]=="ready" and Journal.request_from(saved["record"])==request)
    var other := request.duplicate(true)
    other["request_id"]=B
    assert(not fresh.save_pending(ORIGIN,A,Journal.record(other,0)))
    assert(not fresh.clear_pending(ORIGIN,A,Journal.record(other,0)))
    var state = State.new()
    assert(state.restore_pending(Journal.request_from(saved["record"]),int(saved["record"]["seat"])))
    assert(state.current_view().is_empty() and state.uncertain() and not state.can_order())
    assert(state.pending_order()==request)
    var controller = Controller.new()
    root.add_child(controller)
    assert(controller.configure_test_journal(directory))
    assert(controller.attach_session(ORIGIN,A,"a.b.c"))
    assert(controller.pending_order()==request and not controller.can_order())
    controller.logout()
    assert(controller.pending_order().is_empty())
    assert(fresh.load_pending(ORIGIN,A)["status"]=="ready")
    assert(controller.attach_session(ORIGIN,B,"d.e.f"))
    assert(controller.pending_order().is_empty())
    assert(controller.attach_session(ORIGIN,A,"a.b.c"))
    assert(controller.pending_order()==request)
    assert(controller.abandon_pending())
    assert(fresh.load_pending(ORIGIN,A)["status"]=="empty")
    controller.logout()

    # Simulate a staged valid record from a process interrupted before rename.
    assert(fresh.save_pending(ORIGIN,A,entry))
    var path: String=fresh._path(ORIGIN,A)
    assert(DirAccess.rename_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path(path+".tmp"))==OK)
    assert(fresh.load_pending(ORIGIN,A)["status"]=="ready")
    assert(fresh.clear_pending(ORIGIN,A,entry))
    # Corruption must not silently create a new request or delete evidence.
    var file:=FileAccess.open(path,FileAccess.WRITE)
    assert(file!=null)
    file.store_string("corrupt")
    file.close()
    assert(fresh.load_pending(ORIGIN,A)["status"]=="blocked")
    assert(not fresh.save_pending(ORIGIN,A,entry))
    assert(controller.attach_session(ORIGIN,A,"a.b.c"))
    assert(controller.journal_blocked() and not controller.can_order())
    controller.logout()
    controller.queue_free()
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))==OK)
    await process_frame
    print("PASS Android pending journal: scoped restart, exact replay, staged recovery and corruption")
    quit(0)
