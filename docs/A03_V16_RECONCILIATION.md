# A03 V1.6 — reconciliation candidate

Original artistic candidate: 17fd5d0878336a32a299d1ca159fbc719fcb4783
Main baseline: 53394c7464cac771be9ca3c0d4c7c4fe05e6025c
Common ancestor: debfdd85556b605f05e8ede92ef83d8e881b6b2f

Four shared files were reconciled via exact three-way line comparison.
Five overlaps were resolved: preserve A06 role index, append A03, preserve
both role sizes and preloads, both model factories and both scene animation
drivers. All other changes were combined independently. Existing
A06/M04/M08 changes are retained; no gameplay or art geometry changes were made.
Three source audits passed with 49 rejected mutations (5 smoke, 12 finish,
15 playback, 17 bridge). The separate native workflow reruns the seven original
A03/A04 suites and seven cross-unit regressions.

A successful original candidate run is not evidence that this merged revision
passed. No artistic approval, Android testing, Pages publication or main
integration is claimed. Review real captures and the cross-unit logs before
merging. Recompare with main again before promotion. Direct inspection of the
committed confirmation function verifies that the A06 listener connects before
confirmation and disconnects exactly once afterward; the earlier suspected
ordering issue was not present in the committed sources.

Selector regression coverage now explicitly preserves A04 index 26, A06
index 27 and A03 index 28. The A03 suite exercises active-motion handoffs
A03 -> A06 -> A03, ensuring actor retirement, camera release, and reuse of the
shared selector and viewport. The existing A06 staging test no longer assumes
A06 is the final item. These updated native tests are not yet executed.
