extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")
const Prologue=preload("res://scripts/ui/CampaignPrologue.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
var failures: int=0
var closed_count: int=0
var pause_events: Array[bool]=[]
var replays: int=0

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func check(value: bool,label: String) -> void:
    if not value:
        failures+=1
        push_error("PROLOGUE: "+label)

func settle() -> void:
    for i in range(5):
        await process_frame

func _run() -> void:
    var viewport:=SubViewport.new()
    viewport.size=Vector2i(1280,720)
    root.add_child(viewport)
    var panel:=Prologue.new()
    viewport.add_child(panel)
    panel.closed.connect(func(): closed_count+=1)
    panel.playback_pause_changed.connect(func(paused: bool): pause_events.append(paused))
    panel.replay_requested.connect(func(): replays+=1)
    check(not panel.visible and not panel.is_processing(),"detached screen initially stopped")
    panel.open()
    await settle()
    check(panel.page==0 and panel._crests.size()==8,"opens first page with eight official insignias")
    for i in range(8):
        var crest: TextureRect=panel._crests[i]
        check(crest.texture!=null and Style.emblem_texture(i)!=null,"approved crest "+str(i))
    check(panel.find_children("*","AudioStreamPlayer",true,false).is_empty(),"no independent audio owner")
    # The actual touch controls remain reachable at supported phone and desktop sizes.
    for dimensions in [Vector2i(390,844),Vector2i(780,360),Vector2i(915,412),Vector2i(1280,720)]:
        viewport.size=dimensions
        await settle()
        var bounds:=Rect2(Vector2.ZERO,Vector2(dimensions))
        for i in range(Prologue.PAGES.size()):
            panel._show_page(i,false)
            await settle()
            for button: Button in [panel._skip,panel._previous,panel._pause,panel._next]:
                check(bounds.encloses(button.get_global_rect()),"navigation bounds "+str(dimensions)+" page "+str(i))
                check(button.size.y>=44.0,"touch target "+str(dimensions))
            check(not panel._copy.text.is_empty() and panel._copy.autowrap_mode!=TextServer.AUTOWRAP_OFF,"readable text")
            check(panel._scroll.size.y>0.0 and panel._scroll.size.x>0.0,"scroll viewport")
            check(panel._scroll.get_global_rect().grow(1.0).encloses(panel._copy.get_global_rect()),"entire narrative visible without scrolling "+str(dimensions)+" page "+str(i))
    # Behind the words, two views of the game for each page; a halted screen
    # cuts from one to another instead of staying in the middle.
    for i in range(Prologue.PAGES.size()*Prologue.VIEWS_PER_PAGE):
        var view:=load(Prologue.Reel.path(i)) as Texture2D
        check(view!=null and view.get_width()>=1280,"view "+str(i))
    panel.elapsed=0.0
    panel._show_page(0,false)
    panel._process(Prologue.SECONDS_PER_PAGE*0.5+0.2)
    check(panel._reel._now==1 and panel._reel._fade<1.0 and panel._reel._pictures.size()==2,"one view melts into the next")
    panel.toggle_playback()
    panel.next_page()
    check(panel._reel._now==2 and panel._reel._fade==1.0,"a cut while halted")
    pause_events.clear()
    panel.close()
    check(panel._reel._pictures.is_empty(),"no picture kept once closed")
    check(closed_count==1,"close emits once")
    panel.close()
    check(closed_count==1,"duplicate close silent")
    panel.open()
    panel._process(Prologue.SECONDS_PER_PAGE+0.1)
    check(panel.page==1,"automatic advance")
    panel.toggle_playback()
    var frozen: float=panel.elapsed
    panel._process(100.0)
    check(panel.elapsed==frozen and pause_events==[true],"paused visual time and signal")
    panel.toggle_playback()
    check(pause_events==[true,false],"resume signal")
    panel._process(100.0)
    check(panel.page==3 and not panel._playing and panel.visible,"ends on readable final page")
    panel.toggle_playback()
    check(panel.page==0 and replays==1 and panel._playing,"explicit replay")
    panel.next_page()
    panel.previous_page()
    check(panel.page==0,"manual next/previous")
    panel.close()
    check(not panel.is_processing() and closed_count==2,"hidden stops timer")
    viewport.free()
    await settle()
    if failures==0:
        print("PASS MERIDIAN PROLOGUE: official crests, four layouts, touch navigation, pause, replay, skip, detached isolation")
    quit(0 if failures==0 else 1)
