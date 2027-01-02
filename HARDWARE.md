# Hardware status

Board used for testing: Orange Pi Zero 2W, Allwinner H618, 1 GiB RAM, no expansion board.

Board tests recorded on 2026-09-04 used nixpkgs revision `61b7c44c4073` and Linux 7.1.3. Later USB0 cleanup changes have no recorded board retest; see below.

## Working

- **CPU:** all four Cortex-A53 cores come up. `cpufreq-dt` exposes 480 MHz to 1.416 GHz.
- **Memory:** 938 MiB usable on the 1 GiB board. The example image enables zram.
- **Boot and microSD:** U-Boot, extlinux and the root filesystem work.
- **UART0:** serial console works at 115200 baud.
- **Thermal:** CPU, GPU, VE, and DDR sensors report sensible values. CPU frequency scaling is available to the thermal framework.
- **HDMI video:** `sun4i-drm`, DE33, TCON, and HDMI bind. `HDMI-A-1` works at 1920x1080.
- **USB1:** a SiS `0457:0819` touch controller survives the boot-time USB rescan. The module disables USB autosuspend, rebinds OHCI before EHCI during boot, and keeps both root hubs awake.
- **Video decode:** Cedrus works through the V4L2 Request API. GStreamer MPEG-2, H.264, H.265, and VP8 stateless decoders completed test streams.

## Present but not fully tested

- **GPU:** Panfrost detects the Mali-G31 and creates a DRM render node. GL rendering was not verified in the recorded tests.
- **Wi-Fi:** the UWE5622 radio enumerates over SDIO, loads firmware, creates `wlan0`, and scans 2.4 and 5 GHz networks. Association and traffic were not verified in the recorded tests.
- **USB0:** the ECM gadget provided `192.168.7.2/24`. Its later start/stop/failure cleanup changes have mock regression tests, but no recorded board retest.
- **SPI NOR:** the 16 MiB flash appears as `/dev/mtd0` and was read. Erase and write tests were not run.
- **Touch input:** the controller binds to `hid-multitouch`. Interactive use and screen mapping still need testing.
- **Analog audio:** the H616 codec registers with ALSA. Physical line output needs the expansion board and was not tested.
- **GPIO:** both controllers are visible. Electrical I/O needs a loopback fixture; voltage changes were not tested.
- **I2C:** PMIC and HDMI DDC work. Header I2C needs a pin configuration and a device to test against. No blind address scans were run.
- **Header SPI:** onboard SPI NOR works. Header SPI needs a pin configuration and a device to test against.
- **CEC:** `/dev/cec0` exists, but no CEC device was connected.
- **RTC:** the SoC RTC exists, but there is no battery-backed clock. Use network time.

## Not yet tested on the board

- **Bluetooth:** opt-in with `hardware.orangePiZero2W.bluetooth.enable`. Uses `sprdbt_tty`, the prebuilt `hciattach_opi`, Armbian's HCI quirks for this controller, and `sunxi-addr` for a stable address. No board test is recorded yet.

## Not supported

- **HDMI audio:** H618 AHUB/HDMI audio support is not part of the current patch set.
- **Hardware video encoding:** Cedrus only exposes decoding formats on this board.
- **Expansion-board Ethernet:** AC300 Ethernet needs additional device-tree, PHY, and stmmac work.
- **Expansion-board USB:** USB2/USB3 need additional device-tree and PHY work.

## Checking hardware

The hardware report (see [README](README.md#hardware-check)) checks CPU frequency scaling, DRM, GPU, USB, Wi-Fi, ALSA, root storage, SPI NOR, GPIO controllers, thermal zones, and failed systemd units. Detection alone does not establish that a peripheral is usable.

For Cedrus, use GStreamer's stateless decoders: `v4l2slmpeg2dec`, `v4l2slh264dec`, `v4l2slh265dec`, and `v4l2slvp8dec`. FFmpeg's `v4l2m2m` codecs use the stateful API and do not test this hardware.

Storage corruption tests were not run.
