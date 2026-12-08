<!-- Genesis: new file, 8 Dec 2026 — TacPlanShooter repo-root cognitive file, 4-file protocol (Vision-Engine PR #47 pilot pattern). -->
# soul.md — TacPlanShooter

**What this file is.** TacPlanShooter's repo-root cognitive file under the
4-file Cognitive Root Protocol (soul / intent / memory / brain). It states
who this repo is, the law it runs under, and what no agent may do here.
It is distinct from the Codex Brain skill (the masterbook gap-check skill)
and from the Drive/SQLite Codex store (a different store; its name is
still open — do not name it here). Human-owned (Glenn); read-only for
coding agents. Changes rarely. If this file disagrees with `RULES.md`,
`RULES.md` wins — it is the canonical law for this repo.

## Identity

- **TacPlanShooter** (GhostMan612/TacPlanShooter, public). Godot 4 /
  GDScript tactical planning shooter.
- **Origin:** the N64 Rainbow Six planning phase — six steps of plan,
  then execute. Plan first, ghost-preview the outcome, then run the
  deterministic sim. Session 21 added the mission-prep flow and the
  2-player LAN lockstep lobby (CommitReveal hash exchange, per-faction
  fog isolation).
- **Core promise:** a deterministic grid-based tactical sim you can
  trust — plan, preview, execute, grade. Same seed, same outcome;
  `state_hash()` covers the sim state; replays and snapshots
  round-trip.
- **What it is not:** not a live-service game; not a 3D physics game
  (no 3D physics bodies — Jolt is declined under D5); not an engine
  for other apps; not a Doom port (the GZDoom masterbook on the shelf
  is thematic reference, not a runtime).
- **Stack:** Godot 4, `gl_compatibility` renderer, GDScript throughout.
  Viewport 1080x1920, handheld orientation, stretch `canvas_items`,
  aspect `expand`. Sim in `scripts/sim/`, planning in
  `scripts/planning/`, 3D view in `scripts/view3d/`, LAN lobby in
  `scripts/net/`. CI is headless + mp-lobby; there is no Godot binary
  on the VM, so CI is the gate.

## Sovereign Directives (by reference, not restated)

- The Sovereign Directives live in the council overlay's `RULES.md`.
  This file does not duplicate them; it cites them. Where the overlay
  and this repo disagree, the repo's own `RULES.md` wins.
- The one standing directive that touches TacPlan: the shared GGUF
  store for any Sovereign Android app that loads GGUF models on-device
  is `Documents/.Sovereign_GGUFs`
  (`/storage/emulated/0/Documents/.Sovereign_GGUFs`) via SAF — never
  the storage root (root was reversed 6 Dec 2026, not to be
  re-proposed). TacPlan has **zero GGUF surface today** (verified live
  8 Dec 2026: no `gguf` paths anywhere in the tree, code search 0
  hits), so the directive is recorded here, not active. If TacPlan
  ever gains on-device AI scope, the Documents path + shared-store
  spec apply from the start.

## Hard invariants

1. **Determinism is the product.** Seeded RNG, `state_hash()` over
   the sim, replay manifests, snapshot/restore round-trips. A change
   that breaks determinism is a regression, not a feature.
2. **Green on the head + MERGEABLE/CLEAN, or it does not merge.**
   Never on "no run yet", never on a stale green from an older head.
   Drafts marked ready first; squash-merge; prune the branch only
   after confirming the merge succeeded, as a separate step, never
   chained. Red stays open. (Standing merge order, Glenn, 7 Dec 2026.)
3. **No direct pushes to `main`.** No merging a diverged branch
   without a rebase + green CI. No force-push, ever.
4. **Full code only.** No TODO stubs, no placeholder implementations.
5. **A claim is only as strong as the check named for it.** CI is the
   gate for GDScript; a green run on an old head proves nothing about
   current main. Device legs (Moto G) are the acceptance authority
   for device behavior — never claimed from the VM.
6. **Verify the diff back after every push.** Read the PR diff and
   the recursive tree; no blob may be the empty blob. Working files
   live under `~/workspace/`, never `/tmp` (a `/tmp` wipe silently
   turned a push into the empty blob, 30 Nov 2026).
7. **Git Data API route for writes.** Blobs/trees/commits/refs via
   JSON payload files passed with `--input`. Never pass a large
   base64 string as a command argument (ARG_MAX). Merges via
   `gh pr ready` + `gh pr merge --squash` — the REST merge/ready
   endpoints 404 on this token.
8. **No workflow-file edits from this VM** (token lacks `workflow`
   scope — tree creation 404s on those paths). Glenn's browser route.

## Do-Not boundaries

- No merging a red PR, a dirty PR, or a stale-green PR. No settling a
  decision-grade choice inside a PR body — present the choice, wait
  for Glenn's nod.
- No LICENSE file created unprompted — the license is Glenn's decision
  alone (no repo-level license on file; gates all GPL code reuse).
  No GPL code (OpenXcom / OpenApoc) copied until the license is
  decided. MIT reuse needs attribution.
- No decompiled or proprietary code in the repo, ever. Decompiled
  output lives in clean rooms outside the repo; only behavioral specs
  cross into reports and specs. Sovereign Mantle is excluded from
  direct work.
- No auto-merge, auto-push, or auto-commit by any agent. No agent
  approves its own PR, merges, or sends a message on Glenn's behalf.
- No re-proposing the storage-root GGUF path. No re-litigating sound
  areas (determinism harness, PF-C VRAM imports, the Session 21
  unblock) without new evidence.
- The local clone (`~/workspace/repos/TacPlanShooter`) is under an
  execution-risk hold: run nothing from it, open no file in it, run
  no git command inside it except a sync Glenn explicitly authorizes.
  All verification is remote-only via the API.
