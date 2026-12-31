{lib, host, pkgs, ... }:
{
  # imports = ( import ../modules/shell ++
  #             import ../modules/terminalEmulators ++
  #             import ../modules/virtualization ++
  #             import ../modules/dev ++
  #             import ../modules/gaming ++
  #             import ../modules/common ++
  #             import ../modules/vpn ++
  #             import ../modules/custom_pkg ++
  #             import ../modules/devices ++
  #             import ../modules/storage ++
  #             import ../modules/nix ++
  #             import ../modules/de);
  time.timeZone = "Europe/Vienna";
  i18n = {
    defaultLocale = "en_US.UTF-8";
    extraLocaleSettings = {
      LC_ADDRESS =        "de_AT.UTF-8";
      LC_IDENTIFICATION = "de_AT.UTF-8";
      LC_MEASUREMENT =    "de_AT.UTF-8";
      LC_MONETARY =       "de_AT.UTF-8";
      LC_NAME =           "de_AT.UTF-8";
      LC_NUMERIC =        "de_AT.UTF-8";
      LC_PAPER =          "de_AT.UTF-8";
      LC_TELEPHONE =      "de_AT.UTF-8";
      LC_TIME =           "de_AT.UTF-8";
    };
  };
  environment = {
    variables = {
      TERMINAL = "${host.vars.terminal}";
      EDITOR = "${host.vars.editor}";
      VISUAL = "${host.vars.editor}";
    };
    systemPackages = with pkgs; [
      file
      wget
      bash
      tree
      htop              # Resource Manager
      coreutils         # GNU Utilities
      killall           # Process Killer
      nano              # Text Editor
      vim
      nix-tree          # Browse Nix Store
      tldr              # Helper
      usbutils          # Manage USB
      wget              # Retriever
      curl
      efibootmgr
      ntfs3g
      fastfetch #neofetch
      gnumake
      openssl
      xdg-utils
      ripgrep
      mission-center # windows like task manager
      # nh
      tmux

      dbus # TODO test
      # dbus-broker
      iperf3
      lsof
      cpak # new packagemanager im trying
    ];
  };
  programs.mtr.enable = true;

  programs.nh = {
    enable = true;
    # clean = {
    #   enable = true;
    #   extraArgs = "--kyeep 5 --keep-since 30d";
    # };
    flake = "/home/user/.flake"; # sets NH_OS_FLAKE variable for you
  };
  services = {
    printing.enable = true;
    pulseaudio.enable = false;
    pipewire = {                            # Sound
      enable = true;
      alsa = {
        enable = true;
        support32Bit = true;
      };
      pulse.enable = true;
    };
    openssh = {                             # SSH
      enable = true;
      allowSFTP = true;                     # SFTP
      extraConfig = ''
        HostKeyAlgorithms +ssh-rsa
      '';
      settings.PasswordAuthentication = true;
      settings.KbdInteractiveAuthentication = true;
      settings.PermitRootLogin = "yes";
    };
  };
  users.users.root.initialPassword = "nixos";
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN91mo7ZXDO2c7ISoURrTwX1s/BAuq7LkJxNGjhBHePk"
  ];
  system = {                                # NixOS Settings
    # autoUpgrade = {                        # Allow Auto Update (not useful in flakes)
    #  enable = true;
    #  flake = inputs.self.outPath;
    #  flags = [
    #    "--update-input"
    #    "nixpkgs"
    #    "-L"];};
    stateVersion = "${host.vars.stateVersion}";
  };
  # systemd.extraConfig = '' # TODO find replacment, and make sure you test it for both user level and root level services
  #   DefaultTimeoutStopSec=5s
  # ''; # sets the systemd stopjob timeout to somethng else than 90 seconds
  systemd.settings.Manager.RebootWatchdogSec = "3m";
  home-manager.users.${host.vars.user} = {       # Home-Manager Settings
    home.stateVersion = "${host.vars.stateVersionHomeManager}";
    home.enableNixpkgsReleaseCheck = false; # <-- Add this line
    programs.home-manager.enable = true;
    xdg.enable= true;
    # xdg.desktopEntries = {
    #   thoooor = {
    #     name = "thoooor";
    #     genericName = "Web Browser";
    #     exec = "thorium ";
    #     terminal = false;
    #     categories = [ "Application" "Network" "WebBrowser" ];
    #     mimeType = [ "text/html" "text/xml" ];
    #   };
    # };
  };

  # mdns
  services.avahi = {
    nssmdns4 = true;
    enable = true;
    settings = {
      server = {
        use-ipv4 = true;
        use-ipv6 = true;
      };
      publish = {
        disable-publishing = false;
        publish-addresses = true;
        publish-workstation = true;
      };
    };
  };
  #

  nix = {
    settings.auto-optimise-store = lib.mkDefault true;
    gc = {                                  # Garbage Collection
      automatic = lib.mkDefault true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
    # package = lib.mkDefault pkgs.nixVersions.stable;
    extraOptions = "experimental-features = nix-command flakes";
    settings.max-jobs = lib.mkDefault 4;
  };
}
