# NixOS on Orange Pi Zero 2W

A NixOS flake for the Orange Pi Zero 2W, with a board-specific kernel, firmware and bootloader. Build an SD image or use the hardware module in your own configuration.

[![Orange Pi Zero 2W board with two USB-C ports, mini-HDMI and a microSD slot](https://www.armbian.com/api/v1/images/boards/480/orangepizero2w.png)](https://www.armbian.com/orange-pi-zero-2w/)

Tested on the **1 GiB board without the expansion board**. Other RAM sizes are untested. The Orange Pi Zero 2 and Zero 3 are different boards.

## Quick start

Use Nix with flakes enabled on `aarch64-linux`. The first build includes a patched kernel; a faster ARM64 machine is preferable to building on the board itself. From another architecture with a configured ARM64 builder, use `nix build .#packages.aarch64-linux.sdImage` instead of the shorthand below.

```sh
git clone https://github.com/invaliddayta/nixos-orangepi-zero2w.git
cd nixos-orangepi-zero2w
nix build .#sdImage
```

**Flashing erases the target disk.** Use `lsblk` to identify the card, unmount any mounted partitions, and replace `CHANGE_ME` with its whole-disk identifier, not a partition.

```bash
lsblk -o NAME,SIZE,MODEL,MOUNTPOINTS
target=/dev/disk/by-id/CHANGE_ME
images=(result/sd-image/*.img)
if [[ -b $target && ${#images[@]} == 1 && -f ${images[0]} ]]; then
  sudo dd if="${images[0]}" of="$target" bs=16M conv=nocreat,fsync status=progress
else
  echo 'Expected one SD image and an existing target block device' >&2
fi
```

Insert the card, connect a local console, and power on. Use a mini-HDMI display and USB1 keyboard, or UART0 at **115200 baud** with a **3.3 V** USB-to-TTL adapter.

Log in as `nixos` with password `nixos`, then change it with `passwd`. The image uses [`examples/minimal.nix`](examples/minimal.nix): **SSH is disabled**, and no graphical session or application is installed. USB recovery provides a network link, not an automatic remote login.

## Hardware status

| Status | Features |
| --- | --- |
| **Tested** | Boot, microSD, UART, CPU frequency scaling, thermal sensors, HDMI video, USB1 host, and Cedrus MPEG-2/H.264/H.265/VP8 decoding |
| **Partly tested** | Panfrost detection, Wi-Fi scanning, USB0 recovery lifecycle, analog ALSA output, touch input, GPIO, header I2C/SPI, SPI NOR, CEC, and RTC |
| **Not yet tested on the board** | Bluetooth (opt-in) |
| **Not supported** | HDMI audio, hardware video encoding, and expansion-board Ethernet/USB |

Recorded tests and their limits are in [`HARDWARE.md`](HARDWARE.md). Wi-Fi traffic and GPU rendering are not verified there; the revised USB0 cleanup has mock tests but no recorded board retest.

## Use the module

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/61b7c44c4073f0b827768aff0049561b5110ea5a";
    orangepi-zero2w.url = "github:invaliddayta/nixos-orangepi-zero2w";
    orangepi-zero2w.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, orangepi-zero2w, ... }: {
    nixosConfigurations.orangepizero2w = nixpkgs.lib.nixosSystem {
      system = "aarch64-linux";
      modules = [
        orangepi-zero2w.nixosModules.default
        {
          hardware.orangePiZero2W.enable = true;
          fileSystems."/" = {
            device = "/dev/disk/by-label/NIXOS_SD";
            fsType = "ext4";
          };
          system.stateVersion = "26.11";
        }
      ];
    };
  };
}
```

The root label above matches the SD image; use your own filesystem configuration for other installations. The pinned nixpkgs revision is the tested configuration. Newer revisions may require patch updates.

## Packages

The default package is the SD image (`nix build .#sdImage`). Build components on an ARM64 builder, for example `nix build .#kernel`. Overlay packages live under `pkgs.orangePiZero2W`:

| Flake package | Overlay attribute |
| --- | --- |
| `kernel` | `kernel`, `kernelPackages` |
| `devicetree` | `deviceTree` |
| `firmware` | `uwe5622Firmware` |
| `hciattach` | `hciattachOpi` |
| `uboot` | `uboot` |

Each build updates `result`. Before flashing, run `nix build .#sdImage` again so it points to the image, not a component.

## USB recovery

USB0 is device-capable and provides ECM Ethernet at `192.168.7.2/24`; configure the host as `192.168.7.1/24`. USB1 is host-only. If a C-to-C cable does not enumerate the gadget, try a USB-A-to-C data cable.

The recovery gadget is enabled by default. The module tells NetworkManager to leave `usb0` to the gadget service while recovery is enabled. To turn it off:

```nix
hardware.orangePiZero2W.recoveryNetwork.enable = false;
```

## Bluetooth

Bluetooth is off by default because it runs Orange Pi's prebuilt `hciattach_opi` binary. To enable it with BlueZ:

```nix
hardware.orangePiZero2W.bluetooth.enable = true;
```

The `uwe5622-bluetooth` service attaches the controller as `hci0` after Wi-Fi initialization. The Bluetooth address, and the Wi-Fi address on all configurations, is derived from the SoC chip ID, so it stays the same across reboots. The example SD image enables Bluetooth.

## Hardware check

On the board:

```sh
sudo orange-pi-zero2w-hardware-check
```

The report runs all probes and exits 1 if any line says `FAIL`. A disconnected HDMI display counts as a failure even on a headless board. See [the test limits](HARDWARE.md#checking-hardware).

## Development

Offline on Linux with Bash, GNU tools and ShellCheck (no board or Nix build needed):

```sh
shellcheck -s bash scripts/*.sh tests/*.sh
bash tests/hardware-check.sh
```

On `aarch64-linux` with Nix:

```sh
nix fmt
nix flake check --no-update-lock-file --all-systems --max-jobs 1 --cores 2
```

Checks cover board components, kernel configuration and USB gadget failure/cleanup/retry paths. They do not replace board tests. CI builds the full kernel and SD image only for version tags and manual runs.

Device-tree patches are built by `pkgs/devicetree`, so changing them does not rebuild the kernel.

## Sources and license

The kernel starts from nixpkgs' `linux_7_1` package and applies selected Armbian sunxi 7.1 patches. The UWE5622 driver and firmware come from Armbian's repositories, pinned by revision or hash. The board photo is also from [Armbian](https://www.armbian.com/orange-pi-zero-2w/).

The repository's own Nix code, shell code, and documentation are MIT licensed. Patches and fetched upstream code or firmware keep their original licenses. `hciattach_opi` is a prebuilt Orange Pi binary from the Armbian build repository; its license is not stated upstream.
