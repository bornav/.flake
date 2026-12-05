{
  config,
  lib,
  pkgs,
  inputs,
  pkgs-unstable-small,
  ...
}: {
  imports = [
    inputs.nixos-hardware.nixosModules.common-gpu-nvidia-nonprime
  ];
  #nvidia
  boot = {
    initrd.kernelModules = [
      "nvidia"
      "nvidia_modeset"
      "nvidia_uvm"
      "nvidia_drm"
    ];
    blacklistedKernelModules = [
      "nouveau"
    ];
  };
  nixpkgs.config.allowUnfree = !config.hardware.nvidia.gsp.enable;
  nixpkgs.config.nvidia.acceptLicense = !config.hardware.nvidia.gsp.enable;

  hardware = {
    nvidia = {
      # modesetting.enable = true;
      open = true;
      # gsp.enable = config.hardware.nvidia.open; #default is config.hardware.nvidia.open == true || lib.versionAtLeast config.hardware.nvidia.package.version "555"
      nvidiaSettings = false;
      branch = "bleeding_edge"; #production stable latest bleeding_edge vulkan_beta new_feature

      # package = config.boot.kernelPackages.nvidiaPackages.beta;
      # package = config.boot.kernelPackages.nvidiaPackages.latest;
      package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
        version = "621.73.03";
        url = "https://developer.nvidia.com/downloads/assets/gameworks/downloads/secure/Vulkan_Beta_Drivers/NVIDIA-Linux-x86_64-621.73.03.run"; # this one probably not needed
        sha256_64bit = "sha256-6BMOyidgtlMPh8lIjHpR2RcEmDPtK8eeHEe6pcsgkC8";
        openSha256 = "sha256-xt20WoLREf8NGoK9uIcHsMrHvoTInQWqE+Dn3X0U+d0="; #lib.fakeHash;
        usePersistenced = false;
        useSettings = false;
      };
      # forceFullCompositionPipeline = true;
      powerManagement.enable = true; #!config.hardware.nvidia.open;
      # powerManagement.finegrained = false;
      #
      moduleParams = {
        nvidia = {
          NVreg_RegistryDwords = lib.concatStringsSep ";" [
            # reduces the time spent in the interrupt top half for low-latency display interrupts
            # by deferring work.
            "RmEnableAggressiveVblank=1"
          ];
        };
        # by default, when VRR is active, memclk will be maxed out. This isn't great for
        # power consumption on idle. disable that behaviour and let memclk downclock.
        nvidia-modeset.disable_vrr_memclk_switch = 1;
      };
    };
    graphics = {
      enable = true;
      enable32Bit = true;
    };
  };
  environment = {
    sessionVariables = {
      VK_ICD_FILENAMES = "/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json"; # if this missing getting warning terminator_CreateInstance in `vulkaninfo --summary`

      # fix hw acceleration and native wayland on losslesscut
      __EGL_VENDOR_LIBRARY_FILENAMES = "/run/opengl-driver/share/glvnd/egl_vendor.d/10_nvidia.json";
      __EGL_VENDOR_LIBRARY_CONFIG_DIRS = "/run/opengl-driver/share/glvnd/egl_vendor.d";
      # fix hw acceleration in bwrap (osu!lazer, wrapped appimages)
      __EGL_EXTERNAL_PLATFORM_CONFIG_DIRS = "/run/current-system/etc/egl/egl_external_platform.d";

      # DXVK_NVAPI_D3D12_NV_SHADER_EXTN = 1;
      # also enable descriptor heap
      # VKD3D_CONFIG = "descriptor_heap";
      # DXVK_CONFIG = "dxvk.enableDescriptorHeap = True;";

      # increase max size to xGB
      __GL_SHADER_DISK_CACHE_SIZE = 12 * 1024 * 1024 * 1024;

      # avoid creation of $HOME/.nv dir
      CUDA_CACHE_PATH = "$XDG_CACHE_HOME/nv";
      # stop forcing high GPU clocks when CUDA is in use
      CUDA_DISABLE_PERF_BOOST = 1;
    };
  };
  ##### blacklist igpu
  # boot.kernelParams = [ "module_blacklist=amdgpu" ];
  # services.udev.extraRules = ''
  #   ACTION=="add", KERNEL=="0000:00:03.0", SUBSYSTEM=="pci", RUN+="/bin/sh -c 'echo 1 > /sys/bus/pci/devices/0000:6c:00.0/remove'"
  # '';
  #####
  #

  # # Set power limit
  # systemd.services.nvidia-gpu-powerlimit = {
  #   description = "Set NVIDIA GPU power limit";
  #   wantedBy = [ "multi-user.target" ];
  #   after = [
  #     # "nvidia-persistenced.service"
  #     "systemd-udev-settle.service"
  #   ];
  #   # requires = [ "nvidia-persistenced.service" ];
  #   serviceConfig = {
  #     Type = "oneshot";
  #     RemainAfterExit = true;
  #     ExecStart = [
  #       "${config.hardware.nvidia.package.bin}/bin/nvidia-smi -pl 350" # number indicates watts, there is diff min,max per gpu
  #     ];
  #   };
  # };
  #
  environment.systemPackages = [
    pkgs.nvtop
    # pkgs.egl-wayland # TODO look into removing
  ];
}
