# BP-09 — Mission Content & Enemy AI
> Status: ⬜ · Gates: CP-070, CP-071 · Source: blueprint §"Execution Phase" paragraphs + tactical vocabulary implications

## Enemy AI model (deterministic)
- States: IDLE / PATROL / CHASE / ENGAGE. Transitions ONLY on SimClock ticks consuming sim events.
- **Detection inputs:**
  - Visual: LOS-gated cone check (uses BP-06 polygons — no separate math path).
  - Acoustic: stance emission radius (BP-03 table) vs patrol distance — Blitz pulls patrols, Cautious slips past.
- Engagement resolution: seeded RNG ONLY for weapon spread/reaction jitter (seed in snapshot, G3); everything else fixed math.
- No cross-agent float avoidance (G5) — enemy paths follow the same adherence laws as operatives (fairness + determinism).

## Mission structure
- Objectives authored per map: reach-and-secure, hostage-extract, intel-grab archetypes (start with reach-and-secure).
- **Fatal funnels are the curriculum:** every mission must contain ≥1 doorway/corridor choke that punishes unsynchronized entry — this is where go-codes earn their keep.
- End-of-mission report: timeline of recorded events (ticks → timestamps), casualty list, detection log; deep-link each event row to replay scrub position.

## Win/fail states
- Success: objectives complete with ≥1 operative alive.
- Fail: all operatives down OR hard-fail condition (hostage harm etc.). Either way → report + replay, NEVER mid-mission retry (plan-commit irreversibility, BP-03).

## Steps
1. Patrol route authoring format (cell waypoints + dwell ticks) stored in mission JSON.
2. Detection event pipeline: candidate checks per tick (cheap distance pre-filter → LOS confirm).
3. Engagement: first-seen reaction delay (RNG-jittered), fire resolution vs cover cells.
4. Report generator reading the tick-event journal written during execution.
5. First REAL map: two-entry building, one central fatal funnel, one patrol pair on staggered timing — designed to REQUIRE a synchronized Alpha breach to clear clean.

## Exit checkpoints
CP-070 stealth/detection numbers behave per spec · CP-071 loop closes deterministically

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-015 | Tick-event journal as replay/report backbone | single recording mechanism serves scrub UI + after-action report |
