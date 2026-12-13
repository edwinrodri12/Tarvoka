extends RefCounted
class_name TarvokaInfantryGuardToeCapReview

# Molded toe replaces the existing bulbous sphere, preserving its node,
# material and transform. The physical sole stays unchanged.
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Upper=preload("res://scripts/ui/InfantryGuardBootUpperReview.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const FLAG:String="tarvoka_guard_toe_cap_review"
const BANK:String=FLAG+"_bank"
const PIECES:Array[String]=["V2_PunteraProtegida_-1","V2_PunteraProtegida_1"]

static func _eligible(actor:Node3D)->bool:
    return is_instance_valid(actor) and not actor.is_queued_for_deletion() and str(actor.get_meta("tarvoka_infantry_role",""))=="line" and int(actor.get_meta("tarvoka_infantry_lod",0))==8 and actor.get_meta(Boot.FLAG,false)==true

static func _front(mesh:Mesh,t:Transform3D,y:float,x:float=0.0)->float:
    var faces:PackedVector3Array=mesh.get_faces()
    if faces.size()<24 or faces.size()%3!=0:return INF
    var p:=Vector2(x,y)
    var front:float=INF
    for i in range(0,faces.size(),3):
        var va:Vector3=t*faces[i]
        var vb:Vector3=t*faces[i+1]
        var vc:Vector3=t*faces[i+2]
        var a:=Vector2(va.x,va.y)
        var b:=Vector2(vb.x,vb.y)
        var c:=Vector2(vc.x,vc.y)
        var den:float=(b-a).cross(c-a)
        if absf(den)<1e-10:continue
        var u:float=(p-a).cross(c-a)/den
        var v:float=(b-a).cross(p-a)/den
        if u>=-.00001 and v>=-.00001 and u+v<=1.00001:
            front=minf(front,va.z+u*(vb.z-va.z)+v*(vc.z-va.z))
    return front

static func _fit(actor:Node3D,part:MeshInstance3D,old:Mesh,original:Transform3D)->Dictionary:
    if old==null or not old is SphereMesh or not is_instance_valid(part):return {}
    var side:int=-1 if str(part.name).ends_with("_-1") else 1
    var sole:MeshInstance3D=actor.find_child("V2_Suela_%d"%side,true,false) as MeshInstance3D
    var upper:MeshInstance3D=actor.find_child("V2_BotaMoldeada_%d"%side,true,false) as MeshInstance3D
    var parent:Node3D=part.get_parent() as Node3D
    if not is_instance_valid(sole) or not is_instance_valid(upper) or not sole.visible or not upper.visible or not Head._opaque(sole,parent) or not Head._opaque(upper,parent):return {}
    var canonical:Dictionary=Upper.canonical(actor,upper)
    if canonical.is_empty():return {}
    var sole_box:AABB=sole.transform*sole.mesh.get_aabb()
    var old_box:AABB=original*old.get_aabb()
    var upper_box:AABB=upper.transform*upper.mesh.get_aabb()
    if not sole_box.size.is_finite() or not old_box.size.is_finite() or not upper_box.size.is_finite():return {}
    var floor_y:float=sole_box.end.y-.008
    var sample_y:float=sole_box.end.y+.042
    var original_front:float=_front(canonical["mesh"],canonical["transform"],sample_y)
    var live_front:float=_front(upper.mesh,upper.transform,sample_y)
    if not is_finite(original_front) or not is_finite(live_front):return {}
    var front_z:float=sole_box.position.z+.008
    var back_z:float=original_front+.045
    var width:float=minf(old_box.size.x*.5,sole_box.size.x*.46)
    var overhang:float=sole_box.position.z-old_box.position.z
    if overhang<.02 or back_z-front_z<.055 or back_z-front_z>.16 or width<.08 or back_z-live_front<.025:return {}
    return {"sole_id":sole.get_instance_id(),"upper_id":upper.get_instance_id(),"sole_box":sole_box,"upper_transform":upper.transform,"original_front":original_front,"front":front_z,"back":back_z,"floor":floor_y,"width":width,"old_overhang":overhang,"clearance":front_z-sole_box.position.z,"sole_overlap":sole_box.end.y-floor_y}

static func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,n:Vector3,inv:Transform3D)->void:
    st.add_vertex(inv*a)
    if (b-a).cross(c-a).dot(n)>0.0:
        st.add_vertex(inv*c)
        st.add_vertex(inv*b)
    else:
        st.add_vertex(inv*b)
        st.add_vertex(inv*c)

static func molded(fit:Dictionary,original:Transform3D)->ArrayMesh:
    var floor_y:float=fit["floor"]
    var width:float=fit["width"]
    var rows:Array[PackedVector3Array]=[]
    var centers:Array[Vector3]=[]
    # Raise the central vamp and taper the buried rear ring. The previous
    # rear-peaked profile exposed two high side lobes around the boot upper.
    # Retain the 5x16 ring topology, floor, width and maximum height .108.
    for spec in [[0.0,.72,.080],[.16,.94,.098],[.42,1.0,.108],[.73,.97,.105],[1.0,.82,.096]]:
        var z:float=lerpf(fit["front"],fit["back"],spec[0])
        var half_y:float=spec[2]*.5
        var center:=Vector3(0,floor_y+half_y,z)
        centers.append(center)
        var row:=PackedVector3Array()
        for i in range(16):
            var angle:float=TAU*float(i)/16.0
            var cx:float=cos(angle)
            var sy:float=sin(angle)
            row.append(center+Vector3(signf(cx)*pow(absf(cx),.56)*width*float(spec[1]),signf(sy)*pow(absf(sy),.56)*half_y,0))
        rows.append(row)
    var inv:Transform3D=original.affine_inverse()
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(0)
    for row in range(4):
        for i in range(16):
            var j:int=(i+1)%16
            var radial:Vector3=rows[row][i]+rows[row][j]-centers[row]*2.0
            _triangle(st,rows[row][i],rows[row][j],rows[row+1][i],radial,inv)
            _triangle(st,rows[row][j],rows[row+1][j],rows[row+1][i],radial,inv)
    st.set_smooth_group(-1)
    for i in range(16):
        var j:int=(i+1)%16
        _triangle(st,centers[0],rows[0][i],rows[0][j],Vector3.FORWARD,inv)
        _triangle(st,centers[4],rows[4][i],rows[4][j],Vector3.BACK,inv)
    st.generate_normals()
    var candidate:ArrayMesh=st.commit()
    if candidate==null or not Upper._closed(candidate):return null
    var box:AABB=original*candidate.get_aabb()
    if absf(box.position.y-floor_y)>1e-5 or absf(box.position.z-fit["front"])>1e-5 or absf(box.end.z-fit["back"])>1e-5:return null
    if box.position.z<fit["sole_box"].position.z or box.position.y<fit["sole_box"].position.y or box.size.x>fit["sole_box"].size.x:return null
    return candidate

static func _valid(actor:Node3D,part:MeshInstance3D,row:Dictionary,active:bool)->bool:
    if not is_instance_valid(part) or not part.visible or not Head._opaque(part,part.get_parent() as Node3D):return false
    var old:Mesh=row.get("mesh") as Mesh
    var next:ArrayMesh=row.get("next") as ArrayMesh
    var t:Variant=row.get("transform")
    if old==null or next==null or not t is Transform3D or not Upper._closed(next):return false
    if part.get_instance_id()!=row.get("id") or part.get_parent().get_instance_id()!=row.get("parent") or part.transform!=t or part.material_override!=row.get("material") or part.mesh!=(next if active else old):return false
    var fit:Dictionary=_fit(actor,part,old,t)
    if fit.is_empty() or fit!=row.get("fit"):return false
    var box:AABB=t*next.get_aabb()
    return absf(box.position.y-fit["floor"])<1e-5 and absf(box.position.z-fit["front"])<1e-5 and absf(box.end.z-fit["back"])<1e-5 and box.size.x<=fit["sole_box"].size.x

static func canonical(actor:Node3D,part:MeshInstance3D)->Dictionary:
    if not is_instance_valid(part):return {}
    var actual:Dictionary={"id":part.get_instance_id(),"mesh":part.mesh,"material":part.material_override,"transform":part.transform,"visible":part.visible}
    if str(part.name) not in PIECES or not actor.has_meta(FLAG):return actual
    if not _eligible(actor) or actor.get_meta(FLAG)!=true:return {}
    var bank:Variant=actor.get_meta(BANK,{})
    if not bank is Dictionary or not bank.get("rows") is Array or bank["rows"].size()!=2:return {}
    var row:Variant=bank["rows"][PIECES.find(str(part.name))]
    if not row is Dictionary or not _valid(actor,part,row,true):return {}
    return {"id":row["id"],"mesh":row["mesh"],"material":row["material"],"transform":row["transform"],"visible":true}

static func select(actor:Node3D,enabled:bool)->bool:
    if not _eligible(actor):return false
    var active:bool=actor.has_meta(FLAG)
    if active and actor.get_meta(FLAG)!=true:return false
    var bank:Dictionary={}
    if actor.has_meta(BANK):
        var stored:Variant=actor.get_meta(BANK)
        if not stored is Dictionary:return false
        bank=stored
    elif active:return false
    else:
        if not enabled:return true
        var rows:Array[Dictionary]=[]
        for label in PIECES:
            var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            if not is_instance_valid(part) or not part.visible or not Head._opaque(part,part.get_parent() as Node3D):return false
            var fit:Dictionary=_fit(actor,part,part.mesh,part.transform)
            if fit.is_empty():return false
            var next:ArrayMesh=molded(fit,part.transform)
            if next==null:return false
            rows.append({"id":part.get_instance_id(),"parent":part.get_parent().get_instance_id(),"mesh":part.mesh,"next":next,"material":part.material_override,"transform":part.transform,"fit":fit})
        bank={"rows":rows}
    var saved:Variant=bank.get("rows")
    if not saved is Array or saved.size()!=2:return false
    var parts:Array[MeshInstance3D]=[]
    for i in range(PIECES.size()):
        var part:MeshInstance3D=actor.find_child(PIECES[i],true,false) as MeshInstance3D
        if not saved[i] is Dictionary or not _valid(actor,part,saved[i],active):return false
        parts.append(part)
    if active==enabled:return true
    for i in range(parts.size()):parts[i].mesh=saved[i]["next"] if enabled else saved[i]["mesh"]
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:actor.remove_meta(FLAG)
    return true
