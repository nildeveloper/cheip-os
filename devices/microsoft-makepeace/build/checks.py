#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks for the source-only build and negative board tests on the actual DTB."""
from pathlib import Path
import json
import sys
import libfdt

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / "kernel"))
import board


def must_reject(fn, value):
    try:
        fn(value)
    except ValueError:
        return
    raise RuntimeError(f"{fn.__name__} accepted an invalid input")


def check_source(src):
    for module in ("torch", "wifi_fix", "pinyin"):
        if not (src / "shell/src" / (module + ".rs")).is_file():
            raise ValueError(f"missing Shell module {module}")
    path = src / "system/cheip-web/cheip-web"
    compile(path.read_bytes(), str(path), "exec")
    for path in here.glob("*.py"):
        compile(path.read_bytes(), str(path), "exec")
    for rel, marker in [
        ("shell/src/camera.rs", "CHEIP_CAMERA_TURN"),
        ("shell/src/ctl_rotate.rs", "in_accel_mount_matrix"),
        ("shell/src/player.rs", "rm1096-buffer-check"),
        ("shell/src/pinyin.rs", "pinyin.txt"),
        ("system/cheip-firmware", "wifi-stop-unconfirmed"),
        ("system/cheip-firmware", "if ! off modem && [ -e /var/lib/cheip/modem-on ]"),
        ("system/cheip-helper", "rm1096-gnss.py"),
    ]:
        if marker not in (src / rel).read_text():
            raise ValueError(f"missing {marker} in {rel}")
    method = json.loads((board.device / "install.json").read_text())["methods"]["lumia-sd"]
    for lang in ("en", "zh"):
        if not all(method[key].get(lang) for key in ("requirements", "name", "summary", "revert")):
            raise ValueError(lang)
        if not method["steps"] or not all(step[key].get(lang) for step in method["steps"] for key in ("title", "body")):
            raise ValueError("missing installation step")


def check_dtb(raw):
    final = board.compile_board(raw)
    stock, built = libfdt.Fdt(raw), libfdt.Fdt(final)
    for cpu in range(1, 4):
        path = f"/cpus/cpu@{cpu}"
        addr = stock.getprop(stock.path_offset(path), "cpu-release-addr")
        if len(addr) != 4 or built.getprop(built.path_offset(path), "cpu-release-addr") != addr:
            raise ValueError(f"{path}: parking address differs from the stock DTB")
    must_reject(board.compile_board, final)
    for node, key, value in [
        ("/cpus/cpu@2", "cpu-release-addr", b"\0\0"),
        ("/soc/remoteproc@fc880000", "compatible", b"qcom,msm8226-mss-pil\0"),
        ("/soc/remoteproc@fc880000", "qcom,ext-bhs-reg", b""),
        ("/soc/remoteproc@fb204000/smd-edge/wcnss/wifi", "interrupts",
         bytes.fromhex("00000000 00000091 00000001 00000000 00000092 00000001")),
        ("/soc/camss@fda0ac00", "status", b"okay\0"),
        ("/soc/camss@fda0ac00/ports/port@0/endpoint", "status", b"okay\0"),
        ("/soc/camss@fda0ac00/ports/port@1/endpoint", "status", b"okay\0"),
    ]:
        dt = libfdt.Fdt(final)
        dt.resize(len(final) + 256)
        dt.setprop(dt.path_offset(node), key, value)
        must_reject(board.verify_board, dt.as_bytearray())
    camera = board.compile_board(raw, camera=True)
    must_reject(board.verify_board, camera)

    def check_camera(data):
        board.verify_board(data, camera=True)

    must_reject(check_camera, final)
    for node, key, value in [
        ("/soc/camss@fda0ac00/ports/port@1/endpoint", "remote-endpoint", 0),
        ("/camera-mux/i2c-mux/i2c@0/camera@10", "clock-frequency", 19200000),
        ("/remoteproc/smd-edge/rpm-requests/regulators/l19", "regulator-max-microvolt", 2850000),
    ]:
        dt = libfdt.Fdt(camera)
        dt.setprop_u32(dt.path_offset(node), key, value)
        must_reject(check_camera, dt.as_bytearray())
    print("PASS Makepeace identity, CPU parking addresses, MSS supply, WLAN IRQs and camera guard")


if __name__ == "__main__":
    check_source(Path(sys.argv[1]))
    if len(sys.argv) == 3:
        check_dtb(Path(sys.argv[2]).read_bytes())
