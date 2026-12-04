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
      # Optional overrideAttrs fn applied to pkgs-custom.thorium, on top of the
      # commandLineArgs override below — lets one host pin another version/src
      # without touching the shared package in nixpkgs-local. null = package default.
      # version alone is not enough: the deb URL is interpolated from version at
      # package-eval time, so src must be overridden together with it.
      package = mkOption {
        type = types.raw;
        default = null;
        example = literalExpression "old: { version = \"150.0.7871.47\"; src = pkgs.fetchurl { ... }; }";
        description = "overrideAttrs function applied to pkgs-custom.thorium, or null for the package default.";
      };
      # Per-host extra Chromium flags, appended after thorium-flags_dot_conf
      # (Chromium: later switch occurrence wins). For GPU/workaround flags
      # that are host-specific — e.g. the NVIDIA+Wayland ANGLE-GLES video
      # black-screen fix (--use-gl=egl, see alex313031/thorium#1271 and
      # brave-browser#57974) must not be pushed to the AMD host.
      extraFlags = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = literalExpression ''[ "--use-gl=egl" ]'';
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
        (let thorium-pkg = pkgs-custom.thorium.override { commandLineArgs = thorium-flags; };
         in if config.thorium.package == null
            then thorium-pkg
            else thorium-pkg.overrideAttrs config.thorium.package)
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
