{ config, lib, system, inputs, host, vars, pkgs, pkgs-unstable, ... }:

{
  imports = [
    inputs.home-manager.nixosModules.home-manager {
      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;}
    inputs.nixos-hardware.nixosModules.common-pc-ssd
    inputs.nix-flatpak.nixosModules.nix-flatpak
    inputs.disko.nixosModules.disko
    ./hardware-configuration.nix
    ./disk-config.nix
    {_module.args.disks = [ "/dev/sda" ];}
  ];

  boot.loader = {
    timeout = 1;
    grub.enable = true;
    grub.device = "nodev";
    grub.efiSupport = true;
    grub.efiInstallAsRemovable = lib.mkForce true;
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
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEGiVyNsVCk2KAGfCGosJUFig6PyCUwCaEp08p/0IDI7"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN91mo7ZXDO2c7ISoURrTwX1s/BAuq7LkJxNGjhBHePk"
  ];
  users.users.root.initialPassword = "nixos";
  users.users.${host.vars.user} = {
    isNormalUser = true;
    description = "${host.vars.user}";
    extraGroups = [ "networkmanager" "wheel"];
    # packages = with pkgs; [];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEGiVyNsVCk2KAGfCGosJUFig6PyCUwCaEp08p/0IDI7"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN91mo7ZXDO2c7ISoURrTwX1s/BAuq7LkJxNGjhBHePk"
    ];
  };
  environment.sessionVariables = {
    flake_name=host.hostName;
    FLAKE="$HOME/.flake";
    NIXOS_CONFIG="$HOME/.flake";
    # NIXOS_CONFIG="/home/${host.vars.user}/.flake";
  };
  networking = {
      vlans = {
        vlan10 = { id=10; interface="ens19"; };
        vlan99 = { id=99; interface="ens19"; };
      };
      interfaces.vlan10.useDHCP = true;
      interfaces.vlan99.useDHCP = true;
      # interfaces.vlan10.ipv4.addresses = [{
      #   address = "10.1.10.111";
      #   prefixLength = 24;
      # }];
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
}
