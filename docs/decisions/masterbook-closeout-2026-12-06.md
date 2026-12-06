# Masterbook buildout — closeout decisions (Glenn, 6 Dec 2026)

Glenn closed the Masterbook buildout on 6 Dec 2026: **60 sets across 13 repos.
Zero book-sized Matrix gaps left.**

Source of record: `~/workspace/your_files/masterbook-closeout-decisions-2026-12-06.md`
(verbatim copy of Glenn's six calls below, plus repo-relevance notes for
TacPlanShooter).

## Repo-relevant calls — read these first

### ★ Godot D11 — MOST RELEVANT HERE

> Adopt the v1.1 in-frustum warmup wording. Require an active 3D camera
> frustum; skip on pure-2D gl_compatibility loading screens.

Applies directly to TacPlanShooter's PF-F (corrected PSO warmup, fixes P-M7;
see `docs/audits/tacplanshooter-profiling-delta-2026-12-06.md` §5):

- Cite the **v1.1** step-1 wording — "place tiny warmup meshes INSIDE the
  active camera frustum (behind UI overlay!)" — not the v1.0 "offscreen"
  wording.
- The warmup meshes must sit in the live 3D scene in front of
  `TacticalCamera3D` (or a dedicated warmup `SubViewport` with its own
  `Camera3D`), behind the loading overlay, and the build must **assert at
  least one PSO compile happened** rather than assuming the meshes rendered.
  A 2D loading screen with no 3D camera warms nothing (delta carry-forward
  N1 — the v1.1 snippet code is byte-identical to v1.0 and still does
  `mi.position = Vector3(0, 0, -2)` with no camera creation or verification).
- **Scope correction (do not paste the D11 phrase verbatim):** the notes'
  D11 wording scopes the warmup to "the 3D view's materials and the
  GPUParticles2D effects". There are **no particle nodes in this repo**
  (re-verified at main `3f342cc`: 0 hits for `GPUParticles`,
  `CPUParticles`, `ParticleProcessMaterial` repo-wide). PF-F scope stays
  **shaders + greybox materials + pooled VFX meshes** — the D11 phrase is a
  notes error carried from v1.0 D8, not a build instruction.

### ★ QA D15 — applies to any future QA run records here

> Adopt the v1.2 M15 fields verbatim. One JSON file per run:
> `docs/qa/runs/<date>_<sha>.json` (avoids git merge conflicts across PR
> branches). Status enum: `pass | fail | flaky | quarantined`.

This overrides the audit's "single accumulating file is fine"
recommendation — Glenn chose one-file-per-run. No `docs/qa/runs/` exists in
this repo yet; the first QA run that adopts the M15 format creates it.

## The six calls in full (verbatim from Glenn, 6 Dec 2026)

```
- QA D15: Adopt the v1.2 M15 fields verbatim. One JSON file per run:
  docs/qa/runs/<date>_<sha>.json (avoids git merge conflicts across PR
  branches). Status enum: pass | fail | flaky | quarantined.
- Geo D14: Pin the glyph builder to an exact version in package.json
  (never bare npx). Build Latin + extended ranges 0-255 through 768-1023
  for one compact fontstack (Noto Sans Regular/Bold). Extend the Pack 9
  §4 CI check to fail if assets/glyphs/ contains only .keep stubs.
- TS MCP D12: Pin floor = @modelcontextprotocol/server@^2.4.0 AND
  @modelcontextprotocol/node. Flag the v1.1 toNodeHandler import line
  as do-not-paste.
- Godot D11: Adopt the v1.1 in-frustum warmup wording. Require an active
  3D camera frustum; skip on pure-2D gl_compatibility loading screens.
- Federal D11: The v1.1 table row IS the spec — 5% compounded annually
  to Mar 24, 1986, then DOI general rate. Implement the two-phase
  function fresh in code, with tests pinned to both Federal Register
  notices (76 FR 43699; 78 FR 11160).
- Flutter D1/C9: C9 stays parked until the D1 product call — which
  Flutter apps, if any, to monetize.
```

Notes (from the source file):

- QA D15 overrides the audit's "single accumulating file is fine"
  recommendation — Glenn chose one-file-per-run.
- Pivot queued after closeout (not yet authorized as builds): merging
  PRs and fixing the live code catches — Pathfinder/Vault DNS-rebinding
  403, API 31+ data_extraction_rules.xml, IndiOSINT's inbound drop.

## Other calls — relevance to TacPlanShooter

| Call | Relevance here |
|---|---|
| Geo D14 (glyph builder pin) | None — no glyph directories, no MapLibre surface in this repo. |
| TS MCP D12 (server pin floor) | None — no MCP server in this repo. |
| Federal D11 (WELSA interest) | None — no trust-accounting code in this repo. |
| Flutter D1/C9 (monetization call) | None — Godot repo, no Flutter app. |

## Standing rules

- Glenn is the sole merge authority. All PRs are drafts until he says
  otherwise. Nothing in this file authorizes a code build or a merge.
- Code builds are Glenn-led from the side chats, not from this
  knowledge-base operation.
