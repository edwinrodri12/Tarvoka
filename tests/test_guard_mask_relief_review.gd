extends "res://tests/test_guard_continuous_mask_review.gd"
const Relief=preload("res://scripts/ui/InfantryGuardMaskReliefReview.gd")
const RELIEF_OUT:String="res://build/qa/guard-mask-relief-review"

func _texture_proof(mat:StandardMaterial3D)->Dictionary:
    if not mat.normal_enabled or mat.albedo_texture==null or mat.roughness_texture==null or mat.normal_texture==null:return {}
    var bytes:int=0
    var images:Array[Image]=[]
    for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
        var im:Image=tex.get_image()
        if im==null or im.get_size()!=Relief.TEX_SIZE or not im.has_mipmaps():return {}
        bytes+=im.get_data().size()
        images.append(im)
    var dark:int=0
    var relief:int=0
    var rough:int=0
    for y in range(Relief.TEX_SIZE.y):
        for x in range(Relief.TEX_SIZE.x):
            var a:Color=images[0].get_pixel(x,y)
            var n:Color=images[2].get_pixel(x,y)
            if a.r<.8:dark+=1
            if absf(n.r-.5)>.025 or absf(n.g-.5)>.025:relief+=1
            if images[1].get_pixel(x,y).r>images[1].get_pixel(Relief.TEX_SIZE.x-1,y).r+.01:rough+=1
            if x>95 and (a.r<.999 or absf(n.r-.5)>.005 or absf(n.g-.5)>.005):return {}
    if dark<30 or relief<30 or rough<30 or bytes>110000:return {}
    return {"bytes":bytes,"dark_texels":dark,"relief_texels":relief,"roughness_texels":rough,"textures":3}

func _relief_capture(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing real relief frame")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(RELIEF_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

# Frozen prior two-channel finish, using identical shader and UV layout.
func _prior_height(uv:Vector2)->float:
    var p:=Vector2((uv.x-.08)/.60,(uv.y-.08)/.84)
    if p.x<0.0 or p.x>1.0 or p.y<0.0 or p.y>1.0:return 0.0
    return -.018*Relief._slot(p)

func _prior_coat(source:StandardMaterial3D)->StandardMaterial3D:
    var a:=Image.create(Relief.TEX_SIZE.x,Relief.TEX_SIZE.y,false,Image.FORMAT_RGB8)
    var r:=Image.create(Relief.TEX_SIZE.x,Relief.TEX_SIZE.y,false,Image.FORMAT_RGB8)
    var n:=Image.create(Relief.TEX_SIZE.x,Relief.TEX_SIZE.y,false,Image.FORMAT_RGB8)
    var step:=Vector2(1.0/float(Relief.TEX_SIZE.x),1.0/float(Relief.TEX_SIZE.y))
    for y in range(Relief.TEX_SIZE.y):
        for x in range(Relief.TEX_SIZE.x):
            var uv:=Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y)
            var depth:float=clampf(-_prior_height(uv)/.018,0.0,1.0)
            var tone:float=lerpf(1.0,.42,depth)
            var gloss:float=lerpf(source.roughness,minf(1.0,source.roughness+.12),depth)
            var dx:float=(_prior_height(uv+Vector2(step.x,0))-_prior_height(uv-Vector2(step.x,0)))/(2.0*step.x)
            var dy:float=(_prior_height(uv+Vector2(0,step.y))-_prior_height(uv-Vector2(0,step.y)))/(2.0*step.y)
            var v:=Vector3(-dx*.45,-dy*.45,1.0).normalized()
            a.set_pixel(x,y,Color(tone,tone,tone,1))
            r.set_pixel(x,y,Color(gloss,gloss,gloss,1))
            n.set_pixel(x,y,Color(v.x*.5+.5,v.y*.5+.5,v.z*.5+.5,1))
    if a.generate_mipmaps()!=OK or r.generate_mipmaps()!=OK or n.generate_mipmaps(true)!=OK:return null
    var mat:StandardMaterial3D=source.duplicate() as StandardMaterial3D
    mat.albedo_texture=ImageTexture.create_from_image(a)
    mat.roughness=1.0
    mat.roughness_texture=ImageTexture.create_from_image(r)
    mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    mat.normal_enabled=true
    mat.normal_scale=1.0
    mat.normal_texture=ImageTexture.create_from_image(n)
    return mat

func _manufacturing_proof()->void:
    var slot_exact:bool=true
    var outside_exact:bool=true
    var changed:int=0
    var symmetry:bool=true
    for y in range(Relief.TEX_SIZE.y):
        for x in range(Relief.TEX_SIZE.x):
            var uv:=Vector2((float(x)+.5)/Relief.TEX_SIZE.x,(float(y)+.5)/Relief.TEX_SIZE.y)
            var p:=Vector2((uv.x-.08)/.60,(uv.y-.08)/.84)
            var old:float=_prior_height(uv)
            var next:float=Relief._height(uv)
            if absf(old-next)>1e-8:changed+=1
            if p.x<0.0 or p.x>1.0 or p.y<0.0 or p.y>1.0:outside_exact=outside_exact and old==next
            if Relief._slot(p)>.99:slot_exact=slot_exact and old==next
            if p.x>=0.0 and p.x<=1.0 and p.y>=0.0 and p.y<=1.0:
                var mirrored:=Vector2(.08+.60*(1.0-p.x),uv.y)
                symmetry=symmetry and absf(next-Relief._height(mirrored))<.000001
            check(next>=-.018 and next<=0.0,"bounded detail depth")
    check(changed>=40 and outside_exact and slot_exact and symmetry,"local symmetric detail; existing slots and non-front atlas preserved")
    print("GUARD MANUFACTURED PANEL changed_height_texels=",changed)

# Frozen pre-optimization sampler: all mip levels must remain byte-identical.
func _reference_maps(roughness:float)->Array[Image]:
    var a:=Image.create(Relief.TEX_SIZE.x,Relief.TEX_SIZE.y,false,Image.FORMAT_RGB8)
    var r:=Image.create(Relief.TEX_SIZE.x,Relief.TEX_SIZE.y,false,Image.FORMAT_RGB8)
    var n:=Image.create(Relief.TEX_SIZE.x,Relief.TEX_SIZE.y,false,Image.FORMAT_RGB8)
    var step:=Vector2(1.0/float(Relief.TEX_SIZE.x),1.0/float(Relief.TEX_SIZE.y))
    for y in range(Relief.TEX_SIZE.y):
        for x in range(Relief.TEX_SIZE.x):
            var uv:=Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y)
            var depth:float=clampf(-Relief._height(uv)/.018,0.0,1.0)
            var tone:float=lerpf(1.0,.42,depth)
            var gloss:float=lerpf(roughness,minf(1.0,roughness+.12),depth)
            var dx:float=(Relief._height(uv+Vector2(step.x,0))-Relief._height(uv-Vector2(step.x,0)))/(2.0*step.x)
            var dy:float=(Relief._height(uv+Vector2(0,step.y))-Relief._height(uv-Vector2(0,step.y)))/(2.0*step.y)
            var v:=Vector3(-dx*.45,-dy*.45,1.0).normalized()
            a.set_pixel(x,y,Color(tone,tone,tone,1))
            r.set_pixel(x,y,Color(gloss,gloss,gloss,1))
            n.set_pixel(x,y,Color(v.x*.5+.5,v.y*.5+.5,v.z*.5+.5,1))
    check(a.generate_mipmaps()==OK and r.generate_mipmaps()==OK and n.generate_mipmaps(true)==OK,"reference mipmaps")
    return [a,r,n]

func _height_grid_proof()->void:
    var stride:int=Relief.TEX_SIZE.x+2
    var step:=Vector2(1.0/float(Relief.TEX_SIZE.x),1.0/float(Relief.TEX_SIZE.y))
    var grid:PackedFloat64Array=Relief._height_grid(step)
    check(grid.size()==stride*(Relief.TEX_SIZE.y+2),"bounded height grid")
    var exact:bool=true
    for y in range(Relief.TEX_SIZE.y):
        for x in range(Relief.TEX_SIZE.x):
            var i:int=(y+1)*stride+x+1
            var uv:=Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y)
            exact=exact and grid[i]==Relief._height(uv) and grid[i+1]==Relief._height(uv+Vector2(step.x,0)) and grid[i-1]==Relief._height(uv-Vector2(step.x,0)) and grid[i+stride]==Relief._height(uv+Vector2(0,step.y)) and grid[i-stride]==Relief._height(uv-Vector2(0,step.y))
    check(exact,"every centre and neighbour equals original height sampler")
    var reference_usec:int=0
    var optimized_usec:int=0
    for roughness in [0.0,.17,.42,.68,.88,.99,1.0]:
        var source:=StandardMaterial3D.new()
        source.roughness=roughness
        var started:int=Time.get_ticks_usec()
        var reference:Array[Image]=_reference_maps(source.roughness)
        reference_usec+=Time.get_ticks_usec()-started
        started=Time.get_ticks_usec()
        var mat:StandardMaterial3D=Relief._coat(source)
        optimized_usec+=Time.get_ticks_usec()-started
        if mat==null:
            check(false,"optimized material")
            continue
        var textures:Array=[mat.albedo_texture,mat.roughness_texture,mat.normal_texture]
        for i in range(3):
            var image:Image=textures[i].get_image()
            check(image!=null and image.get_format()==reference[i].get_format() and image.get_size()==reference[i].get_size() and image.has_mipmaps() and image.get_data()==reference[i].get_data(),"all mip bytes unchanged "+str(roughness)+" map "+str(i))
        check(not source.normal_enabled and source.albedo_texture==null and source.roughness_texture==null,"source material untouched")
    print("GUARD HEIGHT GRID samples=",grid.size()," baseline=",Relief.TEX_SIZE.x*Relief.TEX_SIZE.y*5," reference_usec=",reference_usec," optimized_usec=",optimized_usec)

func _run()->void:
    _height_grid_proof()
    _manufacturing_proof()
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RELIEF_OUT))==OK,"output")
    check(Relief.mesh_with_uv(null)==null,"null rejected")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Relief.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not Jaw.apply(actor) or not Mask.apply(actor) or not Rounded.select(actor,true) or not HeadComparison.select(actor,true) or not Continuous.select(actor,true):
            check(false,"certified continuous prerequisites")
            actor.free()
            continue
        var chin:MeshInstance3D=actor.find_child(Jaw.CHIN,true,false) as MeshInstance3D
        var old:ArrayMesh=chin.mesh as ArrayMesh
        var old_mat:StandardMaterial3D=chin.material_override as StandardMaterial3D
        var baseline:Dictionary=_state(actor)
        var triangles:int=_visible_triangles(actor)
        var before_contact:Dictionary=_contact_proof(actor)
        var before_visor:Dictionary=_visor_contact(actor)
        if not Relief.select(actor,true):
            check(false,"PBR relief selected")
            actor.free()
            continue
        var candidate:Dictionary=_state(actor)
        var path:String=str(actor.get_path_to(chin))
        var next:ArrayMesh=chin.mesh as ArrayMesh
        var mat:StandardMaterial3D=chin.material_override as StandardMaterial3D
        var a:Array=old.surface_get_arrays(0)
        var b:Array=next.surface_get_arrays(0)
        var exact:bool=old.get_aabb()==next.get_aabb() and old.get_faces()==next.get_faces() and a[Mesh.ARRAY_VERTEX]==b[Mesh.ARRAY_VERTEX]
        for channel in range(Mesh.ARRAY_MAX):
            if channel not in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_TEX_UV]:exact=exact and a[channel]==b[channel]
        check(exact and _visible_triangles(actor)==triangles,"exact geometry, zero triangle cost")
        check(_contact_proof(actor)==before_contact and _visor_contact(actor)==before_visor,"exact physical contacts")
        var changed:int=0
        for key in baseline:
            if baseline[key]==candidate[key]:continue
            changed+=1
            check(key==path,"only central plate changed")
            for field in ["transform","parent","visible","bounds"]:check(baseline[key][field]==candidate[key][field],"preserve "+field)
        check(changed==1 and candidate.size()==baseline.size(),"same nodes")
        check(mat!=old_mat and mat.albedo_color==old_mat.albedo_color and mat.metallic==old_mat.metallic and not old_mat.normal_enabled and old_mat.albedo_texture==null,"isolated cloned material")
        var topology:Dictionary=_rounded_topology(next,192,98,288)
        var texture:Dictionary=_texture_proof(mat)
        check(not topology.is_empty() and not texture.is_empty(),"mesh basis and real maps")
        check(not Continuous.select(actor,false) and _state(actor)==candidate,"no incompatible layer removal")
        check(Relief.select(actor,false) and _state(actor)==baseline,"exact restore")
        check(Relief.select(actor,true) and _state(actor)==candidate,"exact warm cache")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"pose")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"grip")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage")
            check(chin.mesh==next and chin.material_override==mat,"resources survive damage")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"triangle_delta":0,"exact_geometry":exact,"topology":topology,"texture":texture})
        actor.free()
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"native baseline")
    studio.call("_infantry_review_focus",true)
    var actor:Node3D=studio.model_root
    var view:SubViewport=studio.preview
    check(Rounded.select(actor,true) and HeadComparison.select(actor,true) and LowerBody.select(actor,true) and MaskShellReview.select(actor,true) and Continuous.select(actor,true),"actual continuous")
    var proofs:Dictionary={}
    for spec in [[180.0,"front"],[225.0,"oblique"]]:
        var label:String=spec[1]
        studio.call("_infantry_review_look",spec[0],label)
        var baseline:Dictionary=_state(actor)
        var camera:Transform3D=studio.camera.global_transform
        var zoom:float=studio.camera.size
        var before:PackedByteArray=await _relief_capture(view,label+"_baseline")
        var region:Rect2i=_head_rect(actor,studio.camera,view.size)
        var part:MeshInstance3D=actor.find_child(Jaw.CHIN,true,false) as MeshInstance3D
        var source:StandardMaterial3D=part.material_override as StandardMaterial3D
        var prior:StandardMaterial3D=_prior_coat(source)
        check(prior!=null,"prior two-channel material")
        check(Relief.select(actor,true),"actual relief "+label)
        var candidate:StandardMaterial3D=part.material_override as StandardMaterial3D
        var mesh:Mesh=part.mesh
        part.material_override=prior
        var previous:PackedByteArray=await _relief_capture(view,label+"_prior_pbr")
        part.material_override=candidate
        var after:PackedByteArray=await _relief_capture(view,label+"_candidate")
        check(part.mesh==mesh and part.material_override==candidate,"same actual geometry and candidate material")
        check(_pixel_gate(_pixel_proof(previous,after,view.size,region)),"localized new manufacturing detail "+label)
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized real relief "+label)
        check(Relief.select(actor,false) and _state(actor)==baseline,"exact original resources")
        var restored:PackedByteArray=await _relief_capture(view,label+"_restored")
        check(before==restored and studio.model_root==actor and studio.preview==view and studio.camera.global_transform==camera and studio.camera.size==zoom,"exact raster and framing")
        proofs[label]=proof
    studio.free()
    var f:FileAccess=FileAccess.open(RELIEF_OUT+"/receipt.json",FileAccess.WRITE)
    if f==null:check(false,"receipt")
    else:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":proofs,"failures":failures,"scope":"isolated PBR relief, exact continuous geometry, no default change"},"  "))
        f.close()
    if failures==0:print("PASS GUARD MASK PBR RELIEF")
    quit(0 if failures==0 else 1)
