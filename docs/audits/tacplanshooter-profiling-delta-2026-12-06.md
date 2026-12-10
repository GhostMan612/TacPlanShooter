# TacPlanShooter — Godot 4 Profiling Handbook v1.1 Delta Track, 2026-12-06

**Repo:** GhostMan612/TacPlanShooter (public, Godot 4)
**Prior audit:** `~/workspace/your_files/tacplanshooter-profiling-audit-2026-12-05.md` — baseline remote `main` `6738487` (merge of PR #24), verdict **NOT RECONCILED — 11 MAJOR + 18 minor**, plans PF-A–PF-K (drafts only, none opened).
**Delta baseline:** remote `main` `3f342ccc51cdfb3972205846783bb971078f8b18` (`3f342cc`, "feat(n64-parity): add CLEAR pointmode, per-actor pending_go_code 4-squad dispatcher, and live WAIT->MODE SquadHud badges", 6 Dec 2026) — verified first.
**Lens:** Godot 4 Profiling, Mobile Frame Budgets & Asset Optimization masterbook **v1.1** (notes §7, `~/workspace/research_notes/godot4-profiling-mobile-frame-budgets-master-handbook-notes.md` lines 631–744; raw extractions `godot4_profiling_v1_0_raw.txt` / `godot4_profiling_v1_1_raw.txt`). Placed as PR #25 update in place, head `0d0d829`, open, MERGEABLE — untouched by this track.
**Method:** delta track per D13, not a full re-audit. Remote-only reads (`gh api` contents/tree/search/compare). The local clone was not opened, no git command ran inside it, nothing executed from it. No PRs opened, nothing pushed, nothing merged.
**Verdict: NOT RECONCILED stands — 11 MAJOR + 18 minor, unchanged.** The book fixes do not fix the code. 0 findings closed, 0 new findings. Two plan wordings updated (PF-F, PF-B), three correction statuses changed in the lens (C1–C3 fixed in-book), one correction carried forward (C4 still wrong), two new carry-forwards (N1, N2). One commit of baseline drift, additive only — line numbers re-pointed in §1.

## 1. Baseline drift: 6738487 → 3f342cc (1 commit, 17 files)

Exactly one commit landed on main since the audit. Its file list (compare API): `.github/workflows/headless-ci.yml`, `blueprints/CHANGELOG.md`, `blueprints/CURRENT_STATE.md`, `blueprints/SESSION_HANDOFF.md`, `scripts/audio/tactical_audio.gd`, `scripts/autoload/event_bus.gd`, `scripts/planning/planning_root.gd`, `scripts/planning/squad_hud.gd`, `scripts/sim/ai/ai_coordinator.gd`, `scripts/sim/ai/friendly_reflex_ai.gd`, `scripts/sim/combat_system.gd`, `scripts/sim/sim_constants.gd`, `scripts/sim/sim_operative.gd`, `scripts/sim/sim_world.gd`, `scripts/view3d/route_3d_overlay.gd`, `scripts/view3d/vfx_3d.gd`, `tests/n64_parity_harness.gd`. Pure feature work (CLEAR pointmode, per-actor pending go-codes, 4-squad dispatcher, SquadHud badges, go-callout labels). No finding is overturned; no audit-surface file was deleted or rewritten.

### 1a. Audit-surface files touched (7) — re-pointed evidence, all verified live

| File | What changed | Audit evidence now at |
|---|---|---|
| `scripts/sim/sim_world.gd` (+41/−6) | `squad_config` var, `_squad_name_of()`, go-code release journaling; `wait_code` → `pending_go_code` rename (net 0) | P-M8 `ai.step_world(self)`: **:435 → :470** (verified by grep) |
| `scripts/view3d/route_3d_overlay.gd` (+30/−0) | `set_node_modes()` + `_add_mode_label()` (Label3D per waypoint mode); `_rebuild()` also frees label children | P-M5 mat lines: **:95 → :128** (`_add_node`), **:109 → :142** (`_add_beacon`) (verified by grep) |
| `scripts/view3d/vfx_3d.gd` (+35/−0) | 4 pre-allocated `Label3D` go-callouts in `_ready()` + `spawn_go_callout()` + lifetime handling in `_process()` | P-M5 mat lines now **:55 / :70 / :84 / :108**; P-m14 `_process` range **:221–264 → :250–293** (verified by grep) |
| `scripts/planning/planning_root.gd` (+34/−1) | `world.squad_config = squads` (+1 at :210), go-code-released event branch, `_push_route_modes_3d()`, CLEAR mode in node menu | P-M6 `_ready` body **:104–214 → :104–215**; `_toggle_view3d` call **:213–214 → :214–215**; P-M8 `_physics_process` **:280–338 → :281–339** (`:297` → `:298`, `:312` → `:313`); P-M2 boot print :107–112 unchanged |
| `scripts/sim/ai/ai_coordinator.gd` (+4/−4) | `wait_code` → `pending_go_code` rename only, net 0 | P-M8 citations **unchanged** |
| `scripts/sim/sim_constants.gd` (+10/−0) | `PointMode` enum + `POINT_MODES` / `POINT_MODE_SHORT` appended at :31 | P-M9 `:10–11` **unchanged** (before the insertion) |
| `.github/workflows/headless-ci.yml` (+5/−0) | New "N64 R6 parity harness" step appended after the perf step, gated by `ci_gate.sh n64_parity.log "[HARNESS] RESULT PASS failures=0"` | Perf step still at **:203**; P-m10 citation unchanged; gate wiring untouched |

### 1b. Audit-surface files NOT touched (10)

`tests/perf_stress_harness.gd`, `scripts/autoload/power_governor.gd`, `scripts/view3d/room_ecosystem_3d.gd`, `scripts/view3d/world_view_3d.gd`, `scenes/loading.tscn`, `scripts/ui/loading_screen.gd`, `tools/ci_gate.sh`, all texture `.import` files, `export_presets.cfg`, `tests/scene_smoke.gd`. No drift in any of them.

### 1c. Drift notes (not new findings)

- The route overlay's new `_add_mode_label()` creates one `Label3D` per waypoint mode on every `_rebuild()` and frees them on the next rebuild — churn, same class as P-M5's waypoint/beacon churn, no `StandardMaterial3D` involved. P-M5 stands; the label churn is a footnote to it, not a separate finding.
- The vfx go-callouts are 4 `Label3D` nodes pre-allocated once in `_ready()` — the pooled pattern, no new materials. No P-M5 impact.
- The new `tests/n64_parity_harness.gd` CI step is unrelated to profiling (go-code / squad parity); it does not touch any Pack 1/9 quantity.

## 2. The 3 change sites — verified from the raw extractions

Diff of the two raw extractions: exactly **3 hunks, 28 changed lines** — matches the notes §7. Each site re-verified independently (grep counts below are from the raw files, not copied from the notes).

### Site 1 — Pack 5 warmup step 1 (C2 fix): FIXED (instruction only)

- v1.0: `# 1. At loading screen, instantiate a tiny offscreen warmup quad/mesh for each unique ShaderMaterial` — "offscreen" 1 hit in v1.0.
- v1.1 line 298: `# 1. At loading screen, place tiny warmup meshes INSIDE the active camera frustum (behind UI overlay!)` — "offscreen" **0 hits** in v1.1.
- The book now prescribes exactly what the v1.0 notes demanded. See N1 (§3) for what is *not* fixed.

### Site 2 — Pack 5 ubershader row (C1 fix): FIXED

- v1.1 line 320: `Use Ubershaders (Godot 4.4+, Vulkan/Mobile Only)`; lines 322–323: `Godot 4.4+ ubershaders eliminate Vulkan/Mobile PSO stalls (inert on gl_compatibility); keep the pipeline cache enabled so compiled shaders persist across launches.`
- "4.3": 1 hit in v1.0 → **0 hits** in v1.1. "100%": 1 hit in v1.0 ("100% hitch-free") → **0 hits** in v1.1. The in-book "inert on gl_compatibility" is the exact caveat the v1.0 notes had to attach from outside.
- Residual wording (not filed): "eliminate Vulkan/Mobile PSO stalls" is still an absolute verb, now correctly scoped to Vulkan/Mobile.

### Site 3 — Pack 9 soak command (C3 fix): FIXED

- v1.0 line 451: `# godot --headless --path . --script res://tests/perf_budget_gate.gd -- --frames 300`
- v1.1 line 452: `# godot --headless --quit-after 300 --path . --script res://tests/perf_budget_gate.gd`
- "--frames": **0 hits** in v1.1. The command is now safe to paste. (The book's gate script `perf_budget_gate.gd` is still hypothetical — the repo's actual gate is `perf_stress_harness.gd`; see §5 PF-B.)

## 3. Carry-forwards

### C4 — STILL WRONG (Pack 7 untouched)

Diff of the Pack 7 Jolt region (v1.0 lines 395–410 vs v1.1 lines 396–411): **identical**. v1.1 line 401 still prints `Godot 4.4+ ships built-in Jolt Physics for 3D,` with no opt-in, no 4.6-default note. The correction must keep being attached to every Pack 7 citation (D12). D5 (explicitly decline Jolt for TacPlanShooter — no 3D physics bodies, deterministic grid sim) stands unchanged; the book fix does not change it, since the book didn't change.

### N1 — Residual C2 caveat: the warmup CODE is unchanged (build requirement, not a book error)

Verified in the raw extractions: the snippet body is byte-identical in v1.0 and v1.1 — `mi.mesh = box; mi.material_override = mat; mi.position = Vector3(0, 0, -2)`, `add_child(mi)`, `await get_tree().process_frame` ×2, `queue_free()`. No camera creation, no camera verification, no frustum check. The position (0,0,−2) is only in-frustum if a 3D camera is present and looking at it. A builder copying the snippet verbatim onto a 2D loading screen still warms nothing — the second half of v1.0 C2, carried forward as a build requirement: warm up inside the 3D scene (or a dedicated warmup `SubViewport` with a camera), not just follow the step-1 wording. PF-F (§5) carries it.

### N2 — Metadata regression: v1.1 dropped the Subject metadata

`pdfinfo` verified: v1.0 carries Title + Subject ("Godot 4 Performance Monitors, Visual Profiler, MultiMesh, ETC2/ASTC VRAM, PSO Warmup, ADB gfxinfo & Headless CI") + Author; v1.1 carries Title "(v1.1 Patched)" + Author only — no Subject line. Minor, no action needed; recorded so the loss is visible. The v1.0 Subject was the useful one-line index of the book's contents.

### Standing items verified unchanged

C9 VRAM arithmetic still correct (Pack 3 byte-identical — no diff hunk touches it); C5 (QOA default on 4.7.2), C6 (150 hard ceiling / 100 target), C7 (soak-count reconciliation), C8 ("2–3x" unverified magnitude), C10 (framestats profileable caveat), C11 (GPU-timer caveat on GLES3) all unchanged; 16 KB template floor 4.5 (NDK r28b) unchanged (Pack 9 CI matrix byte-identical).

### Placed-README staleness (PR #25 branch, `docs/handbooks/README.md` — verified via API)

The placed README was written from the v1.0 notes before the Dec 5 audit's corrections, and three of its lines are now stale against the v1.1 book and the audit. These are one-line doc corrections for the README's next touch, not findings against the code:

1. **"Real Title/Subject metadata"** — wrong for the placed file: v1.1 dropped Subject (N2). Should read "Real Title metadata (Subject dropped in v1.1)".
2. **"Pack 9: the CI gate doesn't bite — every headless harness step in `headless-ci.yml` ends in `|| true`, so a `[PERF] FAIL` line never fails the job"** — already disproven by the Dec 5 audit §2a (three-way verification: `ci_gate.sh` fails on empty log, FAIL lines, and missing markers, and requires a `RESULT PASS` line for bare PASS markers). The gate bites for what the harness measures; the gap is gate *content*, not bite.
3. **"Pack 3 ETC2/ASTC: `import_etc2_astc = true`" under "Already built"** — overturned by P-M4 (all 30 texture `.import` files are Lossless, `compress/mode=0`; the flag is inert). Only the project flag is built.

Placement itself verified: the branch tree contains `docs/handbooks/godot4_profiling_mobile_frame_budgets_complete_masterbook_v1_1.pdf` (1,230,145 bytes, 12 pages, as named in the README). PR #25 head `0d0d829`, open, MERGEABLE, retitled "(v1.1 Patched)".

## 4. Audit-impact table (finding by finding)

**Changed (2):**

| Finding / plan | v1.1 effect |
|---|---|
| **P-M7 / PF-F** — PSO warmup (Pack 5) | Book now prescribes the correct shape (Site 1). Plan updated to cite the v1.1 wording (§5). N1 camera-guarantee stays a build requirement. **D11's "GPUParticles2D effects" phrase is NOT adopted** — see §5 flag. |
| **PF-B** — Pack 9 soak gate | Soak command now safe to paste as printed (§5). Nothing else in the plan changes: the gate-content gap is unchanged, the book fix only repairs the cited command. |

**Unchanged (all others — no v1.1 hunk touches their packs):**

| Finding | Status |
|---|---|
| P-M1 zero frame telemetry; P-M2 no HUD/logger; P-M3 600 ticks are not frames | Unchanged (Pack 1 / Pack 9 shape). PF-A unchanged. |
| P-M4 VRAM Lossless / inert flag | Unchanged (Pack 3 byte-identical). PF-C unchanged. C9 still correct. |
| P-M5 material-per-instance | Unchanged in substance; evidence re-pointed (§1a). PF-D unchanged (line refs updated: `route_3d_overlay.gd:128/:142`, `vfx_3d.gd:55/:70/:84/:108`). |
| P-M6 threaded loading absent | Unchanged (Pack 6 untouched). PF-E unchanged; still needs Glenn's call (§2b of the audit). |
| P-M8 AI tick not staggered | Unchanged (Pack 4). Evidence re-pointed: `sim_world.gd:470`, `planning_root.gd:281–339`. PF-K unchanged. |
| P-M9 no thermal leg; P-M10 no device QA; P-M11 release preset / profileable | Unchanged (Pack 8). PF-G / PF-H unchanged. |
| P-m1–P-m18 (all minors) | Unchanged. Line re-pointing only: P-m14 `_process` range now `vfx_3d.gd:250–293`; P-m10 `headless-ci.yml:203` still correct (perf step untouched by the new parity step). |
| C5, C6, C7, C8, C10, C11; 16 KB floor 4.5 | Unchanged (§3). |
| C4 / D5 (Jolt) | **Still wrong in-book**; D12 applies; D5 stands. |

**Scorecard (Dec 5 audit §6): 0 compliant / 5 partial / 3 violated / 2 N-A — unchanged.** No pack changed compliance: Pack 5's *book text* is fixed, but the repo's warmup state (none exists) is unchanged, so Pack 5 stays partial, not compliant. A book fix is not a code fix.

## 5. Updated plan wording (replaces the Dec 5 audit's PF-F and PF-B citations)

### PF-F (revised) — Corrected PSO warmup (fixes P-M7; D8 + D11 — depends on PF-E for the overlay, can land standalone)

**What changed vs the Dec 5 draft:** the book now prescribes the correct shape. Cite the **v1.1** step-1 wording — "place tiny warmup meshes INSIDE the active camera frustum (behind UI overlay!)" — instead of the v1.0 "offscreen" wording. Everything else in the plan stands, plus the N1 requirement made explicit:

- The warmup list is unchanged: `fog_mask` + `wall_cutaway` + inline fog-overlay shader + greybox `StandardMaterial3D`s + one instance of each pooled VFX mesh/material. Explicitly excluded: the 4 unreferenced addon shaders and `palette_swap`.
- **N1 build requirement (do not copy the book's snippet verbatim):** the v1.1 snippet code is unchanged from v1.0 — it still does `mi.position = Vector3(0, 0, -2)` + `add_child(mi)` with no camera creation or verification. The build must place the warmup meshes in the live 3D scene in front of `TacticalCamera3D` (or a dedicated warmup `SubViewport` with its own `Camera3D`), positioned behind the loading overlay, and **assert at least one PSO compile happened** (e.g. log the warmup pass) rather than assuming the meshes rendered. A 2D loading screen with no 3D camera warms nothing.
- **FLAG — D11's "GPUParticles2D effects" phrase is wrong and must not enter the plan:** the notes §7.4 D11 says to scope the warmup to "the 3D view's materials and the GPUParticles2D effects". The Dec 5 audit (P-M7) established there are **no particle nodes in this repo** — re-verified at current main: code search returns **0 hits** for `GPUParticles`, `CPUParticles`, and `ParticleProcessMaterial` repo-wide. All VFX is pooled `MeshInstance3D` / `Sprite3D` / `OmniLight3D`. The PF-F scope stays **shaders + greybox materials + pooled VFX meshes**; the D11 phrase is a notes error carried from v1.0 D8, not a build instruction.
- No ubershader / pipeline-cache / Shader Baker code (inert under `gl_compatibility` — C1, now stated in-book at Site 2). Headless skip unchanged. Acceptance criteria unchanged from the Dec 5 draft.

### PF-B (revised citation only) — Extend `perf_stress_harness.gd` into the Pack 9 soak gate (fixes P-M1 gate half, P-M3, P-m8, P-m10; D2)

**What changed vs the Dec 5 draft:** one citation. The book's soak command is now safe to paste as printed:

```
godot --headless --quit-after 300 --path . --script res://tests/perf_budget_gate.gd
```

(C3 fixed, Site 3.) Nothing else in PF-B changes: the harness + CI wiring, the orphan / MEMORY_STATIC / draw-call sampling, the 60-frame pump phase, the `600-tick sim × 2 + 60-frame pump` soak shape (C7), the `[PERF] RESULT PASS` marker, and the `IMPL-P6:206` `timeout 120` → `180` doc correction are all as drafted. Note the book's "300-frame step" shape is still rejected for the headless gate (P-M3 — the gate runs zero frames); C7 stands. The book's gate script `perf_budget_gate.gd` remains hypothetical — the repo's actual gate is `perf_stress_harness.gd` as PF-B specifies.

## 6. Decisions for Glenn (D11–D13, continuing D1–D10 — not decided here)

- **D11 — Adopt the v1.1 warmup step-1 wording for the D8 build?** Recommend: **yes** — the book now prescribes the correct shape (inside the frustum, behind the overlay). Keep the N1 camera-guarantee requirement, and scope the warmup to the 3D view's materials and the pooled VFX meshes — **not** GPUParticles2D effects (none exist; §5 flag). See revised PF-F.
- **D12 — C4 still wrong: attach the Jolt opt-in correction to every Pack 7 citation.** Jolt built in from 4.4, default only for new 3D projects from 4.6, opt-in via `physics/3d/physics_engine = "Jolt Physics"`. D5 (explicitly decline Jolt for TacPlanShooter) stands unchanged.
- **D13 — Delta track, not a full re-audit (recommendation).** Executed as this track: exactly 3 change sites, all in Packs 5 and 9; the rest of the book is byte-identical and the v1.0 findings stand as filed.

## 7. Verdict

**NOT RECONCILED stands.** The Dec 5 audit's 11 MAJOR + 18 minor findings are all still open against current main `3f342cc`; the v1.1 book fixes repair three of the four wrong items in the *handbook* (C1, C2, C3 — the three sharpest v1.0 corrections, fixed with the exact wording the v1.0 notes prescribed) and leave one still wrong (C4). No code changed in response to the book. The ranked plan order from the Dec 5 audit (PF-A → PF-B → PF-C → PF-D → PF-I → PF-E → PF-F → PF-G → PF-H → PF-K → PF-J) is unchanged; PF-F and PF-B now cite the corrected v1.1 book text. Glenn remains the sole merge authority; PR #25 (handbook PDFs) is still open and docs-only.
