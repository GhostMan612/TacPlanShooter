#!/usr/bin/env python3
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
import argparse
import io
import struct
import sys
import zipfile

ELF_MAGIC = b"\x7fELF"
PT_LOAD = 1
PT_GNU_RELRO = 0x6474E552
PAGE_16KB = 0x4000
APK_SIG_MAGIC = b"APK Sig Block 42"

FORBIDDEN_ARCHIVE_PATTERNS = (
    ".keystore",
    ".jks",
    ".env",
    "local.properties",
    "export_credentials.cfg",
)

FORBIDDEN_MANIFEST_PERMS = (
    b"android.permission.READ_EXTERNAL_STORAGE",
    b"android.permission.WRITE_EXTERNAL_STORAGE",
    b"android.permission.RECORD_AUDIO",
    b"android.permission.CAMERA",
    b"android.permission.ACCESS_FINE_LOCATION",
    b"com.google.android.gms.permission.AD_ID",
)


def inspect_elf64_bytes(blob: bytes, name: str) -> list[str]:
    errs: list[str] = []
    if len(blob) < 64 or blob[:4] != ELF_MAGIC:
        return [f"{name}: invalid ELF header"]
    if blob[4] != 2 or blob[5] != 1:
        return [f"{name}: expected 64-bit little-endian ELF"]
    e_phoff = struct.unpack_from("<Q", blob, 32)[0]
    e_phentsize = struct.unpack_from("<H", blob, 54)[0]
    e_phnum = struct.unpack_from("<H", blob, 56)[0]
    if e_phoff + e_phentsize * e_phnum > len(blob):
        return [f"{name}: truncated program header table"]
    has_load = False
    has_relro = False
    for idx in range(e_phnum):
        off = e_phoff + idx * e_phentsize
        p_type = struct.unpack_from("<I", blob, off)[0]
        p_align = struct.unpack_from("<Q", blob, off + 48)[0]
        if p_type == PT_LOAD:
            has_load = True
            if p_align < PAGE_16KB or (p_align % PAGE_16KB) != 0:
                errs.append(f"{name}: PT_LOAD[{idx}] p_align=0x{p_align:x} < 0x4000 (16 KB rule)")
        elif p_type == PT_GNU_RELRO:
            has_relro = True
    if not has_load:
        errs.append(f"{name}: missing PT_LOAD segment")
    if not has_relro:
        errs.append(f"{name}: missing PT_GNU_RELRO hardening segment")
    return errs


def inspect_manifest_bytes(blob: bytes) -> list[str]:
    errs: list[str] = []
    for perm in FORBIDDEN_MANIFEST_PERMS:
        utf16_perm = perm.decode("ascii").encode("utf-16le")
        if perm in blob or utf16_perm in blob:
            errs.append(f"AndroidManifest.xml contains forbidden permission {perm.decode('ascii')}")
    if b"debuggable" in blob and b'debuggable="true"' in blob:
        errs.append("AndroidManifest.xml enables android:debuggable=true")
    return errs


def audit_apk_bytes(raw_zip: bytes, require_v2_sig: bool = False) -> list[str]:
    errs: list[str] = []
    with zipfile.ZipFile(io.BytesIO(raw_zip), "r") as zf:
        names = zf.namelist()
        for entry in names:
            low = entry.lower()
            for bad_ext in FORBIDDEN_ARCHIVE_PATTERNS:
                if low.endswith(bad_ext):
                    errs.append(f"Archive contains sensitive artifact: {entry}")
            if low.startswith("lib/") and low.endswith(".so"):
                errs.extend(inspect_elf64_bytes(zf.read(entry), entry))
        if "AndroidManifest.xml" not in names:
            errs.append("Missing AndroidManifest.xml")
        else:
            errs.extend(inspect_manifest_bytes(zf.read("AndroidManifest.xml")))
    if require_v2_sig and APK_SIG_MAGIC not in raw_zip:
        errs.append("Missing APK Signature Block v2/v3 magic")
    return errs


def _synth_elf64(p_align: int, include_relro: bool) -> bytes:
    buf = bytearray(64 + 2 * 56)
    buf[0:4] = ELF_MAGIC
    buf[4] = 2
    buf[5] = 1
    buf[6] = 1
    struct.pack_into("<HHIQQQIHHHHHH", buf, 16, 3, 183, 1, 0, 64, 0, 0, 64, 56, 2 if include_relro else 1, 0, 0, 0)
    struct.pack_into("<IIQQQQQQ", buf, 64, PT_LOAD, 5, 0, 0, 0, 128, 128, p_align)
    if include_relro:
        struct.pack_into("<IIQQQQQQ", buf, 64 + 56, PT_GNU_RELRO, 4, 0, 0, 0, 64, 64, 16)
    return bytes(buf)


def _synth_zip(entries: dict[str, bytes]) -> bytes:
    bio = io.BytesIO()
    with zipfile.ZipFile(bio, "w", compression=zipfile.ZIP_STORED) as zf:
        for k, v in entries.items():
            zf.writestr(k, v)
    return bio.getvalue()


def run_self_test() -> int:
    good_apk = _synth_zip({
        "AndroidManifest.xml": b'<manifest package="com.tacplan.shooter"></manifest>',
        "lib/arm64-v8a/libgodot_android.so": _synth_elf64(PAGE_16KB, True),
    }) + APK_SIG_MAGIC
    good_errs = audit_apk_bytes(good_apk, require_v2_sig=True)
    if good_errs:
        print("SELF_TEST unexpected errors on compliant sample:", good_errs)
        return 1

    bad_4kb = _synth_zip({
        "AndroidManifest.xml": b'<manifest><uses-permission android:name="android.permission.CAMERA"/></manifest>',
        "lib/arm64-v8a/libbad.so": _synth_elf64(0x1000, False),
        "secrets/upload.keystore": b"secret",
    })
    bad_errs = audit_apk_bytes(bad_4kb, require_v2_sig=True)
    joined = "\n".join(bad_errs)
    expected = ("p_align=0x1000", "PT_GNU_RELRO", "CAMERA", "upload.keystore", "APK Signature Block")
    for token in expected:
        if token not in joined:
            print(f"SELF_TEST missed expected detection '{token}' in:\n{joined}")
            return 1
    print("[APK_AUDIT] SELF_TEST PASS")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="TacPlan Shooter Android 16 & Security Release Auditor")
    ap.add_argument("apk", nargs="?", help="Path to APK/AAB to inspect")
    ap.add_argument("--require-v2-sig", action="store_true", help="Require APK Sig Block 42")
    ap.add_argument("--self-test", action="store_true", help="Run internal synthetic compliance/non-compliance tests")
    args = ap.parse_args()
    if args.self_test:
        return run_self_test()
    if not args.apk:
        ap.print_help()
        return 2
    with open(args.apk, "rb") as f:
        errs = audit_apk_bytes(f.read(), require_v2_sig=args.require_v2_sig)
    if errs:
        for e in errs:
            print("[APK_AUDIT] ERROR:", e)
        return 1
    print("[APK_AUDIT] RESULT PASS:", args.apk)
    return 0


if __name__ == "__main__":
    sys.exit(main())
