"""Run two independent Godot games over loopback and compare their recordings."""

import argparse
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import tempfile
import time


ROOT = Path(__file__).resolve().parents[1]
# Mode and map indices from the lobby; the user data directory starts empty.
CASES = {
    "breach": (0, 1),
    "coop": (1, 1),
    "floors": (1, 4),
    "procedural": (1, 10),
    "extraction": (2, 1),
}
PASS = re.compile(r"^\[LAN_GAME\] PASS tick=\d+ winner=-?\d+ state=[0-9a-f]{64} journal=[0-9a-f]{64}$")
ERROR = re.compile(r"\b(?:ERROR|FAIL|FAILED)\b|Leaked instance:|were leaked|[Rr]esource.*still in use|^WARNING:")


def executable(requested):
    if requested:
        return shutil.which(requested)
    for candidate in (ROOT / "bin/godot", "godot", "godot4",
                      r"C:\Godot\4.8\Godot_v4.8-stable_win64_console.exe",
                      r"C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe"):
        path = shutil.which(str(candidate))
        if path:
            return path
    return None


def run_case(godot, case, directory, asymmetric_backend=False):
    mode, level = CASES[case]
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind(("127.0.0.1", 0))
        port = str(sock.getsockname()[1])
    jobs = {}
    deadline = time.monotonic() + 75
    try:
        for role in ("host", "client"):
            work = directory / role
            work.mkdir(parents=True)
            env = os.environ.copy()
            for key in ("APPDATA", "LOCALAPPDATA", "TMP", "TEMP", "HOME", "XDG_DATA_HOME",
                        "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                env[key] = str(work)
            if asymmetric_backend and role == "client":
                env["TACPLAN_FORCE_GDSCRIPT"] = "1"
            else:
                env.pop("TACPLAN_FORCE_GDSCRIPT", None)
            cmd = [godot, "--headless", "--path", str(ROOT), "--log-file", str(work / "godot.log"),
                   "--script", "res://tests/lan_gameplay.gd", "--", role, port, str(mode), str(level)]
            with (work / "output.log").open("wb") as log:
                jobs[role] = subprocess.Popen(cmd, cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT)
        for job in jobs.values():
            job.wait(timeout=max(0, deadline - time.monotonic()))
    except subprocess.TimeoutExpired:
        print(f"[LAN] FAIL {case}: process timeout")
        return False
    finally:
        for job in jobs.values():
            if job.poll() is None:
                job.kill()
                job.wait()
    # Godot exit codes vary across versions. Require a positive terminal marker
    # from each game and check the entire log, including shutdown.
    results = []
    for role in jobs:
        lines = (directory / role / "output.log").read_text(encoding="utf-8", errors="replace").splitlines()
        errors = [line for line in lines if ERROR.search(line)]
        passed = [line for line in lines if PASS.fullmatch(line)]
        if errors or len(passed) != 1:
            details = errors or ["missing or duplicate terminal result"]
            print(f"[LAN] FAIL {case} {role}: " + "\n".join(details[:6]))
        else:
            results.append(passed[0])
    if len(results) != 2:
        return False
    if results[0] != results[1]:
        print(f"[LAN] FAIL {case}: different outcomes\n" + "\n".join(results))
        return False
    print(f"[LAN] {case} {results[0].split('] ')[1]}", flush=True)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN"))
    parser.add_argument("--case", action="append", choices=CASES, dest="cases")
    parser.add_argument("--asymmetric-backend", action="store_true",
                        help="Run host with native Rust GDExtension and client with forced GDScript FpMath fallback.")
    args = parser.parse_args()
    godot = executable(args.godot)
    if not godot:
        parser.error("Godot 4.8 not found. Set GODOT_BIN or use --godot.")
    scratch = ROOT / "tmp"
    scratch.mkdir(exist_ok=True)
    failures = 0
    for case in args.cases or CASES:
        with tempfile.TemporaryDirectory(prefix="lan-", dir=scratch) as tmp:
            if not run_case(godot, case, Path(tmp), asymmetric_backend=args.asymmetric_backend):
                failures += 1
    print(f"[LAN] RESULT {'FAIL' if failures else 'PASS'} failures={failures}")
    return int(failures != 0)


if __name__ == "__main__":
    raise SystemExit(main())
