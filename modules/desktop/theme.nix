{ lib, osConfig, pkgs, ... }:
let
  inherit (lib) mkDefault;
  colors = import ./tokyo-night.nix;
in
{
  home.pointerCursor = {
    enable = true;
    name = "Bibata-Modern-Ice";
    package = pkgs.bibata-cursors;
    size = 24;
    gtk.enable = true;
  };
  gtk = {
    enable = true;
    colorScheme = "dark";
    font = { name = "Inter"; size = 11; };
    iconTheme = { name = "Papirus-Dark"; package = pkgs.papirus-icon-theme; };
    gtk3.theme = { name = "Tokyonight-Dark"; package = pkgs.tokyonight-gtk-theme; };
  };
  qt = {
    enable = true;
    platformTheme.name = "gtk3";
  };

  services.wpaperd = {
    enable = mkDefault true;
    settings.any = {
      mode = mkDefault "center";
      path = mkDefault (toString (pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/omacom/omarchy-themes-backgrounds/d6d0d28ec23b4978d057314b9e3a9e1a7b7be507/tokyo-night/1-winding-road.webp";
        hash = "sha256-UdQBcxOl1q/tcsix8DMz5VG7lGtXLY+2fU2zvS6BKNc=";
      }));
    };
  };

  programs.foot.settings.main = {
    font = mkDefault "JetBrains Mono:size=11";
    dpi-aware = "no";
    include = "${osConfig.programs.foot.package.themes}/share/foot/themes/tokyonight-night";
  };
  programs.bat.config.theme = mkDefault "ansi";
  programs.fzf.colors = with colors; {
    "bg+" = "#${selection}";
    hl = "#${blue}";
    "hl+" = "#${blue}";
    prompt = "#${yellow}";
    pointer = "#${cyan}";
  };
  programs.swaylock.settings = with colors; {
    color = background;
    inside-color = background;
    text-color = foreground;
    ring-color = blue;
    ring-ver-color = green;
    ring-wrong-color = red;
    key-hl-color = green;
    line-uses-inside = true;
    separator-color = "00000000";
  };
}
