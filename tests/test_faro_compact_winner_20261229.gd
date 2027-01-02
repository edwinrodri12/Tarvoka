extends SceneTree
const ResultsPanel = preload("res://scripts/ui/ResultsPanel.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
var failures:=0
var checks:=0
func _initialize()->void:
    call_deferred("_run")
func _expect(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        print("FAIL ",label)
func _run()->void:
    var vp:=SubViewport.new()
    vp.size=Vector2i(1280,720)
    root.add_child(vp)
    var panel=ResultsPanel.new()
    vp.add_child(panel)
    for dims in [Vector2i(1280,720),Vector2i(882,411),Vector2i(780,360),Vector2i(640,300),Vector2i(560,280),Vector2i(1280,720)]:
        vp.size=dims
        for modern in [false,true]:
            for winner in [0,1]:
                var units:Array=[Roles.make_unit("A",0,Vector2i(1,2),"line"),Roles.make_unit("X",1,Vector2i(8,2),"line")]
                units[1-winner].hp=0
                var game:Dictionary=Session.start(units,Scenarios.terrain(0),0,false,false,true)
                if modern:
                    game.visual_factions={"0":"confederacion_solar","1":"pacto_escarlata"}
                var copy:Dictionary=game.duplicate(true)
                for viewer in [0,1]:
                    var tag:String="%s %s %s %s" % [dims,modern,winner,viewer]
                    _expect(panel.open_for(game,viewer),tag+" opens")
                    for i in range(4):
                        await process_frame
                    _expect(panel.title_label.text==("VICTORIA" if viewer==winner else "DERROTA"),tag+" result")
                    var name:String=("CONFEDERACIÓN SOLAR" if winner==0 else "PACTO ESCARLATA") if modern else ("AZUL" if winner==0 else "ROJO")
                    _expect(panel.cause_label.text.contains(name),tag+" winner "+panel.cause_label.text)
                    var sc:Rect2=panel.identity_scroll.get_global_rect()
                    _expect(sc.encloses(panel.title_label.get_global_rect()),tag+" title geometry")
                    _expect(sc.encloses(panel.cause_label.get_global_rect()),tag+" winner geometry "+str(panel.cause_label.get_global_rect())+" in "+str(sc))
                    _expect(game==copy,tag+" pure")
                    for b in panel.action_buttons.get_children():
                        _expect(Rect2(Vector2.ZERO,Vector2(dims)).encloses(b.get_global_rect()),tag+" action visible")
    print("WINNER_LAYOUT checks=",checks," failures=",failures)
    vp.queue_free()
    await process_frame
    quit(0 if failures==0 else 1)
