{
  config,
  lib,
  system,
  inputs,
  pkgs,
  pkgs-master,
  ...
}: {
  programs = {
    opencode = {
      package = pkgs.llm-agents.opencode;
      enable = false;
      web.enable = true;
      web.extraArgs= [
        "--mdns"
        "--cors"
        "vallium.nix.internal"
        "--cors"
        "vallium.nb.internal"
        "--port" "10002"
      ];
      extraPackages = [];
    };
  };
  home.file.".config/llama-swap/config.yaml" = {
    source = ./llama-swap-config.yaml;
    # force = true;
    # mutable = true;
  };
  # The maya llama-swap entry's launcher scripts + engine config (the zbook
  # gufo pattern). Whole-DIR source on purpose: per-file links would split the
  # scripts across store paths and the launcher finds guard.sh beside itself
  # ($D/guard.sh). Exec bits live in the repo (chmod +x), which home-manager
  # copies into the store.
  home.file.".llama/maya".source = ./llama-maya;
  # home.file.".config/opencode/opencode.json" = {
  #   source = ./opencode-config.json;
  # };
}
