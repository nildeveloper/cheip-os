#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Patch the pinned renderer inside a fresh device export, never in Cargo's cache."""
import hashlib
import io
import os
from pathlib import Path
import subprocess
import tarfile
import urllib.request

version = "0.28.0"
digest = "bdd6dfbb6f827356c8a284b9b7ab83828d6d630fe5457aa59f56092ee49f407a"
name = f"femtovg-{version}"
crate = f"{name}.crate"
patch = Path(__file__).resolve().parents[1] / "patches/femtovg.patch"
manifest = Path("Cargo.toml")
lock = Path("Cargo.lock")
dest = Path("vendor") / name
entry = f'name = "femtovg"\nversion = "{version}"\n'
source = ('source = "registry+https://github.com/rust-lang/crates.io-index"\n'
          f'checksum = "{digest}"\n')
toml, pins = manifest.read_text(), lock.read_text()
if (Path("../.git").exists() or dest.exists() or pins.count(entry + source) != 1
        or toml.count("[patch.crates-io]\n") != 1):
    raise SystemExit("Expected a fresh Makepeace export with pinned FemtoVG 0.28.0")

cache = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo")) / "registry/cache"
cached = next(cache.glob(f"index.crates.io-*/{crate}"), None)
if cached:
    data = cached.read_bytes()
else:
    with urllib.request.urlopen(f"https://static.crates.io/crates/femtovg/{crate}", timeout=60) as r:
        data = r.read()
if hashlib.sha256(data).hexdigest() != digest:
    raise SystemExit("FemtoVG crate checksum mismatch")
with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as archive:
    archive.extractall("vendor", filter="data")
# A build directory can live below the developer's checkout. Keep git apply
# rooted in the crate even in that case, or it can silently skip the patch.
env = dict(os.environ, GIT_CEILING_DIRECTORIES=str(dest.resolve().parent))
subprocess.run(["git", "apply", "--whitespace=error", str(patch)], cwd=dest, check=True, env=env)
manifest.write_text(toml.replace("[patch.crates-io]\n",
                                 f'[patch.crates-io]\nfemtovg = {{ path = "{dest}" }}\n'))
lock.write_text(pins.replace(entry + source, entry))
