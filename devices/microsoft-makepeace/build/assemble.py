#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a microSD image offline. Never mount a partition or write a device."""
import hashlib
import json
import lzma
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from checks import board, check_dtb

BASE = "4aed57cb644eddbd6d0416d0a059980d2066b35a19717d9cdbc7380578ebc5f6"
DT = "qcom-msm8226-microsoft-makepeace.dtb"
CONF = "extlinux/extlinux.conf"
HERE = Path(__file__).resolve().parent
MIB = 1 << 20


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def read(fs, cmd):
    return subprocess.check_output(["debugfs", "-R", cmd, fs], stderr=subprocess.DEVNULL)


def batch(fs, cwd, commands, write=False):
    argv = ["debugfs", *(["-w"] if write else []), "-f", "-", fs]
    proc = subprocess.run(argv, cwd=cwd, input="\n".join(commands) + "\n", text=True,
                          stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, check=True)
    errors = [s for s in proc.stderr.splitlines() if not s.startswith("debugfs ")]
    if errors:
        raise RuntimeError("\n".join(errors[:12]))


def inject(fs, folder, service=False):
    # Input names come only from the pinned release and this build. Verify each
    # payload after writing because debugfs can return success after an error.
    files, commands, dumps = [], [], []
    with tempfile.TemporaryDirectory(dir=fs.parent) as tmp:
        for path in sorted(folder.rglob("*")):
            name = path.relative_to(folder).as_posix()
            if path.is_symlink() or not re.fullmatch(r"[a-zA-Z0-9._/+@,-]+", name):
                raise ValueError(f"invalid overlay path {name}")
            if path.is_dir():
                if b"Type: directory" not in read(fs, "stat /" + name):
                    commands.extend([f"mkdir /{name}", f"sif /{name} mode 040755"])
            else:
                if not path.is_file():
                    raise ValueError(name)
                if name in {CONF, DT, "xl/" + DT, "vmlinuz", "initramfs", "usr/bin/cheip-shell",
                            "usr/bin/cheip-web", "usr/libexec/cheip/cheip-helper",
                            "usr/libexec/cheip/cheip-firmware", "usr/libexec/cheip/cheip-session"}:
                    commands.append(f"rm /{name}")
                mode = "0100755" if path.stat().st_mode & 0o111 else "0100644"
                commands.extend([f"write {name} /{name}", f"sif /{name} mode {mode}"])
                dumps.append(f"dump /{name} {len(files)}")
                files.append(path)
            commands.extend([f"sif /{name} uid 0", f"sif /{name} gid 0"])
        if service:
            commands.append("symlink /etc/runlevels/default/makepeace-memory /etc/init.d/makepeace-memory")
        batch(fs, folder, commands, True)
        batch(fs, tmp, dumps)
        for i, path in enumerate(files):
            if digest(path) != digest(Path(tmp) / str(i)):
                raise ValueError(f"readback mismatch {path}")
    subprocess.run(["e2fsck", "-fn", fs], check=True)
    print(fs.name, len(files), "files verified")


def customize(boot, root, stage, payload, work):
    overlay = work / "overlay"
    (overlay / "extlinux").mkdir(parents=True)
    (overlay / "xl").mkdir()
    base = read(boot, "cat /" + DT)
    if read(boot, "cat /xl/" + DT) != base:
        raise ValueError("inconsistent upstream Makepeace trees")
    check_dtb(base)
    mdt = board.compile_board(base)
    for name in [DT, "xl/" + DT]:
        (overlay / name).write_bytes(mdt)
    conf = read(boot, "cat /" + CONF).decode("ascii")
    old = "fdt /qcom-msm8926-microsoft-superman-lte.dtb"
    if conf.count(old) != 1 or conf.count("append ") != 1 or "cheip.off=" in conf:
        raise ValueError("unexpected upstream extlinux")
    conf = conf.replace(old, "fdt /xl/" + DT).replace("append ", "append cheip.off=modem ")
    (overlay / CONF).write_text(conf)
    (work / "early").write_bytes(read(boot, "cat /initramfs"))
    subprocess.run(["bash", HERE / "initramfs.sh", payload, work / "early", overlay / "initramfs"], check=True)
    shutil.copyfile(payload / "vmlinuz", overlay / "vmlinuz")
    inject(boot, overlay)
    inject(root, stage, service=True)
    for name in [DT, "xl/" + DT]:
        board.verify_board(read(boot, "cat /" + name))
    if read(root, "stat /var/lib/cheip/modem-on") or b"symlink" not in read(
            root, "stat /etc/runlevels/default/makepeace-memory"):
        raise ValueError("unexpected service state")
    if b"cheip.off=modem" not in read(boot, "cat /" + CONF):
        raise ValueError("modem must remain off")
    return hashlib.sha256(mdt).hexdigest()


def assemble(base, payload, stage, dest):
    if not base.is_file() or digest(base) != BASE:
        raise ValueError("expected official 0.6.46 dist-qcom-msm8226.img.xz")
    release = (payload / "kernelrelease.txt").read_text().strip()
    if release != "6.16.12-makepeace" or not (stage / "usr/lib/modules" / release / "modules.dep").is_file():
        raise ValueError("missing Makepeace kernel or modules")
    dest.mkdir()
    with tempfile.TemporaryDirectory(dir=dest) as folder:
        work = Path(folder)
        boot, root = work / "boot", work / "root"
        # Exact partition boundaries of the SHA-256 pinned release, in MiB.
        with lzma.open(base) as stream:
            header = stream.read(MIB)
            for path, length in [(boot, 487), (root, 1127)]:
                with path.open("wb") as out:
                    for _ in range(length):
                        chunk = stream.read(MIB)
                        if len(chunk) != MIB:
                            raise ValueError("truncated partition")
                        out.write(chunk)
            if stream.read(1):
                raise ValueError("unexpected trailing data")
        dtb_hash = customize(boot, root, stage, payload, work)
        archive = work / "cheip-os-0.6.46-microsoft-makepeace-rm1096.img.xz"
        with lzma.open(archive, "wb", preset=5) as out:
            out.write(header)
            for part in (boot, root):
                with part.open("rb") as src:
                    shutil.copyfileobj(src, out, MIB)
        subprocess.run(["xz", "-t", archive], check=True)
        info = {"upstream": "7dc9c942ef3161aa9e0b77b3aaf0bda952501049",
                "source": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=HERE, text=True).strip(),
                "model": "RM-1096", "base_sha256": BASE, "dtb_sha256": dtb_hash, "kernel": release,
                "modem": "off", "sha256": digest(archive)}
        (dest / "build-info.json").write_text(json.dumps(info, indent=2) + "\n")
        (dest / "SHA256SUMS").write_text(info["sha256"] + "  " + archive.name + "\n")
        archive.rename(dest / archive.name)


if __name__ == "__main__":
    os.environ["LC_ALL"] = "C"
    assemble(*(Path(arg).resolve() for arg in sys.argv[1:]))
