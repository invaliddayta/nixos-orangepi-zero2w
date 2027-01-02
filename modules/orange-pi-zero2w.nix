{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.hardware.orangePiZero2W;
  usbGadgetCleanup = pkgs.writeShellScript "usb-gadget-cleanup" ''
    set -eu

    gadget=/sys/kernel/config/usb_gadget/orangepizero2w
    [ -d "$gadget" ] || exit 0
    # A zero-byte write does not unbind a configfs gadget.
    if [ -e "$gadget/UDC" ] && [ -n "$(cat "$gadget/UDC")" ]; then
      printf '\n' > "$gadget/UDC"
    fi
    rm -f "$gadget/configs/c.1/ecm.usb0"
    for directory in configs/c.1/strings/0x409 configs/c.1 functions/ecm.usb0 strings/0x409; do
      [ ! -d "$gadget/$directory" ] || rmdir "$gadget/$directory"
    done
    rmdir "$gadget"
  '';
  hardwareCheck = pkgs.writeShellApplication {
    name = "orange-pi-zero2w-hardware-check";
    # A failed probe must not stop the rest of the report.
    bashOptions = [
      "nounset"
      "pipefail"
    ];
    runtimeInputs = with pkgs; [
      alsa-utils
      coreutils
      getconf
      gnugrep
      iproute2
      iw
      libgpiod
      systemd
      usbutils
      util-linux
    ];
    text = builtins.readFile ../scripts/hardware-check.sh;
  };
in
{
  options.hardware.orangePiZero2W = {
    enable = lib.mkEnableOption "Orange Pi Zero 2W board support";

    recoveryNetwork.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to configure USB0 as a fixed ECM recovery network.";
    };

    bluetooth.enable = lib.mkEnableOption "onboard UWE5622 Bluetooth, using BlueZ and Orange Pi's prebuilt hciattach_opi";
  };

  config = lib.mkIf cfg.enable {
    nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";

    boot.loader.grub.enable = false;
    boot.loader.generic-extlinux-compatible = {
      enable = true;
      configurationLimit = 5;
    };
    boot.loader.timeout = 3;
    boot.kernelPackages = pkgs.orangePiZero2W.kernelPackages;
    boot.kernelParams = [
      "console=tty1"
      "console=ttyS0,115200n8"
      "usbcore.autosuspend=-1"
    ];
    boot.initrd.availableKernelModules = [ "mmc_block" ];
    boot.initrd.includeDefaultModules = false;
    boot.kernelModules = [
      "hid_multitouch"
      "panfrost"
      "sun50i-cpufreq-nvmem"
    ];

    hardware.deviceTree = {
      enable = true;
      dtbSource = pkgs.orangePiZero2W.deviceTree;
      name = "allwinner/sun50i-h618-orangepi-zero2w.dtb";
    };
    hardware.firmware = [ pkgs.orangePiZero2W.uwe5622Firmware ];
    hardware.graphics.enable = true;

    # The gadget service owns usb0's static address, including outside the example image.
    networking.networkmanager.unmanaged = lib.mkIf cfg.recoveryNetwork.enable [ "interface-name:usb0" ];

    systemd.services.usb-gadget = lib.mkIf cfg.recoveryNetwork.enable {
      description = "USB ECM recovery network";
      wantedBy = [ "multi-user.target" ];
      after = [
        "local-fs.target"
        "systemd-modules-load.service"
      ];
      before = [ "sshd.service" ];
      path = with pkgs; [
        coreutils
        iproute2
        kmod
        util-linux
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStartPre = usbGadgetCleanup;
        ExecStopPost = usbGadgetCleanup;
        ExecStart = pkgs.writeShellScript "usb-gadget-start" ''
          set -eu

          gadget=/sys/kernel/config/usb_gadget/orangepizero2w

          modprobe libcomposite
          mountpoint -q /sys/kernel/config || mount -t configfs configfs /sys/kernel/config
          mkdir -p "$gadget"

          printf '0x1d6b' > "$gadget/idVendor"
          printf '0x0104' > "$gadget/idProduct"
          printf '0x0200' > "$gadget/bcdUSB"
          printf '0x0100' > "$gadget/bcdDevice"

          mkdir -p "$gadget/strings/0x409"
          printf 'orangepizero2w' > "$gadget/strings/0x409/serialnumber"
          printf 'NixOS' > "$gadget/strings/0x409/manufacturer"
          printf 'Orange Pi Zero 2W recovery network' > "$gadget/strings/0x409/product"

          mkdir -p "$gadget/functions/ecm.usb0"
          printf '02:00:00:00:07:01' > "$gadget/functions/ecm.usb0/host_addr"
          printf '02:00:00:00:07:02' > "$gadget/functions/ecm.usb0/dev_addr"

          mkdir -p "$gadget/configs/c.1/strings/0x409"
          printf 'ECM network' > "$gadget/configs/c.1/strings/0x409/configuration"
          printf '250' > "$gadget/configs/c.1/MaxPower"
          ln -s "$gadget/functions/ecm.usb0" "$gadget/configs/c.1/ecm.usb0"

          udc=
          for candidate in /sys/class/udc/*; do
            [ -e "$candidate" ] || continue
            udc="''${candidate##*/}"
            break
          done
          if [ -z "$udc" ]; then
            echo "No USB device controller found" >&2
            exit 1
          fi
          printf '%s' "$udc" > "$gadget/UDC"

          attempts=0
          until [ -e /sys/class/net/usb0 ]; do
            attempts=$((attempts + 1))
            if [ "$attempts" -ge 50 ]; then
              echo "USB ECM interface did not appear" >&2
              exit 1
            fi
            sleep 0.1
          done
          ip address replace 192.168.7.2/24 dev usb0
          ip link set usb0 up
        '';
      };
    };

    systemd.services.usb-host-rescan = {
      description = "Rescan USB1 host devices after PHY initialization";
      wantedBy = [ "multi-user.target" ];
      after = [ "usb-gadget.service" ];
      path = with pkgs; [ coreutils ];
      unitConfig.ConditionPathExists = "/sys/bus/platform/devices/5200000.usb";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "usb-host-rescan" ''
          set -eu

          if [ -L /sys/bus/platform/devices/5200000.usb/driver ]; then
            printf '5200000.usb' > /sys/bus/platform/drivers/ehci-platform/unbind
          fi
          if [ -L /sys/bus/platform/devices/5200400.usb/driver ]; then
            printf '5200400.usb' > /sys/bus/platform/drivers/ohci-platform/unbind
          fi

          sleep 1
          printf '5200400.usb' > /sys/bus/platform/drivers/ohci-platform/bind
          sleep 1
          printf '5200000.usb' > /sys/bus/platform/drivers/ehci-platform/bind

          for control in /sys/bus/platform/devices/5200*.usb/usb*/power/control; do
            [ -e "$control" ] || continue
            printf 'on' > "$control"
          done
        '';
      };
    };

    systemd.services.uwe5622-wifi = {
      description = "Initialize onboard AW859A/UWE5622 Wi-Fi";
      wantedBy = [ "multi-user.target" ];
      after = [ "systemd-udev-settle.service" ];
      before = [ "NetworkManager.service" ];
      wants = [ "systemd-udev-settle.service" ];
      path = with pkgs; [
        coreutils
        kmod
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "uwe5622-wifi-start" ''
          set -eu

          # The driver and hciattach_opi use fixed /lib/firmware paths.
          mkdir -p /lib/firmware/uwe5622
          for file in uwe5622/wcnmodem.bin wifi_2355b001_1ant.ini bt_configure_pskey.ini bt_configure_rf.ini; do
            ln -sfn ${pkgs.orangePiZero2W.uwe5622Firmware}/lib/firmware/$file /lib/firmware/$file
          done

          attempts=0
          sdio_device=
          for candidate in /sys/bus/mmc/devices/mmc1:*; do
            [ -e "$candidate" ] || continue
            sdio_device="$candidate"
            break
          done
          while [ -z "$sdio_device" ]; do
            attempts=$((attempts + 1))
            if [ "$attempts" -ge 100 ]; then
              echo "UWE5622 SDIO function did not appear" >&2
              exit 1
            fi
            sleep 0.1
            for candidate in /sys/bus/mmc/devices/mmc1:*; do
              [ -e "$candidate" ] || continue
              sdio_device="$candidate"
              break
            done
          done
          modprobe sprdwl_ng
        '';
      };
    };

    hardware.bluetooth.enable = lib.mkIf cfg.bluetooth.enable true;

    systemd.services.uwe5622-bluetooth = lib.mkIf cfg.bluetooth.enable {
      description = "Attach onboard AW859A/UWE5622 Bluetooth";
      wantedBy = [ "multi-user.target" ];
      # The Wi-Fi service waits for the SDIO function and links the firmware.
      requires = [ "uwe5622-wifi.service" ];
      after = [ "uwe5622-wifi.service" ];
      path = with pkgs; [
        coreutils
        kmod
        util-linux
      ];
      serviceConfig = {
        Type = "simple";
        Restart = "on-failure";
        RestartSec = 5;
        ExecStartPre = pkgs.writeShellScript "uwe5622-bluetooth-prepare" ''
          set -eu

          # sunxi_addr provides /sys/class/addr_mgt/addr_bt, a stable address.
          modprobe sunxi_addr
          modprobe sprdbt_tty
          attempts=0
          until [ -c /dev/ttyBT0 ]; do
            attempts=$((attempts + 1))
            if [ "$attempts" -ge 50 ]; then
              echo "UWE5622 Bluetooth TTY did not appear" >&2
              exit 1
            fi
            sleep 0.1
          done
          rfkill unblock bluetooth
        '';
        ExecStart = "${lib.getExe pkgs.orangePiZero2W.hciattachOpi} -n -s 1500000 /dev/ttyBT0 sprd";
      };
    };

    environment.systemPackages = [ hardwareCheck ];
    system.build.orangePiZero2WHardwareCheck = hardwareCheck;
  };
}
