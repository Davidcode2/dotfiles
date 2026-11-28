{ config, lib, pkgs, ... }:
{
  options.dotfiles.wayland.enable = lib.mkEnableOption "the Sway desktop profile";

  config = lib.mkIf config.dotfiles.wayland.enable {
    home.packages = with pkgs; [
      waybar wofi wl-clipboard cliphist
      dunst networkmanagerapplet udiskie grim slurp playerctl brightnessctl
      pavucontrol pulseaudio libnotify feh
      nerd-fonts.inconsolata
      (callPackage ./waybar-timer.nix { })
    ];
    fonts.fontconfig.enable = true;
    home.sessionVariables = { TERMINAL = "alacritty"; BROWSER = "firefox"; };
    home.activation.screenshotDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p "$HOME/Pictures/Screenshots"
    '';
    programs.firefox = {
      enable = true;

      # Apply settings only to the Nix package, without managing profiles.ini
      # or sharing a profile with the newer Arch Firefox.
      policies = {
        Preferences = lib.mapAttrs (_: Value: { inherit Value; Status = "user"; }) {
          "extensions.activeThemeID" = "firefox-compact-dark@mozilla.org";
          "layout.css.prefers-color-scheme.content-override" = 0;
          "sidebar.revamp" = true;
          "sidebar.verticalTabs" = true;
          "browser.toolbars.bookmarks.visibility" = "never";
          "browser.newtabpage.activity-stream.feeds.section.topstories" = false;
          "browser.newtabpage.activity-stream.feeds.topsites" = false;
          "browser.search.suggest.enabled" = false;
          "browser.urlbar.suggest.searches" = false;
          "browser.urlbar.suggest.recentsearches" = false;
          "browser.urlbar.suggest.trending" = false;
        };

        ExtensionSettings = lib.mapAttrs (_: slug: {
          installation_mode = "normal_installed";
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
        }) {
          "addon@darkreader.org" = "darkreader";
          "uBlock0@raymondhill.net" = "ublock-origin";
          "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = "vimium-ff";
        };
      };
    };
    programs.zathura = {
      enable = true;
      options = { selection-clipboard = "clipboard"; guioptions = "none"; };
    };
    xdg.configFile = {
      "sway/config".source = ../../config/sway/config;
      "sway/outputs.conf".source = ../../hosts/arch/sway-outputs.conf;
      "waybar" = { source = ../../config/waybar; recursive = true; };
      "wofi" = { source = ../../config/wofi; recursive = true; };
      "alacritty/alacritty.toml".source = ../../config/alacritty/alacritty.toml;
      "alacritty/aura.toml".source = ../../config/alacritty/aura.toml;
      "feh/keys".source = ../../config/feh/keys;
    };
  };
}
