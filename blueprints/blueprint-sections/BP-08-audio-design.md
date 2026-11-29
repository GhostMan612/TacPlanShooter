# BP-08 — Audio Design (Ducking, Radio Squelch, Heartbeat Filter)
> Status: ⬜ · Gates: CP-090 (USER listen test) · Source: blueprint §"Audio Engineering for Top-Down Tactical Feedback"

Top-down orthographic views are sterile; audio is the PRIMARY vector for visceral feedback, danger, impact, and operational status.

## Mixing architecture
- Bus layout: Master → [Ambient, SFX, UI] (+ sidechain-capable duck node on Ambient).
- **Dynamic ducking:** critical gameplay info overrides ambiance. When a synchronized breach lands (C4 on reinforced door), low-frequency ambient room noise auto-compresses to emphasize acoustic impact of the explosion.
- **C4I aesthetic:** UI interactions (waypoint placed, go-code assigned) accompanied by short RANDOMIZED radio squelch transients + telemetry blips — reinforces military command-center feel and confirms input without looking.

## Audio-as-UI
On operative damage: synthesized **heartbeat** dynamically drives a LowPassFilter over the entire environmental mix — simulates combat stress / auditory exclusion. Alerts player to failing plan instantly WITHOUT diverting eyes from firefight to check health bars.

## Determinism note
Audio is presentation-layer: it may consume sim events but NEVER mutates game state (CQS). Randomization of squelch variants uses non-sim RNG freely.

## Steps
1. Default bus layout resource + duck effect wired to breach/explosion events via EventBus.
2. Synthesized placeholder clips (squelch/blips/heartbeat) — replaceable later without code changes (naming convention `sfx_ui_squelch_%02d`).
3. Heartbeat controller: intensity ↔ operative HP; filter cutoff mapping documented here when tuned.
4. USER listen gate CP-090 on device.

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-014 | Synth placeholders first, real recordings later | keeps M9 unblocked by asset sourcing |
