extends RefCounted

# Read-only visual controller for the experimental support board.
# Callers supply confirmed living HP, never infer gameplay damage from pose.
# No orders, unit state, movement path, visibility or production activation.
const Preview=preload("res://scripts/ui/SupportTacticalPreview.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const G15Damage=preload("res://scripts/ui/G15AntennaFinishDamageV5.gd")
const G16Damage=preload("res://scripts/ui/G16PremiumMaterialsDamageV5.gd")
const G16Mechanics=preload("res://scripts/ui/G16LogisticsMechanicsDamageV3.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const ACTIONS={
    "ew":["idle","move","deploy","scan","jam","damage"],
    "logistics":["idle","move","deploy","unload","resupply","camp","pack","hit"]
}
const HEADINGS=[Vector2i(0,-1),Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0)]

static func _role(model: Node3D) -> String:
    if not is_instance_valid(model) or not bool(model.get_meta(Preview.FLAG,false)):
        return ""
    var role: String=str(model.get_meta("support_preview_role",""))
    if not ACTIONS.has(role):
        return ""
    if role=="ew" and not Preview.G15.has_model(model):
        return ""
    if role=="logistics" and not Preview.G16.has_model(model):
        return ""
    return role

static func visual_stage(model: Node3D) -> int:
    var role: String=_role(model)
    if role=="ew":
        return int(model.get_meta("tarvoka_g15_v5_visual_damage",-1))
    if role=="logistics":
        return G16Mechanics.stage(model)
    return -1

static func _apply_stage(model: Node3D,role: String,stage: int) -> bool:
    if stage<0 or stage>3:
        return false
    if visual_stage(model)==stage:
        return true
    return G15Damage.set_damage(model,stage) if role=="ew" else G16Damage.set_damage(model,stage)

static func _confirmed_stage(model: Node3D,role: String) -> int:
    var hp: int=int(model.get_meta("support_preview_hp",0))
    var max_hp: int=int(Arsenal.profile(role).get("hp",0))
    var stage: int=Preview.damage_stage(role,hp)
    if hp<=0 or hp>max_hp or stage!=int(model.get_meta("support_preview_damage",-1)):
        return -1
    return stage

# Only for an already-public living actor. HP=0 is rejected deliberately:
# removal/wreck effects belong to the eventual confirmed-order controller.
static func set_confirmed_hp(model: Node3D,hp: int) -> bool:
    var role: String=_role(model)
    if role.is_empty() or _confirmed_stage(model,role)<0 or hp<=0 or hp>int(Arsenal.profile(role).get("hp",0)):
        return false
    var stage: int=Preview.damage_stage(role,hp)
    if not _apply_stage(model,role,stage):
        return false
    model.set_meta("support_preview_hp",hp)
    model.set_meta("support_preview_damage",stage)
    return true

static func pose(model: Node3D,kind: String,progress: float,heading: Vector2i) -> bool:
    var role: String=_role(model)
    if role.is_empty() or kind not in ACTIONS[role] or heading not in HEADINGS or not is_finite(progress) or progress<0.0 or progress>1.0:
        return false
    var stage: int=_confirmed_stage(model,role)
    if stage<0 or not _apply_stage(model,role,stage):
        return false
    if not Models.pose_model(Preview.role_art(role),model,kind,progress,heading):
        return false
    # G15's Studio damage pose can select D0-D4. Restore confirmed living
    # HP before yielding to the renderer. G16 already preserves stage.
    # No redundant damage setter on ordinary poses where the stage agrees.
    return _apply_stage(model,role,stage)

static func restore(model: Node3D) -> bool:
    var role: String=_role(model)
    if role.is_empty():
        return false
    var stage: int=_confirmed_stage(model,role)
    if stage<0:
        return false
    Models.restore_model_pose(Preview.role_art(role),model)
    # Studio's G15 restore repairs the antenna; that is not a gameplay heal.
    return _apply_stage(model,role,stage)
