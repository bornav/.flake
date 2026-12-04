{
  vars,
  pkgs,
  ...
}: let
  # pkgs = import inputs.nixpkgs-unstable {
  #     config.allowUnfree = true;
  #     inherit system;
  # };
in {
  environment.systemPackages = [
    pkgs.alacritty
    pkgs.alacritty-theme
  ];

  home-manager.users.${vars.user} = {config, pkgs, lib, ...}: {
    programs.alacritty = {
      enable = true;
      settings = {
        # https://github.com/tmcdonell/config-alacritty/blob/master/alacritty.yml
        window = {
          dimensions = {
            lines = 34;
            columns = 89;
          };
          padding = {
            x = 0;
            y = 0;
          };
          # Available values:
          # - full: borders and title bar
          # - none: neither borders nor title bar
          # - transparent: title bar, transparent background and title bar buttons
          # - buttonless: title bar, transparent background, but no title bar buttons
          decorations = "full";
        };

        # keyboard.bindings = [
        #     {
        #     key = "K";
        #     mods = "Control";
        #     chars = "\\x0c";
        #     }
        # ];
        # working_directory = "/home/user";
        cursor.style.shape = "Beam";
        window.opacity = 1.0;
        scrolling.history = 50000;
        scrolling.multiplier = 7;
        # live_config_reload = false;
        # decorations = "None";
        font = {
          # TODO see how i like the font
          # The normal (roman) font face to use.
          # Style can be specified to pick a specific face.

          normal.family = "Hack Nerd Font Mono";
          normal.style = "Regular";
          # family: "Fira Code"
          # family: "Source Code Pro"
          # style: Retina

          # The bold font face
          bold.family = "Hack Nerd Font Mono";
          bold.style = "Bold";
          # family: "Fira Code"
          # family: "Source Code Pro"

          italic.family = "Hack Nerd Font Mono";
          italic.style = "Italic";
          # style: "Light Oblique"
          # family: "Fira Code"
          # family: "Source Code Pro"
          # style: "Medium Italic"
        };
      };
    };

    # Dolphin's "Open Terminal Here" (Alt+Shift+F4) is NOT provided by the
    # terminal emulator package — it is a built-in Dolphin action
    # (dolphinmainwindow.cpp: open_terminal_here) that launches the terminal
    # via KIO::KTerminalLauncherJob. That job reads [General] TerminalService
    # from kdeglobals and falls back to org.kde.konsole when it is unset —
    # which is why the entry looked konsole-ish and never used alacritty.
    # Pointing it at Alacritty.desktop (exact filename — the sycoca lookup is
    # case-sensitive) makes it launch `alacritty` with CWD = the folder
    # (CommandLauncherJob sets the process working dir, and alacritty inherits
    # CWD for its shell).
    # TODO: the menu entry currently shows NO icon. Dolphin resolves it as
    # QIcon::fromTheme(KDesktopFile("Alacritty.desktop").readIcon()) -> "Alacritty",
    # but that icon name only exists in hicolor (scalable/apps/Alacritty.svg)
    # and Papirus — Breeze has no Alacritty icon and the hicolor fallback
    # lookup comes up empty, so the entry renders with an empty icon slot.
    home.activation.kde-terminal-service = lib.mkIf config.programs.alacritty.enable (
      lib.hm.dag.entryAfter [
        "writeBoundary"
      ] ''
        ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file "$HOME/.config/kdeglobals" --group General --key TerminalService Alacritty.desktop
      ''
    );
  };
}
