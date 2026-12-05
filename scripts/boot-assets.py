#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Import and verify the SV-33A6X boot inputs and the raw image layout."""

import argparse
import hashlib
import json
import lzma
from pathlib import Path
import stat
import struct
import sys

SECTOR = 512
ROOT_START = 16 * 1024 * 1024
BOOT_START = 32 * 1024
REGIONS = {
    "idbloader": (BOOT_START, 8 * 1024 * 1024),
    "uboot": (8 * 1024 * 1024, 12 * 1024 * 1024),
    "trust": (12 * 1024 * 1024, ROOT_START),
}
LOCK = Path(__file__).resolve().parents[1] / "config/demo-sha256.json"
DTB = "rk3399-sv-33a6x.dtb"
BOOT = "demo-boot.bin.xz"


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def check_dtb(data):
    require(len(data) >= 40 and data[:4] == bytes.fromhex("d00dfeed"), "Invalid DTB header")
    require(struct.unpack_from(">I", data, 4)[0] == len(data), "Incorrect DTB size")
    require(sha256(data) == json.loads(LOCK.read_text())["dtb"], "Unexpected board DTB hash")


def boot_hashes(boot):
    return {name: sha256(boot[start - BOOT_START:end - BOOT_START])
            for name, (start, end) in REGIONS.items()}


def check_demo(boot):
    expected = json.loads(LOCK.read_text())
    require(len(boot) == ROOT_START - BOOT_START, "Incorrect Demo boot region length")
    for name, digest in boot_hashes(boot).items():
        require(expected[name] == digest, f"Unexpected Demo {name} hash")


def check_mbr(image):
    info = image.stat()
    require(stat.S_ISREG(info.st_mode), "Expected a regular image file")
    require(info.st_size % SECTOR == 0, "Image size is not sector aligned")
    with image.open("rb") as disk:
        mbr = disk.read(SECTOR)
    require(mbr[510:512] == b"\x55\xaa", "Missing MBR signature")
    entry = mbr[446:462]
    require(mbr[462:510] == bytes(48) and entry[0] in (0, 0x80) and entry[4] == 0x83,
            "Expected one Linux primary partition in MBR slot 1")
    start, sectors = struct.unpack_from("<II", entry, 8)
    require(start * SECTOR == ROOT_START and sectors > 0, "Expected root at 16 MiB")
    require((start + sectors) * SECTOR <= info.st_size, "Partition exceeds image size")
    return start, sectors


def read_boot(image):
    with image.open("rb") as disk:
        disk.seek(BOOT_START)
        return disk.read(ROOT_START - BOOT_START)


def read_assets(directory, profile):
    dtb = (directory / DTB).read_bytes()
    check_dtb(dtb)
    if profile == "upstream":
        return None
    with lzma.open(directory / BOOT) as source:
        boot = source.read(ROOT_START - BOOT_START + 1)
    check_demo(boot)
    return boot


def import_demo(args):
    check_mbr(args.image)
    dtb = args.dtb.read_bytes()
    boot = read_boot(args.image)
    check_dtb(dtb)
    check_demo(boot)
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / DTB).write_bytes(dtb)
    (args.output / BOOT).write_bytes(lzma.compress(boot))
    print(f"Imported SHA256-verified inputs into {args.output}")


def install_boot(args):
    check_mbr(args.image)
    boot = read_assets(args.assets, args.profile)
    if boot is not None:
        with args.image.open("r+b") as disk:
            disk.seek(BOOT_START)
            disk.write(boot)


def inspect_image(args):
    start, sectors = check_mbr(args.image)
    boot = read_boot(args.image)
    if args.profile == "demo":
        check_demo(boot)
    else:
        require(boot[:4] == bytes.fromhex("3b8cdcfc"), "Unexpected RK3399 IDB loader")
        require(boot[8 * 1024 * 1024 - BOOT_START:][:8] == b"LOADER  ", "Missing legacy U-Boot")
        require(boot[12 * 1024 * 1024 - BOOT_START:][:4] == b"BL3X", "Missing Rockchip Trust")
    print(json.dumps({"first_sector": start, "sectors": sectors, "boot_sha256": boot_hashes(boot)},
                     indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    importer = commands.add_parser("import-demo")
    importer.add_argument("image", type=Path)
    importer.add_argument("dtb", type=Path)
    importer.add_argument("output", type=Path)
    for name in ("check-assets", "install-boot", "inspect-image"):
        command = commands.add_parser(name)
        command.add_argument("profile", choices=("demo", "upstream"))
        if name != "inspect-image":
            command.add_argument("assets", type=Path)
        if name != "check-assets":
            command.add_argument("image", type=Path)
    args = parser.parse_args()
    try:
        if args.command == "import-demo":
            import_demo(args)
        elif args.command == "check-assets":
            read_assets(args.assets, args.profile)
        elif args.command == "install-boot":
            install_boot(args)
        else:
            inspect_image(args)
    except (ValueError, OSError, EOFError, lzma.LZMAError) as exc:
        sys.exit(str(exc))


if __name__ == "__main__":
    main()
