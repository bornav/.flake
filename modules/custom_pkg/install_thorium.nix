{ config, vars, lib, pkgs-custom, ... }:
with lib;
let
    # Flags for all hosts. If one flag is invalid Chromium drops ALL features,
    # so verify each one actually takes effect (e.g. middle-click autoscroll).
    # Valid flag list: https://github.com/Alex313031/thorium/blob/9bdeac89dd5cebe7120c063942ce0842dea40dec/infra/CMDLINE_FLAGS_LIST.md#L1054
    # (--ozone-platform=wayland is deliberately not used; hint=auto covers it)
    thorium-flags_dot_conf = ''--enable-blink-features=MiddleClickAutoscroll --enable-features=VaapiOnNvidiaGPUs --gtk-version=4 --custom-ntp=https://dashboard.icylair.com --enable-features=UseOzonePlatform --ozone-platform-hint=auto'';
in
{
  options = {
    thorium = {
      enable = mkOption {
        type = types.bool;
        default = false;
      };
      # Per-host extra Chromium flags, appended after thorium-flags_dot_conf
      # (Chromium: later switch occurrence wins, and these land last in the
      # wrapper). For GPU/workaround flags that are host-specific — e.g. the
      # NVIDIA+Wayland 10-bit video black-screen workaround
      # (--disable-gpu-memory-buffer-video-frames, see chromium-review 8791401
      # and brave-browser#57885) must not be pushed to the AMD host.
      extraFlags = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = literalExpression ''[ "--disable-gpu-memory-buffer-video-frames" ]'';
        description = "Additional Chromium command-line flags appended after thorium-flags_dot_conf.";
      };
    };
  };
  config = mkIf (config.thorium.enable) {
    environment.systemPackages = let
        # The package lives in the nixpkgs-local repo (pkgs/t/thorium/package.nix),
        # consumed via the pkgs-custom specialArg (import inputs.nixpkgs-local).
        thorium-flags = thorium-flags_dot_conf
          + optionalString (config.thorium.extraFlags != [ ])
              (" " + strings.concatStringsSep " " config.thorium.extraFlags);
    in [
        (pkgs-custom.thorium.override { commandLineArgs = thorium-flags; })
    ];
    home-manager.users.${vars.user} = {
        xdg.mimeApps.defaultApplications."text/html" = "thorium-browser.desktop";
        xdg.mimeApps.defaultApplications = {
            "text/xml" = [ "thorium-browser.desktop" ];
            "x-scheme-handler/http" = [ "thorium-browser.desktop" ];
            "x-scheme-handler/https" = [ "thorium-browser.desktop" ];
        };
    };
  };
}
