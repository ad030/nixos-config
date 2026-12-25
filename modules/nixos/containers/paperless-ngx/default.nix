{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "paperless";
  uid = 2070;

  # https://github.com/paperless-ngx/paperless-ngx/pkgs/container/paperless-ngx/versions?filters%5Bversion_type%5D=tagged
  image = {
    name = "ghcr.io/paperless-ngx/paperless-ngx"; # e.g. docker.io/slskd/slskd
    tag = "3.5.1"; # e.g. 0.26.1
    digest = "sha256:8508853b8a0f8394074260957d0be186c8c64f346973b24a7583de4580f306b9"; # sha256 hash
  };

  domain = "home.4384381.xyz"; # base domain
  subdomain = "paperless.${domain}";
  backend = "http://127.0.0.1:${toString ports.web}";

  ports = {
    web = 8010;
  };

  directories = {
    export = "/srv/exports/${serviceName}";
    consume = "/srv/consume/${serviceName}";
  };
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
              proxyWebsockets = true;
              extraConfig = ''
                client_max_body_size 500M;
              '';
              # extraConfig = auth.appendProtect "";
            };
            # "/tinyauth" = auth.locationConfig;
          };

          forceSSL = true;
          useACMEHost = domain;
        };
      };

      systemd.tmpfiles.settings."${serviceName}-config" = {
        ${directories.consume}.d = {
          user = serviceName;
          group = serviceName;
          mode = "0770";
        };
        ${directories.export}.d = {
          user = serviceName;
          group = serviceName;
          mode = "0750";
        };
      };

      sops.secrets."paperless/env" = {
        sopsFile = "${self}/secrets/containers.yaml";
        owner = serviceName;
      };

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
      };

      services.podman = {
        enable = true;

        networks.${serviceName} = { };

        containers = {
          ${serviceName} =
            let
              dataDir = "${config.xdg.dataHome}/${serviceName}";
              uid = osConfig.users.users.${serviceName}.uid;
              gid = osConfig.users.groups.${serviceName}.gid;
            in
            {
              image = "${image.name}:${image.tag}@${image.digest}";
              network = [ "${serviceName}.network" ];
              user = "${toString uid}:${toString gid}";
              userNS = "keep-id";
              ports = [
                "127.0.0.1:${toString ports.web}:8000"
              ];
              volumes = [
                "${dataDir}/data:/usr/src/paperless/data" # service configuration
                "${dataDir}/media:/usr/src/paperless/media"
                "${directories.export}:/usr/src/paperless/export"
                "${directories.consume}:/usr/src/paperless/consume"
              ];
              environment = {
                PAPERLESS_REDIS = "redis://broker:6379";
                PAPERLESS_DBENGINE = "sqlite";
                PAPERLESS_URL = "https://${subdomain}";
                PAPERLESS_TIME_ZONE = "America/Toronto";
                PAPERLESS_FILENAME_FORMAT = "{{ created_year }}/{{ correspondent }}/{{ doc_pk }} {{ title }}";
              };
              environmentFile = [
                "${osConfig.sops.secrets."paperless/env".path}"
              ];
              autoStart = true;
              extraConfig = {
                Unit = {
                  Requires = [ "podman-broker.service" ];
                  After = [ "podman-broker.service" ];
                };
              };
            };

          "broker" =
            let
              image = {
                name = "docker.io/valkey/valkey";
                tag = "9.2.2-alpine";
                digest = "sha256:63acba13b60aa26caba528dd1db935fc635607daf043cd49f76162187059784c";
              };
            in
            {
              image = "${image.name}:${image.tag}@${image.digest}";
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
