{ config, lib, pkgs, ... }:
let
  colors = config.lib.stylix.colors.withHashtag;
  cursor = config.stylix.cursor;
  stylix = import <stylix>;
  compat = (lib.importJSON <stylix/flake/dev/flake.lock>).nodes.flake-compat.locked;
in
{
  # Stylix passes this theme to Home Manager. Only style the desktop and
  # the applications selected in this directory's home.nix.
  imports = [ stylix.nixosModules.stylix ];

  # Stylix reads the palette and its locked sources during evaluation.
  # Retain them through garbage collection for offline rebuilds.
  system.extraDependencies = [
    pkgs.base16-schemes
    (builtins.fetchTarball {
      url = "https://github.com/NixOS/flake-compat/archive/${compat.rev}.tar.gz";
      sha256 = compat.narHash;
    })
    # flake-parts evaluates its locked Nixpkgs library before importing our
    # modules. This is a source dependency, not another system package set.
    stylix.inputs.nixpkgs.outPath
    stylix.inputs.flake-parts.outPath
    stylix.inputs.systems.outPath
    stylix.inputs.base16.outPath
    stylix.inputs.base16.inputs.fromYaml.outPath
  ];

  stylix = {
    enable = true;
    autoEnable = false;
    polarity = "dark";
    base16Scheme = "${pkgs.base16-schemes}/share/themes/tokyo-night-dark.yaml";

    # The Base16 scheme uses pale text for ANSI red. Use Tokyo Night's
    # terminal accents for errors, warnings and focused controls.
    override = {
      base08 = "f7768e";
      base09 = "ff9e64";
      base0A = "e0af68";
      base0D = "7aa2f7";
    };

    image = lib.mkDefault (pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/omacom/omarchy-themes-backgrounds/d6d0d28ec23b4978d057314b9e3a9e1a7b7be507/tokyo-night/1-winding-road.webp";
      hash = "sha256-UdQBcxOl1q/tcsix8DMz5VG7lGtXLY+2fU2zvS6BKNc=";
    });

    targets.font-packages.enable = true;
    targets.fontconfig.enable = true;
    fonts = {
      sansSerif = { name = "Inter"; package = pkgs.inter; };
      monospace = { name = "JetBrains Mono"; package = pkgs.jetbrains-mono; };
      sizes.applications = 11;
      sizes.popups = 11;
    };
    icons = {
      enable = true;
      dark = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };
    cursor = {
      name = "Bibata-Modern-Ice";
      package = pkgs.bibata-cursors;
      size = 24;
    };
  };

  # Niri has no Stylix target. Append the palette to the native KDL so the
  # bindings and startup commands can stay in a regular Niri config file.
  environment.etc."niri/config.kdl".text = builtins.readFile ./config.kdl + ''
    cursor {
        xcursor-theme "${cursor.name}"
        xcursor-size ${toString cursor.size}
    }

    layout {
        gaps 8
        background-color "${colors.base00}"
        focus-ring {
            width 2
            active-color "${colors.base0D}"
            inactive-color "${colors.base02}"
        }
    }
  '';
}
