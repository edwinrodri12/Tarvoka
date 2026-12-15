#!/usr/bin/env bash
# Extracted from the exact shared Pages gate to stay below GitHub's 500 KB
# workflow admission limit. All original native, PCK, browser and replay
# checks are retained; no publication is performed by this script.
set -euo pipefail
case "${1:-}" in
  native)
    if test -s /tmp/tarvoka-sfx-evidence/source-sha256.txt; then
      sha256sum -c /tmp/tarvoka-sfx-evidence/source-sha256.txt
    fi
    if test -s /tmp/tarvoka-sfx-bake/bake_sfx_bank.gd; then
      mkdir -p tools tests
      cp /tmp/tarvoka-sfx-bake/bake_sfx_bank.gd tools/
      cp /tmp/tarvoka-sfx-bake/test_sfx_baked_bank.gd tests/
      python3 /tmp/tarvoka-sfx-bake/test_audit_sfx_pack.py
      timeout 240s /tmp/Godot_v4.3-stable_linux.x86_64 --headless --path . --script res://tools/bake_sfx_bank.gd 2>&1 | tee /tmp/studio-pages-sfx-bake.log
      grep -F 'PASS SFX baked resources:' /tmp/studio-pages-sfx-bake.log
      if grep -E 'SCRIPT ERROR:|ERROR:' /tmp/studio-pages-sfx-bake.log; then exit 1; fi
    fi
    for f in test_sfx_{shared_naval,service}_studio.gd test_sfx_naval_studio_pause.gd; do
      if test -s "/tmp/$f"; then cp "/tmp/$f" tests/; cmp "/tmp/$f" "tests/$f"; fi
    done
    if test -s /tmp/tarvoka-sfx-m02-studio.gd; then
      sha256sum -c /tmp/tarvoka-sfx-evidence/m02-test-sha256.txt
      cp /tmp/tarvoka-sfx-m02-studio.gd tests/test_sfx_m02_studio.gd
      cmp /tmp/tarvoka-sfx-m02-studio.gd tests/test_sfx_m02_studio.gd
    fi
    /tmp/Godot_v4.3-stable_linux.x86_64 --headless --editor --path . --import --quit 2>&1 | tee /tmp/studio-pages-import.log
    if grep -E "SCRIPT ERROR:|ERROR:|Import failed" /tmp/studio-pages-import.log; then
      echo "Godot HQ V8 atlas import failed" >&2
      exit 1
    fi
    test -d .godot/imported
    if test -s /tmp/tarvoka-m08-composed/m08-assembly-receipt.json; then
      mkdir -p build/qa/m08-shared
      timeout 240s xvfb-run -a -s '-screen 0 1280x800x24' env LIBGL_ALWAYS_SOFTWARE=1 /tmp/Godot_v4.3-stable_linux.x86_64 --rendering-method gl_compatibility --audio-driver Dummy --path . --script res://tests/test_m08_shared_studio_v15.gd 2>&1 | tee build/qa/m08-shared/native.log
      if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed' build/qa/m08-shared/native.log; then exit 1; fi
      grep -F 'PASS M08 SHARED NATIVE:' build/qa/m08-shared/native.log
    fi
    if test -s /tmp/tarvoka-sfx-bake/bake_sfx_bank.gd; then
      timeout 90s /tmp/Godot_v4.3-stable_linux.x86_64 --headless --path . --script res://tests/test_sfx_baked_bank.gd 2>&1 | tee /tmp/studio-pages-sfx-load.log
      grep -E 'SFX baked bank: .*failures=0' /tmp/studio-pages-sfx-load.log
      if grep -E 'SCRIPT ERROR:|ERROR:' /tmp/studio-pages-sfx-load.log; then exit 1; fi
    fi
    for suite in shared_naval service; do
      f=test_sfx_${suite}_studio.gd
      if test -s "/tmp/$f"; then
        log=/tmp/studio-pages-sfx-${suite}.log
        timeout 180s xvfb-run -a -s '-screen 0 1280x720x24' env LIBGL_ALWAYS_SOFTWARE=1 /tmp/Godot_v4.3-stable_linux.x86_64 --rendering-method gl_compatibility --audio-driver Dummy --verbose --path . --script "res://tests/$f" 2>&1 | tee "$log"
        grep -F "SFX ${suite//_/ } Studio: failures=0" "$log"
        if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|ObjectDB instances leaked' "$log"; then exit 1; fi
      fi
    done
    if grep -Fq 'res://scripts/ui/M02MissileBoatV1.gd' scripts/ui/UnitModels3D.gd; then
      sha256sum -c /tmp/tarvoka-m02-browser/native-test.sha256
      mkdir -p build/qa/m02-browser
      timeout 240s xvfb-run -a -s '-screen 0 1280x720x24' env LIBGL_ALWAYS_SOFTWARE=1 /tmp/Godot_v4.3-stable_linux.x86_64 --rendering-method gl_compatibility --audio-driver Dummy --path . --script res://tests/test_m02_shared_studio.gd 2>&1 | tee build/qa/m02-browser/assembled-native-studio.log
      if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed' build/qa/m02-browser/assembled-native-studio.log; then exit 1; fi
      grep -F 'PASS M02 SHARED STUDIO:' build/qa/m02-browser/assembled-native-studio.log
      if test -s /tmp/tarvoka-sfx-m02-studio.gd; then
        timeout 180s xvfb-run -a -s '-screen 0 1280x720x24' env LIBGL_ALWAYS_SOFTWARE=1 /tmp/Godot_v4.3-stable_linux.x86_64 --verbose --rendering-method gl_compatibility --audio-driver Dummy --path . --script res://tests/test_sfx_m02_studio.gd 2>&1 | tee /tmp/studio-pages-sfx-m02.log
        grep -F 'M02 SFX Studio: failures=0' /tmp/studio-pages-sfx-m02.log
        if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|ObjectDB instances leaked' /tmp/studio-pages-sfx-m02.log; then exit 1; fi
      fi
    fi
    if grep -Fq 'res://scripts/ui/M06SubmarineV1.gd' scripts/ui/UnitModels3D.gd; then
      sha256sum -c /tmp/tarvoka-m06-browser/native-test.sha256
      mkdir -p build/qa/m06-browser
      timeout 240s xvfb-run -a -s '-screen 0 1280x720x24' env LIBGL_ALWAYS_SOFTWARE=1 /tmp/Godot_v4.3-stable_linux.x86_64 --rendering-method gl_compatibility --audio-driver Dummy --path . --script res://tests/test_m06_shared_studio.gd 2>&1 | tee build/qa/m06-browser/assembled-native-studio.log
      if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed' build/qa/m06-browser/assembled-native-studio.log; then exit 1; fi
      grep -F 'PASS M06 SHARED STUDIO' build/qa/m06-browser/assembled-native-studio.log
    fi
    if grep -Fq 'func _sfx_preview_pause()' scripts/ui/UnitArtStudioWeb.gd; then
      sha256sum -c /tmp/tarvoka-sfx-evidence/naval-pause-test.sha256
      cmp /tmp/test_sfx_naval_studio_pause.gd tests/test_sfx_naval_studio_pause.gd
      timeout 240s xvfb-run -a -s '-screen 0 1280x720x24' env LIBGL_ALWAYS_SOFTWARE=1 /tmp/Godot_v4.3-stable_linux.x86_64 --rendering-method gl_compatibility --audio-driver Dummy --path . --script res://tests/test_sfx_naval_studio_pause.gd 2>&1 | tee /tmp/studio-pages-sfx-naval-pause.log
      grep -E 'Naval Studio pause SFX: checks=[1-9][0-9]* failures=0' /tmp/studio-pages-sfx-naval-pause.log
      if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|ObjectDB instances leaked' /tmp/studio-pages-sfx-naval-pause.log; then exit 1; fi
    fi
    ;;
  pack)
    if test -s /tmp/tarvoka-sfx-evidence/source-sha256.txt; then
      sha256sum -c /tmp/tarvoka-sfx-evidence/source-sha256.txt
    fi
    if test -s /tmp/tarvoka-sfx-bake/audit_sfx_pack.py; then
      reference_args=()
      if test -e /tmp/tarvoka-sfx-bake/sfx_pcm_v32_reference.json; then
        test -s /tmp/tarvoka-sfx-bake/sfx_pcm_v32_reference.json
        reference_args=(--reference /tmp/tarvoka-sfx-bake/sfx_pcm_v32_reference.json)
      fi
      python3 /tmp/tarvoka-sfx-bake/audit_sfx_pack.py --generated assets/generated/sfx_pcm_v32 --pck build/web/index.pck "${reference_args[@]}" --output build/qa/sfx-web-pack.json
      test -s build/qa/sfx-web-pack.json
      cp build/qa/sfx-web-pack.json /tmp/tarvoka-sfx-evidence/
      cp assets/generated/sfx_pcm_v32/manifest.json /tmp/tarvoka-sfx-evidence/
      for receipt in bake-timing.json load-timing.json; do
        if test -s "assets/generated/sfx_pcm_v32/$receipt"; then
          cp "assets/generated/sfx_pcm_v32/$receipt" /tmp/tarvoka-sfx-evidence/
        fi
      done
      if test -e /tmp/tarvoka-sfx-bake/sfx_pcm_v32_reference.json; then
        cp /tmp/tarvoka-sfx-bake/sfx_pcm_v32_reference.json /tmp/tarvoka-sfx-evidence/
      fi
      sha256sum build/web/index.pck > /tmp/tarvoka-sfx-evidence/web-pck-sha256.txt
    fi
    ;;
  m02-pre)
    set -euo pipefail
    d=/tmp/tarvoka-m02-browser
    o=build/qa/m02-browser
    p=build/qa/m02-replay
    if ! grep -Fq '"m02_revision"' build/web/studio-version.json; then
      if grep -Fq 'res://scripts/ui/M02MissileBoatV1.gd' scripts/ui/UnitModels3D.gd; then exit 1; fi
      exit 0
    fi
    sha256sum -c "$d/tools.sha256" -c "$d/source.sha256"
    node --check "$d/check_m02_studio.cjs"
    node "$d/check_m02_studio.cjs" --self-test
    if test -f "$d/studio_sfx_web_probe.cjs"; then node --check "$d/studio_sfx_web_probe.cjs"; fi
    export M02_MANIFEST="$PWD/build/web/studio-version.json"
    export EXPECTED_M02_REVISION="$(python3 -c 'import json,os; print(json.load(open(os.environ["M02_MANIFEST"]))["m02_revision"])')"
    export EXPECTED_M02_SOURCE="$(sha256sum scripts/ui/M02MissileBoatV1.gd | cut -d' ' -f1)"
    npm install --no-save playwright-core pngjs
    mkdir -p "$o"
    export M02_EVIDENCE_DIR="$PWD/$o"
    python3 -m http.server 8142 --bind 127.0.0.1 --directory build/web >/tmp/m02-http.log 2>&1 &
    server=$!
    trap 'kill "$server" 2>/dev/null || true' EXIT
    for attempt in $(seq 1 20); do curl -fsS http://127.0.0.1:8142/studio-version.json >/dev/null && break; sleep 1; done
    curl -fsS http://127.0.0.1:8142/studio-version.json >/dev/null
    node "$d/check_m02_studio.cjs" 2>&1 | tee "$o/browser.log"
    grep -F 'PASS M02 REAL SHARED WEBGL' "$o/browser.log"
    test -s "$o/receipt.json"
    if test -s "$d/audit_sfx_web_evidence.cjs"; then
      node "$d/audit_sfx_web_evidence.cjs" --self-test
      node "$d/audit_sfx_web_evidence.cjs" "$o" "$M02_MANIFEST" --full > "$o/independent-full-replay.json"
    fi
    if test -s "$d/check_m02_studio_pause.cjs"; then
      node --check "$d/check_m02_studio_pause.cjs"
      node "$d/check_m02_studio_pause.cjs" --self-test
      node "$d/naval_pause_audio.cjs" --self-test
      export M02_PAUSE_EVIDENCE_DIR="$PWD/$o/pause"
      mkdir -p "$M02_PAUSE_EVIDENCE_DIR"
      node "$d/check_m02_studio_pause.cjs" 2>&1 | tee "$M02_PAUSE_EVIDENCE_DIR/browser.log"
      grep -F 'PASS M02 NAVAL PAUSE AUDIO:' "$M02_PAUSE_EVIDENCE_DIR/browser.log"
      node "$d/naval_pause_audio.cjs" "$M02_PAUSE_EVIDENCE_DIR" "$M02_MANIFEST" missile_boat > "$M02_PAUSE_EVIDENCE_DIR/independent-pause-replay.json"
    fi
    mkdir -p "$p"
    cp "$d"/*.cjs build/web/studio-version.json "$o/receipt.json" "$p/"
    cp "${BASH_SOURCE[0]}" "$p/shared_audio_pages_gate.sh"
    if test -s "$o/pause/receipt.json"; then cp "$o/pause/receipt.json" "$p/pause-receipt.json"; fi
    (cd "$p" && sha256sum *.cjs shared_audio_pages_gate.sh studio-version.json *receipt.json > SHA256SUMS && sha256sum -c SHA256SUMS)
    echo "replay_sha256=$(sha256sum "$p/SHA256SUMS" | cut -d' ' -f1)" >> "$GITHUB_OUTPUT"
    ;;
  m02-public)
    set -euo pipefail
    test "$(sha256sum /tmp/m02-tested/SHA256SUMS | cut -d' ' -f1)" = "$EXPECTED_REPLAY"
    (cd /tmp/m02-tested && sha256sum -c SHA256SUMS)
    export EXPECTED_M02_REVISION="$(python3 -c 'import json,os; print(json.load(open(os.environ["M02_MANIFEST"]))["m02_revision"])')"
    export EXPECTED_M02_SOURCE="$(python3 -c 'import json,os; print(json.load(open(os.environ["M02_MANIFEST"]))["m02_source_sha256"])')"
    npm install --no-save playwright-core pngjs
    mkdir -p "$M02_EVIDENCE_DIR"
    node /tmp/m02-tested/check_m02_studio.cjs | tee "$M02_EVIDENCE_DIR/browser.log"
    grep -F 'PASS M02 REAL SHARED WEBGL' "$M02_EVIDENCE_DIR/browser.log"
    test -s "$M02_EVIDENCE_DIR/receipt.json"
    if test -s /tmp/m02-tested/audit_sfx_web_evidence.cjs; then
      node /tmp/m02-tested/audit_sfx_web_evidence.cjs "$M02_EVIDENCE_DIR" "$M02_MANIFEST" --full > "$M02_EVIDENCE_DIR/independent-full-replay.json"
    fi
    if test -s /tmp/m02-tested/check_m02_studio_pause.cjs; then
      test -s /tmp/m02-tested/pause-receipt.json
      export M02_PAUSE_EVIDENCE_DIR="$M02_EVIDENCE_DIR/pause"
      mkdir -p "$M02_PAUSE_EVIDENCE_DIR"
      node /tmp/m02-tested/check_m02_studio_pause.cjs | tee "$M02_PAUSE_EVIDENCE_DIR/browser.log"
      grep -F 'PASS M02 NAVAL PAUSE AUDIO:' "$M02_PAUSE_EVIDENCE_DIR/browser.log"
      node /tmp/m02-tested/naval_pause_audio.cjs "$M02_PAUSE_EVIDENCE_DIR" "$M02_MANIFEST" missile_boat > "$M02_PAUSE_EVIDENCE_DIR/independent-pause-replay.json"
    fi
    ;;
  m08-pre)
    set -euo pipefail
    npm install --no-save playwright-core pngjs
    mkdir -p build/qa/m08-replay/scripts/ui
    cp /tmp/tarvoka-m08-tools/*.cjs build/qa/m08-replay/
    cp build/web/studio-version.json build/qa/m08-replay/
    for stem in M08SurfaceDroneV1 M08StudioControlsV1 M08StudioFrameV1 M07StudioFrameV16 CampUnifiedStudioAdapterV1; do
      cp "scripts/ui/$stem.gd" build/qa/m08-replay/scripts/ui/
    done
    cp /tmp/tarvoka-m08-composed/m08-assembly-receipt.json build/qa/m08-replay/
    python3 -m http.server 8127 --directory build/web > /tmp/m08-browser-http.log 2>&1 &
    server=$!
    trap 'kill "$server" 2>/dev/null || true' EXIT
    for n in {1..30}; do
      if curl -fsS http://127.0.0.1:8127/studio-version.json >/dev/null; then break; fi
      sleep 1
    done
    M08_REQUIRE_PUBLIC_MENU=1 node build/qa/m08-replay/check_m08_studio.cjs
    test -s build/qa/m08-browser/report.json
    ;;
  engineer-capture)
set -euo pipefail
mkdir -p build/qa/engineer-browser
npm install --no-save playwright-core pngjs
python3 -m http.server 8123 --directory build/web > /tmp/engineer-browser-http.log 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
cat > /tmp/engineer-browser.cjs <<'JS'
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs');
async function compactEngineerMenu(page,mobile=false){
  const menu=page.locator('#tarvoka-a02-compact-nav');
  const summary=menu.locator('summary');
  await menu.waitFor({state:'visible',timeout:10000});
  const closed=await menu.evaluate(el=>({
    open:el.open,
    navCount:el.querySelectorAll('nav[aria-label="Navegacion TARVOKA Estudio 3D"]').length,
    outsideNavs:document.querySelectorAll('nav[aria-label="Navegacion TARVOKA Estudio 3D"]').length-el.querySelectorAll('nav[aria-label="Navegacion TARVOKA Estudio 3D"]').length,
    links:[...el.querySelectorAll('nav a')].map(a=>a.getAttribute('href')),
    badge:!!el.querySelector('#tarvoka-engineer-build')
  }));
  const bounds=await menu.boundingBox();
  if(closed.open||closed.navCount<6||closed.outsideNavs!==0||!closed.badge||!bounds||bounds.height>45||bounds.width>220)throw Error('Engineer compact navigation failed: '+JSON.stringify({closed,bounds}));
  for(const href of ['batalla/','batalla-g09/','apc/'])if(!closed.links.includes(href))throw Error('Lost original Studio destination '+href);
  const toggle=async()=>mobile?summary.tap():summary.click();
  await toggle();
  if(!await menu.evaluate(el=>el.open)||!await menu.locator('nav a').first().isVisible())throw Error('Engineer navigation cannot expand');
  await toggle();
  if(await menu.evaluate(el=>el.open)||await menu.locator('nav a').first().isVisible())throw Error('Engineer navigation cannot collapse');
  return {...closed,bounds,expanded_and_collapsed:true};
}
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  try {
    const page=await browser.newPage({viewport:{width:1280,height:720},deviceScaleFactor:1});
    const errors=[];
    page.on('pageerror',e=>errors.push(String(e)));
    page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text())) errors.push(m.text());});
    await page.goto('http://127.0.0.1:8123/?unidad=ingeniero',{waitUntil:'domcontentloaded',timeout:60000});
    await page.waitForFunction(()=>window.__tarvokaEngineerEntry!==undefined,null,{timeout:180000});
    const info=await page.evaluate(()=>window.__tarvokaEngineerEntry);
    console.log('G05 actual browser model',JSON.stringify(info));
    const manifest=JSON.parse(fs.readFileSync('build/web/studio-version.json','utf8'));
    const expected=manifest.engineer_art_revision;
    if(info.role!=='infantry_engineer'||info.edition!==manifest.engineer_base_edition||info.visible_meshes<20)
      throw Error('Actual WebGL entry does not load current G05');
    if(expected!=='V17'&&(info.engineer_art_revision!==expected||!info.engineer_compact_hands||(expected==='V19'&&!info.engineer_compact_arms)))
      throw Error('Actual WebGL G05 does not apply the expected anatomy: '+JSON.stringify({expected,info}));
    const menu=await compactEngineerMenu(page);
    await page.waitForTimeout(1500);
    const png=await page.screenshot({path:'build/qa/engineer-browser/g05-v17-real-webgl.png'});
    const image=PNG.sync.read(png);
    if(image.width!==1280||image.height!==720)throw Error('Bad screenshot dimensions');
    fs.writeFileSync('build/qa/engineer-browser/report.json',JSON.stringify({info,expected_revision:expected,source_commit:manifest.source_commit,errors,menu},null,2));
    if(errors.length)throw Error(errors.join('\n'));
    if(info.transparent_meshes.length)console.log('REVIEW visible translucent materials',info.transparent_meshes);
    await page.close();
    if(manifest.engineer_lod8_accessory_sha256){
      if(info.lod!==13||info.optimized_accessory_saving!==0)throw Error('Default engineer detail entry changed');
      if(!/^[0-9a-f]{64}$/.test(manifest.engineer_lod8_accessory_sha256))throw Error('Missing exact helper provenance');
      const rows=[];
      for(const [name,width,height] of [['desktop',1280,720],['mobile',844,390]]){
        const tactical=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:name==='mobile'});
        const errors=[];
        tactical.on('pageerror',e=>errors.push(String(e)));
        tactical.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
        await tactical.goto('http://127.0.0.1:8123/?unidad=ingeniero&lod=8',{waitUntil:'domcontentloaded',timeout:60000});
        await tactical.waitForFunction(()=>window.__tarvokaEngineerEntry?.lod===8,null,{timeout:180000});
        const info=await tactical.evaluate(()=>window.__tarvokaEngineerEntry);
        if(info.role!=='infantry_engineer'||info.damage_stage!==0||info.visible_meshes!==226||info.visible_triangles!==33068||info.optimized_accessory_saving!==480)throw Error('Wrong actual optimized engineer LOD8: '+JSON.stringify(info));
        const parts=info.accessory_triangles;
        if(!parts||Object.keys(parts).length!==8)throw Error('Missing actual optimized accessory receipt');
        for(const side of [-1,1]){
          for(const [prefix,n] of [['V2_OrejeraMoldeada',168],['V7_PunteraBotaReforzada',168],['V7_ProteccionOido',216],['V9_CubiertaAuricularPerfil',216]]){
            if(parts[prefix+'_'+side]!==n)throw Error('Wrong actual accessory '+prefix+'_'+side);
          }
        }
        if(info.transparent_meshes.length)throw Error('Unexpected transparent tactical engineer parts');
        const menu=await compactEngineerMenu(tactical,name==='mobile');
        await tactical.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
        const screenshot=await tactical.screenshot({path:'build/qa/engineer-browser/g05-lod8-'+name+'.png'});
        const image=PNG.sync.read(screenshot);
        if(image.width!==width||image.height!==height||errors.length)throw Error('Invalid tactical screenshot or WebGL errors: '+errors.join('\n'));
        rows.push({name,info,errors,menu});
        await tactical.close();
      }
      fs.writeFileSync('build/qa/engineer-browser/lod8-report.json',JSON.stringify({source_commit:manifest.source_commit,helper_sha256:manifest.engineer_lod8_accessory_sha256,rows},null,2));
    }
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
JS
node /tmp/engineer-browser.cjs
    ;;
  *) echo 'Expected native, pack, m02-pre, m02-public, m08-pre or engineer-capture' >&2; exit 2 ;;
esac
