{ lib, osConfig, pkgs }:
let
  layouts = osConfig.services.xserver.xkb.layout;
  guide = section: "spawn -- foot less '+/^## ${section}' ${../recipes.md}";
  terminal = command: "spawn -- foot --hold ${command}";
  # Older installations can use a hardware scan without a Disko disk ID.
  disk = osConfig.disko.devices.disk.system.device or null;
  smart = disk != null && !lib.hasPrefix "/dev/disk/by-id/virtio-" disk;
  firewall = {
    iptables = "firewall.service";
    nftables = "nftables.service";
    firewalld = "firewalld.service";
  }.${osConfig.networking.firewall.backend};
in
{
  desktop = [
    { text = "Applications  ›"; subtext = "Super + Alt + Space"; value = "spawn -- walker --provider desktopapplications"; }
    { text = "Window overview"; subtext = "Super + Space"; value = "open-overview"; keywords = [ "workspaces" ]; }
    { text = "Capture  ›"; subtext = "Super + Ctrl + C"; submenu = "capture"; }
    { text = "Tools  ›"; submenu = "tools"; }
    { text = "Setup  ›"; submenu = "setup"; keywords = [ "settings" "configure" ]; }
    { text = "System Updates  ›"; subtext = "Super + U"; submenu = "updates"; }
    { text = "Security  ›"; submenu = "security"; }
    { text = "Keyboard shortcuts"; subtext = "Super + K"; value = "show-hotkey-overlay"; keywords = [ "help" "hotkeys" "keybindings" ]; }
    { text = "System  ›"; subtext = "Super + Esc"; submenu = "system"; keywords = [ "power" "session" ]; }
  ];
  capture = [
    { text = "Screenshot region"; subtext = "Print"; value = "screenshot"; keywords = [ "snip" "selection" "print screen" ]; }
    { text = "Screenshot window"; subtext = "Alt + Print"; value = "screenshot-window"; }
    { text = "Screenshot entire screen"; subtext = "Ctrl + Print"; value = "screenshot-screen"; }
    { text = "Copy text from screen (OCR)"; subtext = "Super + Ctrl + Print"; value = "spawn -- desktop-copy text"; keywords = [ "ocr" "extract" "scan" ]; }
    { text = "Pick a colour"; subtext = "Super + Print"; value = "spawn -- desktop-copy colour"; keywords = [ "color" "hex" "eyedropper" ]; }
  ];
  tools = [
    { text = "Copy an emoji"; subtext = "Super + Ctrl + E"; value = "spawn -- walker --provider symbols"; }
    { text = "tmux shortcuts"; subtext = "Super + Alt + K"; value = "spawn -- terminal-shortcuts tmux"; keywords = [ "tdl" "hotkeys" "keybindings" ]; }
    { text = "Herdr shortcuts"; subtext = "Super + Ctrl + K"; value = "spawn -- terminal-shortcuts herdr"; keywords = [ "hdl" "hotkeys" "keybindings" ]; }
    { text = "System resources"; value = "spawn -- resources"; keywords = [ "monitor" "processes" "cpu" "memory" ]; }
    { text = "System services"; value = "spawn -- foot isd"; keywords = [ "isd" "systemd" "timers" ]; }
    { text = "System logs"; value = "spawn -- kjournaldbrowser"; keywords = [ "journal" "kjournaldbrowser" ]; }
    { text = "Disk usage"; value = "spawn -- baobab"; keywords = [ "baobab" "space" "storage" ]; }
    {
      text = "Disk health";
      subtext = if smart then "System drive · SMART" else "Btrfs error counts";
      value = terminal (if smart then "sudo smartctl -H -A ${lib.escapeShellArg disk}" else "btrfs device stats /");
      keywords = if smart then [ "smartctl" "ssd" "nvme" ] else [ "btrfs" "errors" ];
    }
    { text = "Toggle the bar"; subtext = "Super + Shift + Space"; value = "spawn -- ashell msg toggle-visibility"; keywords = [ "ashell" "panel" ]; }
  ];
  setup = [
    { text = "Wallpaper"; value = guide "Wallpaper"; keywords = [ "background" "appearance" ]; }
  ] ++ lib.optional osConfig.networking.networkmanager.enable {
    text = "Network settings";
    value = "spawn -- foot nmtui";
    keywords = [ "wifi" "wireless" "ethernet" "nmtui" ];
  } ++ [
    { text = "Audio mixer"; value = "spawn -- foot wiremix"; keywords = [ "microphone" "volume" "speakers" "pipewire" "wiremix" ]; }
    { text = "Displays"; value = "spawn -- ${lib.getExe pkgs.nwg-displays}"; keywords = [ "scale" "monitor" "resolution" "nwg-displays" ]; }
    { text = "Keyboard layout"; value = if lib.hasInfix "," layouts then "switch-layout next" else guide "Keyboard"; keywords = [ "language" "xkb" ]; }
    { text = "Bluetooth"; value = if osConfig.hardware.bluetooth.enable then "spawn -- foot bluetui" else guide "Bluetooth"; keywords = [ "pair" "headphones" ]; }
    { text = "Backups"; value = guide "Backups"; keywords = [ "restic" "restore" ]; }
    { text = "Sign in to GitHub"; value = terminal "gh auth login --hostname github.com --git-protocol https --web"; keywords = [ "login" "gh" ]; }
    { text = "Personal configuration"; value = guide "Personal"; keywords = [ "home manager" "packages" "preferences" ]; }
  ];
  updates = [
    {
      text = "Last update status";
      # Nix logs "using cached version" at info priority, even on a successful rebuild.
      value = terminal "journalctl -u nixos-upgrade.service -I --no-hostname --no-pager -g 'nixos upgrade|cached|error|fail'";
      keywords = [ "result" "success" "failure" "warnings" ];
    }
    { text = "Update NixOS and applications"; value = terminal "sudo systemctl --verbose --output=cat start nixos-upgrade.service"; keywords = [ "upgrade" ]; }
    { text = "Update schedule"; value = terminal "systemctl list-timers --all nixos-upgrade.timer"; }
    { text = "Update log"; value = terminal "journalctl -eu nixos-upgrade.service"; }
    { text = "System generations"; value = terminal "nixos-rebuild list-generations"; }
    { text = "Package changes"; value = terminal "nvd history"; keywords = [ "nvd" "versions" ]; }
    { text = "Package dependencies"; value = "spawn -- foot nix-tree /run/current-system"; keywords = [ "nix-tree" "store" ]; }
  ];
  security = [
    { text = "Secure Boot"; value = terminal "sbctl status"; }
    { text = "Disk encryption"; value = terminal "lsblk -f"; keywords = [ "luks" ]; }
    { text = "Firewall"; value = terminal "systemctl status ${firewall}"; }
    { text = "Incoming SSH"; value = terminal "systemctl status sshd.service sshd.socket"; }
    { text = "TPM 2.0"; value = terminal "systemd-analyze has-tpm2"; }
    { text = "Service isolation"; value = terminal "systemd-analyze security"; }
    { text = "Full security audit"; value = terminal "sudo -i lynis audit system"; keywords = [ "lynis" "benchmark" ]; }
    { text = "Last security audit"; value = terminal "sudo cat /var/log/lynis.log"; }
  ];
  system = [
    { text = "Lock session"; subtext = "Super + Ctrl + L"; value = "spawn -- swaylock"; }
    { text = "Log out…"; subtext = "Super + Shift + E"; value = "spawn -- desktop-session logout"; keywords = [ "logout" "sign out" ]; }
    { text = "Restart…"; value = "spawn -- desktop-session restart"; keywords = [ "reboot" ]; }
    { text = "Shut down…"; value = "spawn -- desktop-session shutdown"; keywords = [ "poweroff" "shutdown" ]; }
  ];
}
