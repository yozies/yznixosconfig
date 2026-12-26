{ role }:
let
  inherit (import <nixpkgs/lib>) filterAttrs hasInfix mkForce;
  eval = modules: import <nixpkgs/nixos/lib/eval-config.nix> { inherit modules; };
  starter = extra: eval ([ <starter/configuration.nix> ] ++ extra);
  base = starter [ ];
  stock = base.config;
  desktop = role == "workstation";
  saw = <starter/modules/security/specialized.nix>;
  paw = <starter/modules/security/privileged.nix>;
  plainDisk = { device = "/dev/vdb1"; fsType = "ext4"; };
  hasOpenCode = user:
    builtins.elem base.pkgs.opencode user.home.packages
    && user.programs.bash.shellAliases.c == "opencode"
    && user.programs.opencode.settings == stock.home-manager.users.operator.programs.opencode.settings;

  # A broken import or an unrelated failure must not count as a policy rejection.
  rejects = reason: modules:
    let c = (starter modules).config; in
    builtins.any (check: !check.assertion && hasInfix reason check.message) c.assertions
    && !(builtins.tryEval c.system.build.toplevel.drvPath).success;
  system = c:
    let
      disk = c.disko.devices.disk.system;
      mounted = path: subvolume:
        c.fileSystems.${path}.device == "/dev/mapper/cryptroot"
        && builtins.elem "subvol=${subvolume}" c.fileSystems.${path}.options;
    in
    assert !disk.destroy;
    assert c.fileSystems."/boot".device == "${disk.device}-part1";
    assert c.boot.initrd.luks.devices.cryptroot.device == "${disk.device}-part2";
    assert mounted "/" "@" && mounted "/home" "@home" && mounted "/nix" "@nix";
    assert c.boot.loader.limine.secureBoot.enable;
    assert c.zramSwap.enable && c.services.zram-generator.enable;
    assert c.swapDevices == [ ];
    assert c.system.autoUpgrade.enable && !c.system.autoUpgrade.allowReboot;
    assert !(c.systemd.timers ? restic-backups-machine);
    assert c.networking.firewall.enable && c.security.sudo.wheelNeedsPassword;
    assert c.programs.niri.enable == desktop;
    assert !c.programs.xwayland.enable;
    # OpenCode and its shortcut belong to enrolled accounts only.
    assert !(builtins.elem base.pkgs.opencode c.environment.systemPackages);
    assert !(c.environment.shellAliases ? c);
    c.system.build.toplevel;

  dedicated = { policy, desktopDrives }:
    let c = (starter [ policy ]).config; in
    assert c.security.sudo.execWheelOnly;
    assert !c.services.openssh.enable;
    assert !(builtins.elem 22 c.networking.firewall.allowedTCPPorts);
    assert c.services.gvfs.enable == desktopDrives && c.services.udisks2.enable == desktopDrives;
    assert builtins.all hasOpenCode (builtins.attrValues c.home-manager.users);
    (system c).drvPath;
in
{
  stock =
    assert stock.disko.devices.disk.system.device == "/dev/disk/by-id/virtio-test";
    assert stock.programs.git.enable && stock.programs.git.package == base.pkgs.gitMinimal;
    assert builtins.attrNames (filterAttrs (_: u: u.isNormalUser) stock.users.users) == [ "operator" ];
    assert !stock.services.openssh.enable && !(builtins.elem 22 stock.networking.firewall.allowedTCPPorts);
    assert !stock.services.openssh.authorizedKeysInHomedir;
    assert !desktop || stock.home-manager.users.operator.services.swayidle.enable;
    assert !desktop || hasOpenCode stock.home-manager.users.operator;
    system stock;

  withSSH =
    let
      c = (eval [
        <fixture/source/configuration.nix>
        {
          services.openssh.enable = true;
          services.openssh.settings.AllowUsers = [ "operator" ];
          users.users.operator.openssh.authorizedKeys.keyFiles = [ <fixture/test.pub> ];
        }
      ]).config;
    in
    assert c.services.openssh.enable && !c.services.openssh.settings.PasswordAuthentication;
    assert !c.services.openssh.settings.KbdInteractiveAuthentication;
    assert c.services.openssh.settings.PermitRootLogin == "no";
    assert c.services.openssh.settings.AllowUsers == [ "operator" ];
    assert builtins.elem 22 c.networking.firewall.allowedTCPPorts;
    system c;

  # Test the merged service scripts in a sandbox without using real channels.
  updates = base.pkgs.runCommandLocal "check-${role}-updates" {
    inherit (stock.systemd.services.nixos-upgrade) preStart postStart postStop;
    checkAge = stock.systemd.services.nixos-upgrade-check.script;
  } (builtins.readFile ./updates.sh);

  releases = base.pkgs.runCommandLocal "check-signed-configuration-releases" {
    nativeBuildInputs = with base.pkgs; [ gitMinimal openssh util-linux ];
    updater = ../modules/update-config.sh;
  } (builtins.readFile ./config-releases.sh);

  upgradeFlags = base.pkgs.writeText "upgrade-flags"
    (base.pkgs.lib.concatLines stock.system.autoUpgrade.flags);

  operatorHome = stock.home-manager.users.operator.home.activationPackage;

  # Inspect the packaged CLI's merged rules in the build sandbox. Global
  # prompts must not turn Plan's or Explore's edit denials into approvals.
  openCode = base.pkgs.runCommandLocal "check-opencode" {
    nativeBuildInputs = with base.pkgs; [ opencode jq ];
    settings = stock.home-manager.users.operator.xdg.configFile."opencode/opencode.json".source;
  } ''
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME/.config/opencode"
    ln -s "$settings" "$HOME/.config/opencode/opencode.json"
    jq -e '.share == "disabled" and .update == "disable"' "$settings"
    opencode debug agents --standalone > agents.json
    jq -e '
      def rule($action):
        [.permissions[] | select((.action == "*" or .action == $action) and .resource == "*")][-1].effect;
      map({key: .id, value: [rule("shell"), rule("edit"), rule("external_directory")]})
      | from_entries
      | .build == ["ask", "ask", "ask"] and .general == .build
        and .plan == ["ask", "deny", "ask"] and .explore == .plan
        and .title == ["deny", "deny", "deny"] and .summary == .title
    ' agents.json > "$out"
  '';

  additionalStorage =
    let
      c = (starter [
        <starter/modules/backups.nix>
        {
          boot.initrd.luks.devices.data.device = "/dev/vdb1";
          fileSystems."/srv/data" = { device = "/dev/mapper/data"; fsType = "ext4"; };
          swapDevices = [ { device = "/swap/swapfile"; size = 4096; priority = 1; } ];
          services.restic.backups.machine.paths = [ "/srv/data" ];
        }
      ]).config;
      backup = c.services.restic.backups.machine;
    in
    assert c.zramSwap.priority > (builtins.head c.swapDevices).priority;
    assert hasInfix "/swap/swapfile none swap" c.environment.etc.fstab.text;
    assert builtins.all (path: builtins.elem path backup.paths) [ "/etc/nixos" "/home" "/srv/data" ];
    assert !backup.initialize && backup.pruneOpts == [ ];
    assert c.systemd.timers.restic-backups-machine.timerConfig.Persistent;
    c.system.build.toplevel.drvPath;

  specialized = dedicated {
    policy = saw;
    desktopDrives = true;
  };

  privileged = dedicated {
    policy = paw;
    desktopDrives = false;
  };

  personal =
    let
      monitor = { key = "prefix+alt+m"; type = "popup"; command = "btm"; };
      c = (starter [
        ({ pkgs, ... }: {
          home-manager.users.operator = {
            imports = [ ../home.nix ];
            home.packages = [ pkgs.jq ];
            programs.foot.settings.main.pad = "6x6";
            programs.opencode.enable = false;
            programs.herdr.settings.keys = {
              prefix = "ctrl+b";
              command = [ monitor ];
            };
            programs.tmux = {
              historyLimit = 10000;
              plugins = [ pkgs.tmuxPlugins.resurrect ];
            };
          };
          users.users.guest.isNormalUser = true;
          home-manager.users.guest.home.stateVersion = "26.11";
        })
      ]).config;
      inherit (c.home-manager.users) operator guest;
      tmuxConfig = user: user.xdg.configFile."tmux/tmux.conf".text;
    in
    assert operator.programs.foot.settings.main.pad == "6x6";
    assert guest.programs.foot.settings.main.pad == "8x8 center";
    assert !(builtins.elem base.pkgs.opencode operator.home.packages);
    assert !(operator.programs.bash.shellAliases ? c);
    assert !(operator.xdg.configFile ? "opencode/opencode.json");
    assert hasOpenCode guest;
    assert operator.programs.herdr.settings.keys.prefix == "ctrl+b";
    assert guest.programs.herdr.settings.keys.prefix == "ctrl+space";
    assert operator.programs.herdr.settings.keys.split_vertical == guest.programs.herdr.settings.keys.split_vertical;
    assert operator.programs.herdr.settings.keys.command == guest.programs.herdr.settings.keys.command ++ [ monitor ];
    assert operator.programs.tmux.historyLimit == 10000;
    assert guest.programs.tmux.historyLimit == c.programs.tmux.historyLimit;
    assert hasInfix "resurrect.tmux" (tmuxConfig operator);
    assert !(hasInfix "resurrect.tmux" (tmuxConfig guest));
    assert builtins.elem base.pkgs.jq operator.home.packages;
    assert !(builtins.elem base.pkgs.jq guest.home.packages);
    assert operator.services.swayidle.enable && guest.services.swayidle.enable;
    (system c).drvPath;

  rejected =
    assert builtins.all (device: !(builtins.tryEval (import <starter/modules/disk.nix> device)).success)
      [ "/dev/vda" "/dev/disk/by-id/virtio-test-part2" "/dev/disk/by-id/<disk-id>" ];
    assert rejects "firewall" [ { networking.firewall.enable = mkForce false; } ];
    assert rejects "authenticate" [ { security.sudo.wheelNeedsPassword = mkForce false; } ];
    assert rejects "sandbox" [ { nix.settings.sandbox = mkForce false; } ];
    assert rejects "SSH must reject" [
      {
        services.openssh.enable = true;
        services.openssh.settings.PasswordAuthentication = mkForce true;
      }
    ];
    assert rejects "Secure Boot" [ { boot.loader.limine.secureBoot.enable = mkForce false; } ];
    assert rejects "LUKS" [ { boot.initrd.luks.devices = mkForce { }; } ];
    assert rejects "manual unlock" [ { boot.initrd.luks.devices.cryptroot.keyFile = "/key"; } ];
    assert rejects "manual unlock" [ { boot.initrd.luks.devices.cryptroot.tryEmptyPassphrase = true; } ];
    assert rejects "manual unlock" [
      { boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = [ "tpm2-device=auto" ]; }
    ];
    assert rejects "LUKS" [ { fileSystems."/".device = mkForce "/dev/vda2"; } ];
    assert rejects "/home must" [ { fileSystems."/home".device = mkForce "/dev/mapper/unrelated"; } ];
    assert rejects "/nix must" [ { fileSystems."/nix".device = mkForce "/dev/vda3"; } ];
    assert rejects "/var/lib/sbctl must" [
      { fileSystems.keys = plainDisk // { mountPoint = "/var/lib/sbctl"; }; }
    ];
    assert rejects "/var/lib/sbctl/keys must" [ { fileSystems."/var/lib/sbctl/keys" = plainDisk; } ];
    assert rejects "/home/operator must" [ { fileSystems."/home/operator" = plainDisk; } ];
    assert rejects "/home must" [
      {
        fileSystems."/home".enable = false;
        fileSystems.users = plainDisk // { mountPoint = "/home"; };
      }
    ];
    assert rejects "root Btrfs" [ { fileSystems."/".fsType = mkForce "ext4"; } ];
    assert rejects "Disk swap" [ { swapDevices = [ { device = "/dev/vda3"; } ]; } ];
    assert rejects "disk writeback" [ { zramSwap.writebackDevice = "/dev/vda3"; } ];
    assert rejects "/swap must" [ { fileSystems."/swap" = plainDisk; } ];
    assert !desktop || rejects "SSH server" [ saw { services.openssh.enable = true; } ];
    assert !desktop || rejects "SSH server" [ paw { services.openssh.enable = mkForce true; } ];
    assert !desktop || rejects "sudo execution" [ paw { security.sudo.execWheelOnly = mkForce false; } ];
    assert !desktop || rejects "GVfs" [ paw { services.gvfs.enable = mkForce true; } ];
    assert !desktop || rejects "UDisks2" [ paw { services.udisks2.enable = true; } ];
    true;
}
