{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "paperless-ngx";
  uid = 2070;

  # https://github.com/paperless-ngx/paperless-ngx/pkgs/container/paperless-ngx/versions?filters%5Bversion_type%5D=tagged
  image = "ghcr.io/paperless-ngx/paperless-ngx"; # e.g. docker.io/slskd/slskd
  tag = "3.5.1"; # e.g. 0.26.1
  digest = "sha256:8508853b8a0f8394074260957d0be186c8c64f346973b24a7583de4580f306b9"; # sha256 hash

  domain = "home.4384381.xyz"; # base domain
  subdomain = "paperless-ngx.${domain}";
  backend = "http://127.0.0.1:${toString ports.web}";

  ports = {
    web = 8010;
  };

  directories = { };
in
{
  flake.modules.nixos."containers-${serviceName}" =
    {
      config,
      pkgs,
      lib,
      ...
    }:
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
              # extraConfig = auth.appendProtect "";
            };
            # "/tinyauth" = auth.locationConfig;
          };

          forceSSL = true;
          useACMEHost = domain;
        };
      };

      systemd.tmpfiles.settings."${serviceName}-config" = { };

      networking.firewall = {
        allowedTCPPorts = [ ];
        allowedUDPPorts = [ ];
        # open ports to lan and wireguard interfaces
        interfaces = lib.genAttrs (interfaces.lan ++ interfaces.wg) (_: {
          allowedTCPPorts = [ ];
          allowedUDPPorts = [ ];
        });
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
      xdg.dataFile = {
        "${serviceName}/.empty" = {
          text = "";
          force = true;
        };
        "${serviceName}/data/.empty" = {
          text = "";
          force = true;
        };
        "${serviceName}/media/.empty" = {
          text = "";
          force = true;
        };
        "${serviceName}/export/.empty" = {
          text = "";
          force = true;
        };
        "${serviceName}/consume/.empty" = {
          text = "";
          force = true;
        };
      };

      services.podman = {
        enable = true;
        containers = {
          ${serviceName} =
            let
              dataDir = "${config.xdg.dataHome}/${serviceName}";
            in
            {
              image = "${image}:${tag}@${digest}";
              network = [ "${serviceName}.network" ];
              user = "${toString osConfig.users.users.${serviceName}.uid}:${
                toString osConfig.users.groups.${serviceName}.gid
              }";
              ports = [
                "127.0.0.1:${ports.web}:8000"
              ];
              volumes = [
                "${dataDir}/data:" # service configuration
                "${dataDir}/media:"
                "${dataDir}/export:"
                "${dataDir}/consume:"
              ];
              environment = {
                PAPERLESS_REDIS = "redis://broker:6379";
                PAPERLESS_DBENGINE = "sqlite";
              };
              environmentFile = [ ];
              autoStart = true;
            };
          "broker" = {
            image = "docker.io/valkey/valkey:9.2.0-alpine@sha256:c8e2d17498838af5d91e12eb7c11220b3434a7b7131a333e3af52ad5e0b80882";
            network = [ "${serviceName}.network" ];
            volumes = [
              "redisdata:/data"
            ];
            autoStart = true;
          };
        };
      };
    };

}
