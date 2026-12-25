#!/usr/bin/env python3
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
import argparse
import os
import platform
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CRATE_DIR = ROOT / "native" / "tacplan-sim"
BIN_DIR = ROOT / "addons" / "tacplan_native" / "bin"


def _find_android_linker() -> Path | None:
    is_win = platform.system() == "Windows"
    host_tag = "windows-x86_64" if is_win else "linux-x86_64"
    ext = ".cmd" if is_win else ""
    candidates: list[Path] = []
    for env_key in ("ANDROID_NDK_LATEST_HOME", "ANDROID_NDK_HOME", "ANDROID_NDK_ROOT"):
        val = os.environ.get(env_key)
        if val:
            candidates.append(Path(val))
    for sdk_env in ("ANDROID_SDK_ROOT", "ANDROID_HOME"):
        val = os.environ.get(sdk_env)
        if val:
            ndk_root = Path(val) / "ndk"
            if ndk_root.is_dir():
                candidates.extend(sorted(ndk_root.iterdir(), reverse=True))
    if is_win:
        win_ndk = Path(r"C:\android\sdk\ndk")
        if win_ndk.is_dir():
            candidates.extend(sorted(win_ndk.iterdir(), reverse=True))
    for ndk in candidates:
        bin_dir = ndk / "toolchains" / "llvm" / "prebuilt" / host_tag / "bin"
        if not bin_dir.is_dir():
            continue
        for api in (35, 34, 33, 31, 29, 24, 21):
            clang = bin_dir / f"aarch64-linux-android{api}-clang{ext}"
            if clang.is_file():
                return clang
    return None


def build_host() -> Path:
    cmd = ["cargo", "build", "--release"]
    subprocess.run(cmd, cwd=CRATE_DIR, check=True)
    is_win = platform.system() == "Windows"
    lib_name = "tacplan_sim.dll" if is_win else "libtacplan_sim.so"
    src = CRATE_DIR / "target" / "release" / lib_name
    if not src.is_file():
        raise FileNotFoundError(f"Missing compiled host library: {src}")
    BIN_DIR.mkdir(parents=True, exist_ok=True)
    dst = BIN_DIR / lib_name
    shutil.copy2(src, dst)
    print(f"[NATIVE_BUILD] HOST OK -> {dst} ({dst.stat().st_size} bytes)")
    return dst


def build_android() -> Path:
    linker = _find_android_linker()
    if linker is None:
        raise RuntimeError("Android NDK aarch64-linux-android clang linker not found")
    env = os.environ.copy()
    env["CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER"] = str(linker)
    cmd = ["cargo", "build", "--release", "--target", "aarch64-linux-android"]
    subprocess.run(cmd, cwd=CRATE_DIR, env=env, check=True)
    src = CRATE_DIR / "target" / "aarch64-linux-android" / "release" / "libtacplan_sim.so"
    if not src.is_file():
        raise FileNotFoundError(f"Missing compiled Android arm64 library: {src}")
    BIN_DIR.mkdir(parents=True, exist_ok=True)
    dst = BIN_DIR / "libtacplan_sim_android_arm64.so"
    shutil.copy2(src, dst)
    print(f"[NATIVE_BUILD] ANDROID_ARM64 OK -> {dst} ({dst.stat().st_size} bytes)")
    return dst


def main() -> int:
    ap = argparse.ArgumentParser(description="Build tacplan-sim Rust GDExtension binary.")
    ap.add_argument("--android", action="store_true", help="Cross-compile aarch64-linux-android .so")
    ap.add_argument("--host-and-android", action="store_true", help="Build both host and Android arm64")
    ns = ap.parse_args()
    if ns.host_and_android:
        build_host()
        build_android()
    elif ns.android:
        build_android()
    else:
        build_host()
    return 0


if __name__ == "__main__":
    sys.exit(main())
