{
  config,
  lib,
  system,
  inputs,
  host,
  pkgs,
  pkgs-unstable,
  pkgs-stable,
  pkgs-master,
  pkgs-custom,
  ...
}:
let
# dsh needs a Node build without zerocallusedregs hardening
  # (see nixpkgs#565667). Scoped to dsh only, so nothing else rebuilds.
  # dsh = pkgs.llm-agents.dsh.override {
  #   nodejs = pkgs.nodejs-slim.overrideAttrs {
  #     hardeningDisable = ["zerocallusedregs"];
  #   };
  # };
in
# TODO remove system, only when from all modules it is removed
{

  nixpkgs.overlays = [
    inputs.llm-agents.overlays.shared-nixpkgs
  ];

  environment.systemPackages = [
    pkgs-master.llama-cpp-cuda
    pkgs-stable.aichat
    pkgs.nodejs # for npm and so on

    # pkgs-unstable.opencode
    pkgs.pi-coding-agent

    pkgs.libcap_ng #this here to fix openshell vm driver

    # pkgs.vllm

    pkgs.llm-agents.pi
    # pkgs.llm-agents.dsh
    # dsh # revert back once this is closed https://github.com/numtide/llm-agents.nix/issues/9994
    pkgs-custom.dsh
    # pkgs.llm-agents.opencode # defined in programs.opencode
    # pkgs.llm-agents.opencode2
    # pkgs.llm-agents.qwen-code

    pkgs-custom.penguin-burner
    pkgs-custom.ninfer-4090
    pkgs-custom.basalt-rtx40 # CUDA 13 / sm_89 LLM engine from nixpkgs-local (pkgs/b/basalt-rtx40/package.nix)
    pkgs-custom.unbiased-strata
    # pkgs-custom.adamant
    pkgs-custom.rustingstrata
    pkgs-custom.maya
  ];
  programs.nix-ld = {
    #this here to fix openshell vm driver
    enable = true;
    libraries = with pkgs; [
      libcap_ng
    ];
  };
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [11434 10002 10001 10000 9999];
    allowedUDPPorts = [11434 10002 10001 10000 9999];
  };

  # systemd.user.services.
  systemd.services.llama-swap = {
    description = "Llama Swap - OpenAI Compatible Proxy";
    after = ["network.target"];
    wantedBy = ["multi-user.target"];
    enable = true;
    serviceConfig = {
      Type = "simple";
      User = "${host.vars.user}";
      Group = "users";
      # WorkingDirectory = "/home/user/workspace/llama-swap";
      ExecStart = "${pkgs.llama-swap}/bin/llama-swap -config /home/${host.vars.user}/.config/llama-swap/config.yaml --listen 0.0.0.0:10001 -watch-config";
      Restart = "always";
      RestartSec = "5";
      # The security.pam.loginLimits entry below gives interactive sessions
      # memlock=unlimited, but systemd units never go through PAM: without this
      # this unit runs with the 8 MiB default, which is what basalt (Adamant)
      # needs to page-lock the ~29 GiB of experts it keeps in RAM, and what CUDA
      # pinned transfers want.
      LimitMEMLOCK = "infinity";
      StandardOutput = "journal";
      StandardError = "journal";
    };
    # StartLimit directives belong in [Unit], not [Service]
    unitConfig = {
      StartLimitBurst = "3";
      StartLimitIntervalSec = "30"; # systemd uses IntervalSec, not Interval
    };
  };

  home-manager = {
    backupFileExtension = "backup";
    extraSpecialArgs = {inherit inputs pkgs-master;};
    users.${host.vars.user} = lib.mkMerge [
      (import ./ai-home.nix)
    ];
  };

  # this sets ulimit -l to unlimited from current 8192
  security.pam.loginLimits = [
    { domain = "*"; type = "soft"; item = "memlock"; value = "unlimited"; }
    { domain = "*"; type = "hard"; item = "memlock"; value = "unlimited"; }
  ];

  # dsh deepseek harness
  # systemd.user.services.
  systemd.services.dsh = {
    description = "Deepseek harness (dsh web profile)";
    after = ["network.target"];
    wantedBy = ["multi-user.target"];
    enable = true;
    serviceConfig = {
      Type = "simple";
      User = "${host.vars.user}";
      Group = "users";
      ExecStart = "${pkgs-custom.dsh}/bin/dsh --profile web --port 9999 --no-auth --host 0.0.0.0";
      Restart = "always";
      RestartSec = "5";
      # systemd does not expand $PATH inside Environment=, so the extension
      # is spelled out in full: the stock systemd default PATH first, then
      # the NixOS system profile appended at the end. This lets dsh (and the
      # agent processes it spawns) resolve the usual system tools (git, rg,
      # node, nvidia-smi, ...) from /run/current-system/sw/bin without
      # shadowing anything earlier in the lookup order.
      Environment = [
        "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/run/current-system/sw/bin"
      ];
      # Termination policy: do not block shutdown — give dsh 10s to exit on
      # SIGTERM, then SIGKILL the whole cgroup (dsh spawns child agent procs).
      TimeoutStopSec = "10";
      KillMode = "control-group";
      SendSIGKILL = true;
      StandardOutput = "journal";
      StandardError = "journal";
    };
    # StartLimit directives belong in [Unit], not [Service]
    unitConfig = {
      StartLimitBurst = "3";
      StartLimitIntervalSec = "30"; # systemd uses IntervalSec, not Interval
    };
  };

  # systemd.services.openshell-gateway = {
  #   description = "OpenShell gateway (local, VM driver)";
  #   documentation = [ "https://docs.nvidia.com/openshell/" ];
  #   wantedBy = [ "default.target" ];
  #   after = [ "network-online.target" ];
  #   wants = [ "network-online.target" ];
  #   serviceConfig = {
  #     Type = "simple";
  #     User = "user"; # Change to your username if running as user
  #     Group = "users";
  #     # Environment variables
  #     Environment = [ "OPENSHELL_LOG_LEVEL=info" ];
  #     # ExecStart: Replace /var/lib/openshell with the actual home dir if different
  #     # Note: You need to ensure 'openshell-gateway' is in pkgs or defined elsewhere
  #     ExecStart = ''
  #       /home/user/.local/bin/openshell-gateway \
  #         --bind-address 127.0.0.1 \
  #         --port 8085 \
  #         --disable-tls \
  #         --db-url sqlite:///home/user/.local/share/openshell/db.sqlite \
  #         --drivers vm \
  #         --driver-dir /home/user/.local/libexec/openshell \
  #         --vm-driver-state-dir /home/user/.local/share/openshell/vm \
  #         --grpc-endpoint http://host.containers.internal:8085
  #     '';
  #     Restart = "on-failure";
  #     RestartSec = 3;
  #     # Sandboxing options (mapped from original)
  #     NoNewPrivileges = true;
  #     ProtectSystem = "strict";
  #     ReadWritePaths = [
  #       "/home/user/.local/share/openshell"
  #       "/tmp" # %t is typically /tmp or a private tmpfs in systemd, but NixOS handles PrivateTmp below
  #     ];
  #     ProtectHome = "read-only";
  #     PrivateTmp = true;
  #     # # Additional NixOS-specific hardening (optional but recommended)
  #     # ProtectKernelTunables = true;
  #     # ProtectControlGroups = true;
  #     # RestrictSUIDSGID = true;
  #     # SystemCallFilter = [ "@system-service" ];
  #   };
  # };
}
