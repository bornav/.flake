# Out-of-tree gpu_unlock kernel module from gpu-unlock-ada
# (https://github.com/JustAResearcher/gpu-unlock-ada), built against the
# system kernel. Loaded very early in the initrd, before the NVIDIA driver
# binds, it performs the PCIe FLR unlock on GA102/AD102 (RTX 4090) cards.
#
# Build idiom follows nixpkgs out-of-tree modules: kernel.moduleBuildDependencies
# + kernelModuleMakeFlags; install via kbuild's modules_install so the
# kmodigest certificate ships alongside the .ko for pkgs.aggregateModules.
{
  lib,
  stdenv,
  fetchFromGitHub,
  kernel,
  kernelModuleMakeFlags,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "gpu-unlock-ada";
  version = "1.1.1";
  src = fetchFromGitHub {
    owner = "JustAResearcher";
    repo = "gpu-unlock-ada";
    rev = "d28c485418c3d9d034cd4bac19200bc33dd3453b"; # v1.1.1
    sha256 = "sha256-+asA7z8uR3dwJROyK8xl2Xe2VvWmVv/vZ8nx/SjB4fk=";
  };

  sourceRoot = "${finalAttrs.src.name}/kernel/gpu_unlock";

  nativeBuildInputs = kernel.moduleBuildDependencies;

  dontConfigure = true;

  # kernel/gpu_unlock/Makefile is just `make -C $(KDIR) M=$(CURDIR) modules`;
  # point KDIR at the system kernel's build tree and let kbuild do the rest.
  # MODLIB redirects `modules_install` into the output; kbuild also installs
  # the kmodigest certificate (gpu_unlock.ko.cer) that pkgs.aggregateModules
  # concatenates into modules.cer, so plain `install` of the .ko is not enough.
  makeFlags = [
    "KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
  ]
  ++ kernelModuleMakeFlags;

  # The module Makefile has no modules_install rule, so drive kbuild
  # directly. INSTALL_MOD_PATH lands the module under
  # $out/lib/modules/<ver>/updates/ together with its kmodigest certificate
  # (gpu_unlock.ko.cer), which pkgs.aggregateModules concatenates into
  # modules.cer — a plain `install` of the .ko is not enough.
  # escapeShellArgs keeps kbuild's `cmd_sign=... $(space) $@` intact.
  installPhase = ''
    runHook preInstall
    make -C "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build" \
         M="$PWD" INSTALL_MOD_PATH="$out" \
         modules_install ${lib.escapeShellArgs kernelModuleMakeFlags}
    runHook postInstall
  '';

  passthru.modDirVersion = kernel.modDirVersion;

  meta = {
    description = "Unlock FP/BF16 SM speed-select on NVIDIA GA102/AD102 via early PCIe FLR";
    homepage = "https://github.com/JustAResearcher/gpu-unlock-ada";
    license = lib.licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
  };
})
