{ config, lib, pkgs, ... }:
let
  inherit (lib) mkDefault;
  uiFont = config.gtk.font.name;
  # Swayidle waits (-w) until Swaylock has secured the display (-f).
  lock = "${pkgs.swaylock}/bin/swaylock -f";
in
{
  imports = [ ./theme.nix ./launcher.nix ];

  # nwg-displays owns monitor.kdl. Niri watches optional includes.
  xdg.configFile."niri/config.kdl".text = mkDefault ''
    include "/etc/niri/config.kdl"
    include optional=true "monitor.kdl"
  '';

  services.swayidle = {
    enable = true;
    timeouts = [ { timeout = 600; command = lock; } ];
    events = {
      before-sleep = lock;
      inherit lock;
    };
  };

  xdg.userDirs = {
    enable = true;
    createDirectories = mkDefault true;
  };

  # Let the Home Manager modules install their interactive shell bindings.
  programs.bash = {
    enable = mkDefault true;
    package = null; # Use the login shell from NixOS.
    shellAliases = {
      c = lib.mkIf config.programs.opencode.enable (mkDefault "opencode");
      ff = lib.mkIf (config.programs.fzf.enable && config.programs.bat.enable)
        (mkDefault "fzf --preview 'bat --style=numbers --color=always -- {}'");
    };
  };
  programs.git = {
    enable = mkDefault true;
    package = null; # Use the platform's Git.
    # Match `gh auth setup-git` so login recognises the helper without
    # trying to rewrite Home Manager's Git configuration.
    settings.credential = lib.genAttrs [ "https://github.com" "https://gist.github.com" ] (_: {
      helper = mkDefault [ "" "!${lib.getExe pkgs.gh} auth git-credential" ];
    });
  };
  programs.zoxide.enable = mkDefault true;
  programs.fzf.enable = mkDefault true;
  programs.bat.enable = mkDefault true;
  programs.eza = {
    enable = mkDefault true;
    extraOptions = mkDefault [ "--group-directories-first" ];
  };
  programs.opencode = {
    enable = mkDefault true;
    validateFiles.config = mkDefault true;
    # The last matching rule wins. Keep account-specific rules last.
    settings = lib.mapAttrsRecursive (path:
      if lib.last path == "permissions" then lib.mkBefore else mkDefault)
      (import ../opencode-settings.nix);
  };

  # NixOS provides Ashell, Foot, Herdr and Swaylock. Home Manager writes
  # their settings without installing another copy in the user's profile.
  programs.ashell = {
    enable = true;
    package = null;
    settings = {
      appearance = with import ./tokyo-night.nix; {
        font_name = uiFont;
        background_color = "#${background}";
        text_color = "#${foreground}";
        primary_color = "#${blue}";
        success_color = "#${green}";
        warning_color = "#${yellow}";
        danger_color = "#${red}";
        workspace_colors = [ "#${blue}" "#${purple}" "#${cyan}" ];
        bar = {
          surface = mkDefault "solid";
          radius = mkDefault "none";
          padding = mkDefault [ "none" "xs" ];
        };
        modules = {
          default.radius = mkDefault "none";
          workspaces.spacing = mkDefault "xs";
          custom.Menu.text_color = mkDefault "primary";
        };
      };
      CustomModule = [
        { name = "Menu"; icon = "☰"; command = "walker"; }
      ];
      modules = {
        left = mkDefault [ "Menu" "Workspaces" ];
        center = mkDefault [ "Tempo" ];
        right = mkDefault [ [ "Privacy" "Notifications" "Settings" ] ];
      };
      settings = {
        lock_cmd = "swaylock";
        # Use the same confirmations as Walker. Ashell's default logout
        # kills every session for the user, including SSH.
        logout_cmd = mkDefault "desktop-session logout";
        reboot_cmd = mkDefault "desktop-session restart";
        shutdown_cmd = mkDefault "desktop-session shutdown";
      };
    };
  };

  programs.foot = {
    enable = true;
    package = null;
    settings.main.pad = mkDefault "8x8 center";
    # Foot runs pipe commands in its last reported directory. Discard the text.
    settings.key-bindings.pipe-visible = mkDefault ''[sh -c "exec cosmic-files . </dev/null"] Mod4+Mod1+Shift+f'';
    # Distinguish modified Enter keys in terminal applications (CSI u).
    settings.text-bindings = {
      "\\x1b[13;2u" = mkDefault "Shift+Return";
      "\\x1b[13;4u" = mkDefault "Mod1+Shift+Return";
    };
  };

  programs.tmux = {
    enable = true;
    package = null;
    terminal = mkDefault "tmux-256color";
    baseIndex = mkDefault 1;
    historyLimit = mkDefault 50000;
    keyMode = mkDefault "vi";
    aggressiveResize = mkDefault true;
    clock24 = mkDefault true;
    escapeTime = mkDefault 10;
    mouse = mkDefault true;
    focusEvents = mkDefault true;
    extraConfig = lib.mkBefore (builtins.readFile ./tmux.conf);
  };

  programs.herdr = {
    enable = true;
    package = null;
    # Override individual settings, but append personal commands to the list.
    settings = lib.mapAttrsRecursive (path:
      if path == [ "keys" "command" ] then lib.mkBefore else mkDefault)
      (lib.importTOML ./herdr.toml);
  };
  # The module runs `herdr server reload-config` on a private PATH.
  home.extraActivationPath = [ pkgs.herdr ];

  # Herdr's tui.js wrapper expects the installer's directory layout.
  # OpenCode 2 can discover the plugin directly, leaving cli.json writable.
  xdg.configFile."opencode/plugins/herdr/tui.js" =
    lib.mkIf (config.programs.opencode.enable && config.programs.herdr.enable) {
      source = "${pkgs.herdr}/share/herdr/integrations/opencode/herdr-tui-session.js";
    };

  programs.swaylock = {
    enable = true;
    package = null;
    settings.font = mkDefault uiFont;
    settings.indicator-idle-visible = mkDefault true;
  };
}
