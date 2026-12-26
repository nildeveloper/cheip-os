# RM-1096 patch guide and troubleshooting index

[简体中文](PATCHES.zh-CN.md) · [Build guide](BUILD.md) · [Acceptance tests](TESTING.md) · [Device overview](../README.md)

For the Lumia 640 XL LTE Dual SIM RM-1096 on Cheip OS 0.6.46. **A full RM-1096 build automatically applies 20 device kernel patches and 5 userspace patches.** It also uses 13 shared upstream kernel patches. Numbers below refer only to the device kernel series.

## Start with the symptom

| Symptom | Where to look | Evidence and next step |
| --- | --- | --- |
| Slow boot, first Wi-Fi start returns 38 | [Wireless startup](#wireless-startup) | Association recovered on the earlier card. Time the desktop and association separately. |
| Bluetooth stutters, stops on lock or plays through the speaker | [Audio and locking](#audio-and-locking) | Both smooth playback and crackling occurred. Check the active output, lock tones and reconnection. |
| Backlight stays on, rotation fails or the shade flickers | [Display and sensors](#display-and-sensors) | Lock, wake, rotation and the three top buttons worked on the earlier card. Check flicker and slider overlap again. |
| Browser exits or Chinese text is missing | [Browser and Chinese](#browser-and-chinese) | A damaged WebKit library was confirmed on the earlier card. Layout and input need phone tests. |
| Camera and torch still unavailable | [Camera and torch](#camera-and-torch) | CAMSS remains disabled. Flash diagnostics are read-only. Do not force streaming or light output. |
| No cellular service, GPS fix or NFC tag read | [Modem, location and NFC](#modem-location-and-nfc) | MSS stays offline. Test network location, satellite positioning and tag reading separately. |

Earlier phone observations describe previous test cards. Host checks exercise software paths. The last column of each patch table describes what to verify on a fresh card or during future hardware work. Mark missing evidence as untested.

## Which image includes these patches?

The [shared release workflow](../../../.github/workflows/release.yml) produces the base image `dist-qcom-msm8226.img.xz`. Selecting the Makepeace device tree alone does not apply these 25 patches. The device PR keeps the stock kernel. On `dev/microsoft-makepeace`, the [optional board kernel](../kernel/README.md) adds 20 patches and the [full local build](BUILD.md) also applies five userspace patches. The development branch also runs the same device scripts through a [manual workflow](https://github.com/nildeveloper/cheip-os/blob/dev/microsoft-makepeace/.github/workflows/makepeace.yml).

Before writing the card, open `build-info.json` in the `makepeace-rm1096-sd-<run number>` artifact. Check that `model` is `RM-1096`, `source` matches the expected commit, `kernel` is `6.16.12-makepeace` and `modem` is `off`. Verify the image checksum using the [installation instructions](../README.md).

## How the patches reach the image

| Order | Entry point | What it does |
| --- | --- | --- |
| 1. Kernel | [build.sh](../build.sh) | Export [6.16.12-msm8226-u2](https://github.com/msm8226-mainline/linux/commit/57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8). Apply the [shared series](../../../kernel/) first, then [0001 through 0020](../kernel/) in filename order. Merge [config-additions](../kernel/config-additions) and build the kernel and matching modules. |
| 2. Userspace | [prepare.sh](../build/prepare.sh) | Apply [shell.patch](../patches/shell.patch), [services.patch](../patches/services.patch) and [browser.patch](../patches/browser.patch) to a clean upstream export. The [Chinese staging script](../pkg/zh-CN/prepare.sh) applies [zh.patch](../patches/zh.patch) last, generates the dictionary and installs the translation and font. |
| 3. Desktop and services | [build-shell.sh](../build/build-shell.sh) · [stage.sh](../build/stage.sh) | Apply [femtovg.patch](../patches/femtovg.patch) to the verified renderer source and cross-compile the ARMv7 desktop. Stage services, private camera libraries, memory priorities and modules. A kernel-only update omits these userspace changes. |
| 4. Device tree and image | [board.py](../kernel/board.py) · [assemble.py](../build/assemble.py) | Apply [makepeace.dtsi](../kernel/makepeace.dtsi) to the pinned stock Makepeace DTB. Check every property, replace both copies and select the one under `/xl/` in extlinux. Rebuild initramfs, read back injected files and check both filesystems. |

Always include the patch directory when reporting a number. The shared series has its own 0001 and supplies the Lumia baseline for secondary CPUs, GPU, WCN36xx and audio.

### Find a change inside a combined patch

To read the edited upstream files, run [prepare.sh](../build/prepare.sh) and open `source/` in its output directory. To inspect a diff directly, search for these paths or symbols.

| File | Search terms |
| --- | --- |
| [shell.patch](../patches/shell.patch) | Startup timing in `main.rs` at `boot_marker`, shade in `screens.slint`, rotation in `ctl_rotate.rs`, audio in `player.rs` and `system.rs`, camera and torch in `ctl_camera.rs` and `torch.rs`, location in `modem.rs` and `wifi_fix.rs`. |
| [services.patch](../patches/services.patch) | Wireless startup in `wifi_nv_install`, `wifi_epoch` and `wifi_retry`. Start modem checks at `modem_files_ready`. See `system/cheip-helper` for helper commands. |
| [browser.patch](../patches/browser.patch) | In `system/cheip-web/cheip-web`, find `check_webkit`, `compile_rules` and `on_web_process_terminated`. |
| [zh.patch](../patches/zh.patch) | Language table in `shell/build.rs`, keyboard in `keyboard.slint`. See also the [input method](../pkg/zh-CN/pinyin.rs) and [dictionary generator](../pkg/zh-CN/dictionary.py). |
| [femtovg.patch](../patches/femtovg.patch) | See `src/clip/fill.rs` in `source/shell/vendor/femtovg-0.28.0` after [build-shell.sh](../build/build-shell.sh) runs. |

## Wireless startup

- The [board overlay](../kernel/makepeace.dtsi) changes WLAN interrupts 145 and 146 to level high. [checks.py](../build/checks.py) rejects the previous edge-triggered configuration.
- [services.patch](../patches/services.patch) changes `cheip-firmware` and `cheip-helper`. Verify the WCN3620 NV file by digest and preserve unknown local data. Wait for wireless autoboot. Only repeated HAL 38 failures in one firmware boot shorten the grace period. Check the target, radio activity and stop state before restarting. After a restart, a fresh HAL success on a running radio with wlan0 skips the redundant six-second probe. Only confirmed HAL startup lets network association run alongside audio. Missing or stale evidence keeps the conservative waits. The twelve-second post-ADSP guard remains in place.
- Stock 0.6.42 boot files also reproduced status 38. In one previous warm-boot comparison, association time fell from 52.38 s to 35.86 s. Cold-start reliability and the link between reassociation and audio glitches remain open. The PTA experiment stays off.
- In [tests 1 and 2](TESTING.md), record `hal38`, `wlan-success`, `associations` and timestamps from the same boot. A later connection after an initial error counts as recovery. Missing kernel logs leave the first attempt unknown.

## Audio and locking

| Patch | Behavior and conditions | Verification |
| --- | --- | --- |
| [0001 · WCD9306](../kernel/0001-audio-wcd9306.patch) | Register SLIM TX3/TX4 capture routes only on WCD9306, which has DEC3/4. This avoids unconnected capture muxes on WCD9302. | Record from the microphone and test speaker playback separately from A2DP. |
| [shell.patch](../patches/shell.patch) | Confirm output changes, invalidate cached ALSA routing and reopen playback. Suppress lock and unlock tones during Bluetooth playback. The 200/320 ms buffer comparison requires explicit trial flags. | Run [test 4](TESTING.md) on the same local track. Compare idle and scrolling, tones on and off, then reconnect. Record output, interruptions, replay and noise timestamps. |
| [services.patch](../patches/services.patch) | Bound short Bluetooth queries while keeping pairing and discovery separate. | Distinguish paired, connected and audible through the headset. |

## Display and sensors

| Patch | Behavior and conditions | Verification |
| --- | --- | --- |
| [0006 · WLED](../kernel/0006-wled-settings.patch) | Expose read-only PM8226 controller, string, limit and modulation settings while retaining the boot configuration. | Inspect `module_enabled` and `enabled_strings` after binding. These fields provide diagnostics only. |
| [0016 · Backlight power](../kernel/0016-wled-pm8226.patch) | Extend 0006 to register `pm8226-wled-power` on Makepeace when the panel is already lit. The desktop uses `bl_power` separately from brightness. | In a dark room check for complete backlight shutoff on lock, then wake. Check the slider separately. |
| [0007 · Current](../kernel/0007-iadc-current.patch) | Preserve the ADC offset sign and microamp precision. The desktop separately uses a nominal 3000 mAh capacity. | Compare current direction and magnitude with USB attached and removed. Verify percentage accuracy independently. |
| [0008 · Kionix](../kernel/0008-kxcjk-read-error.patch) | Include the bus error code on failed KXCJK identity reads. The observed RM-1096 sensor is a BMA250E. | For rotation, check the board tree, `bma=registered` and mount matrix. This diagnostic cannot validate the BMA. |
| [0010 · Adreno](../kernel/0010-adreno-a3xx.patch) | Add the optional `msm_gpu_a3xx_sample` tracepoint for busy cycles, clock and selector. Leave the counter setup intact. | Correlate idle and scrolling samples with flicker times. The event provides measurements only. |
| [FemtoVG](../patches/femtovg.patch) | Calculate the row count before widening the clip atlas. Multiplying the old byte count by the new width could overflow a 32-bit integer even when the output was only 4 MiB. | [ARMv7 regression](TESTING.md#atlas-armv7) checks copied pixels and zero padding. Retest shade gestures and rotation on the phone. |

The [board overlay](../kernel/makepeace.dtsi) replaces the previous 0x1e node with BMA250E at 0x18. [shell.patch](../patches/shell.patch) reads the IIO mount matrix and indexed APDS9930 light channel and separates the shade gesture target from animation progress. Run [test 3](TESTING.md) for rotation, automatic brightness, both shade levels, Edit, Power, Settings and handle spacing.

## Camera and torch

The normal image keeps CAMSS disabled. The [camera test DTB](TESTING.md#camera-modules--双摄模组) produced rear and front RAW10 frames. [stage.sh](../build/stage.sh) installs [libcamera.yaml](../pkg/runtime/libcamera.yaml) as `/etc/libcamera/configuration.yaml` for CPU debayering and the private IPA paths. On the Lumia desktop, libcamera ignores environment overrides in secure execution mode. Without the file, both lenses failed with `Camera stopped` even though SSH tests succeeded. [camera-preview.sh](../tests/camera-preview.sh) received six RGBA buffers. The app now opens and saves photos. Check front alignment with `front bars` and verify orientation in the viewfinder.

| Patch | Purpose | Verification target |
| --- | --- | --- |
| [0002 · DMA](../kernel/0002-camss-dma.patch) | Use contiguous DMA buffers because the VFE takes one base address per image plane. | Check `vb2_dma_contig` and eventually the mapping for each plane. |
| [0003 · VFE](../kernel/0003-camss-vfe41.patch) | Program RDI write bounds from stride and height and clear them on release. | Later check buffer integrity across resolution changes. |
| [0004 · ARM32](../kernel/0004-camss-arm32.patch) | Allow the ARM32 CAMSS build with contiguous DMA from 0002. | Check `CONFIG_VIDEO_QCOM_CAMSS=m` and the matching module. |
| [0005 · Platform resources](../kernel/0005-camss-msm8226.patch) | Add MSM8226 resources and version checks, partly modeled on MSM8916. Register compatibility remains unverified. | CSID0 and CSID1 test patterns reached memory through ISPIF and VFE. External MIPI input is a separate test. |
| [0011 · CCS sizes](../kernel/0011-ccs-sizes.patch) | Enumerate the current pixel-array format only and reject invalid indices. | Later compare the advertised size with `G_FMT`. |
| [0014 · Capture path](../kernel/0014-camss-stream.patch) | Handle two CSIDs sharing one VFE, unwind failed power transitions and tolerate an unimplemented optional operation. | Sequential restarts passed on both paths. Error recovery and simultaneous capture remain untested. |
| [0015 · CCS state](../kernel/0015-ccs-core.patch) | Initialize pixel-array and binner state, retain sink formats and allow a native array wider than the output. | Later validate format negotiation through the array, binner and scaler. |
| [0017 · Camera clock](../kernel/0017-msm8226-camera-mclk.patch) | Add the XO/2 divider. | Both clocks reported 9.6 MHz and returned to zero users. |
| [0018 · Rear camera](../kernel/0018-imx214-xclk.patch) | Keep four lanes at 9.6 MHz MCLK and bin 2×2 in the sensor. | 2080×1560 input, aligned bars and 2072×1560 in-memory JPEG passed. 11AD17 focus defaults to 352 on the tested 0x6405 controller. |
| [0019 · Camera mux](../kernel/0019-makepeace-camera-mux.patch) | Separate the two clients at 0x10 with exclusive power and suspend CCI on release. | Both drivers bound automatically after reboot. Repeat switching and recovery tests. |
| [0020 · Front output](../kernel/0020-camera-ccs-output.patch) | Keep native crop bounds, use the active 2592×1944 area and require an output divider of at least two on 0A2140. | Report eight dummy pixels for a 3256-byte stride. RAW10 bars and converted preview passed without an OEM binary. Set the initial exposure, cap analogue gain at 2× and cycle four RDI periods. See [cadence](TESTING.md#preview-cadence--预览间隔). |

**RM-1096 power and identification evidence**

- The 029D1F DSDT (firmware `02177.00000.15313.35003`) matches 023BEA, 02A020 and 01E551 byte for byte. Rear `CAMS` and front `CAMF` D0 both request L19 at 2.80 V, then S4, L6 and LVS1 at 1.80 V, then CSI and PHY timers at 200 MHz and MCLK at 9.6 MHz. The rear configures GPIO26 then 36, the front GPIO27 then 35. CAMF also lists CAMS as a dependency and requests both CSI0 and CSI1 in D0. D3 releases the control signal before clocks and rails. These values are firmware requests.
- Both stock `qccam*sensor*SMIApp8626.sys` query tables pair 8-bit address `0x20` with register `0x0003` and `0x42` with `0x300a`, using two-byte register addresses. The Linux candidates are `0x10` and `0x21` for either position. Isolated reads on this unit confirmed both modules at 0x10 on CCI0. The rear reported AD17 / 0214 and the front 2140 / 03BB.
- [CCS](https://github.com/msm8226-mainline/linux/blob/57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8/drivers/media/i2c/ccs/ccs-core.c) uses bulk regulator enable and already requires `link-frequencies` during endpoint parsing. 0019 sequences the shared rails. The test DTB requests 2.8 V for L19. Keep the 200 MHz timer rate out of sensor link frequencies.
- [CAMSS](https://github.com/msm8226-mainline/linux/blob/57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8/drivers/media/platform/qcom/camss/camss.c) requires a remote parent for each available endpoint. Both unlinked endpoints were disabled in the isolated CSID pattern test. Enable a port only with reciprocal sensor links. The normal build still rejects active CAMSS.

**Torch support currently stops at diagnostics.** The following attributes depend on matching hardware and drivers. Do not infer safe current limits from the values or force boost on.

| Patch | Read-only evidence | Limit |
| --- | --- | --- |
| [0009 · Flash identity](../kernel/0009-pm8226-flash-id.patch) | `peripheral_type` and `peripheral_subtype` | Identifies the PM8226 peripheral without registering a working LED. |
| [0012 · Controls](../kernel/0012-flash-controls.patch) | `flash_controls` for the 0x18/0x02 identity from 0009 | Timer and limit fields may contain reset defaults. |
| [0013 · SMBB supply](../kernel/0013-pm8226-supply.patch) | `flash_supply` on the matching charger | Voltage selection, USB, temperature and boost status are snapshots. No boost control is implemented. |

[shell.patch](../patches/shell.patch) handles camera discovery, preview formats and ownership of an existing `white:torch` LED. The [runtime libraries](../pkg/runtime/) still require working sensor drivers. In [test 6](TESTING.md), record UI behavior separately from actual frames and light output.

## Modem, location and NFC

- **Cellular.** The DTB selects `qcom,msm8926-mss-pil` and removes `qcom,ext-bhs-reg`. The driver may bind while `cheip.off=modem` keeps MSS offline. [services.patch](../patches/services.patch) checks firmware, shared memory, partition aliases and backups. In test 2 expect `ext-bhs=absent` and `mss-state=offline`. Leave the modem off. Calls, SMS and mobile data remain unavailable.
- **Location.** [shell.patch](../patches/shell.patch) separates GNSS from one-shot network location and rejects stale fixes. Satellite positioning still depends on the modem. An explicit network request with location and app network access enabled sends BSSIDs and signal strengths of 2–16 eligible nearby access points to BeaconDB. IP fallback is disabled and accuracy radii above 800 m are rejected. Record network location and GPS separately.
- **NFC.** The DTB describes PN547. The earlier card exposed `nfc0`. Check `nfc=registered` and test reading a non-payment tag separately.

## Browser and Chinese

| Patch | Behavior and conditions | Verification |
| --- | --- | --- |
| [browser.patch](../patches/browser.patch) | Accept the verified 0.6.46 WebKit build and the earlier verified build by SHA-256 before compiling Lite network filters. Both use the same library filename. Keep a CSS fallback and offer retry on a web process failure. The damaged library on the earlier card was replaced separately. | In test 5 open a blank page, local HTML and a public page. Rotate and return. Distinguish page failure, process termination and application exit. |
| [zh.patch](../patches/zh.patch) | Add Chinese to language selection, dates, UI and keyboard. Uses the [catalog, offline Pinyin and font setup](../pkg/zh-CN/). | Host checks covered translations, glyphs and the dictionary. In test 5 switch languages, page through candidates, edit and reboot to verify persistence. |

## Retest and maintenance

1. Follow the [build guide](BUILD.md) and run [check.sh](../build/check.sh). [boot-test](../tests/boot-test.sh), [nv-test](../tests/nv-test.sh) and [backup-test](../tests/backup-test.sh) exercise wireless recovery, NV preservation, partition aliases and backup handling with simulated inputs. [browser-test](../tests/browser-test.py) checks both accepted WebKit builds, a different digest and an unreadable library.
2. Write a spare card and collect the [read-only report](../tests/report.sh) as described in [acceptance tests](TESTING.md). Record the commit, image digest, symptoms and times. The report covers selected fields only. Mark missing observations unknown. Power off and swap back to the original card to revert.
3. On upstream changes, check whether each patch is still needed. Recheck 0002→0004, 0006→0016, 0009→0012 and 0011→0015 together. Review actual DTB changes before updating [board verification](../kernel/board.py). Keep both indexes and the test plan in sync when adding or dropping patches.
