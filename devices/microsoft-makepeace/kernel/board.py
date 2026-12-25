#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compile the 640 XL overlay and verify all properties against the pinned RM-1096 tree."""
import hashlib
import subprocess
import sys
from pathlib import Path

import libfdt

device = Path(__file__).resolve().parents[1]


def nodes(tree, path="/"):
    off = tree.path_offset(path)
    props = {}
    i = tree.first_property_offset(off, (libfdt.NOTFOUND,))
    while i >= 0:
        prop = tree.get_property_by_offset(i)
        props[prop.name] = bytes(prop)
        i = tree.next_property_offset(i, (libfdt.NOTFOUND,))
    yield path, props
    i = tree.first_subnode(off, (libfdt.NOTFOUND,))
    while i >= 0:
        yield from nodes(tree, path.rstrip("/") + "/" + tree.get_name(i))
        i = tree.next_subnode(i, (libfdt.NOTFOUND,))


def fingerprint(raw):
    h = hashlib.sha256()
    for name, props in sorted(nodes(libfdt.Fdt(raw))):
        h.update(name.encode() + b"\0")
        for key, value in sorted(props.items()):
            h.update(key.encode() + b"\0" + len(value).to_bytes(4, "big") + value)
        h.update(b"\0")
    return h.hexdigest()


def compile_board(raw):
    if hashlib.sha256(raw).hexdigest() != "b590ea235116024cba1bff3cddc48affafde16b6eeb16de0ad4ed24e0d960675":
        raise ValueError("expected the 0.6.46 Makepeace DTB")
    dts = subprocess.check_output(["dtc", "-q", "-I", "dtb", "-O", "dts"], input=raw)
    result = subprocess.check_output(["dtc", "-q", "-I", "dts", "-O", "dtb"],
                                     input=dts + b"\n" + (device / "kernel/makepeace.dtsi").read_bytes())
    verify_board(result)
    return result


def verify_board(result):
    board = dict(nodes(libfdt.Fdt(result)))
    mss = board["/soc/remoteproc@fc880000"]
    wifi = board["/soc/remoteproc@fb204000/smd-edge/wcnss/wifi"]
    if mss["compatible"] != b"qcom,msm8926-mss-pil\0" or "qcom,ext-bhs-reg" in mss:
        raise ValueError("wrong MSM8926 MSS binding")
    if wifi["interrupts"] != bytes.fromhex("00000000 00000091 00000004 00000000 00000092 00000004"):
        raise ValueError("expected WLAN SPI 145 and 146 level high")
    if board["/soc/camss@fda0ac00"]["status"] != b"disabled\0":
        raise ValueError("CAMSS must stay disabled until sensor bring-up")
    if fingerprint(result) != "8f996ec6bb071ac6592ef17bf9c5fb14d7595782a685a79ca66efff28a342abc":
        raise ValueError("unexpected device tree property or node")


if __name__ == "__main__":
    data = compile_board(Path(sys.argv[1]).read_bytes())
    with Path(sys.argv[2]).open("xb") as out:
        out.write(data)
