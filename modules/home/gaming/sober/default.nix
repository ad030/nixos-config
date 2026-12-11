{
  self,
  inputs,
  ...
}:
{

  flake.modules.homeManager.sober = {
    imports = with self.modules.homeManager; [
      flatpak
    ];
    services.flatpak.packages = [
      {
        appId = "org.vinegarhq.Sober";
        origin = "flathub";
      }
    ];
  };
}
