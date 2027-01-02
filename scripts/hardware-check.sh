# Keep parsing tool output predictable and finish the report after failures.
export LC_ALL=C
report_status=0

pass() {
  printf 'PASS  %s\n' "$1"
}

fail() {
  report_status=1
  printf 'FAIL  %s\n' "$1"
}

info() {
  printf 'INFO  %s\n' "$1"
}

printf 'Orange Pi Zero 2W hardware report\n'
printf '==================================\n'
info "kernel: $(uname -srmo)"
info "model: $(tr -d '\0' < /sys/firmware/devicetree/base/model)"
uptime_seconds=$(cut -d. -f1 /proc/uptime)
info "uptime: $uptime_seconds seconds"

cpu_count=$(getconf _NPROCESSORS_ONLN)
if [ "$cpu_count" -eq 4 ]; then
  pass "four CPU cores online"
else
  fail "$cpu_count CPU cores online"
fi
if [ -r /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver ]; then
  pass "cpufreq: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver)"
  info "frequency range: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_min_freq)-$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq) kHz"
else
  fail "cpufreq unavailable"
fi

# Panfrost and the display controller need not register in the same order.
hdmi_connected=false
for connector in /sys/class/drm/card*-HDMI-A-1/status; do
  if [ -r "$connector" ] && [ "$(cat "$connector")" = connected ]; then
    hdmi_connected=true
    break
  fi
done
if [ "$hdmi_connected" = true ]; then
  pass "mini-HDMI connected"
else
  fail "mini-HDMI disconnected or unavailable"
fi

if [ -L /sys/bus/platform/devices/1800000.gpu/driver ]; then
  pass "Mali-G31 bound to $(basename "$(readlink /sys/bus/platform/devices/1800000.gpu/driver)")"
else
  fail "Mali-G31 has no driver"
fi

gadget_state=$(systemctl show --property=LoadState --value usb-gadget.service)
if [ "$gadget_state" = not-found ]; then
  info "USB0 ECM recovery network disabled"
elif [ "$gadget_state" = loaded ] && systemctl is-active --quiet usb-gadget.service &&
  ip -4 address show dev usb0 | grep -E 'inet 192\.168\.7\.2/24([[:space:]]|$)' >/dev/null; then
  pass "USB0 ECM recovery network"
else
  fail "USB0 ECM recovery network"
fi

if systemctl is-active --quiet usb-host-rescan.service; then
  pass "USB1 boot rescan completed"
else
  fail "USB1 boot rescan did not complete"
fi
lsusb || fail "could not list USB devices"

if wifi=$(iw dev) && grep -q 'Interface ' <<< "$wifi"; then
  pass "onboard Wi-Fi interface present"
  printf '%s\n' "$wifi"
else
  fail "onboard Wi-Fi interface missing"
fi

bluetooth_state=$(systemctl show --property=LoadState --value uwe5622-bluetooth.service)
if [ "$bluetooth_state" = not-found ]; then
  info "onboard Bluetooth disabled"
elif systemctl is-active --quiet uwe5622-bluetooth.service && [ -e /sys/class/bluetooth/hci0 ]; then
  pass "onboard Bluetooth controller hci0 present"
  if [ -r /sys/class/addr_mgt/addr_bt ]; then
    info "Bluetooth address: $(cat /sys/class/addr_mgt/addr_bt)"
  fi
else
  fail "onboard Bluetooth controller missing"
fi

if cards=$(aplay -l) && grep -q '^card ' <<< "$cards"; then
  pass "ALSA sound card present"
  printf '%s\n' "$cards"
else
  fail "no ALSA sound card"
fi

root_source=$(findmnt -n -o SOURCE / 2>/dev/null || true)
case $root_source in
  /dev/mmcblk0p*)
    pass "microSD root storage: $root_source"
    ;;
  *)
    fail "root storage is not a microSD partition: ${root_source:-unknown}"
    ;;
esac

if [ -c /dev/mtd0 ]; then
  pass "SPI NOR device node present"
else
  fail "SPI NOR unavailable"
fi

if gpio_count=$(gpiodetect 2>/dev/null | wc -l) && [ "$gpio_count" -ge 2 ]; then
  pass "$gpio_count GPIO controllers"
else
  fail "$gpio_count GPIO controllers"
fi

thermal_count=0
for zone in /sys/class/thermal/thermal_zone*; do
  [ -r "$zone/type" ] || continue
  thermal_count=$((thermal_count + 1))
  info "thermal $(cat "$zone/type"): $(cat "$zone/temp") millidegrees C"
done
if [ "$thermal_count" -ge 4 ]; then
  pass "$thermal_count thermal zones"
else
  fail "$thermal_count thermal zones"
fi

if ! failed_units=$(systemctl --failed --no-legend --no-pager); then
  fail "could not query failed systemd units"
elif [ -n "$failed_units" ]; then
  fail "failed systemd units"
  printf '%s\n' "$failed_units"
else
  pass "no failed systemd units"
fi

exit "$report_status"
