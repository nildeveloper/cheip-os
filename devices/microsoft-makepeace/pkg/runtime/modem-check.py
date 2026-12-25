#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Read-only RM-1096 file layout check. Never starts MSS or opens a partition."""
import argparse
from contextlib import contextmanager
import os
from pathlib import Path
import stat
import struct
import sys

# Taken from the actual r7 Makepeace DTB. tests/bus.py pins both references.
MBA = (0x0FE00000, 0x00100000)
MPSS = (0x08000000, 0x05100000)
HEADER = struct.Struct("<16sHHIIIIIHHHHHH")
PHDR = struct.Struct("<IIIIIIII")
TYPE_MASK, METADATA, RELOC = 7 << 24, 2 << 24, 1 << 27
STOCK = ("qcdsp1v28926.mbn", "qcdsp28926.mbn")
LINUX = ("mba.b00", "modem.mbn")


class Layout(Exception):
    pass


def require(ok, reason):
    if not ok:
        raise Layout(reason)


def lookup(directory, name, stock):
    if stock:
        found = [p for p in directory.iterdir() if p.name.lower() == name]
        require(found, "missing")
        require(len(found) == 1, "ambiguous")
        return found[0]
    return directory / name


@contextmanager
def regular(path):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode), "not-regular")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb", buffering=0) as f:
        before = os.fstat(fd)
        require(stat.S_ISREG(before.st_mode) and os.path.samestat(info, before), "changed")
        require(before.st_size > 0, "empty")
        yield f, before.st_size
        after = os.fstat(fd)
        require(before.st_size == after.st_size and before.st_mtime_ns == after.st_mtime_ns,
                "changed")


def table(f, size):
    # Linux 6.16 mdt_header_valid plus the contiguous phdr layout used by
    # q6v5_mpss_load. Limit table allocation on a phone with 1 GiB RAM.
    raw = f.read(HEADER.size)
    require(len(raw) == HEADER.size, "short-header")
    ident, _, _, ver, _, off, shoff, _, eh, ent, count, shent, shnum, _ = HEADER.unpack(raw)
    require(ident[:7] == b"\x7fELF\x01\x01\x01" and ver == 1, "not-elf32-le")
    require(eh == HEADER.size and ent == PHDR.size and off == eh, "unsupported-table")
    require(0 < count <= 1024 and off + count * ent <= size, "table-range")
    if shent or shnum:
        require(shent == 40 and shoff + shnum * shent <= size, "section-range")
    data = f.read(count * ent)
    require(len(data) == count * ent, "table-range")
    return list(PHDR.iter_unpack(data))


def payload(row):
    return row[0] == 1 and row[6] & TYPE_MASK != METADATA and row[5] != 0


def check_mba(f, size, stock):
    if not stock:
        require(size >= 4, "short-raw")
        # The raw file has no ELF headers. Absence of a size error does
        # not establish completeness or origin.
        require(size <= MBA[1], "oversize")
        require(f.read(4) != b"\x7fELF", "unexpected-wrapper")
        return "raw-size-only"
    rows = table(f, size)
    require(payload(rows[0]) and sum(map(payload, rows)) == 1, "unsupported-mba-layout")
    _, offset, _, addr, length, mem, _, _ = rows[0]
    require(addr == MBA[0] and 0 < length <= mem <= MBA[1], "mba-memory")
    require(offset >= HEADER.size + PHDR.size * len(rows) and offset + length <= size,
            "mba-file-range")
    return "first-load-fits"


def check_mpss(f, size, stock):
    # The upstream Lumia importer copies one monolithic ELF. No split files.
    rows = table(f, size)
    require(len(rows) >= 2 and rows[0][0] != 1, "unsupported-metadata")
    meta = next((r for r in rows[1:] if r[6] & TYPE_MASK == METADATA), None)
    require(meta is not None and meta[4] > 0 and
            HEADER.size + PHDR.size * len(rows) <= rows[0][4] <= size and
            meta[1] + meta[4] <= size, "metadata-range")
    loads = [r for r in rows if payload(r)]
    require(loads and any(r[4] for r in loads), "no-load")
    relocate = any(r[6] & RELOC for r in loads)
    base = min(r[3] for r in loads) if relocate else MPSS[0]
    for _, offset, _, addr, length, mem, _, _ in loads:
        require(length <= mem, "filesz-over-memsz")
        require(not length or offset + length <= size, "split-or-truncated")
        require(addr >= base and addr + mem <= min(1 << 32, base + MPSS[1]), "mpss-memory")
    return "relocatable-fits" if relocate else "fixed-fits"


def inspect(directory, stock):
    ok = True
    for key, name, check in zip(("mba", "mpss"), STOCK if stock else LINUX, (check_mba, check_mpss)):
        try:
            with regular(lookup(directory, name, stock)) as (f, size):
                status = check(f, size, stock)
        except (Layout, OSError) as err:
            ok = False
            if isinstance(err, Layout):
                status = str(err)
            elif isinstance(err, FileNotFoundError):
                status = "missing"
            else:
                status = "unreadable"
        print("modem-" + ("stock" if stock else "linux") + "-" + key + "=" + status)
    print("modem-layout=" + ("plausible" if ok else "unconfirmed"))
    return ok


def reference_versions(directory, stock, samples):
    """Opt-in equality check only. Never print a user's hashes or file data."""
    import hashlib
    import re

    matches = []
    for key, name in zip(("MBA", "MPSS"), STOCK if stock else LINUX):
        candidates = set()
        prefix = "" if stock else "linux_"
        with regular(lookup(directory, name, stock)) as (f, length):
            possible = [r for r in samples if r[key][prefix + "size"] == length]
            if possible:
                digest = hashlib.sha256()
                remaining = length
                while remaining:
                    chunk = f.read(min(remaining, 256 * 1024))
                    require(chunk, "short-read")
                    remaining -= len(chunk)
                    digest.update(chunk)
                value = digest.hexdigest()
                for row in possible:
                    require(re.fullmatch(r"\d{5}\.\d{5}\.\d{5}\.\d{5}", row["version"]),
                            "bad-reference")
                    if row[key][prefix + "sha256"] == value:
                        candidates.add(row["version"])
        matches.append(candidates)
    common = matches[0] & matches[1]
    if common:
        return "match", sorted(common)
    return ("mixed" if all(matches) else "unknown"), []


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    group = cli.add_mutually_exclusive_group(required=True)
    group.add_argument("--stock", type=Path, metavar="SYSTEM32")
    group.add_argument("--linux", type=Path, metavar="FIRMWARE_DIR")
    cli.add_argument("--references", type=Path, metavar="JSON",
                     help="also compare the full pair against local reference hashes (optional)")
    args = cli.parse_args()
    directory, stock = args.stock or args.linux, args.stock is not None
    if not inspect(directory, stock):
        sys.exit(1)
    if args.references is not None:
        import json
        try:
            samples = json.loads(args.references.read_text(encoding="utf-8"))
            require(isinstance(samples, list) and samples, "bad-reference")
            result, versions = reference_versions(directory, stock, samples)
        except (OSError, ValueError, Layout, TypeError, KeyError):
            print("modem-reference=unavailable")
            sys.exit(2)
        print("modem-reference=" + result)
        for version in versions:
            print("modem-reference-version=" + version)
        sys.exit(0 if result == "match" else 3)
