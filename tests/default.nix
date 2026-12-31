# Build the installation starters with disposable hardware. Nothing is activated.
let
  inherit (import <nixpkgs/lib>) hasInfix mkForce;

  # Exercise the separate logins recipe after checking the original operator.
  workstationLogins = { config, pkgs, ... }: {
    users.users.admin = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
    };
    users.users.operator.extraGroups = mkForce [ ];
    users.users.guest.isNormalUser = true;
    home-manager.users.guest = {
      home.stateVersion = "26.11";
      programs.opencode.enable = false;
    };

    # Check the built files: moving the plugin could leave a dangling link.
    system.checks = [
      (pkgs.runCommandLocal "check-herdr-opencode" { } ''
        set -x
        plugin=.config/opencode/plugins/herdr/tui.js
        test -s "${config.home-manager.users.operator.home-files}/$plugin"
        test ! -L "${config.home-manager.users.guest.home-files}/$plugin"
        test ! -e "${config.home-manager.users.guest.home-files}/$plugin"
        touch "$out"
      '')
    ];
  };

  serverLogin = { config, pkgs, ... }: {
    # Load the merged interactive settings in a fresh Bash for each login.
    system.checks = [
      (pkgs.runCommandLocal "check-server-opencode" { } ''
        set -x
        export BASH_ENV=${pkgs.writeText "bash-init" config.programs.bash.interactiveShellInit}
        USER=operator bash -c 'test "''${BASH_ALIASES[c]}" = opencode'
        USER=root bash -c '! alias c 2>/dev/null'
        USER=guest bash -c '! alias c 2>/dev/null'
        touch "$out"
      '')
    ];
  };

  check = profile: { desktop, dedicated, drives }:
    let
      # The generated scan doesn't exist here, and the unedited disk ID throws
      # on import. Substitute just those paths and the documented profile choice.
      fixture = m:
        if m == ../hardware-configuration.nix then ./hardware-configuration.nix
        else if m == ../disk-config.nix then import ../modules/disk.nix "/dev/disk/by-id/virtio-test"
        else if m == ../modules/profiles/enterprise.nix then profile
        else m;
      starter = args@{ ... }:
        let
          source = if desktop then import ../configuration.nix args else import ../server-configuration.nix;
        in source // { imports = map fixture source.imports; };
      system = import <nixpkgs/nixos/lib/eval-config.nix> {
        modules = [ starter ];
      };
      stock = system.config;
      changed = module: (system.extendModules { modules = [ module ]; }).config;
      c = changed (if desktop then workstationLogins else serverLogin);
      # An unrelated evaluation error must never count as a policy rejection.
      rejects = reason: module:
        let trial = changed module; in
        builtins.any (a: !a.assertion && hasInfix reason a.message) trial.assertions
        && !(builtins.tryEval trial.system.build.toplevel.drvPath).success;
      ssh = { services.openssh.enable = true; };
      withSSH = changed ssh;
      withoutNM = changed { networking.networkmanager.enable = false; };
      inherit (c.users.groups) wheel networkmanager;
      # A primary group need not list the user in its members.
      inGroup = group: login:
        let user = c.users.users.${login}; in
        user.group == group.name || builtins.elem user.name group.members;
      desktopUsers = [ "operator" "guest" ];
      inherit (c.home-manager.users) operator guest;
      installed = package: builtins.elem package c.environment.systemPackages;
      hasCode = user: builtins.elem system.pkgs.opencode user.home.packages;
      codeSettings =
        if desktop then operator.programs.opencode.settings
        else builtins.fromJSON c.environment.etc."opencode/opencode.json".text;
    in
    assert builtins.seq stock.system.build.toplevel.drvPath stock.users.users.operator.isNormalUser;
    assert builtins.elem "operator" stock.users.groups.wheel.members;
    assert desktop -> builtins.elem "operator" stock.users.groups.networkmanager.members;
    assert desktop -> !(builtins.elem "networkmanager" withoutNM.users.users.operator.extraGroups);
    assert !stock.services.openssh.authorizedKeysInHomedir && !stock.boot.initrd.network.ssh.enable;
    assert stock.security.sudo.enable && stock.security.sudo.wheelNeedsPassword;
    assert rejects "standard sudo" { security.sudo-rs.enable = true; };
    assert rejects "authenticate" { security.sudo.wheelNeedsPassword = mkForce false; };
    assert rejects "Initrd SSH" { boot.initrd.network.ssh.enable = true; };
    assert c.system.autoUpgrade.enable && !c.system.autoUpgrade.allowReboot;
    assert c.boot.loader.limine.secureBoot.enable && c.networking.firewall.enable;
    assert c.system.preSwitchChecks ? signLimine && c.boot.loader.limine.extraInstallCommands != "";
    assert c.nix.settings.sandbox == true && c.zramSwap.enable && c.swapDevices == [ ];
    assert rejects "manual unlock" { boot.initrd.luks.devices.cryptroot.keyFile = "/key"; };
    assert !c.services.openssh.enable && c.security.sudo.execWheelOnly == dedicated;
    assert if dedicated then
      rejects "SSH server" ssh && rejects "sudo execution" { security.sudo.execWheelOnly = mkForce false; }
    else builtins.seq withSSH.system.build.toplevel.drvPath (
      withSSH.services.openssh.enable
      && withSSH.services.openssh.authorizedKeysFiles == [ "/etc/ssh/authorized_keys.d/%u" ]
      && !withSSH.services.openssh.settings.PasswordAuthentication
      && !withSSH.services.openssh.settings.KbdInteractiveAuthentication
      && withSSH.services.openssh.settings.PermitRootLogin == "no"
    );
    assert c.services.gvfs.enable == drives && c.services.udisks2.enable == drives;
    assert desktop && !drives -> (
      rejects "GVfs" { services.gvfs.enable = true; services.udisks2.enable = mkForce false; }
      && rejects "UDisks2" { services.udisks2.enable = true; }
    );
    assert c.programs.niri.enable == desktop && (c ? home-manager) == desktop;
    assert desktop -> inGroup wheel "admin";
    assert desktop -> !(c.home-manager.users ? admin);
    assert desktop -> operator.services.swayidle.enable && guest.services.swayidle.enable;
    assert desktop -> !(builtins.any (inGroup wheel) desktopUsers);
    assert desktop -> !(builtins.any (inGroup networkmanager) desktopUsers);
    assert installed system.pkgs.smartmontools && !c.services.smartd.enable;
    assert installed system.pkgs.baobab == desktop;
    assert !(installed system.pkgs.opencode) && !(c.programs.bash.shellAliases ? c);
    assert (c.environment.etc ? "opencode/opencode.json") == !desktop;
    assert codeSettings.update == "disable" && codeSettings.share == "disabled";
    assert codeSettings.permissions == map (action: {
      inherit action;
      resource = "*";
      effect = "ask";
    }) [ "shell" "edit" "external_directory" ];
    assert if desktop then
      hasCode operator && operator.programs.bash.shellAliases.c == "opencode"
      && !hasCode guest && !(guest.programs.bash.shellAliases ? c)
    else builtins.elem system.pkgs.opencode c.users.users.operator.packages;
    c.system.build.toplevel;
in
{
  enterprise = check ../modules/profiles/enterprise.nix { desktop = true; dedicated = false; drives = true; };
  specialized = check ../modules/profiles/specialized.nix { desktop = true; dedicated = true; drives = true; };
  privileged = check ../modules/profiles/privileged.nix { desktop = true; dedicated = true; drives = false; };
  server = check ../modules/profiles/server.nix { desktop = false; dedicated = false; drives = false; };
}
