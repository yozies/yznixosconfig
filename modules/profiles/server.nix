{
  imports = [ ../common.nix ];
  environment.etc."lynis/custom.prf".text = "machine-role=server\n";
}
