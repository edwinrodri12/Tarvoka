#!/usr/bin/env python3
"""Fail-closed source proof for the historical Studio overlay.

Capture before hq-android-v15 is removed. Verify only the exact approved
G09 default-selection insertion; never normalize arbitrary adapter changes.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

ADAPTER = "scripts/ui/BastionStudioAdapter.gd"
HELPER = "scripts/ui/InfantryGuardGripReview.gd"
SHOULDER = "scripts/ui/InfantryGuardShoulderReview.gd"
BOOT = "scripts/ui/InfantryGuardBootFinish.gd"
TRIM = "scripts/ui/InfantryGuardHelmetTrim.gd"
ARMOR = "scripts/ui/InfantryGuardArmorFinish.gd"
PACK = "scripts/ui/InfantryGuardPackFinish.gd"
FACE = "scripts/ui/InfantryGuardFaceFinish.gd"
JAW = "scripts/ui/InfantryGuardJawReview.gd"
MASK = "scripts/ui/InfantryGuardLowerMaskReview.gd"
MASK_SURFACE = "scripts/ui/InfantryGuardMaskSurfaceReview.gd"
HEAD = "scripts/ui/InfantryGuardHeadComparison.gd"
SHELL_COMPARISON = "scripts/ui/InfantryGuardShellComparison.gd"
SHELL = "scripts/ui/InfantryGuardHelmetShellReview.gd"
COLLAR = "scripts/ui/InfantryGuardNeckCollarReview.gd"
CURVED = "scripts/ui/InfantryGuardCurvedVisorReview.gd"
EAR = "scripts/ui/InfantryGuardEarSurfaceReview.gd"
BODY = "scripts/ui/InfantryGuardLowerBodyReview.gd"
MODES = "scripts/ui/InfantryGuardMaskStudioModes.gd"
ROUNDED_MASK = "scripts/ui/InfantryGuardRoundedMaskReview.gd"
CONTINUOUS_MASK = "scripts/ui/InfantryGuardContinuousMaskReview.gd"
RELIEF_MASK = "scripts/ui/InfantryGuardMaskReliefReview.gd"
MODE_FILES = ((MODES, "guard_mask_studio_modes_sha256"),
              (ROUNDED_MASK, "guard_rounded_mask_sha256"),
              (CONTINUOUS_MASK, "guard_continuous_mask_sha256"),
              (RELIEF_MASK, "guard_mask_relief_sha256"))
MODE_PRELOADS = (HEAD, JAW, MASK, MASK_SURFACE, ROUNDED_MASK, CONTINUOUS_MASK, RELIEF_MASK)
HELMET_PANEL = "scripts/ui/InfantryGuardHelmetPanelReview.gd"
EAR_PANEL = "scripts/ui/InfantryGuardEarPanelReview.gd"
VISOR_LAMINATE = "scripts/ui/InfantryGuardVisorLaminateReview.gd"
CHEST_PANEL = "scripts/ui/InfantryGuardChestPanelReview.gd"
PACK_TEXTILE = "scripts/ui/InfantryGuardPackTextileReview.gd"
SHOULDER_PANEL = "scripts/ui/InfantryGuardShoulderPanelReview.gd"
SOLE_SURFACE = "scripts/ui/InfantryGuardSoleSurfaceReview.gd"
EQUIPMENT_SHELL = "scripts/ui/InfantryGuardEquipmentShellReview.gd"
PANEL_FILES = ((HELMET_PANEL, "guard_helmet_panel_sha256"),
               (EAR_PANEL, "guard_ear_panel_sha256"),
               (VISOR_LAMINATE, "guard_visor_laminate_sha256"),
               (CHEST_PANEL, "guard_chest_panel_sha256"),
               (PACK_TEXTILE, "guard_pack_textile_sha256"),
               (SHOULDER_PANEL, "guard_shoulder_panel_sha256"),
               (SOLE_SURFACE, "guard_sole_surface_sha256"),
               (EQUIPMENT_SHELL, "guard_equipment_shell_sha256"))
PANEL_PRELOADS = {
    HELMET_PANEL: ("scripts/ui/InfantryGuardHelmetShellReview.gd", "scripts/ui/InfantryGuardShellComparison.gd", "scripts/ui/InfantryGuardHeadComparison.gd", "scripts/ui/InfantryGuardBootFinish.gd", "scripts/ui/InfantryGuardMaskSurfaceReview.gd"),
    EAR_PANEL: ("scripts/ui/InfantryGuardFaceFinish.gd", "scripts/ui/InfantryGuardHeadComparison.gd", "scripts/ui/InfantryGuardMaskSurfaceReview.gd"),
    VISOR_LAMINATE: (FACE, HEAD, CURVED, MASK_SURFACE),
    CHEST_PANEL: (ARMOR, PACK, HEAD, MASK_SURFACE),
    PACK_TEXTILE: (ARMOR, PACK, HEAD, MASK_SURFACE, HELMET_PANEL),
    SHOULDER_PANEL: (ARMOR, SHOULDER, HEAD, MASK_SURFACE),
    SOLE_SURFACE: (BOOT, SHOULDER, HEAD, MASK_SURFACE),
    EQUIPMENT_SHELL: (HELPER, ARMOR, SHOULDER_PANEL, HEAD),
}
MARKER = b"func _guard_entry_evidence()"
ANCHOR = b"func _ready() -> void:\n    super._ready()\n"
G09 = (
    b"    # Default to existing APPROVED G09 geometry V31 / animation V32.\n"
    b"    # Users may still choose earlier geometry in the inspector.\n"
    b"    _v25_preview=true\n"
    b"    _v30_preview=true\n"
    b"    _v31_preview=true\n"
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def lower_face_files(adapter):
    """Require the exact optional sculpt helpers when the adapter uses them."""
    jaw = b"GuardJawReview" in adapter
    mask = b"GuardMaskReview" in adapter
    require(not jaw or (b"GuardFaceFinish" in adapter and b"GuardArmorFinish" in adapter),
            "lower-face jaw missing certified face/armor dependencies")
    require(not mask or jaw, "lower-face mask missing jaw dependency")
    files = []
    if jaw:
        files.append((JAW, "guard_jaw_sha256"))
    if mask:
        files.append((MASK, "guard_lower_mask_sha256"))
    if b"GuardMaskSurfaceReview" in adapter:
        require(mask and jaw and b"GuardHeadComparison" in adapter,
                "mask surface finish missing certified mask/head dependencies")
        files.append((MASK_SURFACE, "guard_mask_surface_sha256"))
    if b"GuardHeadComparison" in adapter:
        require(b"GuardFaceFinish" in adapter, "head comparison missing certified face dependency")
        files.extend(((HEAD, "guard_head_comparison_sha256"),
                      (CURVED, "guard_curved_visor_sha256"),
                      (EAR, "guard_ear_surface_sha256")))
    if b"GuardLowerBodyReview" in adapter:
        require(all(marker in adapter for marker in (b"GuardFaceFinish", b"GuardArmorFinish", b"GuardPackFinish")),
                "lower-body finish missing certified dependencies")
        files.append((BODY, "guard_lower_body_sha256"))
    if b"GuardShellComparison" in adapter:
        require(all(marker in adapter for marker in (b"GuardHeadComparison", b"GuardFaceFinish", b"GuardBootFinish", b"GuardHelmetTrim")),
                "shell comparison missing certified dependencies")
        files.extend(((SHELL_COMPARISON, "guard_shell_comparison_sha256"),
                      (SHELL, "guard_helmet_shell_sha256"),
                      (COLLAR, "guard_neck_collar_sha256")))
    if b"GuardMaskStudioModes" in adapter:
        require(all(marker in adapter for marker in
                    (b"GuardMaskSurfaceReview", b"GuardHeadComparison",
                     b"GuardMaskReview", b"GuardJawReview")),
                "four-mode mask missing certified head/mask dependencies")
        files.extend(MODE_FILES)
    if b"GuardHelmetPanelReview" in adapter:
        require(all(marker in adapter for marker in
                    (b"GuardShellComparison", b"GuardHeadComparison", b"GuardBootFinish",
                     b"GuardMaskSurfaceReview")),
                "helmet PBR missing certified shell/head dependencies")
        files.append(PANEL_FILES[0])
    if b"GuardEarPanelReview" in adapter:
        require(all(marker in adapter for marker in
                    (b"GuardHeadComparison", b"GuardFaceFinish", b"GuardMaskSurfaceReview")),
                "ear PBR missing certified head dependencies")
        files.append(PANEL_FILES[1])
    if b"GuardVisorLaminateReview" in adapter:
        require(all(marker in adapter for marker in
                    (b"GuardHeadComparison", b"GuardFaceFinish", b"GuardMaskSurfaceReview")),
                "optical visor missing certified curved head dependencies")
        files.append(PANEL_FILES[2])
    if b"GuardChestPanelReview" in adapter:
        require(all(marker in adapter for marker in (b"GuardArmorFinish", b"GuardPackFinish", b"GuardHeadComparison", b"GuardMaskSurfaceReview")), "chest PBR missing certified armor/pack dependencies")
        files.append(PANEL_FILES[3])
    if b"GuardPackTextileReview" in adapter:
        require(all(marker in adapter for marker in (b"GuardArmorFinish", b"GuardPackFinish", b"GuardHeadComparison", b"GuardMaskSurfaceReview", b"GuardHelmetPanelReview")), "pack textile missing certified armor, pack or UV dependencies")
        files.append(PANEL_FILES[4])
    if b"GuardShoulderPanelReview" in adapter:
        require(all(marker in adapter for marker in (b"GuardArmorFinish", b"GuardShoulderReview", b"GuardHeadComparison", b"GuardMaskSurfaceReview", b"GuardPackTextileReview")), "shoulder PBR missing certified dependencies")
        files.append(PANEL_FILES[5])
    body = (b"GuardSoleSurfaceReview" in adapter, b"GuardEquipmentShellReview" in adapter)
    if any(body):
        require(all(body) and all(marker in adapter for marker in (b"GuardShoulderPanelReview", b"GuardBootFinish", b"GuardGripReview", b"GuardArmorFinish", b"GuardShoulderReview")), "combined body missing certified dependencies")
        files.extend(PANEL_FILES[6:])
    return files


def verify_panel_preloads(root, adapter):
    for helper, marker in ((HELMET_PANEL, b"GuardHelmetPanelReview"),
                           (EAR_PANEL, b"GuardEarPanelReview"),
                           (VISOR_LAMINATE, b"GuardVisorLaminateReview"),
                           (CHEST_PANEL, b"GuardChestPanelReview"),
                           (PACK_TEXTILE, b"GuardPackTextileReview"),
                           (SHOULDER_PANEL, b"GuardShoulderPanelReview"),
                           (SOLE_SURFACE, b"GuardSoleSurfaceReview"),
                           (EQUIPMENT_SHELL, b"GuardEquipmentShellReview")):
        if marker not in adapter:
            continue
        token = ('preload("res://' + helper + '")').encode()
        require(adapter.count(token) == 1, "missing or ambiguous panel adapter preload: " + helper)
        path = root / helper
        require(path.is_file(), "missing exact panel helper: " + helper)
        data = path.read_bytes()
        for dep in PANEL_PRELOADS[helper]:
            token = ('preload("res://' + dep + '")').encode()
            require(data.count(token) == 1, "missing or ambiguous panel preload: " + dep)


def verify_mode_preloads(root, adapter):
    """Confirm the optional selector really references its entire helper chain."""
    if b"GuardMaskStudioModes" not in adapter:
        return
    path = root / MODES
    require(path.is_file(), "missing exact four-mode selector")
    data = path.read_bytes()
    for helper in MODE_PRELOADS:
        token = ('preload("res://' + helper + '")').encode()
        require(data.count(token) == 1, "missing or ambiguous four-mode preload: " + helper)


def capture(source, target, commit):
    require(re.fullmatch(r"[0-9a-f]{40}", commit), "invalid source commit")
    source_adapter = (source / ADAPTER).read_bytes()
    active = MARKER in source_adapter
    result = {"source_commit": commit, "active": active}
    if not active:
        require(MARKER not in (target / ADAPTER).read_bytes(), "unexpected Guard evidence in legacy overlay")
        return result
    require(source_adapter == (target / ADAPTER).read_bytes(), "adapter differs before approved G09 insertion")
    require(source_adapter.count(ANCHOR) == 1, "approved G09 insertion anchor changed")
    result["guard_studio_source_sha256"] = digest(source_adapter)
    result["guard_studio_sha256"] = digest(source_adapter.replace(ANCHOR, ANCHOR + G09, 1))
    files = [(HELPER, "guard_grip_sha256")]
    if b"GuardShoulderReview" in source_adapter:
        files.append((SHOULDER, "guard_shoulder_sha256"))
    if b"GuardBootFinish" in source_adapter:
        files.append((BOOT, "guard_boot_sha256"))
    if b"GuardHelmetTrim" in source_adapter:
        files.append((TRIM, "guard_trim_sha256"))
    if b"GuardArmorFinish" in source_adapter:
        files.append((ARMOR, "guard_armor_sha256"))
    if b"GuardPackFinish" in source_adapter:
        files.append((PACK, "guard_pack_sha256"))
    if b"GuardFaceFinish" in source_adapter:
        files.append((FACE, "guard_face_sha256"))
    files.extend(lower_face_files(source_adapter))
    verify_mode_preloads(source, source_adapter)
    verify_mode_preloads(target, source_adapter)
    verify_panel_preloads(source, source_adapter)
    verify_panel_preloads(target, source_adapter)
    for path, key in files:
        require((source / path).is_file() and (target / path).is_file(), f"missing exact helper: {path}")
        data = (source / path).read_bytes()
        require(data and data == (target / path).read_bytes(), f"exact helper differs: {path}")
        result[key] = digest(data)
    return result


def verify(target, receipt, commit):
    require(isinstance(commit, str) and re.fullmatch(r"[0-9a-f]{40}", commit), "invalid source commit")
    require(isinstance(receipt, dict) and receipt.get("source_commit") == commit, "Guard provenance commit changed")
    actual = (target / ADAPTER).read_bytes()
    active = MARKER in actual
    require(receipt.get("active") is active, "Guard runtime entry evidence lost or unexpected")
    keys = {"source_commit", "active"}
    if not active:
        require(set(receipt) == keys, "unexpected legacy Guard receipt fields")
        return {}
    checks = [(ADAPTER, "guard_studio_sha256"), (HELPER, "guard_grip_sha256")]
    if b"GuardShoulderReview" in actual:
        checks.append((SHOULDER, "guard_shoulder_sha256"))
    if b"GuardBootFinish" in actual:
        checks.append((BOOT, "guard_boot_sha256"))
    if b"GuardHelmetTrim" in actual:
        checks.append((TRIM, "guard_trim_sha256"))
    if b"GuardArmorFinish" in actual:
        checks.append((ARMOR, "guard_armor_sha256"))
    if b"GuardPackFinish" in actual:
        checks.append((PACK, "guard_pack_sha256"))
    if b"GuardFaceFinish" in actual:
        checks.append((FACE, "guard_face_sha256"))
    checks.extend(lower_face_files(actual))
    verify_mode_preloads(target, actual)
    verify_panel_preloads(target, actual)
    keys.add("guard_studio_source_sha256")
    keys.update(key for _, key in checks)
    require(set(receipt) == keys, "incomplete or unexpected Guard receipt fields")
    for key in keys - {"source_commit", "active"}:
        value = receipt[key]
        require(isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value), f"invalid Guard digest: {key}")
    transformed = ANCHOR + G09
    require(actual.count(transformed) == 1, "approved G09 insertion missing or ambiguous")
    original = actual.replace(transformed, ANCHOR, 1)
    require(original.count(ANCHOR) == 1, "approved G09 source anchor ambiguous")
    require(digest(original) == receipt["guard_studio_source_sha256"], "original Guard adapter digest differs")
    for path, key in checks:
        require((target / path).is_file(), f"missing exported helper: {path}")
        data = (target / path).read_bytes()
        require(data and digest(data) == receipt[key], f"final exported source differs: {path}")
    return {key: value for key, value in receipt.items() if key.startswith("guard_")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["capture", "verify"])
    parser.add_argument("--source", type=Path)
    parser.add_argument("--target", type=Path, required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--receipt", type=Path, required=True)
    args = parser.parse_args()
    if args.mode == "capture":
        require(args.source is not None, "capture needs source checkout")
        receipt = capture(args.source, args.target, args.commit)
        args.receipt.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    else:
        receipt = json.loads(args.receipt.read_text(encoding="utf-8"))
        print(json.dumps(verify(args.target, receipt, args.commit)))


if __name__ == "__main__":
    main()
