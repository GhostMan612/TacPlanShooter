#!/usr/bin/env bash
set -u
log="$1"
shift
if [ ! -s "$log" ]; then
  echo "::error::$log is empty"
  exit 1
fi
bad=$(grep -vF 'ERROR: Condition "!m" is true' "$log" | grep -E "SCRIPT ERROR|Parse Error|Compile Error|\bFAIL\b|^ERROR:|^\s*ERROR:" | grep -viE "resources still in use at exit|ObjectDB instances leaked|StringName: .* unclaimed|mesh_get_surface_count|Condition .!m. is true")
if [ -n "$bad" ]; then
  echo "::error::$log contains failures"
  echo "$bad" | head -40
  exit 1
fi
for need in "$@"; do
  if ! grep -qF -- "$need" "$log"; then
    echo "::error::$log is missing required marker: $need"
    exit 1
  fi
done
# M23: a bare "PASS" marker is satisfied by any earlier per-test PASS line,
# so a harness killed mid-run (timeout, crash) still passes the gate: the log
# holds PASS lines and no FAIL/RESULT line at all. The six bare-"PASS" gates
# (determinism, meta progression, UI polish, map validation, UI audio, map
# editor) all print a final "[HARNESS] RESULT PASS failures=0" line, so
# require that line whenever the marker is the bare word PASS. Other gates
# are unaffected: their markers are specific RESULT lines, boot text, or
# probe caps, never the bare word PASS. The workflow's marker arguments are
# unchanged (tightening them to RESULT markers is a workflow edit, left as a
# follow-up); this closes the hole from inside the gate instead.
for need in "$@"; do
  if [ "$need" = "PASS" ] && ! grep -qF "RESULT PASS" "$log"; then
    echo "::error::$log is missing required RESULT PASS line (harness may have been killed mid-run)"
    exit 1
  fi
done
echo "gate ok: $log"

