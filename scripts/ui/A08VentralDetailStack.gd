extends RefCounted
## Optional inspection stack. Does not modify Art.build, gameplay or Studio.
## All transitions happen synchronously on the same actor. Zero means the
## certified wing predecessor; levels 1/2/3/4/5/6 add plates/grilles/aft rails/skin/dorsal fairings/control satin.
const Wing=preload("res://scripts/ui/A08WingJoinFinishReview.gd")
const Ventral=preload("res://scripts/ui/A08VentralServiceReview.gd")
const Relief=preload("res://scripts/ui/A08VentralReliefReview.gd")
const Aft=preload("res://scripts/ui/A08AftVentralRailsReview.gd")
const VentralSkin=preload("res://scripts/ui/A08VentralSkinDetailReview.gd")
const Dorsal=preload("res://scripts/ui/A08DorsalControlFairingsReview.gd")
const Satin=preload("res://scripts/ui/A08ControlSurfaceSatinReview.gd")
const MAX_LEVEL:int=6

static func level(root:Node3D)->int:
    if not is_instance_valid(root):return -1
    var lod:int=int(root.get_meta("a08_lod",0))
    if lod not in [6,8,13]:return -1
    var flags:Array[bool]=[root.has_meta(Ventral.FLAG),root.has_meta(Relief.FLAG),root.has_meta(Aft.FLAG)]
    var counts:Array[int]=[Ventral.parts(root).size(),Relief.parts(root).size(),Aft.parts(root).size()]
    var budgets:Array[int]=[int(root.get_meta("a08_ventral_triangles",0)),int(root.get_meta("a08_ventral_relief_triangles",0)),int(root.get_meta("a08_aft_rail_triangles",0))]
    var expected_counts:Array[int]=[4,2,2]
    var expected_budgets:Array[int]=[128,256,192]
    var active:int=0
    for i in range(3):
        if flags[i]:
            if i!=active or counts[i]!=expected_counts[i] or budgets[i]!=expected_budgets[i]:return -1
            active+=1
        elif counts[i]!=0 or budgets[i]!=0:return -1
    if root.has_meta(VentralSkin.FLAG):
        if active!=3 or not root.has_meta(VentralSkin.ORIGINAL) or not root.has_meta(VentralSkin.ACTIVE):return -1
        var hull:=root.get_node_or_null("Airframe/Fuselage") as MeshInstance3D
        var original:=root.get_meta(VentralSkin.ORIGINAL) as StandardMaterial3D
        var material:=root.get_meta(VentralSkin.ACTIVE) as StandardMaterial3D
        if hull==null or original==null or material==null or original==material or hull.material_override!=material:return -1
        if original.albedo_texture!=VentralSkin.Neutral._texture(true,false) or original.roughness_texture!=VentralSkin.Neutral._texture(true,true):return -1
        if material.albedo_texture!=VentralSkin.texture(false) or material.roughness_texture!=VentralSkin.texture(true):return -1
        active+=1
    elif root.has_meta(VentralSkin.ORIGINAL) or root.has_meta(VentralSkin.ACTIVE):return -1
    var dorsal_parts:=Dorsal.parts(root)
    var dorsal_budget:int=int(root.get_meta("a08_dorsal_control_triangles",0))
    if root.has_meta(Dorsal.FLAG):
        if active!=4 or dorsal_parts.size()!=4 or dorsal_budget!=Dorsal.TRIANGLES:return -1
        var shoulder:=root.get_node_or_null("Airframe/Wing_-1/DorsalShoulder/ReviewShoulderService") as MeshInstance3D
        if shoulder==null:return -1
        for part in dorsal_parts:
            if part.mesh==null or part.mesh.get_faces().size()!=144 or part.material_override!=shoulder.material_override:return -1
        active+=1
    elif not dorsal_parts.is_empty() or dorsal_budget!=0:return -1
    if root.has_meta(Satin.FLAG):
        if active!=5 or not root.has_meta(Satin.ORIGINAL) or not root.has_meta(Satin.ACTIVE):return -1
        var shells:=Satin.parts(root)
        var saved:Variant=root.get_meta(Satin.ORIGINAL)
        var mat:=root.get_meta(Satin.ACTIVE) as StandardMaterial3D
        if shells.size()!=2 or not saved is Array or saved.size()!=2 or mat==null:return -1
        if mat.albedo_texture!=Satin.texture(false) or mat.roughness_texture!=Satin.texture(true) or mat.uv1_triplanar or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return -1
        for i in range(2):
            if not saved[i] is Dictionary or not saved[i].get("mesh") is Mesh or not saved[i].get("material") is StandardMaterial3D:return -1
            if shells[i].material_override!=mat or shells[i].mesh!=Satin._mapped(saved[i]["mesh"]) or mat==saved[i]["material"]:return -1
            if shells[i].mesh.get_faces()!=saved[i]["mesh"].get_faces():return -1
        active+=1
    elif root.has_meta(Satin.ORIGINAL) or root.has_meta(Satin.ACTIVE):return -1
    if active>0 and (lod!=13 or not root.has_meta(Wing.FLAG)):return -1
    return active

static func _add(root:Node3D,index:int)->bool:
    match index:
        1:return Ventral.apply(root)
        2:return Relief.apply(root)
        3:return Aft.apply(root)
        4:return VentralSkin.apply(root)
        5:return Dorsal.apply(root)
        6:return Satin.apply(root)
    return false

static func _drop(root:Node3D,index:int)->bool:
    match index:
        1:return Ventral.remove(root)
        2:return Relief.remove(root)
        3:return Aft.remove(root)
        4:return VentralSkin.remove(root)
        5:return Dorsal.remove(root)
        6:return Satin.remove(root)
    return false

static func set_level(root:Node3D,target:int)->bool:
    if target<0 or target>MAX_LEVEL:return false
    var start:int=level(root)
    if start<0:return false
    if target>0 and (int(root.get_meta("a08_lod",0))!=13 or not root.has_meta(Wing.FLAG)):return false
    if start==target:return true
    if target>start:
        var added:int=start
        for index in range(start+1,target+1):
            if not _add(root,index):
                # A failed layer is atomic itself. Undo only this call's
                # additions, never a previously active layer.
                for undo in range(added,start,-1):
                    if not _drop(root,undo):
                        push_error("A08 ventral stack rollback failed")
                        return false
                if level(root)!=start:push_error("A08 ventral stack rollback state mismatch")
                return false
            added=index
    else:
        # Preflight above rejects incomplete topology and dependency flags.
        # Remove in dependency order. No asynchronous actions occur here.
        for index in range(start,target,-1):
            if not _drop(root,index):
                push_error("A08 ventral stack dependency removal failed")
                return false
    return level(root)==target
