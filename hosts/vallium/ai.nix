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

  # nixpkgs.overlays = [
  #   inputs.llm-agents.overlays.shared-nixpkgs
  #   # The penguin-burner module (imported in ./default.nix) composes the whole
  #   # nixpkgs-local package set as an overlay, which shadows bare pkgs.llama-swap
  #   # with nixpkgs-local's pinned v249. v249 predates llama-swap v252, the
  #   # release that mirrors context_window on /v1/models -- the only field
  #   # Bifrost reads from the model listing -- so re-point llama-swap at
  #   # nixpkgs-unstable (v280). ./ai.nix is imported after
  #   # nixosModules.penguin-burner, so this entry lands later in the merged
  #   # nixpkgs.overlays list and wins for this one name; every other
  #   # nixpkgs-local package keeps shadowing (unchanged behaviour).
  #   (final: prev: {
  #     llama-swap = pkgs-unstable.llama-swap;
  #   })
  # ];

  environment.systemPackages = [
    pkgs-master.llama-cpp-cuda
    pkgs-stable.aichat
    pkgs.nodejs # for npm and so on

    # pkgs-unstable.opencode
    pkgs.pi-coding-agent

    pkgs.libcap_ng #this here to fix openshell vm driver

    # pkgs.vllm

    # pkgs.llm-agents.pi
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
    # pkgs-custom.maya  # BROKEN - do not use. The llama-swap maya entry runs the
    # docker image project-maya:1.2.36-cuda13's own /opt/maya/build/maya instead
    # (see llama-maya/llamaswap-maya-qwen.sh); nothing on the host needs the pkg.
  ];

  # PenguinBurner's root hardware daemon, declaratively (from nixpkgs-local /
  # pkgs-custom). The app's own pkexec "install service" flow can never
  # succeed on NixOS — it writes a unit into read-only /etc/systemd/system —
  # so the service must come from the module. The daemon accepts root plus
  # exactly one desktop uid; allowedUser is resolved to the uid at service
  # start, which is what makes it work with NixOS dynamic uids.
  services.penguin-burner = {
    enable = true;
    package = pkgs-custom.penguin-burner;
    allowedUser = host.vars.user;
  };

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
    # systemd gives this unit a minimal PATH. The maya entry's cmd is an
    # external script that execs docker + awk + coreutils, and its `#!/usr/bin/
    # env sh` shebang needs a shell on PATH before the script even starts, so
    # the unit PATH must carry them (llama-swap execs the script, which
    # inherits this environment). `path` is a service-level option, NOT
    # serviceConfig: inside serviceConfig it lands in the unit as a lowercase
    # `path=` key, systemd logs "Unknown key 'path' in section [Service]" and
    # drops it -> "env: 'sh': No such file or directory" on model load
    # (seen 2026-12-23; same fix and reason as zbook's gufo entry).
    # The script talks to dockerd over /run/docker.sock - user is in the docker
    # group (default.nix extraGroups), the socket is group-rw.
    path = [pkgs.bash pkgs.coreutils pkgs.docker pkgs.findutils pkgs.gawk pkgs.gnugrep pkgs.gnused];
    serviceConfig = {
      Type = "simple";
      User = "${host.vars.user}";
      Group = "users";
      # WorkingDirectory = "/home/user/workspace/llama-swap";
      ExecStart = "${pkgs-unstable.llama-swap}/bin/llama-swap -config /home/${host.vars.user}/.config/llama-swap/config.yaml --listen 0.0.0.0:10001 -watch-config";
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
    overwriteBackup = true;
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
}
