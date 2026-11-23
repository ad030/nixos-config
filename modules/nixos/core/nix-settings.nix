{
  flake.modules.nixos.nix-settings =
    {
      config,
      pkgs,
      ...
    }:
    {
      nix.settings = {
        experimental-features = [
          # enable nix flakes
          "nix-command"
          "flakes"
        ];
        auto-optimise-store = true;

        # make downloads and rebuilds faster
        http2 = false;
        http-connections = 64;
        max-substitution-jobs = 32;
      };

      # automatic garbage collection
      nix.gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 14d";
      };
    };
}
