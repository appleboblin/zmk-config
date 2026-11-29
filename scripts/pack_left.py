#!/usr/bin/env python3
"""Pack the dual-role left half into UF2s (PLAN 3.7, SPEC §5.2, §5.4).

Merges the boot stub, the central image and the peripheral image into one
image, then writes two UF2s with Zephyr's uf2conv.py:

  corne_left_dual.uf2       update: no blocks for the mode page or either
                            settings partition, so mode and bonds are kept
  corne_left_dual_init.uf2  first install / reset: also writes the INIT record
                            over the mode page; the central image then wipes
                            both settings partitions at boot (first_install.c)

The UF2 bootloader (>= 0.7.0 on nRF52840) only accepts blocks below
0xEA000; a block above it is dropped and the whole write never completes
(SPEC §6.1). Both files must stay below that.

Fails on any image outside its partition, a wrong start address, an overlap
or a block past the bootloader limit, and checks the finished UF2s block by
block.
"""

import argparse
import struct
import subprocess
import sys
import zlib
from pathlib import Path

from intelhex import IntelHex

FAMILY_NRF52840 = 0xADA52840
UF2_MAGIC_START0 = 0x0A324655
UF2_MAGIC_START1 = 0x9E5D5157
UF2_MAGIC_END = 0x0AB16F30
UF2_BLOCK = 512

# (name, start, end exclusive) — must match corne_left_dual_layout.dtsi and stub/layout.h
STUB = ("stub", 0x26000, 0x27000)
MODE = ("mode", 0x27000, 0x28000)
CENTRAL = ("central", 0x28000, 0x8C000)
PERIPHERAL = ("peripheral", 0x8C000, 0xE4000)
PERIPHERAL_SETTINGS = ("peripheral settings", 0xE4000, 0xEC000)
CENTRAL_SETTINGS = ("central settings", 0xEC000, 0xF4000)

# Regions the update file must not touch.
PRESERVED = [MODE, PERIPHERAL_SETTINGS, CENTRAL_SETTINGS]

# Highest address + 1 the UF2 bootloader writes: BOOTLOADER_REGION_START
# (0xF4000) - DFU_APP_DATA_RESERVED (10 * 4096) on nRF52840, bootloader
# 0.7.0-0.11.0 (src/usb/uf2/uf2cfg.h). Bootloader 0.5.0/0.6.x: 0xAD000.
UF2_WRITE_END = 0xEA000

# Image manifest in the last 32 bytes of the stub partition (stub/manifest.h)
MANIFEST_ADDR = 0x26FE0
MANIFEST_MAGIC = 0x464D4D44  # "DMMF"

# Mode record written by the init file (config/dual-mode/include/dual_mode/mode.h)
DUAL_MODE_MAGIC = 0x444D4F44
DUAL_MODE_RECORD_INIT = 0x54494E49
INIT_RECORD = struct.pack("<II", DUAL_MODE_MAGIC, DUAL_MODE_RECORD_INIT)


def fail(msg):
    sys.exit(f"pack_left: error: {msg}")


def load(path, region):
    name, start, end = region
    if not path.is_file():
        fail(f"{name} hex not found: {path}")
    ih = IntelHex(str(path))
    # Drop the entry-point record: each image has its own, the bootloader
    # ignores them, and intelhex refuses to merge two different ones.
    ih.start_addr = None
    lo, hi = ih.minaddr(), ih.maxaddr() + 1
    # Fill alignment gaps inside the image with 0x00, so the flashed bytes are
    # exactly what the manifest CRC covers.
    for a in range(lo, hi):
        if a not in ih._buf:
            ih[a] = 0
    if lo != start:
        fail(f"{name} image starts at {lo:#07x}, expected {start:#07x} ({path})")
    if hi > end:
        fail(f"{name} image ends at {hi:#07x}, past its partition end {end:#07x} ({path})")
    return ih, lo, hi


def to_uf2(uf2conv, hex_path, uf2_path):
    subprocess.run(
        [sys.executable, str(uf2conv), "-c", "-f", f"{FAMILY_NRF52840:#x}",
         "-o", str(uf2_path), str(hex_path)],
        check=True, stdout=subprocess.DEVNULL,
    )


def read_uf2(path):
    """Return {target address: 256-byte payload}, checking every header."""
    data = path.read_bytes()
    if len(data) % UF2_BLOCK:
        fail(f"{path.name}: size {len(data)} is not a multiple of {UF2_BLOCK}")
    count = len(data) // UF2_BLOCK
    blocks = {}
    for i in range(count):
        blk = data[i * UF2_BLOCK:(i + 1) * UF2_BLOCK]
        m0, m1, flags, addr, size, blockno, numblocks, family = struct.unpack("<8I", blk[:32])
        (mend,) = struct.unpack("<I", blk[-4:])
        if (m0, m1, mend) != (UF2_MAGIC_START0, UF2_MAGIC_START1, UF2_MAGIC_END):
            fail(f"{path.name}: block {i}: bad magic")
        if family != FAMILY_NRF52840 or not flags & 0x2000:
            fail(f"{path.name}: block {i}: family {family:#x}, flags {flags:#x}")
        if blockno != i or numblocks != count or size != 256:
            fail(f"{path.name}: block {i}: blockno {blockno}, numblocks {numblocks}, size {size}")
        if addr in blocks:
            fail(f"{path.name}: two blocks for {addr:#07x}")
        blocks[addr] = blk[32:32 + 256]
    return blocks


def in_region(addr, region):
    return region[1] <= addr < region[2]


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--stub", type=Path, required=True)
    ap.add_argument("--central", type=Path, required=True)
    ap.add_argument("--peripheral", type=Path, required=True)
    ap.add_argument("--uf2conv", type=Path, required=True)
    ap.add_argument("--work-dir", type=Path, required=True, help="for the merged .hex files")
    ap.add_argument("--out-dir", type=Path, required=True, help="for the two .uf2 files")
    args = ap.parse_args()

    images = [
        (STUB, *load(args.stub, STUB)),
        (CENTRAL, *load(args.central, CENTRAL)),
        (PERIPHERAL, *load(args.peripheral, PERIPHERAL)),
    ]

    stub_hi = images[0][3]
    if stub_hi > MANIFEST_ADDR:
        fail(f"stub ends at {stub_hi:#07x}, overlapping the manifest at {MANIFEST_ADDR:#07x}")

    def image_crc(ih, lo, hi):
        return zlib.crc32(bytes(ih.tobinarray(start=lo, end=hi - 1)))

    (_, c_ih, c_lo, c_hi), (_, p_ih, p_lo, p_hi) = images[1], images[2]
    fields = struct.pack("<5I", MANIFEST_MAGIC, c_hi - c_lo, image_crc(c_ih, c_lo, c_hi),
                         p_hi - p_lo, image_crc(p_ih, p_lo, p_hi))
    manifest = IntelHex()
    manifest.puts(MANIFEST_ADDR, fields + struct.pack("<I", zlib.crc32(fields)))

    merged = IntelHex()
    merged.merge(manifest, overlap="error")
    for (name, _, _), ih, lo, hi in images:
        try:
            merged.merge(ih, overlap="error")
        except Exception as e:  # intelhex raises AddressOverlapError
            fail(f"{name} image overlaps another image: {e}")

    print(f"Manifest at {MANIFEST_ADDR:#07x}: central {c_hi - c_lo} B crc {image_crc(c_ih, c_lo, c_hi):#010x}, "
          f"peripheral {p_hi - p_lo} B crc {image_crc(p_ih, p_lo, p_hi):#010x}")
    print("Address map:")
    for name, start, end in [STUB, MODE, CENTRAL, PERIPHERAL, PERIPHERAL_SETTINGS, CENTRAL_SETTINGS]:
        used = next(((lo, hi) for (n, _, _), _, lo, hi in images if n == name), None)
        if used:
            lo, hi = used
            detail = f"{hi - lo:>7} B used, {end - hi:>6} B free"
        elif name == "mode":
            detail = "kept (update) / INIT record (init)"
        else:
            detail = "kept; wiped at runtime after an init flash"
        print(f"  {start:#07x}-{end:#07x}  {name:<20} {detail}")

    args.work_dir.mkdir(parents=True, exist_ok=True)
    args.out_dir.mkdir(parents=True, exist_ok=True)

    update_hex = args.work_dir / "corne_left_dual.hex"
    init_hex = args.work_dir / "corne_left_dual_init.hex"
    update_uf2 = args.out_dir / "corne_left_dual.uf2"
    init_uf2 = args.out_dir / "corne_left_dual_init.uf2"

    merged.write_hex_file(str(update_hex))

    init = IntelHex()
    init.merge(merged)
    for name, start, end in PRESERVED:
        if any(s < end and e > start for s, e in merged.segments()):
            fail(f"an image has data in the {name} region")
    _, mode_start, mode_end = MODE
    init.puts(mode_start, INIT_RECORD + b"\xff" * (mode_end - mode_start - len(INIT_RECORD)))
    init.write_hex_file(str(init_hex))

    to_uf2(args.uf2conv, update_hex, update_uf2)
    to_uf2(args.uf2conv, init_hex, init_uf2)

    # Check the results block by block.
    upd = read_uf2(update_uf2)
    ini = read_uf2(init_uf2)
    for uf2, blocks in ((update_uf2, upd), (init_uf2, ini)):
        top = max(blocks) + 256
        if top > UF2_WRITE_END:
            fail(f"{uf2.name}: data up to {top:#07x}, past the bootloader's UF2 limit "
                 f"{UF2_WRITE_END:#07x}; the bootloader would never finish writing it")
    for addr in upd:
        for region in PRESERVED:
            if in_region(addr, region) or in_region(addr + 255, region):
                fail(f"{update_uf2.name}: block at {addr:#07x} touches the {region[0]} region")
    for addr in range(mode_start, mode_end, 256):
        if addr not in ini:
            fail(f"{init_uf2.name}: mode page block at {addr:#07x} missing")
    if ini[mode_start][:len(INIT_RECORD)] != INIT_RECORD:
        fail(f"{init_uf2.name}: mode page does not start with the INIT record")
    for addr in ini:
        if addr not in upd and not mode_start <= addr < mode_end:
            fail(f"{init_uf2.name}: unexpected block at {addr:#07x}")
    for addr, payload in upd.items():
        if ini.get(addr) != payload:
            fail(f"{init_uf2.name}: block at {addr:#07x} differs from the update file")

    print(f"Wrote {update_uf2} ({len(upd)} blocks)")
    print(f"Wrote {init_uf2} ({len(ini)} blocks)")


if __name__ == "__main__":
    main()
