# A03 V1.6 — independent material review

Reviewed candidate: 2166667f7f7e3394bcf170c4076c276ed40395e0. Art blob: 9286634869fbd7375d68de4a96759ae3690b0b99. Official faction palette blob: 0d2827dc64991655826ba59a03a86c6bf4c7fc83. This is an independent approximate raster using the existing stylized geometry, procedural color and packed material maps, central-difference normal map, neutral plaque and a simplified BRDF. It is not a native Godot render, actual in-game camera measurement, official crest review, animation proof or artistic approval. No candidate source changes.

## Results
- 10 reconstructed parts, 2,016 triangles at inspection LOD.
- All 65,536 cached normal gradients equal the independent original four-height calculation; minimum unquantized normal Z 0.9192696612.
- Approximate render normal-detail mean absolute RGB change 0.71055 on the 0–255 scale; 2,898 model pixels differ by more than two in at least one channel. Subtle relief, not a native quality metric.
- Eight faction variants: minimum distance between mean model RGB vectors after illustrative downsampling to 64, 96, 128, 256 px canvas respectively 13.724, 13.818, 13.886, 14.000. This does not prove human recognition or real tactical zoom readability.
- D0–D3 material-only views show progressively darker paint. D3 silhouette/readability and D2–D3 smoke separation must be checked against native terrain and lighting before approval. Do not change the finish solely on this approximate raster.

## Evidence
Local user-delivered archive A03_V16_revision_materiales.zip, SHA-256 c84ac0bd41c9eaca53052def647b1bcb13b1550b524091b811160968fce8f58c. Includes five verified PNGs, report, source-derived reconstruction scripts, stations and reproduction notes. Archive and scripts are local, not uploaded to this repository. Material preview script SHA-256 75c8e27a679a6d54a2765d725439bf1842b5700a179e6d1ec0f96ed81aa4cef1.

## Resume
Run 49465169377 remains queued; five earlier A03 runs also queued, no artifacts. Preserve release candidate unchanged. Once native artifacts exist, inspect highlights and panel relief against Bastion, actual official crest legibility, D3 color separation, smoke/destruction, LOD6/8 tactical readability, and shared Studio desktop/mobile; then Android package/device validation and public viewer. This record is on the independent visual QA branch only; no deployment or change to main.

## Reproducible source now preserved

Both local preview programs have been saved as `tools/preview_a03_finish.py` and `tools/preview_a03_material.py`, reusing `tools/preview_a03_source.py` without duplication. Use Python 3, NumPy, Pillow and DejaVu Sans fonts. With this QA branch checked out and a separate checkout of the exact reviewed candidate (2166667...), run:

```sh
python tools/preview_a03_finish.py /path/to/candidate /path/to/finish-evidence
python tools/preview_a03_material.py /path/to/candidate /path/to/material-evidence
````

The CLI refuses different art or palette Git blob identities before reconstructing. It is intentionally specific to this reviewed candidate; it must not silently claim applicability to future revisions. Local reproduction using the previously extracted station block produced exactly the eleven PNG SHA-256 digests and two JSON reports from the original independent reviews. The identity guard passed a matching fixture and rejected three cases (changed art, changed palette, and fixture against production identities). The actual candidate blob IDs were confirmed through the repository; the local CLI was not run on a full candidate checkout. Git blobs for the newly saved scripts match the locally tested bytes. No native rendering or art approval.
