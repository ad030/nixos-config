{
  self,
  inputs,
  config,
  ...
}@top:
let
  serviceName = "forgejo";
  uid = 2019;

  # https://codeberg.org/forgejo/-/packages/container/forgejo
  image = {
    name = "codeberg.org/forgejo/forgejo";
    tag = "17.0.1-rootless";
    digest = "sha256:5ef02fbcf22beef56b8c844952ffad58cfe177b6f98e46e6abb5df90b88dc8d3";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "forgejo.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 8094;
    sshUnprivileged = 2222;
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
        ${webui.subdomain} = {
          locations = {
            "/" = {
              proxyPass = webui.backend;
              recommendedProxySettings = true;
              # extraConfig = auth.appendProtect "";
            };
            # "/tinyauth" = auth.locationConfig;
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      networking.firewall.interfaces = lib.genAttrs (interfaces.lan ++ interfaces.wg) (_: {
        allowedTCPPorts = [
          ports.sshUnprivileged
        ];
        allowedUDPPorts = [ ];
      });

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
            user = "1000:1000";
            userNS = "keep-id:uid=1000,gid=1000";
            volumes = [
              "${config.xdg.dataHome}/${serviceName}:/var/lib/gitea"
              "/etc/localtime:/etc/localtime:ro"
            ];
            ports = [
              "127.0.0.1:${toString ports.web}:3000/tcp"
              "${toString ports.sshUnprivileged}:2222/tcp"
            ];
            environment = {
              USER_UID = 1000;
              USER_GID = 1000;

              FORGEJO__server__DOMAIN = webui.subdomain;
              FORGEJO__server__SSH_DOMAIN = webui.subdomain;
              FORGEJO__server__ROOT_URL = "https://${webui.subdomain}";
            };
            autoStart = true;
          };
        };
      };
    };
}
