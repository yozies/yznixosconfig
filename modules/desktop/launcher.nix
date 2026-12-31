{ config, lib, osConfig, pkgs, ... }:
let
  inherit (lib) mkDefault;
  toml = pkgs.formats.toml { };
  menus = import ./menus.nix { inherit lib osConfig pkgs; };
  menuFile = name: entries: let
    menu = {
      inherit name entries;
      name_pretty = lib.toSentenceCase name;
      action = "niri msg action %VALUE%";
      fixed_order = true;
      priority = [ "text" "keywords" ];
    } // lib.optionalAttrs (name != "desktop") { parent = "desktop"; };
  in lib.nameValuePair "elephant/menus/${name}.toml" {
    source = mkDefault (toml.generate "${name}.toml" menu);
  };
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
  } // lib.mapAttrs' menuFile menus;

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
    };
    theme.style = with import ./tokyo-night.nix; ''
      * {
        all: unset;
        font-family: "${config.gtk.font.name}", "Noto Color Emoji";
        font-size: 11pt;
      }
      .box-wrapper {
        background: #${background};
        color: #${foreground};
        border: 2px solid #${blue};
        padding: 10px;
      }
      .input {
        padding: 8px 10px 14px;
        border-bottom: 1px solid #${selection};
        caret-color: #${blue};
      }
      .input selection { background: #${selection}; }
      .input placeholder, .placeholder { color: #${muted}; }
      .item-box { padding: 8px 10px; }
      .item-image { -gtk-icon-size: 20px; }
      .item-subtext { color: #${muted}; font-size: 0.9em; }
      child:hover .item-box { background: #${panel}; }
      child:selected .item-box { background: #${selection}; color: #${light}; }
      child:selected .item-subtext, child:selected .item-image { color: #${blue}; }
      .error { color: #${red}; }
      scrollbar { opacity: 0; }
    '';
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
