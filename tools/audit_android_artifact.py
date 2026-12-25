#!/usr/bin/env python3
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
import argparse
import struct
import sys
import tempfile
import zipfile
from pathlib import Path

ELF_MAGIC = b"\x7fELF"
PT_LOAD = 1
MIN_ALIGN = 0x4000


def check_elf_16kb(blob: bytes) -> tuple[bool, list[int]]:
    if len(blob) < 64 or blob[:4] != ELF_MAGIC:
        return False, []
    ei_class = blob[4]
    ei_data = blob[5]
    endian = "<" if ei_data == 1 else ">"
    aligns: list[int] = []
    if ei_class == 2:
        e_phoff = struct.unpack_from(endian + "Q", blob, 32)[0]
        e_phentsize, e_phnum = struct.unpack_from(endian + "HH", blob, 54)
        for i in range(e_phnum):
            off = e_phoff + i * e_phentsize
            if off + 56 > len(blob):
                return False, aligns
            p_type = struct.unpack_from(endian + "I", blob, off)[0]
            if p_type == PT_LOAD:
                p_align = struct.unpack_from(endian + "Q", blob, off + 48)[0]
                aligns.append(p_align)
    elif ei_class == 1:
        e_phoff = struct.unpack_from(endian + "I", blob, 28)[0]
        e_phentsize, e_phnum = struct.unpack_from(endian + "HH", blob, 42)
        for i in range(e_phnum):
            off = e_phoff + i * e_phentsize
            if off + 32 > len(blob):
                return False, aligns
            p_type = struct.unpack_from(endian + "I", blob, off)[0]
            if p_type == PT_LOAD:
                p_align = struct.unpack_from(endian + "I", blob, off + 28)[0]
                aligns.append(p_align)
    else:
        return False, aligns
    ok = len(aligns) > 0 and all(a >= MIN_ALIGN for a in aligns)
    return ok, aligns


def audit_archive(path: Path) -> int:
    if not path.is_file():
        print(f"MISSING_ARCHIVE {path}")
        return 1
    failures = 0
    with zipfile.ZipFile(path, "r") as zf:
        names = zf.namelist()
        if not any(n.endswith("AndroidManifest.xml") for n in names):
            print("FAIL_MANIFEST missing AndroidManifest.xml")
            failures += 1
        for n in names:
            low = n.lower()
            if low.endswith(".keystore") or low.endswith(".jks") or low.endswith("local.properties") or low.endswith("/.env"):
                print(f"FAIL_SECRET forbidden archive entry: {n}")
                failures += 1
        so_files = [n for n in names if n.endswith(".so")]
        if not so_files:
            print("FAIL_ELF no .so libraries found")
            failures += 1
        for so in so_files:
            ok, aligns = check_elf_16kb(zf.read(so))
            print(f"ELF {'PASS' if ok else 'FAIL'} {so} pt_load_aligns={[hex(a) for a in aligns]}")
            if not ok:
                failures += 1
    print(f"AUDIT_ANDROID {'PASS' if failures == 0 else 'FAIL'} failures={failures}")
    return 0 if failures == 0 else 1


def _synthetic_elf64(align: int) -> bytes:
    buf = bytearray(64 + 56)
    buf[0:4] = ELF_MAGIC
    buf[4] = 2
    buf[5] = 1
    struct.pack_into("<HHIQQQIHHHHHH", buf, 16, 3, 183, 1, 0, 64, 0, 0, 64, 56, 1, 0, 0, 0)
    struct.pack_into("<IIQQQQQQ", buf, 64, PT_LOAD, 5, 0, 0, 0, 120, 120, align)
    return bytes(buf)


def audit_elf(path: Path) -> int:
    if not path.is_file():
        print(f"MISSING_ELF {path}")
        return 1
    ok, aligns = check_elf_16kb(path.read_bytes())
    print(f"ELF {'PASS' if ok else 'FAIL'} {path} pt_load_aligns={[hex(a) for a in aligns]}")
    print(f"AUDIT_ANDROID {'PASS' if ok else 'FAIL'} failures={0 if ok else 1}")
    return 0 if ok else 1


def self_test() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        good_apk = Path(tmp) / "good.apk"
        with zipfile.ZipFile(good_apk, "w") as zf:
            zf.writestr("AndroidManifest.xml", b"manifest")
            zf.writestr("lib/arm64-v8a/libgodot_android.so", _synthetic_elf64(0x4000))
        bad_apk = Path(tmp) / "bad.apk"
        with zipfile.ZipFile(bad_apk, "w") as zf:
            zf.writestr("AndroidManifest.xml", b"manifest")
            zf.writestr("lib/arm64-v8a/libgodot_android.so", _synthetic_elf64(0x1000))
        good_so = Path(tmp) / "good.so"
        good_so.write_bytes(_synthetic_elf64(0x4000))
        bad_so = Path(tmp) / "bad.so"
        bad_so.write_bytes(_synthetic_elf64(0x1000))
        if audit_archive(good_apk) != 0:
            return 1
        if audit_archive(bad_apk) == 0:
            return 1
        if audit_elf(good_so) != 0:
            return 1
        if audit_elf(bad_so) == 0:
            return 1
    print("AUDIT_ANDROID_SELF_TEST PASS")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("archive", nargs="?")
    ap.add_argument("--elf", dest="elf_path", help="Audit a standalone ELF .so for 16 KB PT_LOAD alignment")
    ap.add_argument("--self-test", action="store_true")
    ns = ap.parse_args()
    if ns.self_test:
        return self_test()
    if ns.elf_path:
        return audit_elf(Path(ns.elf_path))
    if not ns.archive:
        ap.error("provide archive path, --elf, or --self-test")
    return audit_archive(Path(ns.archive))


if __name__ == "__main__":
    sys.exit(main())
