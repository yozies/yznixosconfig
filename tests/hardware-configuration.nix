{ modulesPath, ... }:
{
  # A generic build target. Each installation generates its own hardware scan.
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];
  nixpkgs.hostPlatform = "x86_64-linux";
}
