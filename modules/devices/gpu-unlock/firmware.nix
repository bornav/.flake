# Firmware assets for gpu-unlock-ada (https://github.com/JustAResearcher/gpu-unlock-ada)
#
# Generates the nine firmware blobs the out-of-tree gpu_unlock kmod requests
# from /lib/firmware/gpu-unlock/610.43.03/ using the upstream python
# generators, driven by the two pinned NVIDIA inputs from
# firmware/artifacts-610.43.03.json:
#   * NVIDIA-kernel-module-source-610.43.03.tar.xz  (boot assets, GA102 + AD102)
#   * nvidia-utils-610.43.03 Arch package           (exact gsp_ga10x.bin + v67 payloads)
#
# The generator scripts verify every input and output against pinned SHA-256s,
# so fetchurl hashes + the scripts' own checks guarantee the exact artifacts.
{
  lib,
  stdenv,
  fetchurl,
  fetchFromGitHub,
  python3,
  zstd,
}:
let
  nvVersion = "610.43.03";
  src = fetchFromGitHub {
    owner = "JustAResearcher";
    repo = "gpu-unlock-ada";
    rev = "d28c485418c3d9d034cd4bac19200bc33dd3453b"; # v1.1.1
    sha256 = "sha256-+asA7z8uR3dwJROyK8xl2Xe2VvWmVv/vZ8nx/SjB4fk=";
  };
  nvKernelSource = fetchurl {
    urls = [
      "https://download.nvidia.com/XFree86/NVIDIA-kernel-module-source/NVIDIA-kernel-module-source-${nvVersion}.tar.xz"
    ];
    sha256 = "sha256-fhGJI8eiPtw2EU1jJzpG4+BOmvmGlaQiA+esLf6fwdw=";
  };
  nvidiaUtils = fetchurl {
    urls = [
      "https://archive.cachyos.org/archive/cachyos-v3/nvidia-utils-${nvVersion}-1-x86_64_v3.pkg.tar.zst"
    ];
    sha256 = "sha256-4X58ku7/oXiw/h9A6xekcJX4/Dzkp3vxFc9b1aTfhuk=";
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "gpu-unlock-firmware";
  version = nvVersion;
  inherit src;
  sourceRoot = "${finalAttrs.src.name}/firmware";

  nativeBuildInputs = [
    python3
    zstd
  ];

  dontConfigure = true;

  # Mirrors the upstream top-level Makefile's `firmware:` target.
  buildPhase = ''
    runHook preBuild

    mkdir -p assets.src
    tar -xf ${nvKernelSource} -C assets.src

    python3 generate_v67.py ${nvidiaUtils} assets
    python3 extract_boot_assets.py assets.src/NVIDIA-kernel-module-source-${nvVersion} assets
    python3 extract_boot_assets.py assets.src/NVIDIA-kernel-module-source-${nvVersion} assets --chip ad102

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    dest=$out/lib/firmware/gpu-unlock/${nvVersion}
    mkdir -p $dest
    # booter_load_{ga102,ad102}.bin, gsp_ga10x.bin, gsp_boot_{ga102,ad102}.bin,
    # gsp_boot_desc_{ga102,ad102}.bin, v67-ga102-*.bin, v67-ad102-*-four-plm.bin
    cp assets/*.bin $dest/
    # Fail hard if any of the nine blobs the module requests is missing.
    for f in \
      booter_load_ga102.bin booter_load_ad102.bin \
      gsp_ga10x.bin \
      gsp_boot_ga102.bin gsp_boot_ad102.bin \
      gsp_boot_desc_ga102.bin gsp_boot_desc_ad102.bin \
      v67-ga102-${nvVersion}.bin \
      v67-ad102-${nvVersion}-four-plm.bin; do
      test -f "$dest/$f" || { echo "missing firmware: $f"; exit 1; }
    done

    install -Dm644 assets/NVIDIA-LICENSE $out/share/licenses/${finalAttrs.pname}/NVIDIA-LICENSE
    install -Dm644 NOTICE.md $out/share/licenses/${finalAttrs.pname}/NOTICE.md

    runHook postInstall
  '';

  meta = {
    description = "Generated GPU unlock firmware for GA102/AD102 (RTX 4090), NVIDIA 610.43.03";
    homepage = "https://github.com/JustAResearcher/gpu-unlock-ada";
    license = lib.licenses.unfreeRedistributableFirmware;
    platforms = [ "x86_64-linux" ];
  };
})
