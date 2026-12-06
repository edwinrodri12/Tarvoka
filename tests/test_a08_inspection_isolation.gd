extends SceneTree

# Compare inspection meshes against the exact integrated V1.8 source.
# Visible-only hash detects unintended changes before critical damage.
# Critical-stage hash excludes only the three explicit new heat marks.
const Candidate=preload("res://scripts/ui/A08BomberV1.gd")
const BASELINE="res://tests/_a08_v18_inspection_baseline.gd"
const MARKS:Array[String]=["Nacelle_-1/CriticalAftHeat","Nacelle_1/CriticalVentralChar","Wing_-1/CriticalLeftChar"]
const MARK_NAMES:Array[String]=["CriticalAftHeat","CriticalVentralChar","CriticalLeftChar"]
var failures:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 parity: "+label)

func fingerprint(node:Node3D, omit_marks:bool=false) -> PackedByteArray:
    var parts:Array=[str(node.name),node.transform,node.visible]
    if node is MeshInstance3D:
        var part:=node as MeshInstance3D
        var mat:=part.material_override as StandardMaterial3D
        if mat==null or part.mesh==null:
            check(false,"missing mesh/material "+str(node.name))
        else:
            var surfaces:Array=[]
            var count:int=part.mesh.get_surface_count()
            check(count>0,"empty surface inventory "+str(node.name))
            for i in range(count):
                var arrays:Array=part.mesh.surface_get_arrays(i)
                check(arrays.size()==Mesh.ARRAY_MAX,"surface array size "+str(node.name))
                if arrays.size()==Mesh.ARRAY_MAX:
                    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
                    check(vertices.size()>=3 and normals.size()==vertices.size(),"real mesh vertices/normals "+str(node.name))
                surfaces.append(arrays)
            parts.append(surfaces)
            parts.append([mat.albedo_color,mat.roughness,mat.metallic,mat.transparency,
                mat.emission_enabled,mat.emission,mat.emission_energy_multiplier,
                mat.shading_mode,mat.cull_mode])
    for child in node.get_children():
        if child is Node3D and child.visible and not (omit_marks and str(child.name) in MARK_NAMES):
            parts.append(fingerprint(child,omit_marks))
    var context:=HashingContext.new()
    if context.start(HashingContext.HASH_SHA256)!=OK or context.update(var_to_bytes(parts))!=OK:
        check(false,"cannot hash "+str(node.name))
        return PackedByteArray()
    return context.finish()

func _run() -> void:
    var baseline:Script=load(BASELINE)
    if baseline==null or not baseline.can_instantiate():
        push_error("Missing exact V1.8 baseline")
        quit(1)
        return
    var comparisons:int=0
    var mark_checks:int=0
    var isolation_checks:int=0
    for faction in range(-1,8):
        var old:Node3D=baseline.build(faction,13)
        # Keep the historical V1.9.1 damage contract exact: later optional
        # inspection geometry/materials are covered by test_a08_bomber_v1.
        var current:Node3D=Candidate.build(faction,13,false)
        var independent:Node3D=Candidate.build(faction,13)
        check(not current.has_meta("a08_inspection_finish_v110") and independent.has_meta("a08_inspection_finish_v110"),"explicit historical and production finishes")
        var prefix:String="faction %d LOD13 "%faction
        var independent_hash:PackedByteArray=fingerprint(independent)
        var body:=current.get_node("Airframe") as Node3D
        var heat_nodes:Array[MeshInstance3D]=[]
        for path in MARKS:
            var part:=body.get_node_or_null(path) as MeshInstance3D
            check(part!=null,prefix+"required mark "+path)
            if part!=null:
                var material:=part.material_override as StandardMaterial3D
                check(part.mesh!=null and material!=null and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and material.albedo_color.a>=0.999,prefix+"opaque physical mark "+path)
                heat_nodes.append(part)
        if heat_nodes.size()!=3:
            old.free()
            current.free()
            independent.free()
            quit(1)
            return
        check(Candidate.batch_tactical(current)==0 and baseline.batch_tactical(old)==0,prefix+"inspection never batches")
        var intact:PackedByteArray=fingerprint(current)
        check(intact==fingerprint(old),prefix+"unchanged intact geometry")
        comparisons+=1
        # Negative control: the visible-only hash must detect an extra mark.
        heat_nodes[0].visible=true
        check(fingerprint(current)!=intact,prefix+"negative control detects new surface")
        heat_nodes[0].visible=false
        check(fingerprint(current)==intact,prefix+"negative control restored")
        for action in [["idle",0.35,1],["idle",0.35,2],["move",0.25,0],
                ["attack",0.5,0],["impact",0.3,1],["idle",0.35,3],
                ["idle",0.35,4],["destroy",1.0,4],["idle",0.0,0]]:
            check(baseline.pose(old,action[0],action[1],action[2]) and Candidate.pose(current,action[0],action[1],action[2]),prefix+"pose valid")
            var critical:bool=int(action[2])>=3
            for part in heat_nodes:
                check(part.visible==critical,prefix+"mark threshold "+str(part.name)+" "+str(action))
                mark_checks+=1
            check(fingerprint(old)==fingerprint(current,critical),prefix+"unchanged existing geometry "+str(action))
            if critical:
                check(fingerprint(current)!=fingerprint(old),prefix+"new damage surfaces present")
            comparisons+=1
        check(fingerprint(current)==intact,prefix+"exact intact restoration")
        check(baseline.pose(old,"idle",0.35,3) and Candidate.pose(current,"idle",0.35,3),prefix+"critical repaint setup")
        var heat_colors:Array[Color]=[]
        for part in heat_nodes:
            heat_colors.append((part.material_override as StandardMaterial3D).albedo_color)
        var next_faction:int=(faction+2)%8
        check(baseline.repaint(old,next_faction) and Candidate.repaint(current,next_faction),prefix+"critical repaint")
        check(fingerprint(old)==fingerprint(current,true),prefix+"existing materials match after repaint")
        comparisons+=1
        for i in range(heat_nodes.size()):
            check((heat_nodes[i].material_override as StandardMaterial3D).albedo_color==heat_colors[i],prefix+"char color not repainted")
            mark_checks+=1
        check(fingerprint(independent)==independent_hash,prefix+"other instance unaffected")
        isolation_checks+=1
        check(baseline.pose(old,"idle",0.0,0) and Candidate.pose(current,"idle",0.0,0),prefix+"restore repainted model")
        check(fingerprint(old)==fingerprint(current),prefix+"repainted intact identical")
        comparisons+=1
        old.free()
        current.free()
        independent.free()
        await process_frame
    check(comparisons==108 and mark_checks==270 and isolation_checks==9,"complete inspection inventory")
    if failures==0:
        print("PASS A08 INSPECTION ISOLATION: 108 paired comparisons, 270 mark checks, 9 independent instances")
    quit(0 if failures==0 else 1)
