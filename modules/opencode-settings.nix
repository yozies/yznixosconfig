let
  denyEdits = { action = "edit"; resource = "*"; effect = "deny"; };
  denyTools = { action = "*"; resource = "*"; effect = "deny"; };
in
{
  update = "disable"; # NixOS updates the package.
  share = "disabled";
  permissions = map (action: {
    inherit action;
    resource = "*";
    effect = "ask";
  }) [ "shell" "edit" "external_directory" ];

  # Global rules override built-in denials. Restore the edit limits
  # for Plan and Explore, and keep tools off for Title and Summary.
  agents = {
    plan.permissions = [
      denyEdits
      { action = "edit"; resource = "~/.opencode/plan/*"; effect = "ask"; }
    ];
    explore.permissions = [ denyEdits ];
    title.permissions = [ denyTools ];
    summary.permissions = [ denyTools ];
  };
}
