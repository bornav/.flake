# KDE's built-in RDP server (krdp / krdpserver), configured declaratively.
#
# Facts encoded here, verified against the krdp-6.8.4 build in this profile:
#
#  * Auth: with SystemUserEnabled=true krdpserver calls pam_start("login", ...)
#    — the *login* PAM service, which already exists on both hosts — and only
#    ever runs pam_authenticate + pam_acct_mgmt. pam_unix's auth and account
#    phases fall back to the setuid unix_chkpwd helper, so this works from an
#    unprivileged systemd --user service; no security.pam.services entry is
#    needed. The alternative Users=+KWallet path is useless here because
#    plasma.nix deliberately excludes kwallet.
#  * Certificates: despite the kcfg default "AutogenerateCertificates=true",
#    6.8.4 does NOT autogenerate; Server::start() exits if cert or key is
#    missing, and both hosts had stale 2024 self-signed certs. The ExecStart
#    wrapper below (re)generates a 10-year self-signed pair when missing or
#    about to expire.
#  * Upstream ships a systemd *user* unit (app-org.kde.krdpserver.service)
#    but presets it disabled and it carries no flags. We shadow the exact
#    same unit name from home-manager (~/.config shadows /etc), so Plasma's
#    status-notifier "stop server" button — which stops that exact unit —
#    keeps working, and we can add the flags we need.
#  * --plasma switches the capture backend from the XDG desktop portal to
#    kwin's zkde_screencast_unstable_v1: no portal permission dialogs
#    (nothing to click on a headless box) and it is the backend that can
#    create virtual outputs.
#  * --virtual-monitor WxH@S forces a virtual output regardless of operation
#    mode; with the default SharedAccess mode nothing else is touched (no
#    greeter switch, physical monitors untouched). That is what the headless
#    vallium needs; zbook with real screens streams its existing outputs.
{
  config,
  host,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.plasma.rdp;
  inherit (pkgs) kdePackages;
  user = host.vars.user;

  krdpStart = pkgs.writeShellScript "krdpserver-start" ''
    set -u
    PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.openssl pkgs.findutils ]}:$PATH"

    # krdp 6.8.4 refuses to start without a valid cert/key pair.
    certDir="$HOME/.local/share/krdpserver"
    crt="$certDir/krdp.crt"
    key="$certDir/krdp.key"
    mkdir -p "$certDir"
    if [ ! -f "$crt" ] || [ ! -f "$key" ] || \
       ! openssl x509 -checkend 86400 -noout -in "$crt" >/dev/null 2>&1; then
      umask 077
      openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
        -keyout "$key" -out "$crt" -subj "/CN=${host.hostName}" 2>/dev/null
    fi

    # The user manager learns WAYLAND_DISPLAY only once startplasma imports
    # it; if this unit wins the race at login, fall back to the socket that
    # kwin actually created (wayland-1 in practice, but don't hardcode).
    if [ -z "''${WAYLAND_DISPLAY:-}" ]; then
      runtimeDir="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
      for _ in $(seq 1 60); do
        sock=$(ls "$runtimeDir"/wayland-* 2>/dev/null | head -n1)
        if [ -n "$sock" ]; then
          export WAYLAND_DISPLAY="$(basename "$sock")"
          break
        fi
        sleep 1
      done
    fi

    exec ${kdePackages.krdp}/bin/krdpserver --plasma ${lib.optionalString (cfg.virtualMonitor != "") "--virtual-monitor ${cfg.virtualMonitor}"} ${cfg.extraFlags}
  '';
in
{
  options = {
    plasma.rdp = {
      enable = lib.mkEnableOption "KDE built-in RDP server (krdpserver)";

      listenPort = lib.mkOption {
        type = lib.types.port;
        default = 3389;
        description = "TCP port krdpserver listens on.";
      };

      virtualMonitor = lib.mkOption {
        type = lib.types.str;
        default = "";
        example = "1920x1080@1";
        description = ''
          If non-empty, pass --virtual-monitor WIDTHxHEIGHT@SCALE so clients
          always get a fresh virtual output. Required on headless hosts.
        '';
      };

      extraFlags = lib.mkOption {
        type = lib.types.str;
        default = "";
        example = "--quality 80";
        description = "Extra command-line flags appended to the krdpserver invocation.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # Inert while the firewall is disabled on these hosts; correct if it ever
    # gets enabled.
    networking.firewall.allowedTCPPorts = [ cfg.listenPort ];

    # CLI RDP client (wlfreerdp/xfreerdp) for connecting and testing; the GUI
    # path is Remmina/krdc if wanted, but freerdp is the scriptable one.
    environment.systemPackages = [ pkgs.freerdp ];

    home-manager.users.${user} = {
      # System Settings > Remote Desktop (kcm_krdpserver) writes this file at
      # runtime, so it must be a real mutable file, not a read-only symlink
      # (uses the repo-wide `mutable`/`force` pattern from
      # modules/home-manager/mutability.nix). Activation re-asserts the
      # declarative values on every switch.
      home.file.".config/krdpserverrc" = {
        text = ''
          [General]
          Autostart=true
          ListenPort=${toString cfg.listenPort}
          SystemUserEnabled=true
          ExclusiveMode=false
          Certificate=/home/${user}/.local/share/krdpserver/krdp.crt
          CertificateKey=/home/${user}/.local/share/krdpserver/krdp.key
        '';
        force = true;
        mutable = true;
      };

      # Home Manager's systemd module is section-based (Unit/Service/Install),
      # matching the unit-file INI directly. WantedBy makes HM run
      # `systemctl --user enable`; the X- trigger restarts it on changes.
      systemd.user.services."app-org.kde.krdpserver" = {
        Unit = {
          Description = "KRDP Server (declarative)";
          After = [
            "plasma-core.target"
            "plasma-xdg-desktop-portal-kde.service"
          ];
          "X-Restart-Triggers" = [ krdpStart ];
        };
        Service = {
          Type = "exec";
          ExecStart = krdpStart;
          Restart = "on-abnormal";
          RestartSec = "3";
        };
        Install = {
          WantedBy = [ "plasma-workspace.target" ];
        };
      };
    };
  };
}
