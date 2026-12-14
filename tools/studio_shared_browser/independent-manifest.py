if "guard_mask_studio_modes_sha256" in info:
    mode_root = Path("/tmp/tarvoka-guard-mask-modes")
    for filename,key in (("check_guard_mask_studio_modes_webgl.cjs","guard_mask_mode_replay_sha256"),("review_guard_mask_studio_modes.py","guard_mask_mode_audit_sha256")):
        resource = mode_root / filename
        assert resource.is_file(), filename
        info[key] = hashlib.sha256(resource.read_bytes()).hexdigest()
if "guard_ear_panel_sha256" in info:
    assert "guard_helmet_panel_sha256" in info and "guard_mask_studio_modes_sha256" in info
    panel_root = Path("/tmp/tarvoka-guard-panel-modes")
    for filename,key in (("check_guard_ear_panel_webgl.cjs","guard_ear_panel_replay_sha256"),("review_guard_ear_panel_webgl.py","guard_ear_panel_audit_sha256")):
        resource = panel_root / filename
        assert resource.is_file(), filename
        info[key] = hashlib.sha256(resource.read_bytes()).hexdigest()
if "guard_visor_laminate_sha256" in info:
    assert "guard_helmet_panel_sha256" in info and "guard_ear_panel_sha256" in info
    visor_root = Path("/tmp/tarvoka-guard-visor-replay")
    for filename,key in (("check_guard_visor_laminate_webgl.cjs","guard_visor_laminate_replay_sha256"),("review_guard_visor_laminate_webgl.py","guard_visor_laminate_audit_sha256")):
        resource = visor_root / filename
        assert resource.is_file(), filename
        info[key] = hashlib.sha256(resource.read_bytes()).hexdigest()
if "guard_chest_panel_sha256" in info:
    assert all(k in info for k in ("guard_helmet_panel_sha256","guard_ear_panel_sha256","guard_visor_laminate_sha256","guard_mask_studio_modes_sha256"))
    chest_root = Path("/tmp/tarvoka-guard-chest-replay")
    for filename,key in (("check_guard_chest_panel_webgl.cjs","guard_chest_panel_replay_sha256"),("review_guard_chest_panel_webgl.py","guard_chest_panel_audit_sha256")):
        resource = chest_root / filename
        assert resource.is_file(), filename
        info[key] = hashlib.sha256(resource.read_bytes()).hexdigest()
if "guard_pack_textile_sha256" in info:
    assert all(k in info for k in ("guard_helmet_panel_sha256","guard_ear_panel_sha256","guard_visor_laminate_sha256","guard_chest_panel_sha256","guard_mask_studio_modes_sha256"))
    textile_root = Path("/tmp/tarvoka-guard-pack-textile-replay")
    for filename,key in (("check_guard_pack_textile_webgl.cjs","guard_pack_textile_replay_sha256"),("review_guard_pack_textile_webgl.py","guard_pack_textile_audit_sha256")):
        resource = textile_root / filename
        assert resource.is_file(), filename
        info[key] = hashlib.sha256(resource.read_bytes()).hexdigest()
if "guard_shoulder_panel_sha256" in info:
    assert all(k in info for k in ("guard_helmet_panel_sha256","guard_ear_panel_sha256","guard_visor_laminate_sha256","guard_chest_panel_sha256","guard_pack_textile_sha256","guard_mask_studio_modes_sha256"))
    shoulder_root = Path("/tmp/tarvoka-guard-shoulder-panel-replay")
    for filename,key in (("check_guard_shoulder_panel_webgl.cjs","guard_shoulder_panel_replay_sha256"),("review_guard_shoulder_panel_webgl.py","guard_shoulder_panel_audit_sha256"),("run_guard_shoulder_shared.sh","guard_shoulder_shared_gate_sha256"),("run_guard_shoulder_public.sh","guard_shoulder_public_gate_sha256")):
        resource = shoulder_root / filename
        assert resource.is_file(), filename
        info[key] = hashlib.sha256(resource.read_bytes()).hexdigest()
