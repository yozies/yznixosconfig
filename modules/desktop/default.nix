{ config, lib, pkgs, ... }:
let
  # Set priorities per MIME type so a host can change just one handler.
  handler = desktop: types: lib.genAttrs types (_: lib.mkDefault desktop);
  player = "com.system76.CosmicPlayer.desktop";
  audio = handler player [
    "audio/aac" "audio/flac" "audio/mp4" "audio/mpeg" "audio/ogg"
    "audio/vnd.wave" "audio/x-opus+ogg" "audio/x-vorbis+ogg"
  ];

  # Share one argument list between the shell alias and the desktop launcher.
  tmuxSession = [ "tmux" "new-session" "-A" "-s" "Work" ];
  terminalEntry = desktopName:
    let name = lib.toLower desktopName; in
    pkgs.makeDesktopItem {
      inherit name desktopName;
      exec = "desktop-terminal ${name}";
      icon = "utilities-terminal";
      categories = [ "System" "TerminalEmulator" ];
    };

  desktopTerminal = pkgs.writeShellApplication {
    name = "desktop-terminal";
    runtimeInputs = [ config.programs.niri.package pkgs.jq pkgs.procps pkgs.coreutils ];
    runtimeEnv.TMUX_WORK = tmuxSession;
    text = builtins.readFile ./desktop-terminal.sh;
  };

  terminalLayout = pkgs.writeShellApplication {
    name = "terminal-layout";
    # Validate tools and start the editor with the account's original PATH.
    runtimeEnv.JQ = lib.getExe pkgs.jq;
    text = builtins.readFile ./terminal-layout.sh;
  };

  terminalShortcuts = pkgs.writeShellApplication {
    name = "terminal-shortcuts";
    runtimeInputs = [ desktopMenu pkgs.gawk pkgs.jaq ];
    runtimeEnv.TMUX_CONFIG = config.environment.etc."tmux.conf".source;
    # Herdr publishes its default bindings as commented TOML. Extract them
    # once per package version and check that the prefix was found.
    runtimeEnv.HERDR_KEYS = pkgs.runCommandLocal "herdr-keys.json" {
      nativeBuildInputs = [ pkgs.herdr pkgs.jaq ];
    } ''
      herdr --default-config |
        sed -nE '/^\[keys\]$/,/^# \[\[keys.command\]\]/s/^# ([a-z_]+ = "[^"]*") *(#.*)?$/\1/p' |
        jaq --from toml -e 'select(.prefix)' > "$out"
    '';
    text = builtins.readFile ./terminal-shortcuts.sh;
  };

  terminalTab = pkgs.writeShellApplication {
    name = "terminal-tab";
    runtimeInputs = [ pkgs.jq pkgs.findutils pkgs.fzf ];
    text = builtins.readFile ./terminal-tab.sh;
  };

  # Size every entry point to its contents, up to ten standard menu rows.
  desktopMenu = pkgs.writeShellScriptBin "desktop-menu" ''
    exec ${lib.getExe pkgs.walker} --maxheight=360 "$@"
  '';

  desktopCopy = pkgs.writeShellApplication {
    name = "desktop-copy";
    runtimeInputs = [
      config.programs.niri.package
      pkgs.grim
      pkgs.slurp
      (pkgs.tesseract.override { enableLanguages = [ "eng" ]; })
      pkgs.wl-clipboard
      pkgs.libnotify
    ];
    text = builtins.readFile ./desktop-copy.sh;
  };

  desktopSession = pkgs.writeShellApplication {
    name = "desktop-session";
    runtimeInputs = [ desktopMenu config.systemd.package ];
    text = builtins.readFile ./desktop-session.sh;
  };

  updates = pkgs.writeShellApplication {
    name = "nixos-updates";
    runtimeInputs = [
      pkgs.bash
      pkgs.coreutils
      pkgs.foot
      pkgs.less
      desktopMenu
      config.nix.package
      config.systemd.package
      config.system.build.nixos-rebuild
    ];
    runtimeEnv.RECIPES = "${../recipes.md}";
    text = builtins.readFile ./updates.sh;
  };

  securityMenu = pkgs.writeShellApplication {
    name = "nixos-security";
    runtimeInputs = [
      desktopMenu updates config.systemd.package pkgs.foot pkgs.jq pkgs.sbctl pkgs.util-linux
    ];
    runtimeEnv.FIREWALL_UNIT = {
      iptables = "firewall.service";
      nftables = "nftables.service";
      firewalld = "firewalld.service";
    }.${config.networking.firewall.backend};
    text = builtins.readFile ./security.sh;
  };
in
{
  imports = [ ./theme.nix ];

  # Niri reads the system XKB layout from systemd-localed.
  services.xserver.xkb.layout = lib.mkDefault "gb";

  programs.niri = {
    enable = true;
    useNautilus = false;
  };

  programs.firefox.enable = true;

  environment.shellAliases = lib.mapAttrs (_: lib.mkDefault) {
    ".." = "cd ..";
    "..." = "cd ../..";
    "...." = "cd ../../..";
    open = "xdg-open";
    g = "git";
    gcm = "git commit -m";
    t = lib.escapeShellArgs tmuxSession;
    h = "herdr";
    tdl = "terminal-layout tmux";
    hdl = "terminal-layout herdr";
  };

  programs.tmux = {
    enable = true;
    withUtempter = false;
    terminal = lib.mkDefault "tmux-256color";
    baseIndex = lib.mkDefault 1;
    historyLimit = lib.mkDefault 50000;
    keyMode = lib.mkDefault "vi";
    aggressiveResize = lib.mkDefault true;
    clock24 = lib.mkDefault true;
    escapeTime = lib.mkDefault 10;
    extraConfig = lib.mkBefore (builtins.readFile ./tmux.conf);
  };

  xdg.mime = {
    # COSMIC Player plays music but advertises primarily video formats.
    addedAssociations = audio;
    defaultApplications = lib.mkMerge [
      (handler "com.system76.CosmicFiles.desktop" [ "inode/directory" ])
      (handler "firefox.desktop" [
        "application/xhtml+xml" "text/html" "x-scheme-handler/http" "x-scheme-handler/https"
      ])
      (handler "com.system76.CosmicEdit.desktop" [
        "text/plain" "text/markdown" "application/json" "application/x-zerosize"
      ])
      (handler "org.gnome.Papers.desktop" [ "application/pdf" ])
      (handler "org.gnome.Loupe.desktop" [
        "image/apng" "image/avif" "image/bmp" "image/gif" "image/heif" "image/jpeg"
        "image/jxl" "image/png" "image/svg+xml" "image/tiff" "image/webp"
      ])
      audio
      (handler player [
        "video/matroska" "video/mp4" "video/mpeg" "video/ogg"
        "video/quicktime" "video/vnd.avi" "video/webm"
      ])
      (handler "peazip.desktop" [
        "application/zip" "application/x-7z-compressed" "application/vnd.rar"
        "application/x-tar" "application/x-compressed-tar" "application/x-bzip2-compressed-tar"
        "application/x-xz-compressed-tar" "application/x-zstd-compressed-tar"
        "application/gzip" "application/x-bzip2" "application/x-xz" "application/zstd"
      ])
    ];
  };

  # COSMIC Files uses GVfs to mount drives on demand. NixOS enables
  # UDisks2 with it. The Privileged policy opts out of this integration.
  services.gvfs = {
    enable = lib.mkDefault true;
    package = pkgs.gvfs; # Standalone build without GNOME Online Accounts.
  };

  security.soteria.enable = true;
  systemd.user.services.polkit-soteria = {
    # Stop the authentication agent with the session, before Wayland disappears.
    partOf = [ "graphical-session.target" ];
    # With an existing SSH login, Polkit can take a few seconds to recognise
    # the new desktop session. Back off before hitting the user start limit.
    serviceConfig = {
      RestartSteps = 3;
      RestartMaxDelaySec = "30s";
    };
  };

  services.greetd = {
    enable = true;
    useTextGreeter = true;
    settings.default_session.command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --cmd niri-session";
  };

  security.rtkit.enable = true;
  # Enable sound.
  services.pipewire = {
    enable = true;
    pulse.enable = true;
  };

  environment.systemPackages = with pkgs; [
    ashell
    bottom
    cosmic-edit
    cosmic-files
    cosmic-player
    desktopCopy
    desktopMenu
    desktopSession
    desktopTerminal
    foot
    gh
    gnome-calculator
    herdr
    loupe
    papers
    peazip
    playerctl
    securityMenu
    swaylock
    terminalLayout
    terminalShortcuts
    terminalTab
    (terminalEntry "Herdr")
    (terminalEntry "tmux")
    updates
    wl-clipboard
    wiremix
  ] ++ lib.optional config.hardware.bluetooth.enable pkgs.bluetui;
}
