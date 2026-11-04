{
  config,
  lib,
  host,
  inputs,
  pkgs,
  pkgs-stable,
  pkgs-master,
  ...
}:
# let
#   pkgs = import inputs.nixpkgs-unstable {
#     system = host.system;
#     config.allowUnfree = true;
#   };
#   pkgs-master = import inputs.nixpkgs-master {
#     system = host.system;
#     config.allowUnfree = true;
#   };
# in
{
  imports = [
    inputs.home-manager.nixosModules.home-manager
    {
      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
    }
    inputs.nixos-hardware.nixosModules.common-cpu-amd
    inputs.nixos-hardware.nixosModules.common-cpu-amd-pstate
    inputs.nixos-hardware.nixosModules.common-pc-ssd
    inputs.nix-flatpak.nixosModules.nix-flatpak
    inputs.disko.nixosModules.disko
    ./hardware-configuration.nix
    # ./nvidia.nix
    # ./iscsi.nix
    ./alloy.nix
    # inputs.nixos-hardware.nixosModules.common-gpu-nvidia-nonprime
    # ./journald-gateway.nix
  ];

  boot.kernelPackages = pkgs.linuxPackages_latest;
  # boot.kernelPackages = pkgs-master.linuxPackages_testing;
  # boot.kernelPackages = pkgs-unstable.linuxKernel.packages.linux_6_8;
  # boot.loader = {
  #   timeout = 1;
  #   grub.efiSupport = true;
  #   grub.enable = true;
  #   grub.device = "nodev";
  #   efi.canTouchEfiVariables = true;
  #   grub.efiInstallAsRemovable = lib.mkForce false;
  # };
  boot.loader = {
    efi.canTouchEfiVariables = true;
    timeout = 1;
    systemd-boot.enable = true;
  };
  boot.supportedFilesystems = [
    "ext4"
    "btrfs"
    "xfs"
    #"zfs"
    "ntfs"
    "fat"
    "vfat"
    "exfat"
    "nfs" # required by longhorn
  ];
  networking.hostName = host.hostName; # Define your hostname.
  networking.networkmanager.enable = true;

  # Configure keymap in X11
  services.xserver = {
    xkb.layout = "us";
    xkb.variant = "";
  };

  # mdns
  services.avahi = {
    nssmdns4 = true;
    enable = true;
    ipv4 = true;
    ipv6 = true;
    publish = {
      enable = true;
      addresses = true;
      workstation = true;
    };
  };
  #

  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEGiVyNsVCk2KAGfCGosJUFig6PyCUwCaEp08p/0IDI7"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN91mo7ZXDO2c7ISoURrTwX1s/BAuq7LkJxNGjhBHePk"
  ];
  users.users.root.initialPassword = "nixos";
  users.users.${host.vars.user} = {
    isNormalUser = true;
    description = "${host.vars.user}";
    extraGroups = ["networkmanager" "wheel" "docker"];
    # packages = with pkgs; [];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEGiVyNsVCk2KAGfCGosJUFig6PyCUwCaEp08p/0IDI7"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN91mo7ZXDO2c7ISoURrTwX1s/BAuq7LkJxNGjhBHePk"
    ];
  };
  environment.sessionVariables = {
    flake_name = host.hostName;
    FLAKE = "$HOME/.flake";
    NIXOS_CONFIG = "$HOME/.flake";
    # NIXOS_CONFIG="/home/${host.vars.user}/.flake";
  };
  #### modules
  virtualization.enable = true;
  devops.enable = true;
  rar.enable = true;
  docker.enable = true;
  # builder.builder1.self = true;
  # builder.builder1.remote = true;
  # portainer.enable = false;
  ####
  nixpkgs.config.allowUnfree = true;
  environment.systemPackages = with pkgs; [
    jq
    gparted
    btop
    pciutils # lspci
  ];
  services.qemuGuest.enable = true;
  programs.nix-ld = {
    enable = true;
    # libraries = with pkgs; [
    #   # add any missing dynamic libraries for unpacked programs here, not in the environment.systemPackages
    # ];
  };
  virtualisation.docker.logDriver = lib.mkForce "json-file";
  virtualisation.docker.package = pkgs-stable.docker; # latest docker is broken https://community.traefik.io/t/traefik-stops-working-it-uses-old-api-version-1-24/29019/9
  virtualisation.docker.daemon.settings = {
    "exec-opts" = ["native.cgroupdriver=cgroupfs"];
    "log-opts" = {
      "max-size" = "10m";
      # "tag" = "docker.{{.Name}}";
      "tag" = "local-{{.Name}}|{{.ImageName}}|{{.ID}}";

      "labels" = "com.docker.compose.project";
      "env" = "os,customer";
    };
    "registry-mirrors" = [
      "https://harbor.icylair.com/docker.io" # use my own docker cache
    ];
  };
  services.journald = {
    extraConfig = ''
      SystemMaxUse=50M      # Maximum disk usage for the entire journal
      SystemMaxFileSize=50M # Maximum size for individual journal files
      RuntimeMaxUse=50M     # Maximum disk usage for runtime journal
      MaxRetentionSec=1month # How long to keep journal files
    '';
  };
  home-manager = {
    backupFileExtension = "backup";
    extraSpecialArgs = {inherit inputs;};
    users.${host.vars.user} = lib.mkMerge [
      # (import ./home.nix)
      (import ../../modules/home-manager/mutability.nix)
      # (import ./home-mutable.nix)
    ];
  };
  fileSystems."/docker" = {
    device = "/dev/disk/by-label/container-docker";
    fsType = "ext4";
    options = ["defaults" "_netdev" "noatime"];
  };
  services.netbird.enable = true;
}
