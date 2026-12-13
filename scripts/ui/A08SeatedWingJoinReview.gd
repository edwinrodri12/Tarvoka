extends RefCounted
## Optional LOD13 only. Three replaceable closed service fittings per wing,
## seated on actual native loft faces. No changes to the approved silhouette,
## existing vertices, tactical geometry, faction paint or action state.
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const Neutral=preload("res://scripts/ui/A08NeutralPanelFinishReview.gd")
const FLAG:String="a08_seated_wing_join_review"
const TRIANGLE_BUDGET:int=168

static func apply(root:Node3D)->bool:
    if not is_instance_valid(root) or root.get_meta("a08_lod",0)!=13 or not root.has_meta(Neutral.FLAG) or root.has_meta(FLAG):
        return false
    var plan:Array[Dictionary]=[]
    var total:int=0
    for side in [-1,1]:
        var s:float=float(side)
        var prefix:String="Airframe/Wing_%d/"%side
        var specs:Array[Dictionary]=[
            {"support":"LeadingEdgeArmor","label":"ReviewLeadingJoint","center":Vector2(s*0.51,-0.40),"size":Vector2(0.12,0.08),"metal":true},
            {"support":"DorsalShoulder","label":"ReviewShoulderService","center":Vector2(s*0.53,0.44),"size":Vector2(0.10,0.22),"metal":false},
            {"support":"OuterWing","label":"ReviewOuterService","center":Vector2(s*1.49,0.56),"size":Vector2(0.14,0.19),"metal":false}]
        for spec in specs:
            var support:=root.get_node_or_null(prefix+str(spec["support"])) as MeshInstance3D
            if support==null or support.mesh==null or not support.transform.is_equal_approx(Transform3D.IDENTITY) or support.has_node(NodePath(str(spec["label"]))):
                return false
            # Existing bounded cache includes exact supporting faces and transform.
            var mesh:=Finish._structural_panel_mesh(support,spec["center"],spec["size"],1.0)
            if mesh==null or mesh.get_faces().size()!=84:
                return false
            total+=28
            plan.append({"support":support,"mesh":mesh,"label":spec["label"],"metal":spec["metal"]})
    if total!=TRIANGLE_BUDGET:
        return false
    var steel:=StandardMaterial3D.new()
    steel.albedo_color=Color("#75848c")
    steel.metallic=0.55
    steel.roughness=0.53
    var cover:=StandardMaterial3D.new()
    cover.albedo_color=Color("#465660")
    cover.metallic=0.38
    cover.roughness=0.65
    # All preflight completed. Child attachment inherits exact support
    # visibility; the destroyed right outer wing cannot leave floating parts.
    for spec in plan:
        var support:MeshInstance3D=spec["support"]
        var detail:=MeshInstance3D.new()
        detail.name=str(spec["label"])
        detail.mesh=spec["mesh"]
        detail.material_override=steel if bool(spec["metal"]) else cover
        detail.set_meta("a08_wing_join_support",str(support.name))
        support.add_child(detail)
    root.set_meta(FLAG,true)
    root.set_meta("a08_wing_join_triangles",total)
    return true
