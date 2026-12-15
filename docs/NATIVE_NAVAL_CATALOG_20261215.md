# Native naval catalog recovery — 2026-12-15

Base: 173aff5039b2fe988b3520e54cf7bb127517fab4 (visual reconciliation PR #1842).
M03 optimization independently passed run 49627735851, job 152840084739:
36 corvettes, six exact framebuffer comparisons, 144 draw calls removed,
18 benchmark PNGs and two tactical PNGs. Not an Android FPS measurement.

This isolated candidate appends M03/M04/M07/M08 to the existing 29-entry
standalone native Studio selector. It reuses the existing ship factories,
native action panels and framing contracts, including M07 inspection 1.6,
M03 1.39, M04 1.3/1.2 and M08 1.7/1.3. No gameplay role identifiers,
approved ship geometry, audio files or public exporter are changed.
The branch intentionally disables this extra registration in Web and in
the published derived Studio host, where the naval menu already exists.

New acceptance: original inventory remains 29 roles, four additions use
the same viewport, correct revisions, neutral + eight factions, three
LODs, preserved damage state, actual animation calls, landscape/portrait
framebuffer captures and clean return to Bastion. CI is required before
accepting this candidate. Visual inspection of the generated captures,
public deployment and physical Android validation are still pending.
M01/M05 animation controls and remaining infantry variants are separate
tasks. Do not merge this candidate automatically or replace the public
Studio composition with it.
