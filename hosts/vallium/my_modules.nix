{lib, ...}: {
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
