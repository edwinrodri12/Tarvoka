extends SceneTree
# Cross-owner regression: graphics quality is not authority to retain sound.
# Real board, view and mixer in an externally isolated profile. No acoustic
# output, physical device or release approval is asserted by this test.
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Lease=preload("res://scripts/audio/SfxNativeLeaseV1.gd")
const Profile=preload("res://tests/helpers/ExternalQaProfile.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(3):
        await process_frame

func _run() -> void:
    create_timer(120.0).timeout.connect(func(): quit(1))
    assert(Profile.begin([Prefs.PATH,Prefs.LEGACY_AUDIO,Prefs.LEGACY_SFX,"user://tarvoka_display_preferences_v1.cfg","user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json"]))
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var board: Control=Board.new()
    root.add_child(board)
    board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.set_battery_saver(false)
    var before: Dictionary=board.state.duplicate(true)
    var pending: Dictionary=board.pending_order.duplicate(true)
    var viewer: Control=View.new()
    root.add_child(viewer)
    viewer.set_process(false)
    viewer._prefer_high_quality=true
    await _settle()
    assert(viewer.open_from_board(board))
    await _settle()
    assert(viewer._high_quality_live and viewer._native_framebuffer.active)
    assert(viewer.preview.get_parent()!=viewer.holder)
    assert(board._sfx_live_3d() and board._sfx_3d_owner.get_ref()==viewer)
    var audio: Node=board.get("_sfx") as Node
    assert(is_instance_valid(audio))
    audio.set_process(false)
    var lease=Lease.new()
    assert(lease.bind(audio,viewer) and lease.live())
    var initial_epoch: int=audio.scope_epoch()
    # Same live board retains its public audio scope across two real rebuilds.
    board.set_battery_saver(true)
    viewer._refresh_from_board(true)
    await _settle()
    assert(not viewer._high_quality_live and not viewer._native_framebuffer.active)
    assert(viewer.preview.get_parent()==viewer.holder)
    assert(board._sfx_live_3d() and board._sfx_3d_owner.get_ref()==viewer)
    assert(audio.scope_epoch()==initial_epoch and lease.live())
    board.set_battery_saver(false)
    viewer._refresh_from_board(true)
    await _settle()
    assert(viewer._high_quality_live and viewer._native_framebuffer.active)
    assert(board._sfx_live_3d() and audio.scope_epoch()==initial_epoch and lease.live())
    assert(board.state==before and board.pending_order==pending)
    # A detached high-quality preview is NOT the live audio owner. In
    # particular the fifth positional Boolean means high_quality only.
    assert(viewer.open_from_state(before,"",0,true,true))
    await _settle()
    assert(viewer._high_quality_live and viewer._native_framebuffer.active)
    assert(viewer._live_board==null and board._sfx_3d_owner==null)
    assert(not board._sfx_live_3d() and audio.scope_epoch()!=initial_epoch and not lease.live())
    assert(board.state==before and board.pending_order==pending)
    lease.cancel()
    lease=null
    viewer.close_view()
    assert(not viewer._native_framebuffer.active and viewer.preview.get_parent()==viewer.holder)
    assert(viewer.preview.render_target_update_mode==SubViewport.UPDATE_DISABLED)
    viewer.queue_free()
    board.queue_free()
    await _settle()
    assert(not is_instance_valid(viewer) and not is_instance_valid(board) and not is_instance_valid(audio))
    assert(Profile.finish())
    print("PASS 3D quality switches preserve live audio scope; detached high-quality preview releases authority and tactical state stays unchanged")
    quit(0)
