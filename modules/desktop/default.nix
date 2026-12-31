{ config, lib, pkgs, ... }:
let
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
    runtimeInputs = [ config.programs.niri.package pkgs.jq ];
    runtimeEnv.TMUX_WORK = tmuxSession;
    text = builtins.readFile ./desktop-terminal.sh;
  };

  terminalLayout = pkgs.writeShellApplication {
    name = "terminal-layout";
    # Validate tools and start the editor with the account's original PATH.
    runtimeEnv.JQ = lib.getExe pkgs.jq;
    text = builtins.readFile ./terminal-layout.sh;
  };

  terminalTab = pkgs.writeShellApplication {
    name = "terminal-tab";
    runtimeInputs = [ pkgs.jq pkgs.findutils pkgs.fzf ];
    text = builtins.readFile ./terminal-tab.sh;
  };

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
    runtimeInputs = [ pkgs.walker config.systemd.package ];
    text = builtins.readFile ./desktop-session.sh;
  };

  terminalShortcuts = pkgs.writeShellApplication {
    name = "terminal-shortcuts";
    runtimeInputs = [ pkgs.walker pkgs.coreutils pkgs.jaq pkgs.tmux ];
    runtimeEnv.TMUX_CONFIG = ./tmux.conf;
    text = builtins.readFile ./terminal-shortcuts.sh;
  };
in
{
  environment.etc."niri/config.kdl".source = ./config.kdl;
  fonts = {
    packages = with pkgs; [ inter jetbrains-mono noto-fonts-color-emoji ];
    fontconfig.defaultFonts = {
      sansSerif = [ "Inter" ];
      monospace = [ "JetBrains Mono" ];
      emoji = [ "Noto Color Emoji" ];
    };
  };

  # Niri reads the system XKB layout from systemd-localed.
  services.xserver.xkb.layout = lib.mkDefault "gb";

  programs.niri = {
    enable = true;
    useNautilus = false;
  };

  programs.firefox.enable = true;
  programs.foot.enable = true; # Includes shell directory reporting (OSC 7).

  environment.etc."xdg/isd_tui/config.yaml".text = ''
    startup_mode: system
    theme: tokyo-night
  '';

  # KJournald's controls use KDE colours even with Qt's GTK platform theme.
  environment.etc."xdg/kjournaldrc".text = with import ./tokyo-night.nix;
    lib.concatMapStrings (group: ''
      [Colors:${group}]
      BackgroundNormal=#${background}
      BackgroundAlternate=#${panel}
      ForegroundNormal=#${foreground}
    '') [ "Window" "View" "Button" "Header" "Tooltip" ];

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

  xdg.mime = let
    handler = desktop: types: lib.genAttrs types (_: lib.mkDefault desktop);
    player = "com.system76.CosmicPlayer.desktop";
    # Register the music formats COSMIC Player handles but doesn't advertise.
    audio = handler player [
      "audio/aac" "audio/flac" "audio/mp4" "audio/mpeg" "audio/ogg"
      "audio/vnd.wave" "audio/x-opus+ogg" "audio/x-vorbis+ogg"
    ];
  in {
    addedAssociations = audio;
    defaultApplications = lib.mkMerge [
      audio
      # xdg-mime misses these names in the applications' desktop entries.
      (handler player [ "video/matroska" "video/vnd.avi" ])
      (handler "org.gnome.Loupe.desktop" [ "image/heif" ])
      (handler "com.system76.CosmicEdit.desktop" [ "text/markdown" ])
      # Open archives for inspection. PeaZip also registers an extract action.
      (handler "peazip.desktop" [
        "application/zip" "application/x-7z-compressed" "application/vnd.rar"
        "application/x-tar" "application/x-*compressed-tar"
        "application/gzip" "application/x-bzip2" "application/x-xz" "application/zstd"
      ])
    ];
  };

  # Profiles select drive integration. Use GVfs without GNOME Online Accounts.
  services.gvfs.package = pkgs.gvfs;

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
    baobab
    bottom
    cosmic-edit
    cosmic-files
    cosmic-player
    desktopCopy
    desktopSession
    desktopTerminal
    gh
    gnome-calculator
    herdr
    isd
    kdePackages.kjournald
    loupe
    nix-tree
    nvd
    papers
    peazip
    playerctl
    resources
    swaylock
    terminalLayout
    terminalShortcuts
    terminalTab
    (terminalEntry "Herdr")
    (terminalEntry "tmux")
    tmux
    wl-clipboard
    wiremix
  ] ++ lib.optional config.hardware.bluetooth.enable pkgs.bluetui;
}
