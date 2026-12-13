# TARVOKA — Audio SFX V1 (2026-12-13)

Scope: all sound effects, no music. Dedicated branch; preserve APCWeaponAudioV8 and other agents' native rigs. Base 152393b8dd1d9369fa3798370fb965f15c036dbf.

## Delivery
- 43 profiles: all 32 combat roles and additional studio aliases/infantry variants. Entries explicitly map movement, default weapon, hit material and special cue. Not a modification of gameplay or equipment.
- 52 original procedural candidate cues, shared across factions, PCM 22.05 kHz mono; lazy cached, local deterministic RNG, bounded eight-player pool. No imported sound copyright. Distinct light rifle, mounted weapon, autocannon, heavy gun, air/sea powerplants. Numerical tests authored; ear/Android validation pending.
- Tactical board integration at already filtered move/attack/camp receipts; no hidden source sound; no previews or failed orders. Generic timing only (impact +0.16 s, counter +0.32 s), not certification of native rig muzzle/impact times.
- Public weather rain and snow-wind with rain-only intermittent thunder (presentation only; no new gameplay weather state). Rain thunder is a candidate creative decision, not yet approved. Wind/waves/fire and UI/utility cues exist but are not wired.
- The 3D studio published scene is composed using publishing overlays. Do not claim published studio audio or modify competing art branches. Existing APC V8 audio must not be doubled. Native 3D timing is pending.
- Source-only synthesis is a first-pass library, not commercially approved final sound. No listening test, physical device, or Godot run in this connector environment.

## Matrix (candidate, not final loadout)
| Role | Movement | Weapon | Impact | Special |
|---|---|---|---|---|
| line | step_grass | rifle | impact_soft |  |
| scout | step_grass | rifle | impact_soft |  |
| bulwark | engine_tracked | tank_cannon | impact_metal |  |
| piercer | step_grass | rocket | impact_soft |  |
| artillery | engine_tracked | artillery | impact_metal |  |
| assault | step_grass | rifle | impact_soft |  |
| engineer | step_grass | rifle | impact_soft | repair |
| apc | engine_wheeled | mounted_mg | impact_metal | ramp |
| ifv | engine_tracked | autocannon | impact_metal | ramp |
| tank | engine_tracked | tank_cannon | impact_metal |  |
| spg | engine_tracked | artillery | impact_metal |  |
| mlrs | engine_wheeled | rocket_salvo | impact_metal |  |
| mobile_aa | engine_tracked | autocannon | impact_metal | radar |
| sam | engine_wheeled | missile | impact_metal | radar |
| ew | engine_wheeled |  | impact_metal | ew |
| logistics | engine_wheeled |  | impact_metal | supply |
| uav_recon | drone_rotor |  | impact_airframe | radar |
| fpv | drone_rotor |  | impact_airframe |  |
| loitering | drone_rotor |  | impact_airframe |  |
| ucav | jet_light | missile | impact_airframe |  |
| attack_heli | rotor_heavy | autocannon | impact_airframe |  |
| transport_heli | rotor_heavy |  | impact_airframe | ramp |
| fighter | jet_light | missile | impact_airframe |  |
| bomber | jet_heavy | bomb_release | impact_airframe |  |
| patrol | boat_light | mounted_mg | impact_metal |  |
| missile_boat | boat_light | missile | impact_metal |  |
| corvette | ship_heavy | naval_cannon | impact_metal |  |
| frigate | ship_heavy | naval_cannon | impact_metal | sonar |
| destroyer | ship_heavy | naval_cannon | impact_metal | sonar |
| submarine | submarine | torpedo | impact_water | sonar |
| landing_ship | ship_heavy |  | impact_metal | ramp |
| usv | boat_light |  | impact_water |  |
| infantry_urban | step_urban | rifle | impact_soft |  |
| infantry_defense | step_grass | rifle | impact_soft |  |
| infantry_antitank | step_grass | rocket | impact_soft |  |
| infantry_engineer | step_grass |  | impact_soft | repair |
| infantry_sniper | step_grass | sniper | impact_soft |  |
| infantry_logistic | step_grass |  | impact_soft | supply |
| infantry_medic | step_grass |  | impact_soft | medical |
| infantry_commando | step_grass | rifle | impact_soft |  |
| aa_mobile | engine_tracked | autocannon | impact_metal | radar |
| ew_mobile | engine_wheeled |  | impact_metal | ew |
| logistics_mobile | engine_wheeled |  | impact_metal | supply |

## Resume
1. Check dedicated SFX workflow and correct failures before merge; inspect actual output with speakers/headphones and Android lifecycle; add persistent SFX and ambience volume/mute options before release.
2. Audit actual publishing overlays and action clocks. Use native muzzle flash/projectile release, target hit, ramp endpoints, footsteps/rotors, damage/fire/destruction. Do not use generic fixed timings for commercial certification. Explicitly prevent double playback with APC V8.
3. Complete current native inventory including G13 scan/air/ground, G11 salvo/slow/cooldown, infantry ten variants and work animations, A01/A02 flight/consumption, A05 rotor and missile rig, A06 transport, A07/A08, M01/M03/M05/M07 and future variants; extend on every art merge. Damage stages 0–3 silent as preview selection unless actual damage event; destroyed stage one shot only.
4. Wire building capture/construction/repair/supply, naval water/waves, terrain-specific steps, environmental fire, UI and feedback; no music. Add source provenance and acoustic review to each cue.
5. Verify fog masking, rapid orders, reload/scene exit, pause/background, hidden UI, Web autoplay user gesture, mix headroom and mobile performance. The dedicated branch remains unmerged until CI and review.

## Native clock increment
- Added four candidate sound designs (56 total): rocket pulse, autocannon pulse, bay servo, debris.
- New normalized clock is advanced directly by real studio playback, not wall-clock delays. It handles crossing skipped frames and slow motion, and cancels on role changes or Quick Stop. Source hooks: G11 exact 12 launch times from G11SequentialSalvoV8 constants; HAT-29 exact missile release and gun-flash start times; HAT-29 explosion phases; base G09 native tank; APC motion/ramp/hits, explicitly no duplicate of the existing six-shot APC audio; A08 bay motion and impact (bay servo timing is candidate, no pretend bomb release). Remaining studio and battle unit clocks pending. No public deployment made.
- Added headless contracts for no sound before launch, exactly-once emission, skipped frames, cancel, existing APC ownership, no fictional payload release. Need actual Godot and audible QA.

## Mix / material / audition increment
- Added body fall, sinking hull, airframe crash, track clank (60 total candidate cues). Known explosives and consumable drones now have an explosive impact even if the target survives; hidden sources retain material-only impact, and counter impacts only follow a visible firing origin. Legacy infantry gets a fallback profile without changing saved roles.
- Separate persistent SFX and ambience buses with native 0–100% sliders in the fifth home Settings tab. Existing P06 audio uses SFX bus without modifying its waveform or shot clock. Default mix 80% effects, 65% ambience; independent of music and save data. Existing display settings retained. No in-battle sound sliders yet.
- SFX QA can export every actual engine waveform as WAV (`-- --export-sfx`); CI uploads audition library. Dedicated numerical tests also cover material-specific destruction, consumable impact, mixer validation and cancellation. Listening test and actual Godot run pending.

## Expanded Studio / lifecycle increment
- 62 candidate cues. Added single rifle report for one preview recoil (not a fake automatic burst), optical servo for unarmed recon drone. Connected actual Studio pose tick for A01/A02, A07, G15, G16 and infantry variants (including medic, sniper and logistic). A07 attack and hit use flash thresholds 0.14 and 0.04 from UnitModels3D; infantry gait, support contacts and drone hit/wreck markers are provisional and need individual inspection. No fabricated attacks for unarmed roles. A02 D4 uses its actual wreck tween; A01 D4 still pending. Native sound does not yet cover all naval, G13, engineer-specific or damage-stage actions.
- Suspend and clear queued audio on Android application pause; resume permits new audio only. Suppress tactical receipts when the board is hidden. Added coverage assertions, still awaiting Godot CI and ear review.

## Audition and naval / AA increment (2026-12-13)
- Switched bank noise to explicit portable 32-bit LCG (seed derived from cue name, no engine RNG dependency) for a reproducible external reference render. Existing 62 cue designs retained. Local companion WAV export checked sample peaks, endpoints, and 2,665,394 PCM bytes. Not a Godot output capture; engine comparison pending. Eight illustrative timing sequences have audition-adjusted gains, not the game mix.
- G13 Studio scan/move and native ground/air/rear fire callbacks use phase clock derived from V4 cadence and visible muzzle phase rule. Engineer V6 hinge plays only when there is real travel in either direction. M03 native controls emit cannon at first visible flash and impacts at first observed flash/wave; M07 native controls play ramp, impacts, continuous ship engine and sinking sounds, including automatic gate closure before navigation. M07 remains unarmed. Both panels stop audio on stop/detach or damage selection. Naval engine resumes only on a new explicit movement after app pause. Existing native poses unchanged; exact ear review pending.
- Next: verify all new code in Godot CI (previous jobs queued), compare real PCM export with external reference, fix failures, wire remaining M01/M05 and all actual battle 3D events, damage-stage and environmental sounds. No deployment or merge before validation.

## Reproducible audiovisual evidence
- Added tools/export_sfx_reference.py (stdlib-only portable renderer reads the actual bank, validates sample count/peaks/endpoints and checks against Godot export when supplied). CI compares PCM rather than trusting a separate synthetic mock.
- Added tests/capture_sfx_native_studio.gd and a dependent Movie Maker job. Eight native action clips are requested: G11, HAT-29, Bastion, A07, A08, G13, M03 and M07. The first six use the real source Studio scene and native animation catalog; naval clips use actual native panel and model in an explicitly separate QA viewport because Pages publishing overlays are separate. Actual playback emits an evidence signal, G11 requires exactly 12 reports, and all AVI tracks must contain audible signal before MP4 conversion. No public release/deployment. Godot 4.3 and its capture job not run locally; artifacts do not yet exist.
- The user's local HTML audition and WAV bundle are reference renders, not fabricated native capture. Existing master/music settings not changed. Resume from native engine CI output and compare PCM; record/listen and correct defects before any merge.

## Unified Pages dependency repair and native-control contracts
- Audited actual .github/workflows/tarvoka-3d-pages.yml: it copies Bastion and naval panels from the selected main/PR snapshot, then overwrites the base inspector with a pinned approved G09 V32 branch. Without additive repair, inherited SFX helpers and audio dependencies would be absent, breaking the viewer. Added exact-snapshot audio copy and an anchor-checked Python overlay that preserves the approved G09 inspector and injects only the SFX helpers/clock hooks. Seven critical pinned source anchors verified against the existing G09 branch; no art source replaced. Actual staged build and public WebGL playback still pending. Legacy source revisions without audio remain supported.
- Added separate cue_requested (headless request only) and cue_started (playback call only) diagnostics, plus native M03/M07 request timing tests: early flash silence, no duplicate reports, gate closure before propulsion, no gun for M07, destroyed and detached model denial. G09 distinct V30 hit aliases added. Local 62 WAV + 8 sequence archive integrity passed; embedded HTML verified in Chromium with playback clock, filters/search, all 12 G11 markers and 390px layout. Browser file:// blocked by local admin policy; tested the same HTML content directly, not a public deployment.

## Live battle SFX ownership (G11 and G13)
- Shared the existing TouchBoard player between 2D and the live 3D map, using a weak owner and same-confirmation deferred queue of already visibility-filtered receipts. Native sound may replace only a matching pending public unit ID/role/action after its actual controller accepts playback. Detached previews, rejected actions, hidden origins, and non-native AI receipts keep the old safe fallback. Target damage/counter feedback remains generic and audible; G11 generic impact moves after the first launch (not a claimed projectile collision time).
- G11 native battle controller uses its own absolute launch constants (12 shots, first 0.20 s, 0.096 s spacing), not the distinct Studio timing. G13 uses its native air-fire phase clock. Both bind the one shared player only after confirmation, use the correct chassis sound, cancel only their owned movement voice via generation handles, and release on stop/tree exit. No changes to tactical calculations. Existing unclaimed roles retain generic audio.
- Corrected tracked G11 / wheeled G13 profiles, chronological delayed cue playback, and headless weather clearing queued test events. Added receipt suppression and fallback assertions. Native map lifecycle/clock end-to-end tests and actual engine run pending; no deployment.

## Acoustic V2 / loop continuity and live clock regression coverage
- Replaced artificial quiet endpoints on all 15 sustained cues with 55 ms smooth crossfade from a continuous extension of the waveform. Motor oscillator frequencies use integer cycle counts over each loop. Five environmental cues now have distinct rain-drop, sparse fire-crackle, soft snow-wind, rolling breaker and gust textures. One-shot effects retain their previous design. Portable renderer updated with the same equations and regression checks.
- Local independent reference render: all 62 WAVs, 2,665,394 PCM bytes; 15 loops pass natural seam-jump and >15% seam/overall RMS contracts (lowest 17.94%); all one-shots retain zero endpoints and all cues meet peak limits. Local library V2 includes nine timing examples and five A/B comparisons. Native PCM parity, actual ear review and Godot tests still pending.
- Added live-board tests for correct owner/unit/action, one claim, unclaimed fallback, hidden-origin material only, actual G11/G13 native models and exact marker count, hidden owner cancellation and close clearing. Reset clears queued receipts; native controllers hold weak view owner and stop their movement voice if hidden. All changes remain presentation only. No public deployment.

## Live battle ownership extended to native air/naval animations
- Added reusable weak SfxNativeLeaseV1: shared board mixer, one owned movement handle, cancels on hidden owner/exit. M01 movement and first visible firing phase; A07 flight and native 0.14 attack marker; A08 flight; M03 per accepted public move and first gun flash; M07 accepted movement (never a gun). Claims only match pending public source/role/action and accepted controller; other roles and unmatched AI retain fallback.
- A08 confirmed player payload: only when the existing public target pulse is successfully constructed, replace generic launch and primary hit with sound at the actual visible payload pulse. Do not invent a bomb-release effect in bay animation. Preserve separate destruction and counter cues; retain fallback if no payload effect, including camp attacks. AI payload remains generic until its distinct shorter clock can be verified. No attack/HP/range rules or native pose geometry changed.
- Added helper to exact-snapshot Pages dependency copy. Native validation pending; use headless contracts and Movie Maker artifacts when runners execute. Continue with target hit/wreck timing and other unit families after validation.

## Audio lifecycle and confirmed service feedback
- Player scope epoch invalidates all existing native leases on stop/reset/pause. Weak owner plus epoch prevents old callbacks from producing sound after switching view or resuming Android. Clear deferred board receipts on local-player handoff and game reset. Fast AI no longer floods the mixer with compressed action feedback; detailed public playback retains existing fog masking.
- Successful human camp deployment, resupply, production and visible own captures now have brief repair/supply/confirmation/capture cues. No audio for rejected orders or hidden enemy service actions. These are confirmation cues, not claimed physical animation sync. Generic foot movement uses two contacts, road/wet ground/snow surface mapping; chassis profiles unchanged from previous increment.
- Opportunistic one-cue-per-0.20-second bank warmup while no queued/due effects; disabled by battery saver and headless. Static shared cache retains the verified 2.67 MB PCM budget. Device frame-time benefit not measured. Added epoch, payload suppression and surface tests. V2 HTML passed Chromium playback/filter/9 timeline/5 A-B checks at 390px; 84 ZIP entries verified. Godot unavailable locally (external DNS blocked), CI still queued at last check. No main merge or deployment.

## V3 layered weapons and priority mixer
- Redesigned 18 impulses with separate short crack, low pressure, diffuse tail, mechanical ring and short reflection; rocket family adds a modulated propulsion texture. All durations, IDs, 15 seamless loops and other 44 effects preserved. Portable reference renderer reads the exact new layer table and mirrors equations. Local render: 62 cues, 2,665,394 PCM bytes, all peaks in range and one-shot endpoints zero; 18 changed and 44 byte-identical to V2. Local A/B at equal gain and six illustrative sequences, not native captures. Ear acceptance pending.
- Bounded priority voice selection: free slot first, then oldest lowest eligible priority; footsteps/loops cannot steal destruction or firing voices. Destruction/impact tiers protect critical events under burst load. Fixed pitch for loops to preserve timbre, generation metadata set before actual playback diagnostic. Added pure allocation and layer contract checks. No tactical rules or art changes. Godot CI remains unexecuted.

## Studio native damage clocks and audiovisual evidence coverage
- HAT-29 V14 has three actual spark children, at .13/.31/.49; added missing third impact. A01 V6 fall reaches ground at .78, A02 settles at .85 (candidate sound placement), G16 V4/V5 progressive damage reveals left panel at .40, right at .60, sparks/smoke at .80; synchronized corresponding cues with actual native ticks. Static stage selection remains silent except explicitly animated wrecks. Scope epoch and visibility guard in source base inspector (also extracted by existing pinned Pages overlay); category and manual stop cancel. New small actual-bank cue readout in unified animation tab, not a claim of audio output for external APC native player.
- Movie capture expanded from eight to thirteen cases: HAT-29 ricochets, A01/A02 destruction, G16 progressive wreck and tank shot. Capture logs actual started cues with relative frame indices; A01 and helicopter assert exact reports. Isolated shell per case so one failure does not prevent other recordings, but job still fails and uploads evidence. No recordings yet: CI queued. Keep public viewer unchanged until successful build and audible review.

## Native naval target impacts
- Added a second, independently matched claim for surviving public target impacts (M01/M03/M07). The exact target ID/role must match a pending confirmed receipt and the native hit controller must accept playback. Existing launch/counterfire and destruction remain independent; A08's separate payload ownership is excluded. Central public_impact_cue is shared by native and generic paths, so hidden origins expose only target material, never weapon signature or severity-derived information.
- M03 emits once at native readable impact phase; M01/M07 emit once on their existing first visible impact frame, including delayed-frame recovery. No new model, order, HP or timing rule. Rejected/unclaimed actions retain old fallback. Added owner/target/role, hidden origin and destruction regression cases. Other native hit/wreck roles remain on generic fallback pending Godot validation. All tests pending on queued runners.
- Local V3 HTML tested in Chromium: 62 searchable effects, six sequences, 18 A/B comparisons, 12 G11 markers, audio playback and 390px no overflow. No real native movie artifact yet.

## Concurrent main reconciliation — A08 V1.11.0
- Main advanced from 152393b8dd1d9369fa3798370fb965f15c036dbf to 44745272b900d11a8b938542c2e4030b83b301d4 with the approved A08 V1.11.0 production merge (#1756). Computed full recursive tree differences; only BastionStudioAdapter.gd and tarvoka-3d-pages.yml overlap. Reapplied audio additions on top of current main using unique adjacent anchors. One A08 tick anchor deliberately places the audio hook immediately after the real pose and preserves the new door-peak provenance telemetry. Every current-main line in both overlap files remains intact in order, and all other paths use exact source blobs. Merge commit has both parents; no force, no main write. Native tests remain queued. Continue from this reconciled snapshot before any further merge/publish.

## Native destruction: sinking hull and ground contact
- Added separate public defeated-target claim after the actual wreck is accepted (M01/M03/M07/A07/A08). Retains original launch, initial impact and counter feedback; only replaces the generic destruction tail. No claim for surviving targets, wrong IDs, other viewers, or unaccepted visuals. Existing A08 payload ownership remains separate. Naval cues start at 24% of the existing 1.7 s sink; aircraft crash cues at actual ground contact. Weak lease has a one-shot marker and is carried in the existing visual entry where refresh support exists; no repeated playback after a same-board rebuild. M01 also checks public cell/viewer for audio. No changed geometry or gameplay state. Added contract tests for target identity, single claim, preserved material and one-shot cursor. Native engine and audible validation still pending.

## V3.1 material acoustics
- Eight revised one-shots: impact_soft, body_fall, impact_metal, impact_airframe, impact_water, impact_structure, debris and sinking_hull. Separate transient, damped pressure, inharmonic resonance and diffuse scatter; water effects use modulated spray texture, sinking hull has gliding modal creak and wash. Exact previous duration, IDs and cache budget; all other 54 cues byte-identical in local reference to V3. Both GDScript and portable Python use the same coefficient table and equations. Local render validated 62 files, zero one-shot endpoints, peaks 150–26000, 2,665,394 PCM bytes, minimum revised RMS difference from V3 3159.48. ZIP integrity passed (87 entries), includes eight matched-gain A/B pairs and six illustrative timeline sequences (not native captures). Engine parity/ear review pending.

## Biome ambience and direct wreck regression suite
- Reuse the existing ambience voice for public biome background (coastal waves, winter snow-wind, dry canyon/desert wind); explicit rain/snow take precedence. Temperate/urban remain quiet pending dedicated assets. Smooth sequential fade-out/fade-in, no additional voice. Preserve thunder only during rain. Stop repeated inactive-frame epoch invalidation. Added pure cue routing and idle epoch assertions.
- Added direct five-controller headless wreck test with actual M01/M03/M07/A07/A08 models, including M03/A08 transfer and delayed-frame ground contact. Audio-owned aircraft preserve one ground-contact pose when a stalled frame would otherwise expire the entire effect; no change to unowned visual fixtures, physics or rules. CI now avoids duplicate push+PR runs, cancels obsolete runs of this workflow only, independently runs movie job and uploads available WAV/PCM evidence even on failure. Tests authored, not executed locally; Godot remains unavailable.

## Concurrent Android diagnostics reconciliation
- Main advanced to 21e0b7f941c0a9cb4ee0db0898ac844d603df8ee with Android lifecycle diagnostic tools and host CI. Full-tree comparison against 44745272b900d11a8b938542c2e4030b83b301d4: four main-only paths, zero overlap with the 34 audio paths. Exact blobs copied into a two-parent merge on the audio branch only. No writes to main. Last independent Godot SFX run queued; native evidence still pending. Resume from the merged branch, validate engine outputs and complete unowned target/counterattack destruction and remaining native clocks.

## Public counterattack casualty audio
- Capture actual public attacker HP before/after a committed counterattack; only a living attacker reduced to zero with positive counter damage qualifies. Exclude a consumed one-use unit and hidden origins. Counter impact uses the same public material/weapon rule as the forward exchange. A separate counter-wreck claim is matched by exact visible attacker ID/role and accepted native wreck controller for M01/M03/M07/A07/A08; only the tail is replaced, not the counterfire or impact. All other roles retain the material-specific fallback; avoid a duplicate identical blast. Added headless request assertions for fallback, survivor, consumption, wrong owner/role, hidden origin and once-only ownership. Native timing/ear review remains pending. No tactical changes or production deployment.

## Burst scheduling and voice priorities
- Preserve the eight effect voices and 24 pending-event budget. Every native and generic weapon report has consistent combat priority, ambient thunder remains below combat, and a new higher-priority delayed cue may evict only the latest event of the lowest eligible priority. Equal/lower priority cannot displace existing destruction. Reject unknown cues and non-finite scheduling; clamp negative delays to next tick. Added bounded queue, rejection, ordering and priority contract assertions. No PCM or mechanics change. Native execution pending.

## Deterministic dispatch and cancellation hardening
- Equal-time queued cues use an explicit enqueue serial, not unspecified sort stability. A stop/reset triggered during an accepted-request callback cancels the already extracted due batch, prevents old delayed combat/footstep events from being added, and prevents a stale playback handle after a started-cue callback. Reject nonfinite immediate inputs; defer clip synthesis until a voice slot is available. Added headless regression assertions for each case. No PCM, model or tactical changes; Godot validation remains queued.

## Concurrent M07 V16 reconciliation
- Main snapshot c912df61d8864227d70da8399719b1d2eb1cb3a4 contains the M07 V16 inspection publication. Full recursive tree comparison against 21e0b7f941c0a9cb4ee0db0898ac844d603df8ee: 22 main paths, 34 audio paths, only shared Pages workflow overlaps. Preserve all 21 independent main paths as exact Git blobs/modes; reapply the 24 additive audio lines through four unique source anchors on the current workflow, verifying every main line remains in order. Two-parent merge on audio branch only; no main write, no force. Native CI and listening remain pending.

## Native surviving aircraft and counter impact clocks
- Bind A07/A08 surviving target impacts only after accepted public native controller playback. A07 uses the actual flash threshold (>0.04 of 0.48 s); A08 uses its actual first visible impact phase, including detailed AI when the matching receipt is still available. Recover crossed markers on stalled frames; one lease per hit. Generic fallback remains when not claimed. Separate public counter-impact claim for existing M01/M03/M07/A07/A08 native reactions, independent of counter launch and destruction; no hidden origin, no consumable or defeated participant claim. Exclude A08 primary payload as before. Added live receipt and real model headless tests. Native engine execution pending; no art or gameplay changes.

## Offline native listening page
- Added a reproducible standalone Spanish HTML audition generated from the actual exported WAV files, with one player, search, loop filtering/repeat, exact durations, peaks and SHA-256 per embedded file. Native mode requires every bank cue; portable reference subset mode is explicitly labelled non-native. CI runs packaging contracts and uploads the listening page independently of later PCM parity results when all WAVs are available. No external media, no autoplay, no public viewer deployment. Native CI pending.

## Authoritative public receipt regression and independent CI diagnostics
- Cap reverse damage by both committed result and observed HP loss. Add direct `_record_attack_effect` tests for overkill, no loss, consumed unit and actual fog visibility with downstream native claims and mixer requests. Separate engine import from test execution so independent native suites continue after another suite fails; preserve individual logs and attempt PCM parity/listening packaging when WAVs exist. Overall job remains failed when any contract fails. Local portable subset audition: 12 V3.1 cues and three illustrative mixes; all 15 embedded WAV hashes/formats, ZIP integrity, JS syntax and Chromium mobile playback/search/filter/loop/stop passed. Not a Godot capture or acoustic approval. Native runs still queued.

- Static follow-up: authoritative Rules only accepts 10x8, 24x18 or 40x30 maps, so the real fog fixture uses 10x8 instead of an invalid 5x5. Native engine download is also independent of the portable packaging step once checkout succeeds.

## Deferred board receipt scope hardening
- Stamp queued 3D receipts with the current mixer epoch; native action/hit/wreck claims reject stale epochs. Deferred flush drops old receipts after pause/reset even when the same view is already visible again, and stops a previously extracted batch if a synchronous cue callback changes ownership or scope. New events remain accepted in the new scope. Added regression assertions for stale claim, stale flush, cancellation during batch and fresh receipt. No change to public combat records, game state or PCM. Godot validation pending.

## V3.2 biome acoustics (parallel follow-on branch)
- Five new original cues: forest_air, urban_air, desert_air, step_sand, step_gravel. All six approved visual biomes now route to distinct ambient beds; explicit rain and snow override them. Quiet non-identifying textures, no synthetic voices, traffic or birds. Public destination biome and terrain choose infantry contacts, including snowy visual ground, road, rain, mountain/canyon and desert; vehicle engines remain unchanged. GDScript and portable reference equations match; existing 62 cue specifications and synthesis unchanged. Three 5-second loops plus two short one-shots add 687,518 nominal PCM bytes, still below the 4 MiB cache budget. Added routing contracts; Godot native results remain pending. Isolate on a follow-on branch to avoid cancelling the previous foundation run. No main write or public deployment.

- Local portable V3.2 audition verified: all five new plus nine prior comparison WAVs, mono PCM16/22.05 kHz, peaks 8058–24623, every one-shot zero endpoints, eight loop seam checks; new loop seam/overall RMS ratios 1.072/0.959/0.925. New PCM 687,518 bytes; projected full bank 3,352,912 bytes. ZIP (16 entries) integrity, 14 embedded hashes, Chromium 390px playback clock, filtering, search, loop toggle and stop passed. Local renderer is an exact equation subset, not Godot capture or listening approval.
- Isolate weather RNG from effect pitch, stop active thunder when leaving rain, suppress new thunder while ambience muted, and restart an unexpectedly stopped background loop. Unit-linked fire remains on effects bus. Add real movement receipt tests for public terrain/biome, two steps and hidden enemy denial. Native validation pending; foundation branch kept unchanged.

## Native fire on public A07/A08 wrecks
- Reuse existing original fire_loop only when the actual FighterDamageFlame or A08 Effects/Fire mesh is visible in the scene tree of an accepted public wreck. One quiet finite voice per leased wreck; no new fire or gameplay stage, no speculative smoke sound, no early ground crash. A08 transfer carries the same lease and one-shot flags, no restart; explicitly cancel on expiration, view exit, dropped transfer and rejected adoption. Existing crash marker remains at ground contact. Headless native test assertions updated for lead-in silence, visible fire, stalled frame and transfer. Engine/audio review pending.

## Native certification results and renderer correction
- Runs 49093068499 (foundation) and 49093519733 (V3.2) completed: both native-movies jobs passed all 13 capture commands; portable packaging, actual WAV export, bank and native naval control contracts, and PCM parity passed. V3.2 reports 67 cues, 43 profiles, 3,352,912 bytes, failures=0; live battle and native wreck suites also printed failures=0. Overall SFX jobs failed because the strict log gate detected Godot dummy renderer `Parameter "m" is null` / mesh_get_surface_count errors. No other assertion or script error in V3.2 logs. Do not suppress these messages. Re-run the two scene-building suites under Xvfb/Mesa compatibility renderer, with Dummy audio driver, bounded timeouts and original strict log gate. Pure bank and controls remain headless. New renderer run not yet certified.
- Actual V3.2 evidence artifacts: listening-page 16675364703, WAV 16676466402, 13 native movie clips 16675638932, PCM comparison 16676391609, contract logs 16676525786 (run 49093519733). These are engine exports, not a subjective commercial acoustic approval or a Pages deployment.

## M01 visible wreck combustion
- The M01 D4 art keeps actual `DanoPatrulla/Fuego` visible; attach the existing finite quiet fire voice to the exposed first half of the sink. Stop that loop without resetting the sink cue marker, cancel on lost visibility/viewer, rejected transfer, expiry and controller exit. Test transfer and visibility loss. M03 and M07 D4 art intentionally hides Fuego/Humo; do not invent a fire cue for their submerged wrecks. No geometry or gameplay changes. Native validation pending.

## Tactical destruction Movie Maker evidence
- Added a separate real-renderer capture runner for M01, M03, M07, A07 and A08. It builds the existing tactical LOD6 models on a neutral QA stage and runs their actual accepted public wreck controllers (not alternative animations); records actual mixer and frames. Tests require no pre-defeat audio, exact one-shot sink/crash and fire order, actual aircraft ground-contact position, and no fire voice after wreck expiry. Independent CI job exports five MP4s with strict log and non-silent audio gate. Not yet run; the prior 13 Studio captures remain the verified baseline.

## V3.3 follow-on: surviving naval damage
- Add one quiet finite fire tail to an accepted surviving M01/M03/M07 impact only if the actual native flame node is visible after the impact pose. D1 and nonpublic receipts remain silent for fire; M03/M07 D4 still intentionally hides flames. Cancel owned loop on missing flame, expired phase, controller removal and M01 loss of public visibility. Native D1/D3 and delayed-hidden M01 test cases added. No tactical changes or new voice allocations. Separate descendant of 184fb91 avoids cancelling run 49129823980; main advanced concurrently (7593046 then f749383), so no main merge was attempted. Native validation pending.

## V3.3 Studio visible destruction fire
- G16 V5 D4 flame group is activated by the existing native destruction progression at 0.80. Cache that exact node once; play one quiet finite fire loop after the D4 explosion, only if the group is visible. Helicopter V13 motor-fire group gets a finite loop after its two real explosion pulses (0.29 onward), following normalized progress even in slow motion. Same bounded player, no duplicate APC audio. Role/model changes, Stop, completion and lost scope cancel the lease. Do not start expired engine/rotor loops after an entire animation frame is skipped; crossed one-shots retain their prior behavior. Added duration/expiry checks and exact G16/slow-heli capture sequences, with fire-expiry check. New Studio clip count target 14. Native certification pending.

- Reconciled main's two isolated A08 publishing fixes (pinned Pillow and exact reversed known-edge-pixel audit) on the V3.3 follow-on, preserving all audio workflow additions. No changes to main or V3.2 PR. Both source versions checked against the common ancestor before merging.

- A07/A08 surviving critical damage also gets one finite visible-fire tail after the existing native hit marker. Audio records require the actual tactical scene's public-cell/seen/visible flags and model tree visibility throughout the delayed impact; lost scope, invalid actors, end/stop and controller exit cancel owned fire. Regression fixture now uses the same public scene metadata and D3 model poses; tests require pre-flash silence, one impact/fire sequence and no delayed hidden A08 cue. Studio dispatch additionally stops a batch when a synchronous callback invalidates its mixer epoch. Native validation pending.

## V3.3 synchronous cancellation hardening and V3.2 actual evidence
- V3.2 run 49129823980 native-wreck-movies job 151130051851 passed all five tactical recordings with strict log and audible-track checks. Actual signal order: M01 fire at frame 24, sink 36; M03/M07 sink 36; A07 fire 31, ground crash 61; A08 fire 30, ground crash 66 (30 fps). Fire expiry and aircraft contact contracts passed. Artifact 16683432342. Other V3.2 jobs not yet concluded at time of this entry.
- Native lease revision guard rejects a voice handle returned after synchronous cancel/rebind/stop-fire, without affecting replacement voices. Same protection applies to a one-shot started during lease invalidation. Added headless request-signal regressions for cancel and rebind; real voice ownership still subject to native QA.

## Objective audio/movie audit (isolated QA follow-on)
- Added tools/audit_sfx_movies.py and tools/test_audit_sfx_movies.py, using standard Python plus ffmpeg/ffprobe. Audit original artifact ZIPs or MP4/log pairs; no resampling of deliverables, no changes to gameplay. Validate ZIP CRC, media and logs, decoded finite PCM, no full-scale samples, matched audio/video lengths, 30 fps, first audible onset within 120 ms and energy near each engine marker. APC is intentionally allowed an empty bank marker array because its own native player is retained. Marker energy does not prove isolated cue identity when voices overlap.
- Local test passed on actual V3.2 artifacts 16675638932 (13 Studio) and 16683432342 (5 tactical): 18 clips, 47 marker windows, zero failed, zero full-scale samples, zero duration mismatch. First onset relative to marker -31.7 to -22.4 ms (17 clips); decoded peaks -28.22 to -15.24 dBFS. The small negative offset is compatible with frame indexing/codec timing, not evidence of sound preceding the actual pose. APC onset recorded without a bank marker. No commercial listening or Android loudness conclusion. Synthetic tests passed: accepted normal clip, detected late marker, absent window, script error, missing ZIP log, silent audio and full-scale samples.
- Commands: python3 tools/test_audit_sfx_movies.py; python3 tools/audit_sfx_movies.py <artifact.zip> <artifact.zip> --output sfx_media_audit.json. Kept independent from active V3.3 PR to avoid cancelling its CI. Next: integrate as strict capture job gate after review of V3.3 recordings. Existing engine test and logging gates unchanged.

## Regression discovered during broader integration (V3.2 PR 1761)
- Audio-specific certification run 49129823980 completed green (all three jobs). Broader PR checks are NOT green. Five A08 jobs failed on expired mesh/independent expiry assertions: 49129823855, 49129823762, 49129823622, 49129823939, 49129823977. Source comparison with main f749383 confirms audio-only elapsed clamping had extended an existing 2.0-second A08 wreck lifetime when a frame skipped contact and expiry together. A07 had the equivalent conditional clamp. Restore original absolute lifetimes, emit crossed crash marker at final pose if a valid lease still exists, stop fire and queue deletion immediately. Normal rendered contacts unchanged. Added expiry and staggered two-A08 tests; existing integration assertions remain unchanged. No claim of native pass for this correction until CI. Additional PR failures include missing BastionStudioAdapter preload in trimmed Android fixture and independent UI assertions; investigate separately rather than merging blind.
- Both movie jobs now run the objective media audit after existing capture gates and upload its JSON with the original media. Studio requires 14 clips (including V3.3 slow helicopter); tactical requires 5. Added synthetic positive/negative media contract to Studio job. Local script blobs verified byte-identical to tested GitHub blobs 4ea933e and ed3dae0. No active PR heads changed by this commit.

- Confirmed a second audio-introduced integration failure: test_landscape_command_results.gd line 32 expects the old four-tab home menu. V3.2 UI smoke/P0-07/P0-08 failed there. Update exact contract to five categories, preserve all four original display/performance settings, test actual independent sliders, persisted settings and mute, preserve battle state and restore exact prior file. No unrelated UI checks removed. Native run pending.
- Replace one SceneTreeTimer coroutine per finite loop with a bounded per-voice countdown in the existing eight-voice mixer process; generation checks still protect reused handles. No orphan timer survives owner teardown, and indefinite explicitly owned loops remain unchanged. Added real-renderer finite/indefinite/stale-handle regression. The V16 autosave HUD job reported ObjectDB leak at exit; this eliminates one possible audio-side resource lifetime risk, but does not establish that it caused that particular warning. Re-test broader UI before integration.

- Expanded surviving naval damage regression to D2 as well: native M03/M07 show moderate flames, M01 only D3. Preserve these actual differences. The queued V3.3 snapshot beaf22b has known A08 expiry/UI regressions and no SFX job started as of the last inspection. Prefer a checked fast-forward of its existing draft branch to the corrected descendant rather than opening another PR. Do not touch main or V3.2 certified evidence. Prior run 49132085433 may be superseded only if still queued; verify new run status separately.
