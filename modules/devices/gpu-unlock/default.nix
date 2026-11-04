# gpu-unlock-ada: FP/BF16 SM speed-select unlock for NVIDIA GA102/AD102
# (RTX 4090 10de:2684) — https://github.com/JustAResearcher/gpu-unlock-ada
#
# When enabled:
#   * builds the out-of-tree gpu_unlock kmod against the system kernel,
#   * generates the nine pinned 610.43.03 firmware assets from the NVIDIA
#     sources and drops them into the system + initrd firmware tree,
#   * loads gpu_unlock first in the initrd (before nvidia binds), passing
#     the targets through a kernel parameter.
#
# Upstream pins everything to NVIDIA driver/firmware 610.43.03: the unlock
# only works when the stock NVIDIA driver matches those assets. A mismatch
# (e.g. nvidiaPackages.latest != 610.43.03) is warned about below.
#
# Safety notes from upstream (README/QUICKSTART):
#   * keep a known-good bootloader entry; the card must cold-reboot after a
#     failed unlock attempt (power-cycle, not warm reboot),
#   * do not touch nvidia-smi/CUDA/NVML/nvidia-modprobe before the unlock has
#     been verified for the card on a bench run.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.gpu-unlock;
  kp = config.boot.kernelPackages;

  gpuUnlockKmod = pkgs.callPackage ./kmod.nix {
    kernel = kp.kernel;
    kernelModuleMakeFlags = kp.kernelModuleMakeFlags;
  };

  gpuUnlockFirmware = pkgs.callPackage ./firmware.nix { };

  nvPinnedVersion = "610.43.03";
in
{
  options.gpu-unlock = {
    enable = lib.mkEnableOption ''
      gpu-unlock-ada FP/BF16 unlock for NVIDIA GA102/AD102 GPUs
      (RTX 3090/4090 class). Loads the gpu_unlock kmod in the initrd
      before the NVIDIA driver binds and performs the PCIe FLR unlock.
    '';

    targets = lib.mkOption {
      type = lib.types.str;
      default = "all";
      example = "0000:01:00.0";
      description = ''
        Value for the gpu_unlock `targets` module parameter: "all" (only
        fully-supported IDs are touched) or a comma-separated list of exact
        PCI addresses. Experimental Ada IDs must be named by exact address.
      '';
    };

    extraModuleParams = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "ad103_experimental=1" ];
      description = ''
        Extra gpu_unlock module parameters appended to the kernel command
        line as gpu_unlock.<name>. Experimental Ada targets also require
        naming the card by exact PCI address in {option}`gpu-unlock.targets`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.versionAtLeast config.boot.kernelPackages.kernel.version "6.1";
        message = "gpu-unlock-ada requires a recent kernel (>= 6.1); found ${kp.kernel.version}.";
      }
    ];

    warnings = lib.optional (
      config.hardware.nvidia ? package
      && config.hardware.nvidia.package.version or null != nvPinnedVersion
    ) ''
      gpu-unlock.enable is on, but the NVIDIA driver is version
      ${config.hardware.nvidia.package.version or "unknown"} while
      gpu-unlock-ada pins its firmware assets to ${nvPinnedVersion}.
      The unlock only works against a matching stock NVIDIA driver — pin
      hardware.nvidia.package to ${nvPinnedVersion} (see upstream README)
      or disable gpu-unlock.
    '';

    # The generated blobs land under lib/firmware/gpu-unlock/${nvPinnedVersion}/
    # and match the module's MODULE_FIRMWARE() declarations, so
    # makeModulesClosure picks them up into the initrd automatically.
    hardware.firmware = [ gpuUnlockFirmware ];

    # gpu_unlock.ko becomes part of system.modulesTree, hence the initrd
    # modules closure.
    boot.extraModulePackages = [ gpuUnlockKmod ];

    # Load gpu_unlock before anything binds the GPU. Both the legacy and the
    # systemd stage-1 honour the order of boot.initrd.kernelModules.
    boot.initrd.kernelModules = lib.mkBefore [ "gpu_unlock" ];

    # targets is module_param(..., 0444): boot-time only, so put it on the
    # kernel command line (also visible to kexec/second-stage reloads).
    boot.kernelParams = [
      "gpu_unlock.targets=${cfg.targets}"
    ]
    ++ map (p: "gpu_unlock.${p}") cfg.extraModuleParams;
  };
}
