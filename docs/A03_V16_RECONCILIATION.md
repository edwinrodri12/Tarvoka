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
A03/A04 suites and six cross-unit regressions.

A successful original candidate run is not evidence that this merged revision
passed. No artistic approval, Android testing, Pages publication or main
integration is claimed. Review real captures and the cross-unit logs before
merging. Recompare with main again before promotion. The current main baseline
also contains an A06 receipt listener disconnect preceding the confirmed-order
call; the A03 merge retains that preexisting code rather than silently modifying
another unit. Cross-unit tests should surface any regression.
