"""Adapt the exact canonical M03 tactical SceneTree QA to an isolated Android scene.

All existing game/renderer assertions are retained. Only the runner entry,
frame output path, event-loop access and independent receipt are changed.
No canonical test, production source or project configuration is overwritten here.
"""
from pathlib import Path
import sys
from verify_m03_android_tactical import canonical_revision

src=Path("tests/test_m03_tactical_v1.gd")
text=src.read_text()
def replace(old,new):
    global text
    assert text.count(old)==1, old
    text=text.replace(old,new)

replace("extends SceneTree","extends Node")
replace("var failures:int=0","var failures:int=0\nvar frames:Dictionary={}\nvar observations:Dictionary={}\nconst OUT:=\"user://m03-tactical-qa/\"")
replace("func _initialize()->void:","func _ready()->void:")
# Preserve the canonical SceneTree semantics in an Android Node runner.
text=text.replace("root.add_child(","get_tree().root.add_child(")
text=text.replace("await process_frame","await get_tree().process_frame")
text=text.replace("quit(1)","get_tree().quit(1)")
replace('var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-battle")','var folder:String=ProjectSettings.globalize_path(OUT)')
replace('check(DirAccess.make_dir_recursive_absolute(folder)==OK,"battle capture directory")','check(DirAccess.dir_exists_absolute(folder),"battle capture directory exists")')
replace('        check(image.save_png(folder+"/"+label+".png")==OK,"archive battle framebuffer "+label)','''        var path:String=folder+"/"+label+".png"
        check(image.save_png(path)==OK,"archive battle framebuffer "+label)
        frames[label+".png"]=FileAccess.get_sha256(path)
        var colors:Dictionary={}
        for y in range(0,650,8):
            for x in range(0,900,8):
                var pixel:Color=image.get_pixel(x,y)
                check(pixel.a>0.99,"opaque actual Android tactical frame")
                colors[pixel.to_rgba32()]=true
        check(colors.size()>16,"actual Android tactical scene variety")
        observations[label+"_sampled_colors"]=colors.size()''')
replace("func _run()->void:\n    var map:Array=sea()","""func _run()->void:
    check(OS.get_name()=="Android" and OS.has_feature("android"),"actual Android runtime")
    var directory:String=ProjectSettings.globalize_path(OUT)
    var directory_error:Error=OK
    if not DirAccess.dir_exists_absolute(directory):
        directory_error=DirAccess.make_dir_recursive_absolute(directory)
    print("M03_ANDROID_TACTICAL_DIRECTORY "+directory+" error="+str(directory_error)+" exists="+str(DirAccess.dir_exists_absolute(directory)))
    check(DirAccess.dir_exists_absolute(directory),"private battle output directory created")
    if failures!=0:
        get_tree().quit(1)
        return
    var map:Array=sea()""")
replace('    check(read_model(scene,"dead")==null,"dead model not exposed")','''    observations["fleet_m03_visible"]=stats.get("m03_visible")
    observations["fleet_m03_lod8"]=stats.get("m03_lod8")
    observations["dead_omitted"]=read_model(scene,"dead")==null
    check(read_model(scene,"dead")==null,"dead model not exposed")''')
replace('    check(hulls.size()==1,"shared immutable hull across tactical LODs")','''    observations["shared_hull_count"]=hulls.size()
    check(hulls.size()==1,"shared immutable hull across tactical LODs")''')
replace('    for viewer in [0,1]:','''    observations["fleet_read_only"]=state==before
    var fog_rows:Array=[]
    for viewer in [0,1]:''')
replace('            check(fog==frozen,"fog state unchanged")','''            check(fog==frozen,"fog state unchanged")
            fog_rows.append({"viewer":viewer,"visible":fog_stats.get("m03_visible"),"lod8":fog_stats.get("m03_lod8"),"hidden_omitted":read_model(fog_scene,"hidden")==null,"read_only":fog==frozen})''')
replace('    var attacker:Dictionary=Roles.make_unit','''    observations["fog"]=fog_rows
    var attacker:Dictionary=Roles.make_unit''')
replace('    check(moved.get("valid",false),"actual water order accepted")','''    check(moved.get("valid",false),"actual water order accepted")
    observations["water_move_valid"]=moved.get("valid",false)''')
replace('        check(hit.get("valid",false),"actual corvette attack accepted")','''        check(hit.get("valid",false),"actual corvette attack accepted")
        observations["combat_valid"]=hit.get("valid",false)''')
replace('                check(current==snapshot,"postcombat renderer read-only")','''                check(current==snapshot,"postcombat renderer read-only")
                observations["combat_read_only"]=current==snapshot
                var result_units:Array=[]
                for u in current["units"]:
                    var pos:Vector2i=u["pos"]
                    result_units.append({"id":str(u["id"]),"hp":int(u["hp"]),"cell":[pos.x,pos.y]})
                observations["combat_units"]=result_units''')
replace('    quit(0 if failures==0 else 1)','''    check(frames.size()==2 and observations.get("fog",[]).size()==2,"complete tactical evidence")
    var report:Dictionary={"schema":1,"revision":"CANONICAL_REVISION","runtime_os":OS.get_name(),"android_feature":OS.has_feature("android"),"physical_phone":false,"scope":"canonical tactical assertions; programmatic Session orders, actual Android BattleTerrain3D renderer; no UI touch claim","canonical_test_sha256":"CANONICAL_SHA","frames":frames,"observations":observations,"failures":failures}
    var receipt:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(receipt!=null,"receipt")
    if receipt!=null:
        receipt.store_string(JSON.stringify(report,"  "))
        receipt.flush()
        check(receipt.get_error()==OK,"receipt write")
        receipt.close()
    print("M03_ANDROID_TACTICAL_PASS" if failures==0 else "M03_ANDROID_TACTICAL_FAIL")
    get_tree().quit(0 if failures==0 else 1)''')
import hashlib
text=text.replace("CANONICAL_SHA",hashlib.sha256(src.read_bytes()).hexdigest())
text=text.replace("CANONICAL_REVISION",canonical_revision(src))
assert 'extends Node' in text and 'res://build/qa/m03-battle' not in text
assert 'check(profile["hp"]==12' in text and 'check(state==before' in text
out=Path(sys.argv[1])
out.mkdir(parents=True,exist_ok=True)
(out/"runner.gd").write_text(text)
(out/"runner.tscn").write_text('''[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://qa_android_m03_tactical/runner.gd" id="1"]

[node name="M03AndroidTacticalQA" type="Node"]
script = ExtResource("1")
''')
