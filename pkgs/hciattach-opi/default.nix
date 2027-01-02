{
  armbianBuild,
  autoPatchelfHook,
  lib,
  stdenv,
}:

# Orange Pi's prebuilt hciattach with the Spreadtrum "sprd" protocol, as shipped by Armbian.
stdenv.mkDerivation {
  pname = "hciattach-opi";
  version = "0-unstable-armbian";

  src = "${armbianBuild}/packages/blobs/bt/hciattach/hciattach_opi_arm64";
  dontUnpack = true;

  nativeBuildInputs = [ autoPatchelfHook ];

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/hciattach_opi
    runHook postInstall
  '';

  meta = {
    description = "Orange Pi hciattach for the UWE5622 Bluetooth controller";
    mainProgram = "hciattach_opi";
    platforms = [ "aarch64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
