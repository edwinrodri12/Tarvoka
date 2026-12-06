extends SceneTree
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const Motion=preload("res://scripts/ui/M03BattleMotionV1.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 playback: "+label)
func scene(viewer:int=0)->Node3D:
    var s:=Node3D.new()
    s.set_meta("visual_only",true)
    s.set_meta("viewer",viewer)
    var cells:Dictionary={}
    for x in range(6):
        cells[Vector2i(x,2)]={"kind":"water","seen":true,"visible":x<5}
    s.set_meta("public_cells",cells)
    root.add_child(s)
    return s
func ship(s:Node3D,id:String,side:int,cell:Vector2i,damage:int=0)->Node3D:
    var m:Node3D=Art.build(side,6)
    m.name="Unidad3D_"+id
    m.set_meta("cell",cell)
    m.set_meta("faction",side)
    m.set_meta("selected",false)
    m.set_meta("visual_layer","surface")
    m.set_meta("tarvoka_m03_game_role","corvette")
    m.position=Vector3(cell.x*2.4,0,cell.y*2.4)
    Art.set_damage(m,damage)
    s.add_child(m)
    return m
func driver(s:Node3D)->Node:
    var d:=Motion.new()
    d.cell_span=2.4
    s.add_child(d)
    d.set_process(false)
    return d
func _run()->void:
    var s:Node3D=scene()
    var own:Node3D=ship(s,"own",0,Vector2i(2,2),3)
    var enemy:Node3D=ship(s,"enemy",1,Vector2i(4,2))
    var hidden:Node3D=ship(s,"hidden",1,Vector2i(5,2))
    var d:Node=driver(s)
    var cells:Dictionary=s.get_meta("public_cells").duplicate(true)
    var end:Vector3=own.position
    check(not d.play_move("hidden",Vector2i(4,2),enemy.position,true),"hidden model rejected")
    check(not d.play_move("enemy",Vector2i(3,2),Vector3(7.2,0,4.8)),"enemy not treated as own")
    check(not d.play_move("enemy",Vector2i(0,2),Vector3(0,0,4.8),true),"enemy long route rejected")
    check(not d.play_move("own",Vector2i(1,2),Vector3.ZERO),"wrong origin rejected")
    check(d.play_move("own",Vector2i(1,2),Vector3(2.4,0,4.8)),"confirmed adjacent friendly move")
    check(own.position.is_equal_approx(Vector3(2.4,0,4.8)) and (own.get_node("Estela") as Node3D).visible,"wake and actual start")
    check(not d.play_hit("own","bullet"),"move/hit overlap rejected")
    d._process(0.3)
    check(own.position.x>2.4 and own.position.x<4.8,"intermediate navigation")
    d._process(5.0)
    check(own.position.is_equal_approx(end) and not (own.get_node("Estela") as Node3D).visible,"confirmed final cell restored")
    check(d.play_move("enemy",Vector2i(3,2),Vector3(7.2,0,4.8),true),"adjacent observed enemy")
    d._process(5.0)
    check(enemy.position.is_equal_approx(Vector3(9.6,0,4.8)),"enemy final cell")
    check(not d.play_attack("hidden") and not d.play_hit("hidden","explosive"),"hidden combat rejected")
    check(d.play_attack("own") and d.play_hit("own","explosive") and d.play_hit("enemy","bullet"),"actual attack and counter-impact channels")
    d._process(0.01)
    d._process(6.0)
    check((own.get_node("Buque/TorreProa/DestelloProa") as Node3D).visible,"slow frame cannot skip attack")
    check((own.get_node("Buque/Impacto/Onda") as Node3D).visible and (enemy.get_node("Buque/Impacto") as Node3D).visible,"slow frame cannot skip impacts")
    d._process(6.0)
    check(not (own.get_node("Buque/TorreProa/DestelloProa") as Node3D).visible and not (enemy.get_node("Buque/Impacto") as Node3D).visible,"transient effects expire")
    var after:Dictionary={"units":[{"id":"own","role":"corvette","hp":0,"pos":Vector2i(2,2),"faction":0}]}
    var frozen:Dictionary=after.duplicate(true)
    var bad:Dictionary=after.duplicate(true)
    bad["units"].append(bad["units"][0].duplicate())
    check(d.take_defeated("own",bad).is_empty(),"duplicate defeat rejected")
    var receipt:Dictionary=d.take_defeated("own",after)
    check(not receipt.is_empty() and own.get_parent()==null and not own.has_meta("cell") and own.get_meta("m03_damage")==4,"confirmed defeat transfers cosmetic wreck")
    check(after==frozen and s.get_meta("public_cells")==cells,"no state or cell mutation")
    var next:Node3D=scene()
    var next_driver:Node=driver(next)
    check(next_driver.adopt_wreck(receipt),"same public observer adopts wreck")
    next_driver._process(10.0)
    check(is_instance_valid(own) and (own.get_node("Buque") as Node3D).visible,"delayed first sinking has intermediate frame")
    var carried:Array=next_driver.take_wrecks_for_refresh()
    check(carried.size()==1 and own.get_parent()==null,"mid-sink survives refresh")
    var other:Node3D=scene(1)
    var other_driver:Node=driver(other)
    check(not other_driver.adopt_wreck(carried[0]),"different viewer cannot adopt")
    check(next_driver.adopt_wreck(carried[0]),"same viewer resumes exact phase")
    next_driver._process(10.0)
    check(own.is_queued_for_deletion(),"wreck expires")
    check(not hidden.is_queued_for_deletion(),"hidden fixture never modified")
    s.free()
    next.free()
    other.free()
    if failures==0:
        print("PASS M03 public playback: navigation, observed guards, delayed combat, confirmed sink and refresh")
    quit(0 if failures==0 else 1)
