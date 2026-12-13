# Android lifecycle diagnostics (host-only)

The tool reads the two archived **playable-lifecycle-evidence** ZIPs directly, with no emulator, third-party packages or extraction. It complements (does not replace) functional lifecycle audit. Run from the repository root:

    python3 tools/qa/test_android_lifecycle_diagnostics.py
    python3 tools/qa/android_lifecycle_diagnostics.py normal.zip offline.zip > lifecycle-diagnostics.json

It checks the declared checkout/APK, mode, API 33 x86_64 emulator, PID continuity, diagnostic process identity and readiness receipts. It reports sampled PSS/RSS/swap PSS/native allocation in KiB, readiness time from the producer's polling start (not full app startup), attempts and Android UI cumulative counters. Counter intervals are emitted only within the same process and statistics epoch. Archive SHA-256 values are emitted for comparison against trusted GitHub metadata; a matching declared APK hash alone does not authenticate the archive or establish that the APK bytes were independently verified.

## Baseline — 2026-12-13

Run [49076756086](https://github.com/edwinrodri12/Tarvoka/actions/runs/49076756086), checkout 98c2eda6a10878fda2df3f4404858158df8fdc73, APK SHA-256 5007764605adb8ae9b35aabf884f8d1d66627a61d224acb468fa15bc090a1076. Normal ZIP 16664800896 (SHA-256 1b76600bf576fc4359c64b4cc0c5b5e1b207389f06a196bc11f4625313c8d927); offline ZIP 16663868690 (SHA-256 4733da6a638dcbdf2884a13265a7e1a34573c4e0086de51c7fda3fe8f145482d).

| Metric | Normal | Offline |
| --- | ---: | ---: |
| Initial readiness (s) | 30.531 | 22.483 |
| Resume 1 / 2 / 3 readiness (s) | 13.170 / 14.448 / 13.573 | 14.244 / 11.564 / 9.212 |
| Cold relaunch readiness (s) | 28.007 | 16.084 |
| Resume 1 to 3 PSS change (KiB) | -29315 | +1352 |
| Resume 1 to 3 native heap allocation change (KiB) | +147 | +130 |
| Peak resume swap PSS (KiB) | 15982 | 50 |

Both real emulator archives parsed successfully; six synthetic test methods passed, covering rejection and counter-reset cases. The sample is only three resumes per mode, on two separate virtual devices. Normal PSS decreased while swap rose; it would be misleading to treat that as an optimization or to declare absence of leaks. Android ViewRoot/gfxinfo counters are not Godot renderer FPS. No mobile performance threshold or physical-device certification is imposed. The baseline APK predates the new native Back route; its results do not certify PR #1747.

This branch deliberately does not modify the active candidate or its CI. Next: compare the new candidate's artifacts when available; use Godot frame timing and physical ARM64 tests for a commercial performance gate.
