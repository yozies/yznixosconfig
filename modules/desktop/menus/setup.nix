{ lib, osConfig, pkgs }:
let
  bluetooth = osConfig.hardware.bluetooth.enable;
  backups = osConfig.services.restic.backups ? machine;
  layouts = osConfig.services.xserver.xkb.layout;
  multipleLayouts = lib.hasInfix "," layouts;
  guide = section: "spawn -- foot --title='Setup recipes' less -P'↑↓ scroll   / search   q close' "
    + "'+/^## ${section}' ${../../recipes.md}";
  wallpaper = pkgs.writeShellApplication {
    name = "choose-wallpaper";
    runtimeInputs = [ pkgs.zenity pkgs.wpaperd pkgs.libnotify ];
    text = ''
      image=$(zenity --file-selection --title="Choose a wallpaper for this session" \
        --file-filter="Images | *.png *.jpg *.jpeg *.webp *.PNG *.JPG *.JPEG *.WEBP") || exit 0
      wpaperctl set "$image" || notify-send "Appearance" "Could not set the wallpaper."
    '';
  };
in
{
  name = "setup";
  name_pretty = "Setup";
  parent = "desktop";
  fixed_order = true;
  priority = [ "text" "keywords" ];
  action = "niri msg action %VALUE%";
  entries = [
    {
      text = "Appearance…";
      subtext = "Wallpaper";
      icon = "preferences-desktop-wallpaper-symbolic";
      keywords = [ "wallpaper" "background" ];
      value = "spawn -- ${lib.getExe wallpaper}";
    }
    {
      text = "Network settings";
      icon = "network-wireless-symbolic";
      keywords = [ "wifi" "wireless" "ethernet" "nmtui" ];
      value = "spawn -- foot nmtui";
    }
    {
      text = "Audio mixer";
      icon = "audio-volume-high-symbolic";
      keywords = [ "volume" "speakers" "microphone" "pipewire" "wiremix" ];
      value = "spawn -- foot wiremix";
    }
    {
      text = "Displays";
      icon = "preferences-desktop-display-symbolic";
      keywords = [ "monitor" "resolution" "scale" "nwg-displays" ];
      value = "spawn -- ${lib.getExe pkgs.nwg-displays}";
    }
    {
      text = "Keyboard layout";
      subtext = if multipleLayouts then "Cycle ${layouts}" else "Setup guide";
      icon = "input-keyboard-symbolic";
      keywords = [ "language" "typing" "xkb" ];
      value = if multipleLayouts then "switch-layout next" else guide "Keyboard";
    }
    {
      text = "Bluetooth";
      subtext = if bluetooth then "" else "Setup guide";
      icon = "bluetooth-symbolic";
      keywords = [ "pair" "headphones" ];
      value = if bluetooth then "spawn -- foot bluetui" else guide "Bluetooth";
    }
    {
      text = "Backups";
      subtext = if backups then "Schedule" else "Setup guide";
      icon = "drive-harddisk-symbolic";
      keywords = [ "restic" "restore" ];
      value = if backups then "spawn -- foot --hold systemctl list-timers --all restic-backups-machine.timer"
              else guide "Backups";
    }
    {
      text = "Sign in to GitHub";
      subtext = "GitHub CLI";
      icon = "web-browser-symbolic";
      keywords = [ "gh" "git" "login" ];
      value = "spawn -- foot --hold --title=GitHub gh auth login --hostname github.com --git-protocol https --web";
    }
    {
      text = "Personal configuration";
      subtext = "Recipes";
      icon = "user-home-symbolic";
      keywords = [ "home manager" "preferences" "packages" "applications" ];
      value = guide "Personal";
    }
  ];
}
