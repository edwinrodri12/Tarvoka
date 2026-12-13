extends RefCounted
## Official A08 art facade. One hero finish, exact existing battle LODs.
## Do not route tactical construction through the expensive hero assembly.
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Stack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const Coated=preload("res://scripts/ui/A08CoatedAirframeReview.gd")
const RELEASE:String="1.11.0"
const FLAG:String="a08_production_version"

static func build(faction:int=-1,detail:int=8)->Node3D:
    if detail<13:return Art.build(faction,detail)
    var actor:=Art.build(faction,13,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
    if not Art.has_model(actor) or not Stack.set_level(actor,6) or not Coated.apply(actor):
        if is_instance_valid(actor):actor.free()
        push_error("A08 production composition rejected")
        return null
    actor.set_meta(FLAG,RELEASE)
    if not valid(actor):
        actor.free()
        push_error("A08 production identity rejected")
        return null
    return actor

static func valid(actor:Node3D)->bool:
    if not Art.has_model(actor):return false
    var lod:int=int(actor.get_meta("a08_lod",0))
    if lod in [6,8]:
        return not actor.has_meta(FLAG) and Coated.clean(actor) and Stack.level(actor)==0
    if lod!=13 or actor.get_meta(FLAG,"")!=RELEASE or Stack.level(actor)!=6:return false
    var proof:=Coated.evidence(actor)
    return proof.get("triangles_added")==1000 and proof.get("mesh_delta")==0 and proof.get("material_delta")==2 and proof.get("texture_delta")==6 and proof.get("decoded_texture_bytes_added")==524296 and proof.get("additional_shared_cache_bytes")==699048

static func evidence(actor:Node3D)->Dictionary:
    if not valid(actor):return {}
    var lod:int=int(actor.get_meta("a08_lod"))
    return {"version":RELEASE,"tier":"hero" if lod==13 else ("android" if lod==8 else "fleet"),"lod":lod,"coating_active":lod==13,"proof":Coated.evidence(actor) if lod==13 else {}}
