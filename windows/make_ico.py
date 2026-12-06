#!/usr/bin/env python3
"""Generate multi-resolution Windows AppIcon.ico from VoxTap's Studio Emerald icon."""
import pathlib, struct, subprocess, sys, tempfile

def pack_ico(png_blobs, out_path):
    # Vista+ PNG-compressed ICO format (supports 16, 32, 48, 256px cleanly)
    n = len(png_blobs)
    header = struct.pack("<HHH", 0, 1, n)
    offset = 6 + 16 * n
    entries = bytearray()
    body = bytearray()
    for px, blob in png_blobs:
        w = 0 if px >= 256 else px
        h = 0 if px >= 256 else px
        entries += struct.pack("<BBBBHHII", w, h, 0, 0, 1, 32, len(blob), offset)
        body += blob
        offset += len(blob)
    pathlib.Path(out_path).write_bytes(header + entries + body)

def pack_res(png_blobs, out_res_path):
    """Build a standard Win32 binary .res file embedding IDI_APPICON (ID 1) directly."""
    def pad4(b):
        rem = len(b) & 3
        return b + (b"\x00" * (4 - rem) if rem else b"")

    def res_entry(res_type, res_id, data):
        # Standard 32-byte numeric-type/numeric-name Win32 RES header
        hdr = struct.pack(
            "<IIHHHHIIHHHH",
            len(data), 32,
            0xFFFF, res_type,
            0xFFFF, res_id,
            0, 0,
            0x1030, 0x0409, 0, 0
        )
        return hdr + pad4(data)

    # Empty 32-byte RES prologue
    out = bytearray(struct.pack("<IIHHHHIIHHHH", 0, 32, 0xFFFF, 0, 0xFFFF, 0, 0, 0, 0, 0, 0, 0))
    grp = bytearray(struct.pack("<HHH", 0, 1, len(png_blobs)))
    for idx, (px, blob) in enumerate(png_blobs, 1):
        out += res_entry(3, idx, blob)  # RT_ICON = 3
        w = 0 if px >= 256 else px
        h = 0 if px >= 256 else px
        grp += struct.pack("<BBBBHHIH", w, h, 0, 0, 1, 32, len(blob), idx)
    out += res_entry(14, 1, bytes(grp))  # RT_GROUP_ICON = 14, ID = 1
    pathlib.Path(out_res_path).write_bytes(out)

def main():
    out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else pathlib.Path(__file__).with_name("AppIcon.ico")
    out_res = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else None
    mac_script = pathlib.Path(__file__).resolve().parent.parent / "macos" / "make_icon.swift"
    with tempfile.TemporaryDirectory() as td:
        td_path = pathlib.Path(td)
        icns = td_path / "tmp.icns"
        png512 = td_path / "icon_512.png"
        subprocess.run(["swift", str(mac_script), str(icns), str(png512)], check=True)
        blobs = []
        for px in (16, 32, 48, 256):
            p = td_path / f"icon_{px}.png"
            subprocess.run(["sips", "-z", str(px), str(px), str(png512), "--out", str(p)],
                           check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            blobs.append((px, p.read_bytes()))
        pack_ico(blobs, out)
        if out_res:
            pack_res(blobs, out_res)
    print(f"Generated {out} ({out.stat().st_size} bytes)")

if __name__ == "__main__":
    main()
