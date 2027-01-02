{
  armbianBuild,
  gnutar,
  kernelPatches ? [ ],
  lib,
  linux_7_1,
  features ? { },
  randstructSeed ? "",
  runCommand,
  structuredExtraConfig ? { },
  uwe5622Source,
  xz,
}:

let
  linuxWithUwe5622 =
    runCommand "linux-${linux_7_1.version}-with-uwe5622-source"
      {
        nativeBuildInputs = [
          gnutar
          xz
        ];
      }
      ''
        mkdir -p $out
        tar -xf ${linux_7_1.src} --strip-components=1 -C $out
        cp -R --no-preserve=mode,ownership ${uwe5622Source} $out/drivers/net/wireless/uwe5622
        printf '%s\n' 'obj-$(CONFIG_SPARD_WLAN_SUPPORT) += uwe5622/' >> $out/drivers/net/wireless/Makefile
        printf '%s\n' 'source "drivers/net/wireless/uwe5622/Kconfig"' >> $out/drivers/net/wireless/Kconfig
      '';

  # Device-tree-only patches are intentionally excluded. They are built by
  # orangePiZero2W.deviceTree so DTS changes do not invalidate this kernel.
  h616DrmCodePatchNames = [
    "0025-dt-bindings-sram-Document-Allwinner-H616-VE-SRAM.patch"
    "0026-dt-bindings-sram-sunxi-sram-Add-H616-SRAM-regions.patch"
    "0027-soc-sunxi-sram-Const-ify-sunxi_sram_func-data-and-re.patch"
    "0028-soc-sunxi-sram-Allow-SRAM-to-be-claimed-multiple-tim.patch"
    "0029-soc-sunxi-sram-Support-claiming-multiple-regions-per.patch"
    "0030-soc-sunxi-sram-Add-H616-SRAM-regions.patch"
    "0032-clk-sunxi-ng-de2-Fix-Display-Engine-3.3-definitions.patch"
    "0033-drm-sun4i-Add-support-for-DE33-CSC.patch"
    "0034-drm-sun4i-vi_layer-Limit-formats-for-DE33.patch"
    "0035-clk-sunxi-ng-de2-Export-register-regmap-for-DE33.patch"
    "0036-dt-bindings-display-allwinner-Add-DE33-planes.patch"
    "0037-drm-sun4i-Add-planes-driver.patch"
    "0038-dt-bindings-display-allwinner-Split-H616-DE33-layer-.patch"
    "0039-drm-sun4i-switch-DE33-to-new-bindings.patch"
    "0040-dt-bindings-display-Add-H616-display-engine-compatib.patch"
    "0041-drm-sun4i-Add-support-for-H616-TCON-TOP.patch"
    "0042-drm-sun4i-tcon-Add-support-for-R40-LCD.patch"
    "0043-drm-sun4i-Add-H616-TCON-TV-support.patch"
    "0044-drm-sun4i-Add-support-for-H616-HDMI-PHY.patch"
    "0045-drm-sun4i-Add-compatible-for-H616-display-engine.patch"
  ];
  h616DrmCodePatches = map (name: {
    name = "armbian-${name}";
    patch = "${armbianBuild}/patch/kernel/archive/sunxi-7.1/patches.drm/${name}";
  }) h616DrmCodePatchNames;

  armbianPatch = name: "${armbianBuild}/patch/kernel/archive/sunxi-7.1/patches.armbian/${name}.patch";
  uwe5622BluetoothPatches = [
    # The UWE5622 firmware rejects Park link mode and the default link policy.
    {
      name = "armbian-sprd-broken-park-link-quirk";
      patch = armbianPatch "drv-bluetooth-hci-sprd-broken-park-link-quirk-v6.16-plus";
    }
    {
      name = "armbian-bluetooth-ignore-def-link-policy-error";
      patch = armbianPatch "drv-net-bluetooth-hci-ignore-def-link-policy-error";
    }
    # Stable Bluetooth and Wi-Fi addresses derived from the SoC SID.
    {
      name = "armbian-sunxi-sid-chipid-helpers";
      patch = armbianPatch "drv-nvmem-sunxi-add-chipid-serial-helpers";
    }
    {
      name = "armbian-sunxi-addr-mgt";
      # The Makefile hunk's context includes modem-power, another Armbian-only driver.
      patch = runCommand "sunxi-addr-mgt.patch" { } ''
        sed -e 's/^@@ -77,3 +77,4 @@ obj-y\t\t\t\t+= keba\/$/@@ -76,2 +76,3 @@ obj-y\t\t\t\t+= keba\//' \
          -e '/^ obj-\$(CONFIG_MODEM_POWER)\t+= modem-power\.o$/d' \
          ${armbianPatch "drv-misc-sunxi-add-addr-mgt-driver-uwe5622"} > $out
        if grep -q modem-power $out || ! grep -q '^@@ -76,2 +76,3 @@' $out; then
          echo 'sunxi-addr Makefile hunk did not match' >&2
          exit 1
        fi
      '';
    }
  ];
in
linux_7_1.override {
  autoModules = false;
  buildDTBs = false;
  inherit features randstructSeed;
  # autoModules=false leaves unrelated nixpkgs common-config options unused.
  # checks.kernel-config verifies every board override and essential boot driver.
  ignoreConfigErrors = true;
  argsOverride.src = linuxWithUwe5622;

  kernelPatches =
    h616DrmCodePatches
    ++ [
      {
        name = "mmc-pwrseq-simple-reset-gpio-fallback";
        patch = ../../patches/mmc-pwrseq-simple-reset-gpio-fallback.patch;
      }
      {
        name = "uwe5622-null-safe-loopcheck";
        patch = ../../patches/uwe5622-null-safe-loopcheck.patch;
      }
      {
        name = "cedrus-h616-variant";
        patch = "${armbianBuild}/patch/kernel/archive/sunxi-7.1/patches.armbian/drv-staging-media-sunxi-cedrus-add-H616-variant.patch";
      }
      {
        name = "cedrus-use-h616-variant";
        patch = ../../patches/cedrus-use-h616-variant.patch;
      }
    ]
    ++ uwe5622BluetoothPatches
    ++ kernelPatches;

  structuredExtraConfig =
    (with lib.kernel; {
      BT = module;
      BT_BNEP = module;
      BT_HCIUART = module;
      BT_HCIUART_H4 = yes;
      BT_HIDP = module;
      BT_RFCOMM = module;
      DRM_SUN4I = yes;
      DRM_SUN8I_DW_HDMI = yes;
      DRM_SUN8I_MIXER = yes;
      IP6_NF_MATCH_RPFILTER = module;
      IP_NF_MATCH_RPFILTER = module;
      NETFILTER_XT_MATCH_PKTTYPE = module;
      NF_TABLES = module;
      # Built in so the chip ID is read before sunxi_addr probes.
      NVMEM_SUNXI_SID = yes;
      NF_TABLES_INET = yes;
      NF_TABLES_IPV4 = yes;
      NF_TABLES_IPV6 = yes;
      NFT_COMPAT = module;
      NFT_CT = module;
      NFT_LOG = module;
      NFT_REJECT = module;
      NFT_REJECT_INET = module;
      NFT_REJECT_IPV4 = module;
      NFT_REJECT_IPV6 = module;
      SND_SUN4I_CODEC = module;
      SPARD_WLAN_SUPPORT = yes;
      SUN50I_H6_PRCM_PPU = yes;
      SUNXI_ADDR_MGT = module;
      TTY_OVERY_SDIO = module;
      UNISOC_WIFI_PS = yes;
      VIDEO_SUNXI = yes;
      VIDEO_SUNXI_CEDRUS = module;
      WLAN_UWE5622 = module;
    })
    // structuredExtraConfig;
}
