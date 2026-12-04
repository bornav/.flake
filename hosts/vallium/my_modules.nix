{lib, pkgs, ...}: {
  # gnome.enable = lib.mkDefault true;
  plasma.enable = lib.mkDefault true;
  # hyprland.enable = lib.mkForce false;
  virtualization.enable = true;
  virtualization.qemu = true;
  # virtualization.waydroid = true;
  devops.enable = true;
  steam.enable = true;
  emulation.switch = false;
  games.applications.enable = true;
  rar.enable = true;
  thorium.enable = true;
  # NVIDIA + Wayland + Chromium >=151: HEVC/AV1 frames (software-decoded,
  # since Chromium skips nvidia-drm for VA-API) composite to a black picture
  # with audio still playing. Upstream ANGLE-GLES regression, repros on stock
  # Chrome too — see brave-browser#57974 and Alex313031/thorium#1271.
  # Workarounds tested on M158: --use-gl=egl and --use-angle=vulkan do restore
  # video but make scrolling laggy / drop frames (same complaint upstream),
  # --disable-gpu-compositing fixes video but costs compositor GPU work too.
  # So: pinned to the last release before the regression, and re-test on each
  # Thorium bump whether upstream has fixed the render path.
  thorium.package = old: {
    version = "150.0.7871.47";
    src = pkgs.fetchurl {
      url = "https://github.com/gz83/thorium/releases/download/M150.0.7871.47/thorium-browser_150.0.7871.47_AVX2.deb";
      hash = "sha256-Hbm11HUcTCGEY13o++HJo8aQ8u9kwYMs+SKX8ChSH/M=";
    };
  };
  # Alternative worth revisiting if the pin ever becomes untenable:
  #   thorium.extraFlags = [ "--use-angle=vulkan" ];
  wg-home.enable = false;
  ai.enable = true;
  docker.enable = true;
  podman.enable = true;
  builder.builder1.remote = false;
  ide.vscode = true;
  ide.zed.enable = true;
  ide.zed.language.nix = true;
  ide.zed.language.go = true;
  ide.zed.language.rust = true;
  ide.zed.language.python = true;
  ide.zed.language.nodejs = true;
  ide.zed.language.yaml = true;
  ide.zed.language.docker = true;
  ide.zed.language.java = true;
  flatpak.enable = true;

  device.woothing = true;
  device.finalmouse = true;
  device.orbital-pathfinder = true;
  device.akko = true;
  device.platformio = false;
  device.steam = true;
  device.cannonmg-4200 = true;

  storagefs.share.vega_nfs = true;

  # GPU FP/BF16 unlock for the RTX 4090 (gpu-unlock-ada, GA102/AD102).
  # Flip to false to disable completely (no kmod, no firmware, no kernel params).
  # Upstream pins everything to NVIDIA 610.43.03 — see
  # modules/devices/gpu-unlock/default.nix for the driver-version warning.
  gpu-unlock = {
    enable = false;
    # "all" touches only fully-supported IDs; an exact PCI address is also
    # possible, e.g. targets = "0000:01:00.0";
    targets = "all";
  };
}
