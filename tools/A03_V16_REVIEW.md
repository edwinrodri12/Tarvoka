# A03 V1.6 — handoff for exact native review

Candidate: `17fd5d0878336a32a299d1ca159fbc719fcb4783`
Branch: `art/a03-v16-premium-finish-20261214`
Run: https://github.com/edwinrodri12/Tarvoka/actions/runs/49455172112

## Status at this handoff (2026-12-14, Atlanta)

The native job is queued and no artifact is available. Do not report a native
pass, publish, merge, or mark artistic approval based on the synthetic tests.
The candidate branch is intentionally unchanged so its in-flight run is not
superseded. The independent QA branch contains the image review and evidence
gate. The 16 Python tests passed locally with synthetic fixtures; the two new
Python files were fetched back from GitHub and their Git blob IDs matched the
local tested versions.

## Resume from the actual artifact

1. Check that the run completed successfully at the exact candidate SHA and
   download its `a03-v16-review-evidence` artifact directly from GitHub.
2. Extract it into a new directory containing `a03-complete/` and `a03-v1/`.
   Do not use images from earlier versions or a failed run.
3. Check out the exact candidate SHA in a separate clean worktree.
4. From the QA branch, run (Python 3.10+ with Pillow):

   ```sh
   python3 tools/verify_a03_candidate.py --checkout /path/to/candidate \
     --evidence /path/to/extracted/artifact \
     --sha 17fd5d0878336a32a299d1ca159fbc719fcb4783
   python3 tools/review_a03_frames.py /path/to/extracted/artifact/a03-v1 \
     --output /path/to/review-output
   ```

5. Inspect the four sheets and the original 960x720 PNGs, particularly top,
   bottom, both plaque faces, faction contrast, visible gaps, LOD silhouette,
   damage stages and early/late destruction. The pixel metrics are diagnostic,
   not a substitute for visual judgment. Compare with the approved Bastion.
6. If the native run failed, use the exact failed suite logs and repair the
   relevant code before requesting a new exact-revision validation.
7. Before any merge, recompare against current main and preserve concurrent
   changes. Validate the integrated revision, Android runtime and public
   studio publication separately; the receipt explicitly does not certify them.

## Local checks

```sh
cd tools
python3 -m unittest -v test_review_a03_frames test_verify_a03_candidate
```

The evidence gate checks the exact clean checkout, all recorded source hashes,
all seven suite outcomes, revision and LOD inventory, 28 original PNG digests,
decoded pixels and restoration. It does not cryptographically authenticate a
downloaded GitHub artifact; obtain it from the linked successful run. Synthetic
fixtures are not screenshots of the game.
