extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Navigation = preload("res://scripts/ui/CampaignNavigation.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func _settle(frames: int = 3) -> void:
    for index in range(frames):
        await process_frame

func _confirm_geometry(dialog: ConfirmationDialog, safe: Rect2) -> void:
    var title: int = dialog.get_theme_constant("title_height")
    var outer := Rect2(Vector2(dialog.position)-Vector2(8,8+title),
        Vector2(dialog.size)+Vector2(16,16+title))
    assert(safe.encloses(outer))
    for button in [dialog.get_cancel_button(), dialog.get_ok_button()]:
        assert(button.size.y >= 44.0)
        assert(Rect2(Vector2.ZERO,Vector2(dialog.size)).encloses(button.get_rect()))

func _run() -> void:
    assert(Storage.begin("campaign_system_back"))
    var original_quit := quit_on_go_back
    root.gui_embed_subwindows = true
    root.content_scale_size = Vector2i(1520,720)
    root.size = Vector2i(1520,720)
    var safe := Rect2(184,40,1180,620)
    for chapter in range(1,Catalog.LAST_CHAPTER+1):
        var scene: PackedScene = load("res://scenes/CampaignChapter%02d.tscn" % chapter)
        var screen: Control = scene.instantiate()
        root.add_child(screen)
        await _settle(1)
        var nav: Navigation
        for child in screen.get_children():
            if child is Navigation:
                nav = child
                break
        assert(nav != null and not quit_on_go_back,"Back ownership for chapter %d" % chapter)
        if chapter in [1,7,8,50]:
            var dialog: ConfirmationDialog = screen.get("reset_dialog" if chapter==7 else "restart_dialog")
            if chapter==1:
                screen._ask_restart()
            else:
                dialog.popup_centered()
            await _settle()
            assert(dialog.visible and dialog.is_embedded() and dialog.get_cancel_button().has_focus())
            var shade: CanvasLayer = dialog.get_meta(Chrome.CONFIRMATION_BACKDROP)
            assert(shade.visible and shade.get_child(0).size == Vector2(root.size))
            var saved := FileAccess.get_file_as_bytes(screen.checkpoint_path) if chapter==1 else PackedByteArray()
            assert(nav.apply_safe_dialogs(safe))
            await _settle()
            _confirm_geometry(dialog,safe)
            var output := OS.get_environment("TARVOKA_QA_CAMPAIGN_DIALOG_CAPTURE")
            if chapter==1 and not output.is_empty():
                await RenderingServer.frame_post_draw
                assert(root.get_texture().get_image().save_png(output) == OK)
            screen.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
            screen.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
            await _settle()
            assert(not dialog.visible and is_instance_valid(screen) and not has_meta("tarvoka_return_to_story"))
            assert(not is_instance_valid(shade))
            if chapter==1:
                assert(not screen._restart_pending and FileAccess.get_file_as_bytes(screen.checkpoint_path)==saved)
                var board: Control = screen.board
                var before: Dictionary = board.state.duplicate(true)
                board.tap_tactical_cell(before.units[0].pos)
                var moves: Dictionary = board.legal_action_hints().get("moves",{})
                assert(not moves.is_empty())
                board.tap_tactical_cell(moves.keys()[0])
                assert(not board.pending_order.is_empty())
                # The briefing lies over the map: Back closes it before the order.
                if screen.shell.briefing_open():
                    screen.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
                    await _settle()
                    assert(not screen.shell.briefing_open() and not board.pending_order.is_empty())
                screen.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
                await _settle()
                assert(board.pending_order.is_empty() and board.state==before)
        if chapter == 50:
            current_scene = screen
            screen.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
            await _settle(12)
            var main := current_scene
            assert(main != null and main != screen)
            assert(main.story_chapter_menu.visible and main.story_chapter_menu.selected_chapter==50)
            current_scene = null
            main.free()
        else:
            screen.free()
        assert(quit_on_go_back == original_quit)
    var slots: Array = []
    for name in DirAccess.get_files_at("user://"):
        slots.append("user://"+name.trim_suffix(".bak").trim_suffix(".tmp"))
    assert(Storage.finish(slots))
    print("PASS campaign Back: all 50 scenes own Back, embedded cancel and safe area, real C01 order, C50 returns to the selector")
    quit()
