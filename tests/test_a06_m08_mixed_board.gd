extends SceneTree
## Cross-unit regression on the authoritative mixed A06/M08 board.
## No gameplay changes and no fake visual actors.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Air=preload("res://scripts/ui/A06BattleMotion.gd")
const Sea=preload("res://scripts/ui/M08BattleMotionV1.gd")
const AirReceipts=preload("res://scripts/ui/A06BattleReceipts.gd")
const SeaReceipts=preload("res://scripts/ui/M08BattleReceiptsV1.gd")
const Art=preload("res://scripts/ui/A06TransportHelicopterV1.gd")
var failures:int=0

func _initialize()->void:
    preload("res://tests/reduced_models.gd").units()
    _run.call_deferred()

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A06/M08 mixed board: "+label)

func _run()->void:
    var map:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        map.append(row)
    var air_origin:=Vector2i(2,2)
    var sea_origin:=Vector2i(3,1)
    var destination:=Vector2i(3,2)
    var units:Array=[
        Roles.make_unit("air",0,air_origin,"transport_heli"),
        Roles.make_unit("sea",0,sea_origin,"usv"),
        Roles.make_unit("opponent",1,Vector2i(9,7),"corvette")
    ]
    # Separate air and surface occupancy is an existing gameplay rule.
    # Nine models of each type exercise both independent LOD budgets.
    for i in range(8):
        var cell:=Vector2i(i,4)
        units.append(Roles.make_unit("air_%d"%i,0,cell,"transport_heli"))
        units.append(Roles.make_unit("sea_%d"%i,0,cell,"usv"))
    var initial:Dictionary=Session.start(units,map)
    var untouched:Dictionary=initial.duplicate(true)
    var first:Dictionary=Session.move(initial,"air",destination)
    check(first.get("valid",false) and initial==untouched,"confirmed air move; original state unchanged")
    if not first.get("valid",false):
        quit(1)
        return
    var second:Dictionary=Session.move(first["state"],"sea",destination)
    check(second.get("valid",false),"confirmed surface move beneath aircraft")
    if not second.get("valid",false):
        quit(1)
        return
    var current:Dictionary=second["state"]
    var frozen:Dictionary=current.duplicate(true)
    var scene:Node3D=Terrain.build(current,"air",0)
    check(scene!=null,"mixed public terrain")
    if scene==null:
        quit(1)
        return
    root.add_child(scene)
    var stats:Dictionary=scene.get_meta("render_stats",{}).get("units",{})
    check(stats.get("a06_visible")==9 and stats.get("m08_visible")==9,"both actual unit families rendered")
    check(stats.get("a06_lod8")==8 and stats.get("m08_lod8")==8,"independent bounded LOD budgets")
    var aircraft:=scene.get_node_or_null("Unidad3D_air") as Node3D
    var drone:=scene.get_node_or_null("Unidad3D_sea") as Node3D
    var air_motion:=AirReceipts.ensure(scene,Terrain.CELL)
    var sea_motion:=SeaReceipts.ensure(scene,Terrain.CELL)
    check(aircraft!=null and drone!=null and air_motion!=null and sea_motion!=null,"two public actors and controllers")
    if aircraft==null or drone==null or air_motion==null or sea_motion==null:
        scene.free()
        quit(1)
        return
    check(aircraft.has_meta(Art.FLAG) and Sea.public_model(scene,"sea")==drone,"authored role identities")
    check(aircraft.get_meta("cell")==destination and drone.get_meta("cell")==destination,"same committed cell")
    check(aircraft.get_meta("visual_layer")=="air" and drone.get_meta("visual_layer")=="surface" and aircraft.position.y>drone.position.y+1.0,"distinct vertical layers")
    check(air_motion.get_parent()==scene and sea_motion.get_parent()==scene and air_motion!=sea_motion,"independent scene-owned motion drivers")
    check(AirReceipts.ensure(scene,Terrain.CELL)==air_motion and SeaReceipts.ensure(scene,Terrain.CELL)==sea_motion,"idempotent driver attachment")
    var air_end:Transform3D=aircraft.transform
    var sea_end:Transform3D=drone.transform
    var air_start:Vector3=Terrain.world_at(air_origin)
    air_start.y=air_end.origin.y
    var sea_start:Vector3=Terrain.world_at(sea_origin)
    sea_start.y=sea_end.origin.y
    check(not air_motion.play_move("sea",sea_origin,sea_start,false) and not sea_motion.play_move("air",air_origin,air_start,false),"cross-role playback rejected")
    check(air_motion.play_move("air",air_origin,air_start,false),"public A06 flight starts")
    check(sea_motion.play_move("sea",sea_origin,sea_start,false),"public M08 navigation starts")
    check(aircraft.position.is_equal_approx(air_start) and drone.position.is_equal_approx(sea_start),"both public origins retained")
    var rotor:=aircraft.get_node("Airframe/MainRotor") as Node3D
    var before_rotor:Vector3=rotor.rotation
    air_motion.advance(Air.MOVE_TIME*0.37)
    check(aircraft.position.distance_to(air_start)>0.01 and aircraft.position.distance_to(air_end.origin)>0.01 and not rotor.rotation.is_equal_approx(before_rotor),"actual A06 flight interpolation and rotor")
    check(drone.position.is_equal_approx(sea_start),"air advancement leaves naval actor untouched")
    var air_mid:Transform3D=aircraft.transform
    sea_motion._process(Sea.MOVE_TIME*0.37)
    check(drone.position.distance_to(sea_start)>0.01 and drone.position.distance_to(sea_end.origin)>0.01,"actual M08 interpolation")
    check(drone.get_node("Estela").visible and aircraft.transform.is_equal_approx(air_mid),"naval wake and isolated aircraft")
    var sea_mid:Transform3D=drone.transform
    air_motion.advance(Air.MOVE_TIME)
    check(not air_motion.active() and aircraft.transform.is_equal_approx(air_end),"A06 restores exact committed pose")
    check(drone.transform.is_equal_approx(sea_mid) and drone.get_node("Estela").visible,"A06 stop does not terminate M08")
    sea_motion._process(Sea.MOVE_TIME)
    check(drone.transform.is_equal_approx(sea_end) and not drone.get_node("Estela").visible,"M08 restores exact committed pose")
    check(aircraft.transform.is_equal_approx(air_end) and current==frozen,"mixed visuals never mutate authoritative state")
    scene.free()
    if failures==0:print("PASS A06/M08 MIXED BOARD: shared air and surface cell, independent LOD and simultaneous public motion")
    quit(0 if failures==0 else 1)
