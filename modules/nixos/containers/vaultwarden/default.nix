{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "vaultwarden";
  uid = 2008;

  # https://hub.docker.com/r/vaultwarden/server
  image = {
    name = "docker.io/vaultwarden/server";
    tag = "1.38.0";
    digest = "sha256:56a42f2a8c00a9cdc4ba9e4bcbbe752799d2fa602544b380aa487ca1013ff950";
  };

  domain = "home.4384381.xyz";
  subdomain = "vaultwarden.${domain}";
  backend = "http://127.0.0.1:${toString ports.web}";

  ports = {
    web = 8222;
  };

  directories = { };
in
{
  flake.modules.nixos."containers-${serviceName}" =
    { config, lib, ... }:
    let
      interfaces = {
        lan = builtins.attrNames config.networking.interfaces;
        wg = builtins.attrNames config.networking.wireguard.interfaces;
      };
      auth = top.config.flake.lib.nginx-tinyauth;
    in
    {
      imports = with top.config.flake.modules.nixos; [
        containers
      ];

      # needed for setting up rootless podman containers
      users = {
        users.${serviceName} = {
          inherit uid;
          isNormalUser = true;
          linger = true;
          group = serviceName;
        };
        groups.${serviceName}.gid = uid;
      };
      nix.settings.allowed-users = [ serviceName ];
      home-manager.users.${serviceName}.imports = [
        self.modules.homeManager."containers-${serviceName}"
      ];

      services.nginx.virtualHosts = {
        ${subdomain} = {
          locations = {
            "/" = {
              proxyPass = backend;
              recommendedProxySettings = true;
              proxyWebsockets = true;
            };
          };

          forceSSL = true;
          useACMEHost = domain;
        };
      };

      sops.secrets."vaultwarden/env" = {
        sopsFile = "${self}/secrets/containers.yaml";
        owner = serviceName;
      };
    };

  flake.modules.homeManager."containers-${serviceName}" =
    {
      config,
      lib,
      osConfig,
      pkgs,
      ...
    }:
    {
      home.username = serviceName;
      home.homeDirectory = "/home/${serviceName}";
      home.stateVersion = "26.05";

      # generate xdg directories
      xdg.dataFile."${serviceName}/.empty" = {
        text = "";
        force = true;
      };

      services.podman = {
        enable = true;
        containers = {
          ${serviceName} = {
            image = "${image.name}:${image.tag}@${image.digest}";
            ports = [
              "127.0.0.1:${toString ports.web}:80/tcp"
            ];
            volumes = [
              "${config.xdg.dataHome}/${serviceName}:/data"
            ];
            environment = {
              DOMAIN = "https://${subdomain}";
              ROCKET_LOG = "critical";
            };
            environmentFile = [
              "${osConfig.sops.secrets."vaultwarden/env".path}"
            ];
            autoStart = true;
          };
        };
      };
    };
}
