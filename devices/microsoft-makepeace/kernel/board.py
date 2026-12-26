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


def compile_board(raw, *, camera=False):
    if hashlib.sha256(raw).hexdigest() != "b590ea235116024cba1bff3cddc48affafde16b6eeb16de0ad4ed24e0d960675":
        raise ValueError("expected the 0.6.46 Makepeace DTB")
    dts = subprocess.check_output(["dtc", "-q", "-I", "dtb", "-O", "dts"], input=raw)
    dts += b"\n" + (device / "kernel/makepeace.dtsi").read_bytes()
    if camera:
        dts += b"\n" + (device / "kernel/camera.dtsi").read_bytes()
    result = subprocess.check_output(["dtc", "-q", "-I", "dts", "-O", "dtb"],
                                     input=dts)
    verify_board(result, camera=camera)
    return result


def verify_board(result, *, camera=False):
    board = dict(nodes(libfdt.Fdt(result)))
    mss = board["/soc/remoteproc@fc880000"]
    wifi = board["/soc/remoteproc@fb204000/smd-edge/wcnss/wifi"]
    if mss["compatible"] != b"qcom,msm8926-mss-pil\0" or "qcom,ext-bhs-reg" in mss:
        raise ValueError("wrong MSM8926 MSS binding")
    if wifi["interrupts"] != bytes.fromhex("00000000 00000091 00000004 00000000 00000092 00000004"):
        raise ValueError("expected WLAN SPI 145 and 146 level high")
    camss = "/soc/camss@fda0ac00"
    status = b"okay\0" if camera else b"disabled\0"
    if board[camss]["status"] != status:
        raise ValueError("unexpected CAMSS status")
    for port in (0, 1):
        endpoint = board[f"{camss}/ports/port@{port}/endpoint"]
        if endpoint.get("status") != status:
            raise ValueError(f"unexpected CAMSS endpoint status on {port}")
        if camera:
            sensor = board[f"/camera-mux/i2c-mux/i2c@{port}/camera@10/port/endpoint"]
            if (endpoint.get("remote-endpoint") != sensor["phandle"] or
                    sensor.get("remote-endpoint") != endpoint["phandle"]):
                raise ValueError(f"broken camera link on port {port}")
        elif "remote-endpoint" in endpoint:
            raise ValueError(f"unexpected sensor link on CAMSS port {port}")
    expected = ("27d38b1529e99d5f97e7274b3a8b87e735d53a78a4effe410d2d8e6bc3f31cc2" if camera else
                "bc0ecc8ec90005074ef34cc19dfc635ef4e156e1d17aa40beedda8dd8471777b")
    if fingerprint(result) != expected:
        raise ValueError("unexpected device tree property or node")


if __name__ == "__main__":
    if len(sys.argv) != 3 and not (len(sys.argv) == 4 and sys.argv[3] == "--camera"):
        raise SystemExit("usage: board.py STOCK.dtb OUT.dtb [--camera]")
    data = compile_board(Path(sys.argv[1]).read_bytes(), camera=len(sys.argv) == 4)
    with Path(sys.argv[2]).open("xb") as out:
        out.write(data)
