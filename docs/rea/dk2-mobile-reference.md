# Door Kickers 2 on Android — the new mobile reference (REA wave 2, item 12)

Source: REA pass 2, `deep-proprietary-b.md` §4 (Door Kickers 2) + live
store re-check 8 Dec 2026. Verdict: **IDEAS-ONLY** (proprietary,
KillHouse Games). Nothing below is DK2 code, assets, or behaviour copied
from a binary — it is a reference sheet plus the TacPlan policy it
motivates.

## DK2 Android facts (verified 8 Dec 2026)

- **Launch:** Google Play, 2 Dec 2026 (iOS the same week); 1.0 on PC
  (Windows/macOS) was 10 Feb 2025.
- **Price:** **$9.99** premium, US listing. No ads, no in-app purchases
  on the listing.
- **Package:** `com.khg.doorkickers2`, developer KILLHOUSE GAMES SRL.
- **Version at check:** **1.14.05** (Google Play, updated 3 Dec 2026).
- **Minimum:** **Android 10+** (Play listing data via AndroidFit;
  note the Play web listing itself does not always surface a minimum —
  check the store's own compatibility message on the device before
  treating this as a hard floor).
- **PC↔mobile save transfer:** import/export via **patch 1.13**
  (official FAQ). The save moves between platforms as a file the player
  carries — no account, no cloud lock-in.
- **No editor / modding on mobile at launch** (official FAQ). The level
  editor and Workshop/Nexus modding stay PC-only.
- **Scope note from the FAQ:** co-op up to 4 players, campaigns
  single-player, host-controlled pause.

## What TacPlan takes from this

1. **DK2 mobile is the touch-UX reference to study, not DK1.**
   Full 3D top-down game on a phone at a premium price, Steam Deck
   touchscreen controls included. TacPlan's view3d + touch planning
   should be judged against it.
2. **PC↔mobile save transfer as a file, not a service.** Implemented
   in this PR in `scripts/meta/progression_save.gd` (see "Transfer
   format" below).
3. **"No editor on mobile" as an explicit scope cut to copy.** The
   mission/map editor stays a desktop/laptop feature; mobile ships the
   game, the planner, and the campaign — not the tooling.

## Transfer format (implemented)

- **Envelope:** the existing `TPSAVE1` JSON envelope
  (`ProgressionSave.PORTABLE_FORMAT`), with `schema_version`,
  `device`, `updated_unix`, SHA-256 `digest` over the payload, and a
  `mission_id`.
- **Export:** `export_portable_envelope(device_tag, mission_id,
  updated_unix)` for the string form;
  `export_portable_to_file(path, device_tag, mission_id)` writes it to
  a device-agnostic `user://` path (`PORTABLE_EXPORT_PATH` =
  `user://progression_export.json`) with the same atomic temp+rename
  write as the local save and the same `load_failed` guard.
- **Import:** `import_portable_string(raw, expected_mission_id)` /
  `import_portable_from_file(path, expected_mission_id)`. Strict:
  rejects empty/unparseable input, wrong format, a schema version
  other than `SCHEMA_VERSION`, a digest mismatch, a payload that does
  not load, and — when both sides carry a mission id — a mission-id
  mismatch. Returns `null` on any failure. **An import never touches
  the live save**; the caller decides what to do with the returned
  object (keep both, overwrite, or prompt).
- **Device-agnostic paths:** only `user://` paths are used. No
  absolute device path is ever written into a save or an envelope.

## TacPlan mobile policy (restated from the REA brief)

- Shippable with **zero live services**: no account, no cloud, no
  backend call in the transfer path. The file is the transfer.
- Save transfer is a player-carried file between the player's own
  devices, exactly like DK2's patch-1.13 import/export.
- Editor/modding stays desktop/laptop; mobile is play + plan +
  campaign.

## Deliberately excluded

- No DK2 touch-UX study (controls, layout, gestures) — that is a
  separate playtest task on a real device, not this PR.
- No cloud sync, no conflict UI: `resolve_cloud_conflict()` already
  exists for the cloud envelope and is untouched; the portable path
  refuses a mismatched transfer instead of merging it.
- No mission-id authority: `mission_id` is a caller-supplied label
  (`campaign_state` does not track a current mission id yet). When
  neither side carries one, the check is skipped, never faked.

## Follow-ups

- Wire `export_portable_to_file` / `import_portable_from_file` into a
  campaign-screen share/import flow (Android share sheet on export,
  file picker on import).
- Record the active mission id in `campaign_state` so the mission-id
  check applies on every transfer instead of only when the caller
  passes one.
- Device test: export on the Moto G, carry the file to PC, import,
  and confirm the campaign state matches.
