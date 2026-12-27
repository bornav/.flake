{lib, pkgs, ...}: {
  # gnome.enable = lib.mkDefault true;
  plasma.enable = lib.mkDefault true;
  # KDE built-in RDP server. Vallium runs headless (all DRM outputs
  # disconnected), so force a virtual output for connecting clients.
  plasma.rdp = {
    enable = true;
    virtualMonitor = "1920x1080@1";
  };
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
  # NVIDIA + Wayland + Chromium >=151: 10-bit video (HEVC Main 10, and AV1/VP9
  # 10-bit) renders black with audio intact; 8-bit is fine. Root cause is
  # upstream, not ANGLE and not VA-API: regression commit bb1213dee (landed
  # 151.0.7896.0) makes VideoFrameOutputFormat() pick XB30 for 10-bit, i.e.
  # CPU-written LINEAR dma-bufs, but NVIDIA reports (ABGR2101010, LINEAR) as
  # external_only, so sampling them as GL_TEXTURE_2D yields black.
  # Fixed upstream by CL 8791401 (merged 2026-11-23), which falls back to YV12
  # when the driver reports ABGR2101010+LINEAR dma-bufs as external-only.
  # Verified by grep across branch-heads: absent in 8133/8160, present in 8186
  # => first ships in Chromium 160.0.8186.x, no backport to 151-159.
  # Reports: 551668260, 565711355; also brave-browser#57885/#58186/#58213,
  # Alex313031/thorium#1271.
  # Until Thorium ships 160: keep the newest release and disable the
  # GPU-memory-buffer path for video frames only, so 10-bit frames are copied
  # through shared memory instead of being imported as dma-bufs. Keeps GPU compositing, so
  # scrolling stays smooth (unlike --use-gl=egl / --use-angle=vulkan, which do
  # fix video but add lag/jank, and unlike --disable-gpu-compositing).
  # Re-test on each Thorium bump and remove once it is based on Chromium 160
  # with branch >= 8186 (M158 and M159 both still carry the bug).
  thorium.extraFlags = [ "--disable-gpu-memory-buffer-video-frames" ];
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
