{
  self,
  ...
}:
{
  flake.modules.nixos.reverse-proxy =
    {
      pkgs,
      ...
    }:
    {
      services.nginx = {
        enable = true;

        package = pkgs.nginxMainline;

        recommendedProxySettings = true;
        recommendedGzipSettings = true;
        recommendedOptimisation = true;
        recommendedTlsSettings = true;

        # max amount of data allowed to be sent
        # clientMaxBodySize = "100M";
      };

      networking.firewall = {
        allowedTCPPorts = [
          80
          443
        ];
      };
    };
}
