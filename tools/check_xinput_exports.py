#!/usr/bin/env python3
"""Fail if a built xinput1_3.dll is missing the proxy exports listed in src/xinput1_3.def."""
import struct
import sys

EXPECTED = {
    2: "XInputGetState",
    3: "XInputSetState",
    4: "XInputGetCapabilities",
    5: "XInputEnable",
    6: "XInputGetDSoundAudioDeviceGuids",
    7: "XInputGetBatteryInformation",
    8: "XInputGetKeystroke",
    100: None,  # XInputGetStateEx NONAME
    101: None,
    102: None,
    103: None,
}


def u16(d, o):
    return struct.unpack_from("<H", d, o)[0]


def u32(d, o):
    return struct.unpack_from("<I", d, o)[0]


def rva_to_off(d, sections, rva):
    for va, raw, size in sections:
        if va <= rva < va + size:
            return raw + (rva - va)
    raise SystemExit(f"RVA {rva:#x} is not in any section")


def exports(path):
    d = open(path, "rb").read()
    if d[:2] != b"MZ":
        raise SystemExit(f"{path}: not a PE file")
    pe = u32(d, 0x3C)
    if d[pe:pe + 4] != b"PE\0\0":
        raise SystemExit(f"{path}: missing PE signature")
    nsec = u16(d, pe + 6)
    opt = pe + 24
    magic = u16(d, opt)
    dd = opt + (96 if magic == 0x10B else 112)
    export_rva = u32(d, dd)
    if not export_rva:
        raise SystemExit(f"{path}: no export directory")
    sec0 = opt + u16(d, pe + 20)
    sections = []
    for i in range(nsec):
        s = sec0 + i * 40
        sections.append((u32(d, s + 12), u32(d, s + 20), u32(d, s + 16)))
    exp = rva_to_off(d, sections, export_rva)
    ordinal_base = u32(d, exp + 16)
    nfunc = u32(d, exp + 20)
    nnames = u32(d, exp + 24)
    funcs = rva_to_off(d, sections, u32(d, exp + 28))
    names = rva_to_off(d, sections, u32(d, exp + 32))
    ords = rva_to_off(d, sections, u32(d, exp + 36))
    by_ord = {}
    for i in range(nfunc):
        by_ord[ordinal_base + i] = None if u32(d, funcs + i * 4) == 0 else ""
    named = {}
    for i in range(nnames):
        name_rva = u32(d, names + i * 4)
        name_off = rva_to_off(d, sections, name_rva)
        end = d.index(b"\0", name_off)
        name = d[name_off:end].decode("ascii")
        ordinal = ordinal_base + u16(d, ords + i * 2)
        named[ordinal] = name
        by_ord[ordinal] = name
    return named, by_ord


def main():
    if len(sys.argv) != 2:
        raise SystemExit("usage: check_xinput_exports.py path/to/xinput1_3.dll")
    path = sys.argv[1]
    named, by_ord = exports(path)
    missing = []
    for ordinal, name in EXPECTED.items():
        if ordinal not in by_ord:
            missing.append(f"ordinal {ordinal}")
            continue
        if name and named.get(ordinal) != name:
            missing.append(f"{name} @{ordinal} (got {named.get(ordinal)!r})")
    if missing:
        raise SystemExit(f"{path}: missing exports: {', '.join(missing)}")
    print(f"{path}: XInput exports ok")


if __name__ == "__main__":
    main()
