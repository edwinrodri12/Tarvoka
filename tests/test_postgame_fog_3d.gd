extends SceneTree

# Real factory scene, not a projection mock. Terminal review is read-only;
# no fog mutation, visibility updates, dead actors or stale review cache.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Review=preload("res://scripts/ui/BattleReviewVisibility.gd")
const Scenarios=preload("res://scripts/core/Scenarios.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const AI=preload("res://scripts/core/BasicAI.gd")

var builds:int=0

func _initialize()->void:
    call_deferred("_run")

func _unit(id:String,side:int,pos:Vector2i,hp:int,attack:int)->Dictionary:
    return {"id":id,"faction":side,"pos":pos,"hp":hp,"attack":attack,
        "defense":0,"cover":0,"move_points":3,"vision":1,"acted":false}

func _verify_scene(state:Dictionary,viewer:int,terminal:bool)->Dictionary:
    var snapshot:Dictionary=state.duplicate(true)
    var observed:Dictionary=Visibility.observed_state(state,viewer)
    var explored:Dictionary=Visibility.explored_cells(state,viewer)
    var visible:Dictionary=Visibility.visible_cells(state,viewer)
    var scene:Node3D=Terrain.build(state,"",viewer)
    assert(scene!=null)
    var weak:WeakRef=weakref(scene)
    var cells:Dictionary=scene.get_meta("public_cells")
    var stats:Dictionary=scene.get_meta("render_stats")
    var expected_unknown:int=0
    var terrain:Array=state["terrain"]
    for y in range(terrain.size()):
        for x in range(terrain[y].size()):
            var cell:=Vector2i(x,y)
            assert(cells.has(cell))
            var seen:bool=terminal or explored.has(cell)
            var sight:bool=terminal or visible.has(cell)
            var tile:Dictionary=cells[cell]
            assert(tile["seen"]==seen and tile["visible"]==sight)
            assert(tile["kind"]==(str(terrain[y][x]) if seen else "unknown"))
            assert(tile["details"]==(seen and sight))
            if not seen:
                expected_unknown+=1
    assert(int(stats["unknown"])==expected_unknown)
    var ids:Array[String]=[]
    for unit in state["units"]:
        var living:bool=int(unit["hp"])>0
        var cell:Vector2i=unit["pos"]
        var expected:bool=living and (terminal or (
            explored.has(cell) and (int(unit["faction"])==viewer or visible.has(cell))))
        var model:Node=scene.find_child("Unidad3D_"+str(unit["id"]),true,false)
        assert((model!=null)==expected)
        if model!=null:
            assert(model.get_meta("cell")==cell and int(model.get_meta("faction"))==int(unit["faction"]))
            ids.append(str(unit["id"]))
    ids.sort()
    assert(int(stats["units"]["visible"])==ids.size())
    var expected_sites:int=0
    for site in state.get("economy",{}).get("sites",[]):
        if terminal or explored.has(site["pos"]):
            expected_sites+=1
    for site in state.get("control",{}).get("nodes",[]):
        if terminal or explored.has(site["pos"]):
            expected_sites+=1
    assert(int(stats["sites"])==expected_sites)
    assert(state==snapshot and Visibility.observed_state(state,viewer)==observed)
    scene.free()
    assert(weak.get_ref()==null)
    builds+=1
    return {"cells":cells,"ids":ids,"sites":expected_sites}

func _transition(active:Dictionary,ended:Dictionary,winner:int)->void:
    assert(active["winner"]==-1 and ended["winner"]==winner)
    assert(Visibility.enabled(active) and Visibility.enabled(ended))
    assert(not Review.finished(active) and Review.finished(ended))
    var saved:String=Codec.encode(active)
    var final_save:String=Codec.encode(ended)
    assert(not saved.is_empty() and not final_save.is_empty())
    for viewer in [0,1]:
        var before:Dictionary=_verify_scene(active,viewer,false)
        var review:Dictionary=_verify_scene(ended,viewer,true)
        assert(review["cells"].values().all(func(tile):return tile["visible"] and tile["seen"]))
        var restored:Dictionary=Codec.decode(saved)
        assert(restored==active and _verify_scene(restored,viewer,false)==before)
        assert(Codec.encode(active)==saved and Codec.encode(ended)==final_save)
    assert(not AI.step(ended)["valid"] and not Session.end_turn(ended)["valid"])
    assert(Hints.for_unit(ended,"A")["moves"].is_empty())
    assert(Codec.decode(final_save)==ended)

func _run()->void:
    assert(DisplayServer.get_name()!="headless","native GL required")
    var map:Array=Scenarios.terrain(0)
    var active:Dictionary=Session.start([
        _unit("A",0,Vector2i(1,2),1,1),
        _unit("X",1,Vector2i(2,2),10,8),
        _unit("Y",1,Vector2i(8,6),10,3)
    ],map,1,true,false,true)
    assert(not Visibility.is_unit_visible(active,0,"Y"))
    var killed:Dictionary=Session.attack(active,"X","A")
    assert(killed["valid"])
    _transition(active,killed["state"],1)
    for side in [0,1]:
        var relay:Dictionary=Session.start([
            _unit("A",0,Vector2i(1,2),10,3),
            _unit("X",1,Vector2i(8,6),10,3)
        ],map,side,true,true,true)
        relay["control"]["scores"][side]=relay["control"]["target"]-1
        relay["control"]["nodes"][0]["owner"]=side
        var result:Dictionary=Session.end_turn(relay)
        assert(result["valid"])
        _transition(relay,result["state"],side)
    # A malformed winner must not open the presentation boundary.
    for bad in [2,"1"]:
        var invalid:Dictionary=active.duplicate(true)
        invalid["winner"]=bad
        assert(not Review.finished(invalid))
        _verify_scene(invalid,0,false)
    assert(builds==20)
    print("PASS postgame native 3D review: 20 scenes, elimination and both relay winners, both viewers, immutable saves and active fog restoration")
    quit(0)
