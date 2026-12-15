extends SceneTree

const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Lab = preload("res://scenes/G11AndroidStressLab.tscn")
const OUTPUT := "user://g11_android_performance.json"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if DisplayServer.get_name()=="headless" or not Storage.begin("g11_capture"):
        push_error("G11 capture test requires real rendering and isolated profile")
        quit(1)
        return
    var lab = Lab.instantiate()
    root.add_child(lab)
    await process_frame
    lab.set_scenario(8,10)
    for i in range(60):
        await process_frame
    assert(lab._samples.active() and lab._samples.count()>0)
    lab.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    assert(not lab._samples.active())
    for i in range(190):
        await process_frame
    assert(lab._history.is_empty())
    assert(not FileAccess.file_exists(OUTPUT))
    lab.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    lab.set_scenario(8,10)
    for i in range(250):
        await process_frame
        if lab._history.size()==1:
            break
    assert(lab._history.size()==1)
    assert(lab._last_report["samples"]==180)
    assert(lab._last_report["verified_tactical_models"]==8)
    assert(lab._last_report["lod_validated"])
    assert(not lab._last_report["physical_hardware_verified"])
    assert(not lab._last_report["hardware_tested"])
    assert(lab._last_report["draw_calls_mean"]>0)
    var original := FileAccess.get_file_as_bytes(OUTPUT)
    assert(not original.is_empty())
    var data: Dictionary = JSON.parse_string(original.get_string_from_utf8())
    assert(data["schema"]==2 and data["tests"].size()==1)
    assert(data["tests"][0]["frame_intervals_usec"].size()==180)
    # An invalid second window must not overwrite the completed report.
    lab.set_scenario(8,8)
    for i in range(60):
        await process_frame
    lab.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    assert(not lab._samples.active() and lab._history.size()==1)
    assert(FileAccess.get_file_as_bytes(OUTPUT)==original)
    # Re-serializing the same completed history must preserve exact bytes.
    lab.save_report()
    assert(FileAccess.get_file_as_bytes(OUTPUT)==original)
    assert(not FileAccess.file_exists(OUTPUT+".tmp"))
    lab.queue_free()
    await process_frame
    assert(Storage.finish([OUTPUT]))
    print("PASS G11 GL capture: completed LOD, raw samples, pause/focus invalidation and preserved report")
    quit(0)
