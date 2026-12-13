set -euo pipefail
rm -rf /tmp/tarvoka-guard-mask-modes
if grep -Fq 'InfantryGuardMaskStudioModes.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-mask-modes
  for file in check_guard_lower_face_webgl.cjs check_guard_mask_studio_modes_webgl.cjs review_guard_mask_studio_modes.py; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-mask-modes/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-mask-modes/$file"
  done
  node --check /tmp/tarvoka-guard-mask-modes/check_guard_mask_studio_modes_webgl.cjs
  (cd /tmp/tarvoka-guard-mask-modes && sha256sum *.cjs *.py > SHA256SUMS)
fi
rm -rf /tmp/tarvoka-guard-panel-modes
if grep -Fq 'InfantryGuardEarPanelReview.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-panel-modes
  for file in check_guard_lower_face_webgl.cjs check_guard_ear_panel_webgl.cjs review_guard_mask_studio_modes.py review_guard_ear_panel_webgl.py; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-panel-modes/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-panel-modes/$file"
  done
  node --check /tmp/tarvoka-guard-panel-modes/check_guard_ear_panel_webgl.cjs
  (cd /tmp/tarvoka-guard-panel-modes && sha256sum *.cjs *.py > SHA256SUMS)
fi
rm -rf /tmp/tarvoka-guard-visor-replay
if grep -Fq 'InfantryGuardVisorLaminateReview.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-visor-replay
  for file in check_guard_lower_face_webgl.cjs check_guard_visor_laminate_webgl.cjs review_guard_mask_studio_modes.py review_guard_visor_laminate_webgl.py; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-visor-replay/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-visor-replay/$file"
  done
  node --check /tmp/tarvoka-guard-visor-replay/check_guard_visor_laminate_webgl.cjs
  (cd /tmp/tarvoka-guard-visor-replay && sha256sum *.cjs *.py > SHA256SUMS)
fi
rm -rf /tmp/tarvoka-guard-chest-replay
if grep -Fq 'InfantryGuardChestPanelReview.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-chest-replay
  for file in check_guard_lower_face_webgl.cjs check_guard_chest_panel_webgl.cjs review_guard_mask_studio_modes.py review_guard_visor_laminate_webgl.py review_guard_chest_panel_webgl.py; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-chest-replay/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-chest-replay/$file"
  done
  node --check /tmp/tarvoka-guard-chest-replay/check_guard_chest_panel_webgl.cjs
  (cd /tmp/tarvoka-guard-chest-replay && sha256sum *.cjs *.py > SHA256SUMS)
fi
rm -rf /tmp/tarvoka-guard-pack-textile-replay
if grep -Fq 'InfantryGuardPackTextileReview.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-pack-textile-replay
  for file in check_guard_lower_face_webgl.cjs check_guard_pack_textile_webgl.cjs review_guard_mask_studio_modes.py review_guard_visor_laminate_webgl.py review_guard_pack_textile_webgl.py review_guard_chest_panel_webgl.py; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-pack-textile-replay/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-pack-textile-replay/$file"
  done
  node --check /tmp/tarvoka-guard-pack-textile-replay/check_guard_pack_textile_webgl.cjs
  (cd /tmp/tarvoka-guard-pack-textile-replay && sha256sum *.cjs *.py > SHA256SUMS)
fi
rm -rf /tmp/tarvoka-guard-shoulder-panel-replay
if grep -Fq 'InfantryGuardShoulderPanelReview.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-shoulder-panel-replay
  for file in check_guard_lower_face_webgl.cjs check_guard_shoulder_panel_webgl.cjs review_guard_mask_studio_modes.py review_guard_visor_laminate_webgl.py review_guard_pack_textile_webgl.py review_guard_chest_panel_webgl.py review_guard_shoulder_panel_webgl.py run_guard_shoulder_shared.sh run_guard_shoulder_public.sh; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-shoulder-panel-replay/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-shoulder-panel-replay/$file"
  done
  node --check /tmp/tarvoka-guard-shoulder-panel-replay/check_guard_shoulder_panel_webgl.cjs
  (cd /tmp/tarvoka-guard-shoulder-panel-replay && sha256sum *.cjs *.py *.sh > SHA256SUMS)
fi
