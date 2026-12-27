{
  self,
  inputs,
  config,
  lib,
  ...
}:
let
  name = "";
  nixpkgs = inputs.nixpkgs;
  hostPlatform = "x86_64-linux";
in
{
  flake.nixosConfigurations."microvm-${name}" = nixpkgs.lib.nixosSystem {
    modules = [
      inputs.microvm.nixosModules.microvm
      {
        networking.hostName = name;
        nixpkgs.hostPlatform = hostPlatform;
        microvm.hypervisor = "qemu";
      }
    ];
  };
}
