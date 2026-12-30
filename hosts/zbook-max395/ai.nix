{
  config,
  lib,
  system,
  inputs,
  host,
  pkgs,
  pkgs-unstable,
  pkgs-master,
  pkgs-custom,
  pkgs-unstable-small,
  ...
}:
# TODO remove system, only when from all modules it is removed
{
  boot.kernelParams = [
    "ttm.pages_limit=${toString (55*1024*1024*1024/(1024*4))}" #(GB×1024×1024×1024)/(4×1024)
  ];

  services.ollama = {
    enable = false;
    package = pkgs-master.ollama-vulkan;
    # acceleration = "rocm";
    openFirewall = true;
    # rocmOverrideGfx = "11.0.0";
  };
  environment.systemPackages = [
    pkgs.radeontop
    pkgs.amd-debug-tools
    pkgs.nvtopPackages.amd
    # pkgs.llama-cpp-vulkan
    pkgs-unstable-small.llama-cpp-rocm
    # pkgs.opencode

    # pkgs.openshell
    # pkgs.pi-coding-agent
    pkgs.sqlite
    pkgs.libkrun
    pkgs.libcap
    # --network pasta in llamaswap-gufo-qwen4.sh: podman's netavark looks up
    # the `pasta` binary on PATH and NixOS' podman wrapper does not ship it.
    pkgs.passt

    # pkgs-custom.strix-llama-cpp
  ];

  # systemd.user.services.
  # The Qwen4-35B-A3B llama-swap entry runs rootless podman from inside the
  # llama-swap service, which needs three things a plain system service lacks:
  # 1. XDG_RUNTIME_DIR (podman refuses without it). %U = the User='s uid,
  #    expanded by systemd, so no hardcoded 1000/1001.
  # 2. /run/user/<uid> to exist without a graphical login -> linger = true.
  # 3. /dev/kfd + /dev/dri access without a logind seat ACL -> render/video
  #    groups (appended to default.nix's extraGroups; NixOS concatenates them).
  users.users.${host.vars.user} = {
    linger = true;
    extraGroups = ["render" "video"];
  };

  systemd.services.llama-swap = {
    description = "Llama Swap - OpenAI Compatible Proxy";
    after = ["network.target"];
    wantedBy = ["multi-user.target"];
    enable = true;
    # systemd gives this unit a minimal PATH. The gufo entry's cmd is an
    # external script that execs podman + awk + pasta, and its `#!/usr/bin/env
    # sh` shebang needs a shell on PATH before the script even starts, so the
    # unit PATH must carry them (llama-swap execs the script, which inherits
    # this environment). `path` is a service-level option, not serviceConfig.
    path = [
      pkgs.bash          # /usr/bin/env sh -> bin/sh
      pkgs.gawk          # awk
      pkgs.podman        # podman
      pkgs.passt         # pasta (--network pasta)
      pkgs.coreutils     # date, dirname, readlink, ...
      pkgs.findutils
      pkgs.gnused
      pkgs.gnugrep
    ];
    serviceConfig = {
      Type = "simple";
      User = "${host.vars.user}";
      Group = "users";
      # WorkingDirectory = "/home/user/workspace/llama-swap";
      ExecStart = "${pkgs.llama-swap}/bin/llama-swap -config /home/${host.vars.user}/.config/llama-swap/config.yaml --listen 0.0.0.0:10001 -watch-config";
      Restart = "always";
      RestartSec = "5";
      StandardOutput = "journal";
      StandardError = "journal";
      # NB: no XDG_RUNTIME_DIR here on purpose. In system units %U expands to
      # the manager's uid (0), not User='s -- that produced /run/user/0 for
      # podman. The launch script exports it from $(id -u) instead.
    };
    # StartLimit directives belong in [Unit], not [Service]
    unitConfig = {
      StartLimitBurst = "3";
      StartLimitIntervalSec = "30"; # systemd uses IntervalSec, not Interval
    };
  };

  home-manager = {
    backupFileExtension = "backup";
    # 2026-12-27: ~/.llama/gufo was a hand-made real dir and a stale empty
    # ~/.llama/gufo.backup existed, so the backup-move collision check aborted
    # home-manager-user.service every switch. overwriteBackup makes activation
    # clobber the old backup instead of failing (hm >= 2026-09 news entry).
    overwriteBackup = true;
    extraSpecialArgs = {inherit inputs;};
    users.${host.vars.user} = {
      home.file.".config/llama-swap/config.yaml" = {
        source = ./llama-swap-config.yaml;
        # force = true;
        # mutable = true;
      };
      # External launch scripts for llama-swap model entries (the yaml cmd
      # points at ~/.llama/gufo/llamaswap-gufo-qwen4.sh). Executable bit
      # lives on the repo files (chmod +x), preserved through the store.
      # MUST link the whole directory, not one entry per file: per-file
      # home.file sources flatten each file to the /nix/store ROOT
      # (~/.llama/gufo/x.sh -> /nix/store/<hash>-hm_x.sh), which breaks the
      # script's $D=$(dirname $(readlink -f "$0")) sibling lookup for
      # guard.sh (seen live: "/nix/store/guard.sh: No such file"). A dir
      # source keeps both scripts in one store dir, siblings intact.
      home.file.".llama/gufo".source = ./llama-gufo;
      # Rootless podman/crun resolve newuidmap/newgidmap via PATH. On this box
      # the ONLY privileged copies live in /run/wrappers/bin (file caps
      # cap_setuid,cap_setpcap=ep; the store symlinks sit on a nosuid mount),
      # and the llama-swap unit PATH carries only the store ones -> "newuidmap:
      # write to uid_map failed: Operation not permitted" whenever podman must
      # create a fresh rootless userns (live 2026-12-29; masked while a podman
      # pause process keeps the old namespace alive). The launch script now
      # prepends /run/wrappers/bin to PATH, and this pin makes the lookup
      # PATH-independent for every rootless podman invocation under this user.
      home.file.".config/containers/containers.conf".text = ''
        [engine]
        newuidmap = "/run/wrappers/bin/newuidmap"
        newgidmap = "/run/wrappers/bin/newgidmap"
      '';
      home.file.".config/opencode/opencode.json" = {
        source = ./opencode-config.json;
        # force = true;
        # mutable = true;
      };

      programs = {
        opencode = {
          # package = pkgs-master.opencode;
          enable = false;
          web.enable = true;
          web.extraArgs= [
            "--mdns"
            "--cors"
            "zbook-max395.nix.internal"
          ];
          extraPackages = [];
        };
      };
    };
  };

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [11434 10001 4096];
    allowedUDPPorts = [11434 10001];
  };
}
