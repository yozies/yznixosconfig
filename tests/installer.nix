let
  images = (import <nixpkgs/nixos> { configuration = <media/installer.nix>; }).config.system.build.images;
  iso = images.iso-installer.passthru.config;
  hasPackage = name: builtins.any (p: p.pname or "" == name) iso.environment.systemPackages;
in
assert builtins.any (file: file.target == "/platform.tar" && file.source == <media/platform.tar>) iso.isoImage.contents;
assert !iso.services.openssh.enable;
assert iso.swapDevices == [ ];
assert iso.console.keyMap == "uk";
assert iso.system.tools.nixos-install.enable;
assert iso.system.tools.nixos-enter.enable;
assert iso.environment.etc."RECOVERY.md".source == <media/RECOVERY.md>;
assert iso.environment.shellAliases.rescue == "less /etc/RECOVERY.md";
assert hasPackage "restic" && hasPackage "sbctl";
iso.system.build.image.drvPath
