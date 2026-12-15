'use strict';
// Exact public base blob; generation refuses unreviewed source changes.
const fs=require('node:fs'),crypto=require('node:crypto');
const BASE_BLOB='b3186a4274576aeb13ab2d6dc0a14ef5ddbde1d7';
const SOURCE='77e13fab86ced0a23211cf57ba83bb06d9f20bd8';
const PINS={
  "feat/infantry-barracks-v5-final-corner-clearance-20261116": "b38d723922ebcb6f044eab3d1e9ac39066631fb5",
  "feat/g09-v32-studio-final-animation-20261114": "339d23a642310c4f9173deae6842fb16c71e36cb",
  "art/cities-v8-rear-facades-rooftops-20261117": "e9ba2c19971561f978415edab218dbdf15518420",
  "art/armored-workshop-v1-20261119": "6f86f5ed9e08a8dad6bfa4de4124d816bfd58c65",
  "feat/terrain-v19-snow-biome-20261114": "05be1b6e507e77a5508c321598b10a03d71de4a3",
  "feat/g09-v32-final-animation-pass-20261114": "bace8dfea3c5e6bcfde986b729b05bcbadf50bed"
};
function generate(original,source,pins){
  const need=(v,m)=>{if(!v)throw Error(m)};
  const sha=/^[a-f0-9]{40}$/;
  need(sha.test(source),'source pin');
  const start='  build:\n',end='\n  deploy:\n';
  need(original.split(start).length===2&&original.split(end).length===2,'public build/deploy boundary');
  let b=original.slice(original.indexOf(start),original.indexOf(end));
  const replace=(a,v)=>{need(b.split(a).length===2,'missing or ambiguous anchor: '+a.slice(0,100));b=b.replace(a,v)};
  const section=(a,z,v)=>{need(b.split(a).length===2&&b.split(z).length===2,'section anchor '+a.slice(0,80));const x=b.indexOf(a),y=b.indexOf(z);need(x<y,'section order');b=b.slice(0,x)+v+b.slice(y)};
  replace("    if: github.event_name != 'workflow_run' || (github.event.workflow_run.conclusion == 'success' && github.event.workflow_run.event == 'push')\n","");
  replace("    timeout-minutes: 120 # Extra real WebGL inspection modes; individual test deadlines unchanged.\n","    timeout-minutes: 180\n    env:\n      SFX_QA_SOURCE: "+source+"\n");
  // Pin the actual historical inputs rather than resolving mutable art branches.
  let selected=0,policy=0,history=0;
  b=b.replace(/^          ref: (.+)$/gm,(line,ref)=>{
    if(ref.startsWith("${{ github.event_name == 'pull_request'")){selected++;return "          ref: "+source}
    if(ref==="${{ github.workflow_sha }}"){policy++;return "          ref: "+source}
    if(sha.test(ref))return line;
    need(Object.hasOwn(pins,ref)&&sha.test(pins[ref]),'unresolved historical ref '+ref);
    history++;return "          ref: "+pins[ref];
  });
  need(selected===1&&policy===2&&history===7,'unexpected checkout inventory');
  b=b.replaceAll('GITHUB_SHA','SFX_QA_SOURCE');
  replace("          STUDIO_WORKFLOW_SHA: ${{ github.workflow_sha }}","          STUDIO_WORKFLOW_SHA: "+source);
  // Only a deliberate branch-local launch receipt can trigger this job.
  const authorization=[
    '    steps:',
    '      - name: Read exact private launch receipt',
    '        uses: actions/checkout@v4',
    '        with:',
    '          ref: ${{ github.sha }}',
    '          sparse-checkout: qa/sfx-composed-studio-launch.json',
    '          sparse-checkout-cone-mode: false',
    '          persist-credentials: false',
    '      - name: Require private exact-source launch authorization',
    '        run: |',
    '          python3 - <<\'PY\'',
    '          import json, os',
    '          from pathlib import Path',
    '          launch=json.loads(Path("qa/sfx-composed-studio-launch.json").read_text())',
    '          assert type(launch.get("schema")) is int and launch=={"schema":1,"status":"ready","source_commit":os.environ["SFX_QA_SOURCE"]}',
    '          PY',
    ''
  ].join('\n');
  replace("    steps:\n",authorization);
  replace("          rm -rf hq-android-v15\n",[
    '          test "$(git -C hq-android-v15 rev-parse HEAD)" = "$SFX_QA_SOURCE"',
    '          bash hq-android-v15/tools/sfx_composed_private_gate.sh prepare hq-android-v15',
    '          rm -rf hq-android-v15',''
  ].join('\n'));
  replace("          cp g09-unified-source/scripts/ui/UnitArtStudioWeb.gd scripts/ui/UnitArtStudioWeb.gd\n","          cp g09-unified-source/scripts/ui/UnitArtStudioWeb.gd scripts/ui/UnitArtStudioWeb.gd\n          bash /tmp/tarvoka-sfx-composed-private/sfx_composed_private_gate.sh overlay\n");
  // The shared audio helper performs the original import + native M08,
  // M02 and M06 checks itself, plus audio bake and regression tests.
  section("          /tmp/Godot_v4.3-stable_linux.x86_64 --headless --editor --path . --import --quit 2>&1 | tee /tmp/studio-pages-import.log\n","          if test -f /tmp/tarvoka-m04-pages.sh; then bash /tmp/tarvoka-m04-pages.sh native; fi\n","          bash /tmp/tarvoka-sfx-composed-private/sfx_composed_private_gate.sh native\n");
  section("          # Test the FINAL assembled shared scene, after historical overlays\n","          if [ -s scripts/ui/A08BomberV1.gd ]; then\n            timeout 180s xvfb-run","          # M02/M06 original native gates were run by shared_audio_pages_gate.sh native above.\n");
  replace("          touch build/web/.nojekyll\n","          bash /tmp/tarvoka-sfx-composed-private/sfx_composed_private_gate.sh pack\n          touch build/web/.nojekyll\n");
  const identityEnd="          bash --noprofile --norc -e -o pipefail \"$script\"\n";
  replace(identityEnd,identityEnd+[
    '',
    '      - name: Preserve exact unpublished diagnostic package before browser validation',
    '        id: private_diagnostic',
    '        env:',
    '          EXPECTED_SOURCE: ${{ steps.studio_identity.outputs.source_commit }}',
    '          EXPECTED_BUNDLE: ${{ steps.studio_identity.outputs.bundle_sha256 }}',
    '        run: bash /tmp/tarvoka-sfx-composed-private/sfx_composed_private_gate.sh archive',
    '      - name: Archive exact untested diagnostic package and M06 checkers',
    '        uses: actions/upload-artifact@v4',
    '        with:',
    '          name: tarvoka-composed-untested-diagnostic-web',
    '          path: build/qa/sfx-private-diagnostic/',
    '          if-no-files-found: error',
    '          retention-days: 14',
    '      - name: Measure A06 and M04 real shared Web Audio independently',
    '        id: audio_a06_m04',
    '        continue-on-error: true',
    '        env:',
    '          EXPECTED_SOURCE: ${{ steps.studio_identity.outputs.source_commit }}',
    '          EXPECTED_BUNDLE: ${{ steps.studio_identity.outputs.bundle_sha256 }}',
    '        run: bash /tmp/tarvoka-sfx-composed-private/sfx_composed_private_gate.sh a06-m04',
    '      - name: Measure A04 real shared Web Audio independently',
    '        id: audio_a04',
    '        continue-on-error: true',
    '        env:',
    '          EXPECTED_SOURCE: ${{ steps.studio_identity.outputs.source_commit }}',
    '          EXPECTED_BUNDLE: ${{ steps.studio_identity.outputs.bundle_sha256 }}',
    '        run: bash /tmp/tarvoka-sfx-composed-private/sfx_composed_private_gate.sh a04',
    '      - name: Archive private composed audio evidence even on failure',
    '        if: always()',
    '        uses: actions/upload-artifact@v4',
    '        with:',
    '          name: tarvoka-composed-private-audio',
    '          path: |',
    '            build/qa/a06-m04-audio/',
    '            build/qa/a06-m04-audio-native/',
    '            build/qa/a04-composed-audio/',
    '            build/qa/sfx-web-pack.json',
    '            /tmp/tarvoka-sfx-evidence/',
    '            /tmp/studio-pages-sfx-*.log',
    '          if-no-files-found: warn',
    '          retention-days: 14',''
  ].join('\n'));
  const m02a="      - name: Verify M02 in the exact shared WebGL package before publication\n";
  const m02z="      - name: Archive exact M02 browser auditor for public replay\n";
  section(m02a,m02z,[
    m02a.trimEnd(),
    '        id: m02_browser',
    '        shell: bash',
    '        env:',
    '          EXPECTED_SOURCE: ${{ steps.studio_identity.outputs.source_commit }}',
    '          EXPECTED_BUNDLE: ${{ steps.studio_identity.outputs.bundle_sha256 }}',
    '          M02_STUDIO_BASE: http://127.0.0.1:8142/',
    '        run: bash /tmp/tarvoka-sfx-composed-private/sfx_composed_private_gate.sh m02',''
  ].join('\n'));
  const pub="      - name: Upload GitHub Pages web site\n        uses: actions/upload-pages-artifact@v3\n        with:\n          path: build/web/\n          retention-days: 7\n";
  replace(pub,[
    '      - name: Require all independent private audio gates',
    '        if: always()',
    '        env:',
    '          A06_M04: ${{ steps.audio_a06_m04.outcome }}',
    '          A04: ${{ steps.audio_a04.outcome }}',
    '          M06: ${{ steps.m06_browser.outcome }}',
    '          M02: ${{ steps.m02_browser.outcome }}',
    '          A03: ${{ steps.a03_browser.outcome }}',
    '        run: |',
    '          set -euo pipefail',
    '          test "$A06_M04" = success',
    '          test "$A04" = success',
    '          test "$M06" = success',
    '          test "$M02" = success',
    '          test "$A03" = success',
    '          test -s build/qa/a03-browser/receipt.json',
    '          grep -F "PASS A03 REAL WEBGL" build/qa/a03-browser/browser.log',
    '          test -s /tmp/studio-pages-sfx-shared_naval.log',
    '          grep -Fx "SFX shared naval Studio: failures=0" /tmp/studio-pages-sfx-shared_naval.log',
    '          if grep -E "SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|ObjectDB instances leaked|resources still in use" /tmp/studio-pages-sfx-shared_naval.log; then exit 1; fi',
    '          test -s build/qa/a06-m04-audio/receipt.json',
    '          test -s build/qa/a04-composed-audio/receipt.json',
    '          test -s build/qa/m06-browser/independent-pause-replay.json',
    '          python3 - <<\'PY\'',
    '          import json, os',
    '          from pathlib import Path',
    '          root=Path("build/qa/sfx-private-diagnostic")',
    '          frozen=json.loads((root/"receipt.json").read_text())',
    '          current=json.loads(Path("build/web/studio-version.json").read_text())',
    '          replay=json.loads(Path("build/qa/m06-browser/independent-pause-replay.json").read_text())',
    '          assert frozen["status"]=="UNTESTED_DIAGNOSTIC_PACKAGE" and frozen["release_approved"] is False',
    '          assert frozen["source_commit"]==current["source_commit"]==os.environ["SFX_QA_SOURCE"]==replay["source_commit"]',
    '          assert frozen["bundle_sha256"]==current["bundle_sha256"]==replay["bundle_sha256"]',
    '          assert replay["status"]=="PASS" and replay["role"]=="submarine" and replay["pause_dispatch_schema"]==1 and replay["verified_dispatches"]==6 and len(replay["windows"])==24',
    '          PY',
    '          python3 /tmp/tarvoka-sfx-composed-private/archive_sfx_web_candidate.py verify build/qa/sfx-private-diagnostic --source "$SFX_QA_SOURCE" --bundle "$(sha256sum build/web/index.pck | cut -d" " -f1)"',
    '          test -s build/qa/m02-browser/pause/independent-pause-replay.json',
    '          test -s build/qa/sfx-web-pack.json',
    '      - name: Archive exact unpublished shared Studio root package',
    '        uses: actions/upload-artifact@v4',
    '        with:',
    '          name: tarvoka-composed-private-web-package',
    '          path: |',
    '            build/web/index.*',
    '            build/web/studio-version.json',
    '            build/web/a04-qa-identity.json',
    '          if-no-files-found: error',
    '          retention-days: 14',''
  ].join('\n'));
  const header=[
    '# Generated private QA derivative of the exact existing Studio publisher.',
    '# Do not merge as a public deployment workflow. No Pages permissions or actions.',
    'name: TARVOKA private composed Studio audio QA',
    'on:',
    '  push:',
    "    branches: ['qa/sfx-m06-pause-dispatch-20261215']",
    "    paths: ['qa/sfx-composed-studio-launch.json']",
    'permissions:',
    '  contents: read',
    'concurrency:',
    '  group: tarvoka-private-composed-audio',
    '  cancel-in-progress: false',
    'jobs:',''
  ].join('\n');
  const out=header+b;
  need(!/uses: actions\/(?:deploy-pages|upload-pages-artifact|configure-pages)@|pages: write|id-token: write|^  deploy:/m.test(out),'publication action or permission');
  need(!/^\s+ref: (?:main|feat\/|art\/|\$\{\{ github\.workflow_sha)/m.test(out),'moving source ref');
  need(out.length<490000,'workflow size budget');
  return out;
}
function main(args){if(args.length!==2)throw Error('usage: node generate_sfx_composed_qa.cjs PUBLIC_WORKFLOW OUTPUT');const raw=fs.readFileSync(args[0]);const actual=crypto.createHash('sha1').update('blob '+raw.length+'\0').update(raw).digest('hex');if(actual!==BASE_BLOB)throw Error('public workflow changed; review anchors before generation');fs.writeFileSync(args[1],generate(raw.toString('utf8'),SOURCE,PINS),{flag:'wx'});}
module.exports={generate,SOURCE,PINS,BASE_BLOB};
if(require.main===module)main(process.argv.slice(2));
