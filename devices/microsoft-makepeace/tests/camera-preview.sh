#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Run as the desktop user with the Camera app closed. No images are saved.
set -eu
case ${1:-} in
    rear) port=0 ;;
    front) port=1 ;;
    *) echo "Usage: $0 rear|front [preview|jpeg|bars|exposure]" >&2; exit 2 ;;
esac
mode=${2:-preview}
case $mode in
    preview|jpeg|bars|exposure) ;;
    *) echo "Choose preview, jpeg, bars or exposure" >&2; exit 2 ;;
esac
node=/sys/firmware/devicetree/base/camera-mux/i2c-mux/i2c@$port/camera@10
test -d "$node" || { echo "Camera test DTB required" >&2; exit 1; }
. /var/lib/cheip/shell.env
# Do not let SSH-only overrides hide a missing system configuration.
unset LIBCAMERA_IPA_MODULE_PATH LIBCAMERA_IPA_CONFIG_PATH LIBCAMERA_IPA_PROXY_PATH
unset LIBCAMERA_SOFTISP_MODE LIBCAMERA_IPA_FORCE_ISOLATION LIBCAMERA_PIPELINES_MATCH_LIST
test -r /etc/libcamera/configuration.yaml || { echo "Missing libcamera configuration" >&2; exit 1; }
ulimit -c 0
# Keep a separate supervisor so a pipeline crash or timeout cannot leave
# the test pattern selected. Only the selected sensor is touched.
if [ "$mode" = bars ]; then
    exec python3 -Bu - "$0" "$node" "$1" <<'SUPERVISOR'
import fcntl
import os
import struct
import subprocess
import sys
from pathlib import Path

node = Path(sys.argv[2])
lens = sys.argv[3]
prefix, menu_index, label = (("imx214 ", 1, b"Color Bars") if lens == "rear"
                             else ("smiapp pixel_array ", 2, b"Eight Vertical Colour Bars"))
devices = [p for p in Path("/sys/class/video4linux").glob("v4l-subdev*")
           if (p / "device/of_node").resolve() == node
           and (p / "name").read_text().startswith(prefix)]
if len(devices) != 1:
    sys.exit("Expected one matching pixel array")
sensor = devices[0]
if (sensor / "device/power/runtime_status").read_text().strip() != "suspended":
    sys.exit("Close Camera and wait for the sensor to suspend")
cid = 0x009f0903  # V4L2_CID_TEST_PATTERN


def ctrl(request, value):
    data = bytearray(struct.pack("=Ii", cid, value))
    with (Path("/dev") / sensor.name).open("r+b", buffering=0) as dev:
        fcntl.ioctl(dev, request, data)
    return struct.unpack_from("=i", data, 4)[0]


menu = bytearray(struct.pack("=II36x", cid, menu_index))
with (Path("/dev") / sensor.name).open("r+b", buffering=0) as dev:
    fcntl.ioctl(dev, 0xc02c5625, menu)  # VIDIOC_QUERYMENU
if menu[8:40].split(bytes(1))[0] != label or ctrl(0xc008561b, 0):
    sys.exit("Unexpected test menu or pattern already active")
try:
    result = subprocess.run(["sh", sys.argv[1], lens, "preview"],
                            env=dict(os.environ, CHECK_BARS=sensor.name, BAR_INDEX=str(menu_index)))
finally:
    ctrl(0xc008561c, 0)
    if ctrl(0xc008561b, 0):
        sys.exit("Could not disable the test pattern")
sys.exit(result.returncode)
SUPERVISOR
fi
# The SD image has the GStreamer libraries but no gst-launch executable.
timeout 60 python3 -Bu - "$port" "$mode" <<'PY'
import ctypes as c
import os
import sys
import time

gst = c.CDLL("libgstreamer-1.0.so.0")
app = c.CDLL("libgstapp-1.0.so.0")
ptr = c.c_void_p


def bind(lib, name, result, *args):
    fn = getattr(lib, name)
    fn.restype = result
    fn.argtypes = args
    return fn


bind(gst, "gst_init", None, ptr, ptr)(None, None)
parse = bind(gst, "gst_parse_launch", ptr, c.c_char_p, ptr)
get_sink = bind(gst, "gst_bin_get_by_name", ptr, ptr, c.c_char_p)
state = bind(gst, "gst_element_set_state", c.c_int, ptr, c.c_int)
pull = bind(app, "gst_app_sink_try_pull_sample", ptr, ptr, c.c_uint64)
buffer = bind(gst, "gst_sample_get_buffer", ptr, ptr)
size = bind(gst, "gst_buffer_get_size", c.c_size_t, ptr)
extract = bind(gst, "gst_buffer_extract", c.c_size_t, ptr, c.c_size_t, ptr, c.c_size_t)
release = bind(gst, "gst_sample_unref", None, ptr)
unref = bind(gst, "gst_object_unref", None, ptr)

camera = f"/base/camera-mux/i2c-mux/i2c@{sys.argv[1]}/camera@10"
jpeg = sys.argv[2] == "jpeg"
width, height = ((2072, 1560) if sys.argv[1] == "0" else (2584, 1944)) if jpeg else (1280, 960)
encode = "videoconvert ! video/x-raw,format=I420 ! jpegenc quality=92 ! " if jpeg else ""
convert = "videoconvert" if jpeg else "videoconvertscale"
desc = (f"libcamerasrc camera-name={camera} ! {convert} ! "
        f"video/x-raw,format=RGBA,width={width},height={height} ! {encode}"
        "appsink name=test max-buffers=1 drop=true sync=false")
err = ptr()
pipe = parse(desc.encode(), c.byref(err))
if not pipe or err:
    sys.exit("Cannot create the camera pipeline")
sink = get_sink(pipe, b"test")
if not sink:
    sys.exit("Missing appsink")
try:
    start = time.monotonic()
    if not state(pipe, 4):  # GST_STATE_PLAYING
        sys.exit("Cannot start preview")
    # Match the eight-buffer settling interval in ctl_camera.rs.
    captured = []
    monitor = sys.argv[2] == "exposure"
    count = 120 if monitor else (3 if jpeg else 6)
    if monitor:
        import fcntl
        import struct
        from pathlib import Path

        prefix = "imx214 " if sys.argv[1] == "0" else "smiapp pixel_array "
        nodes = [p for p in Path("/sys/class/video4linux").glob("v4l-subdev*")
                 if (p / "name").read_text().startswith(prefix)]
        if len(nodes) != 1:
            sys.exit("Expected a single matching sensor")
        sensor_dev = Path("/dev") / nodes[0].name

        def read_control(dev, cid):
            value = bytearray(struct.pack("=Ii", cid, 0))
            fcntl.ioctl(dev, 0xc008561b, value)
            return struct.unpack_from("=i", value, 4)[0]

    blank = warmup_blank = 0
    for index in range(-8, count):
        sample = pull(sink, 8_000_000_000)
        if not sample:
            sys.exit(f"Timed out at frame {index}")
        try:
            data = buffer(sample)
            length = size(data)
            if jpeg:
                marker = c.create_string_buffer(2)
                for offset, expected in ((0, b"\xff\xd8"), (length - 2, b"\xff\xd9")):
                    if length < 4 or extract(data, offset, marker, 2) != 2 or marker.raw != expected:
                        sys.exit("Invalid JPEG markers")
            else:
                if length != width * height * 4:
                    sys.exit(f"Unexpected size {length}")
                pixels = c.create_string_buffer(length)
                if extract(data, 0, pixels, length) != length:
                    sys.exit("Cannot read preview buffer")
                # An odd pixel stride samples RGB across rows, excluding alpha.
                rgb = pixels.raw
                if monitor and index % 4 == 0:
                    green = rgb[1::10004]
                    with sensor_dev.open("rb", buffering=0) as dev:
                        lines = read_control(dev, 0x00980911)
                        gain = read_control(dev, 0x009e0903)
                    print(f"frame={index} exposure_lines={lines} gain_code={gain} "
                          f"green_mean={sum(green) / len(green):.1f}")
                # libcamera disables IMX214 test patterns at camera creation.
                # Arm after the first buffer and verify the readback.
                if index == -8 and os.getenv("CHECK_BARS"):
                    import fcntl
                    import struct

                    value = int(os.environ["BAR_INDEX"])
                    pattern = bytearray(struct.pack("=Ii", 0x009f0903, value))
                    with open("/dev/" + os.environ["CHECK_BARS"], "r+b", buffering=0) as fd:
                        fcntl.ioctl(fd, 0xc008561c, pattern)  # VIDIOC_S_CTRL
                        fcntl.ioctl(fd, 0xc008561b, pattern)  # VIDIOC_G_CTRL
                    if struct.unpack_from("=i", pattern, 4)[0] != value:
                        sys.exit("Test pattern not enabled")
                if index >= 0 and os.getenv("CHECK_BARS"):
                    def delta(a, b):
                        return sum(abs(x - y) for x, y in zip(a, b)) / len(a)

                    rows = [rgb[y * width * 4:(y + 1) * width * 4]
                            for y in (80, 244, 480, 640, 872)]
                    drift = max(delta(rows[0], row) for row in rows[1:])
                    contrast = delta(rows[2][:-640], rows[2][640:])
                    print(f"bars drift={drift:.2f} contrast={contrast:.2f}")
                    if contrast < 20 or drift > 5:
                        sys.exit(f"Colour bars unstable: drift={drift:.2f} contrast={contrast:.2f}")
                if not any(any(rgb[channel::10004]) for channel in range(3)):
                    if index < 0:
                        warmup_blank += 1
                    else:
                        blank += 1
            if index < 0:
                continue
            elapsed = time.monotonic() - start
            captured.append(elapsed)
            if not monitor:
                print(f"frame={index} bytes={length} elapsed={elapsed:.3f}s")
        finally:
            release(sample)
finally:
    stopped = state(pipe, 1)  # GST_STATE_NULL
    unref(sink)
    unref(pipe)
if monitor and len(captured) > 1:
    gaps = sorted(b - a for a, b in zip(captured, captured[1:]))
    print(f"fps={len(gaps) / sum(gaps):.2f} p95_ms={gaps[int(.95 * len(gaps))] * 1000:.0f} "
          f"max_ms={gaps[-1] * 1000:.0f} gaps_over_250ms={sum(gap > .25 for gap in gaps)}")
if not stopped:
    sys.exit("Failed to stop preview")
if not jpeg:
    print(f"Warmup black samples {warmup_blank}/8")
if blank:
    sys.exit(f"All-black RGB samples in {blank}/{count} buffers. Retry in daylight.")
print(f"PASS {sys.argv[2]} {width}x{height}")
PY
