{ fetchurl, runCommand }:

let
  fetchFirmware =
    name: hash:
    fetchurl {
      url = "https://raw.githubusercontent.com/armbian/firmware/f50a2a21bcdb77a562b3976930c5c6b521a1df08/${name}";
      inherit hash;
    };
in
runCommand "uwe5622-firmware" { } ''
  install -Dm644 ${fetchFirmware "uwe5622/wcnmodem.bin" "sha256-EZuHzjCHVzSmdGL3KT+4/oWs8ycP6LeMl4riS+dxWoA="} \
    $out/lib/firmware/uwe5622/wcnmodem.bin
  install -Dm644 ${fetchFirmware "uwe5622/wifi_2355b001_1ant.ini" "sha256-HzxA7CRajQuZrRwjcGWX1t1QCKuAzvt7zBlW78TpOPc="} \
    $out/lib/firmware/wifi_2355b001_1ant.ini
  install -Dm644 ${fetchFirmware "bt_configure_pskey.ini" "sha256-WnofY/1okWIBAx1LJKEdxnrkX2zWlZULwyX7akh60Kw="} \
    $out/lib/firmware/bt_configure_pskey.ini
  install -Dm644 ${fetchFirmware "bt_configure_rf.ini" "sha256-QEQlK679+g6IS2HUxC9NB/dKjzEhuhkj54KWjQE9YX0="} \
    $out/lib/firmware/bt_configure_rf.ini
''
