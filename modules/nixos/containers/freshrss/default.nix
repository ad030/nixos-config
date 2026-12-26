{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "freshrss";
  uid = 2005;

  # https://hub.docker.com/r/freshrss/freshrss
  image = {
    name = "docker.io/freshrss/freshrss";
    tag = "1.31.0";
    digest = "sha256:31b0acfcb8e11600aa6ce697ff8d9d7ea620c85d766e5e764f487b433d20d066";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "freshrss.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 8085;
  };

  directories = { };
in
{
  flake.modules.nixos."containers-${serviceName}" =
    {
      config,
      lib,
      pkgs,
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
          extraGroups = [
            "media"
          ];
        };
        groups.${serviceName}.gid = uid;
      };
      nix.settings.allowed-users = [ serviceName ];
      home-manager.users.${serviceName} = self.modules.homeManager."containers-${serviceName}";

      services.nginx.virtualHosts = {
        ${webui.subdomain} = {
          locations = {
            "/" = {
              proxyPass = webui.backend;
              recommendedProxySettings = true;
              extraConfig = auth.appendProtect "";
            };
            "/tinyauth" = auth.locationConfig;

            # exempt from auth protection
            "/api" = {
              proxyPass = "http://127.0.0.1:${toString ports.web}";
              recommendedProxySettings = true;
            };
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      sops.secrets."freshrss/env/ADMIN_PASSWORD" = {
        sopsFile = "${self}/secrets/containers.yaml";
        owner = serviceName;
      };
      sops.secrets."freshrss/env/ADMIN_API_PASSWORD" = {
        sopsFile = "${self}/secrets/containers.yaml";
        owner = serviceName;
      };

      sops.templates."freshrss.env" = {
        owner = serviceName;
        content = ''
          FRESHRSS_USER=--user admin --password ${
            config.sops.placeholder."freshrss/env/ADMIN_PASSWORD"
          } --api-password ${config.sops.placeholder."freshrss/env/ADMIN_API_PASSWORD"} --language en
        '';
      };

      # networking.firewall.allowedTCPPorts = [ 8085 ];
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
      xdg.dataFile."freshrss-extensions/.empty" = {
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
              # "8085:80/tcp"
            ];
            volumes = [
              "${config.xdg.dataHome}/${serviceName}:/var/www/FreshRSS/data"
              "${config.xdg.dataHome}/freshrss-extensions:/var/www/FreshRSS/extensions"
            ];
            environmentFile = [
              "${osConfig.sops.templates."freshrss.env".path}"
            ];
            environment = {
              TZ = "America/Toronto";
              CRON_MIN = "1,31";
              # nix complains about multiline string here
              FRESHRSS_INSTALL = lib.concatStringsSep " " [
                "--api-enabled"
                "--base-url https://${webui.subdomain}"
                "--default-user admin"
                "--language en"
              ];
              TRUSTED_PROXY = "192.168.8.201";
            };
            autoStart = true;
          };

        };
      };
    };
}
