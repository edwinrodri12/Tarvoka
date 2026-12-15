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


## Independent source geometry review (subsequent execution)

The local environment has no Godot binary and cannot resolve github.com for
a direct clone. The native Actions job remains queued; no native artifact
was available at this review. To obtain useful independent evidence without
superseding the candidate, `preview_a03_source.py` reconstructs the decorative
game-art meshes and rasterizes them using NumPy/Pillow with an orthographic
camera and flat approximate lighting.

```sh
python3 tools/preview_a03_source.py /path/to/candidate/scripts/ui/A03LoiteringArtV1.gd /path/to/source-preview
```

The tested local station excerpt matched the exact candidate's source block
(1071 ASCII bytes, FNV-1a db703220; source blob
be135d9b016b52165272ff1470a0bf9ed931f99c).
The published preview script has the same Git blob as the executed local script.
Five camera views for each of the three LODs yielded 15 projected frames.
The mesh inventory exactly matches the candidate receipt contract: 512/640/2016
triangles and 6/6/10 parts. Projected silhouette intersection-over-union
against inspection LOD13:

| View | LOD6 | LOD8 |
| --- | ---: | ---: |
| Top | 1.00000 | 1.00000 |
| Front | 0.95259 | 0.93255 |
| Side | 0.99898 | 0.96580 |
| Three-quarter | 0.97782 | 0.98426 |
| Bottom | 1.00000 | 1.00000 |

The front view of LOD8 is the largest silhouette discrepancy. Review this
in the native viewer before changing tessellation; these metrics are diagnostic
and not an approved acceptance threshold. Do not alter the locked candidate
on the basis of the flat-color preview alone. The images do not reproduce
Godot's smooth normals, PBR, faction crests, or effects. The 16 synthetic
evidence-tool tests were also rerun successfully. The exact native-review
handoff above remains the next integration gate.
