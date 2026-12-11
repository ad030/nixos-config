{ self, inputs, ... }:
{
  flake.modules.homeManager.flatpak = {
    imports = [
      # inputs.d-flatpak.homeModules.default
      inputs.nix-flatpak.homeManagerModules.nix-flatpak
    ];
    services.flatpak = {
      enable = true;
      remotes = [
        {
          name = "flathub";
          location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        }
        {
          name = "flathub-beta";
          location = "https://flathub.org/beta-repo/flathub-beta.flatpakrepo";
        }
      ];

      # auto update flatpak packages
      update.auto = {
        enable = true;
        onCalendar = "weekly"; # Default value
      };
    };
  };

  flake.modules.nixos.flatpak = {
    services.flatpak.enable = true;

    home-manager.sharedModules = [
      self.modules.homeManager.flatpak
    ];
  };
}
