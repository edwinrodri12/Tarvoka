extends SceneTree
# Intentionally disable the original loader only in this isolated subclass.
# Exercise actual imported legacy WAVs without renaming or deleting any OST.
class LegacyDirector:
    extends "res://scripts/audio/AudioDirector.gd"
    func _load_music(_id: String) -> AudioStreamOggVorbis:
        return null

var failures:=0
var checks:=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("OST43 LEGACY FADE: "+label)

func _run() -> void:
    var d:=LegacyDirector.new()
    d.config_path="user://ost43_legacy_fade_qa.cfg"
    root.add_child(d)
    check(d.set_preferences({"master":100,"music":100,"effects":100,"ambience":100}),"isolated profile")
    check(d.set_context("menu"),"legacy menu opens")
    var menu: AudioStream=d.music.stream
    check(menu is AudioStreamWAV and d.active_track=="legacy:menu","real WAV fallback")
    if menu==null:
        d.free()
        quit(1)
        return
    d.music.seek(5.0)
    await create_timer(0.20).timeout
    for next in ["battle","campaign","battle"]:
        check(d.set_context(next),"fallback "+next)
        var other: AudioStream=d.music.stream
        check(other is AudioStreamWAV and other!=menu and d._outgoing.stream==menu,"two different WAVs")
        d._process(0.055)
        var old_position: float=d._outgoing.get_playback_position()
        var sum_before: float=db_to_linear(d.music.volume_db)+db_to_linear(d._outgoing.volume_db)
        check(old_position>1.0,"nonzero outgoing cursor")
        check(d.set_context("menu"),"reverse to fallback menu")
        check(d.music.stream==menu and d._outgoing.stream==other,"no duplicate copy of the same WAV")
        check(absf(d.music.get_playback_position()-old_position)<0.10,"cursor preserved")
        var sum_after: float=db_to_linear(d.music.volume_db)+db_to_linear(d._outgoing.volume_db)
        check(absf(sum_after-sum_before)<0.001,"combined gain preserved")
        d._process(0.275)
        check(db_to_linear(d.music.volume_db)+db_to_linear(d._outgoing.volume_db)<=maxf(sum_before,db_to_linear(-3.0))+0.001,"bounded midpoint")
        d._process(1.0)
        check(d._outgoing.stream==null and not d._outgoing.playing,"old voice retired")
        await create_timer(0.15).timeout
    check(d.play_effect("turn"),"legacy interface effect remains available")
    d.set_suspended(true)
    check(d.music.stream_paused and not d.effects[0].playing,"suspension stops UI and pauses music")
    d.set_suspended(false)
    check(not d.music.stream_paused,"resume restores music")
    menu=null
    d.free()
    await process_frame
    print("OST43_LEGACY_FADE checks=",checks," failures=",failures)
    quit(0 if failures==0 else 1)
