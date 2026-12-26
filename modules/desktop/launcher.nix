{ config, lib, osConfig, pkgs, ... }:
let
  inherit (lib) mkDefault;
  inherit (config.stylix) fonts;
  menuFiles = {
    desktop = ./menus/desktop.toml;
    capture = ./menus/capture.toml;
    tools = ./menus/tools.toml;
    system = ./menus/system.toml;
    setup = (pkgs.formats.toml { }).generate "setup.toml"
      (import ./menus/setup.nix { inherit lib osConfig pkgs; });
  };
  menus = builtins.attrNames menuFiles;
  # Include personal menus and theme overrides when restarting the services.
  configSources = name: lib.mapAttrsToList (path: file: "${path}=${file.source}")
    (lib.filterAttrs (path: file: lib.hasPrefix "${name}/" path && file.enable)
      config.xdg.configFile);
in
{
  services.elephant = {
    enable = true;
    package = pkgs.elephant.override {
      enabledProviders = [ "desktopapplications" "menus" "symbols" ];
    };
  };
  xdg.configFile = {
    # A single initial scores 36. Keep those matches but drop weaker ones.
    "elephant/menus.toml".text = mkDefault "min_score = 35\n";
    "elephant/desktopapplications.toml".text = mkDefault "min_score = 35\n";
    "elephant/symbols.toml".text = mkDefault "history = false\n";
  } // lib.mapAttrs' (name: file: lib.nameValuePair "elephant/menus/${name}.toml" {
    source = mkDefault file;
  }) menuFiles;

  services.walker = {
    enable = true;
    systemd.enable = true;
    settings = {
      # Browse the top level until the first keystroke, then search all menus.
      providers.empty = mkDefault [ "menus:desktop" ];
      providers.default = mkDefault [ "desktopapplications" "menus" ];
      # Treat '#' as search text, not a separator for shell arguments.
      global_argument_delimiter = "\n";
      hide_quick_activation = mkDefault true;
      hide_action_hints = mkDefault true;
      selection_wrap = mkDefault true;
      # Esc opens the parent as a single provider. Super+D always returns
      # to the combined search, including from that parent.
      placeholders = lib.mapAttrsRecursive (_: mkDefault) ({
        default = { input = "Search…"; list = "No matches"; };
        desktopapplications = { input = "Applications"; list = "No applications found"; };
        symbols = { input = "Copy an emoji…"; list = "No matching symbols"; };
      } // lib.genAttrs (map (name: "menus:${name}") menus) (_: {
        input = "Search…";
        list = "No matches in this menu. Press Super+D to search all apps and actions.";
      }));
    };
    theme = {
      layout = lib.genAttrs (map (name: "item_menus-${name}") menus) (_: ./menu-item.xml);
      style = with config.lib.stylix.colors.withHashtag; ''
        * {
          all: unset;
          font-family: "${fonts.sansSerif.name}", "${fonts.emoji.name}";
          font-size: ${toString fonts.sizes.popups}pt;
        }
        .box-wrapper {
          background: ${base00};
          color: ${base05};
          border: 2px solid ${base0D};
          padding: 10px;
        }
        .input {
          padding: 8px 10px 14px;
          border-bottom: 1px solid ${base02};
          caret-color: ${base0D};
        }
        .input selection { background: ${base02}; }
        .input placeholder, .placeholder { color: ${base04}; }
        .item-box { padding: 8px 10px; }
        .item-image { -gtk-icon-size: 20px; }
        .item-subtext { color: ${base04}; font-size: 0.9em; }
        child:hover .item-box { background: ${base01}; }
        child:selected .item-box { background: ${base02}; color: ${base06}; }
        child:selected .item-subtext, child:selected .item-image { color: ${base0D}; }
        .error { color: ${base08}; }
        scrollbar { opacity: 0; }
      '';
    };
  };

  # Home Manager stops and starts Elephant separately on menu changes.
  # Walker requires Elephant, so the stop takes both down. Start both again.
  systemd.user.services.elephant.Unit = {
    Wants = [ "walker.service" ];
    X-Restart-Triggers = configSources "elephant";
  };
  systemd.user.services.walker.Unit = {
    PartOf = [ "graphical-session.target" ];
    X-Restart-Triggers = configSources "walker";
  };
}
