{
  self,
  inputs,
  ...
}:

{
  flake.modules.homeManager.discord = {
    programs.discord = {
      enable = true;
    };

    programs.vesktop = {
      # vesktop provides a warning specifically for nixos
      # nixpkgs version is outdated and broken, do not use
      enable = false;

      settings = {
        arRPC = true;
        splashTheming = true;
        staticTitle = true;
        discordBranch = "stable";
      };

      vencord.settings = {
        MessageLogger = {
          enabled = true;
          ignoreSelf = true;
        };

        FakeNitro.enabled = true;
      };
    };
  };
}
