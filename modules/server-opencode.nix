user:
{ lib, pkgs, ... }:
{
  users.users.${user}.packages = [ pkgs.opencode ];

  # NixOS shellAliases would also give the shortcut to root and other logins.
  programs.bash.interactiveShellInit = ''
    if [[ $USER == ${lib.escapeShellArg user} ]]; then
      alias c=opencode
    fi
  '';

  environment.etc."opencode/opencode.json".text =
    builtins.toJSON (import ./opencode-settings.nix);
}
