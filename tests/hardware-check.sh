#!/usr/bin/env bash
set -euo pipefail

# Run the report body with writeShellApplication's options, not on the host.
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
sed -e 's|/sys/|./sys/|g' -e 's|/proc/|./proc/|g' -e 's|/dev/mtd0|./dev/mtd0|g' \
  scripts/hardware-check.sh > "$work/report"
cd "$work"
cpu=sys/devices/system/cpu/cpu0/cpufreq
mkdir -p proc dev sys/firmware/devicetree/base "$cpu" sys/class/drm/card1-HDMI-A-1 \
  sys/bus/platform/devices/1800000.gpu sys/class/bluetooth/hci0
printf 'board\0' > sys/firmware/devicetree/base/model
echo 12.34 > proc/uptime
echo cpufreq-dt > "$cpu/scaling_driver"
echo 480000 > "$cpu/scaling_min_freq"
echo 1416000 > "$cpu/scaling_max_freq"
echo connected > sys/class/drm/card1-HDMI-A-1/status
ln -s panfrost sys/bus/platform/devices/1800000.gpu/driver
ln -s /dev/null dev/mtd0
for zone in sys/class/thermal/thermal_zone{0..3}; do
  mkdir -p "$zone"
  echo cpu > "$zone/type"
  echo 42000 > "$zone/temp"
done

uname() { echo Linux; }
getconf() { echo 4; }
lsusb() { echo hub; }
ip() { echo "    inet ${address:-192.168.7.2/24} scope global usb0"; }
iw() { echo 'Interface wlan0'; }
aplay() { echo 'card 0: codec'; }
findmnt() { echo /dev/mmcblk0p2; }
gpiodetect() { printf 'gpiochip0\ngpiochip1\n'; }
systemctl() {
  case $1 in
    show) echo "${load_state:-loaded}" ;;
    is-active) return 0 ;;
    --failed)
      case ${units:-ok} in
        error) return 1 ;;
        failed) echo 'example.service failed' ;;
      esac ;;
    *) return 1 ;;
  esac
}
run_report() (
  set +e
  # shellcheck source=/dev/null
  source ./report
)

run_report > log
grep -Fxq 'PASS  mini-HDMI connected' log
grep -Fxq 'PASS  USB0 ECM recovery network' log
grep -Fxq 'PASS  onboard Bluetooth controller hci0 present' log
load_state=not-found run_report > log
grep -Fxq 'INFO  USB0 ECM recovery network disabled' log
grep -Fxq 'INFO  onboard Bluetooth disabled' log

if address=192.168.7.20/24 run_report > log; then exit 1; fi
grep -Fxq 'FAIL  USB0 ECM recovery network' log
grep -Fxq 'PASS  no failed systemd units' log
if units=error run_report > log; then exit 1; fi
grep -Fxq 'FAIL  could not query failed systemd units' log
if units=failed run_report > log; then exit 1; fi
grep -Fxq 'FAIL  failed systemd units' log
grep -Fxq 'example.service failed' log

rmdir sys/class/bluetooth/hci0
if run_report > log; then exit 1; fi
grep -Fxq 'FAIL  onboard Bluetooth controller missing' log
mkdir sys/class/bluetooth/hci0

echo disconnected > sys/class/drm/card1-HDMI-A-1/status
if run_report > log; then exit 1; fi
grep -Fxq 'FAIL  mini-HDMI disconnected or unavailable' log
grep -Fxq 'PASS  no failed systemd units' log
echo 'Hardware report checks passed'
