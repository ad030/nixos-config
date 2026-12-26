{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "navidrome";
  uid = 2006;

  # https://hub.docker.com/r/deluan/navidrome
  image = {
    name = "docker.io/deluan/navidrome";
    tag = "0.65.0";
    digest = "sha256:9e53a54af883627d7c4ca54a7a11c804e4b89844544eb715656fa93badce0ce4";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "navidrome.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 4533;
  };

  directories = {
    music = "/srv/media/tank/Music";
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
        ${webui.subdomain} = {
          locations = {
            "/" = {
              proxyPass = webui.backend;
              recommendedProxySettings = true;
              extraConfig = auth.appendProtect "";
            };
            "/tinyauth" = auth.locationConfig;

            # exempt from auth protection
            "/rest" = {
              proxyPass = webui.backend;
              recommendedProxySettings = true;
            };
            "/auth" = {
              proxyPass = webui.backend;
              recommendedProxySettings = true;
            };
            "/api" = {
              proxyPass = webui.backend;
              recommendedProxySettings = true;
            };
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      networking.firewall = {
        interfaces = lib.genAttrs (interfaces.lan ++ interfaces.wg) (_: {
          allowedTCPPorts = [
            ports.web
          ];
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
              "${toString ports.web}:4533/tcp"
            ];
            volumes = [
              "${config.xdg.dataHome}/${serviceName}:/data"

              "${directories.music}:/music:ro"
            ];
            environment = {
              ND_BASEURL = "http://${webui.subdomain}";
              ND_PORT = "4533";
              ND_DATAFOLDER = "/data";
              ND_MUSICFOLDER = "/music";
            };
            autoStart = true;

            extraConfig = {
              Unit = {
                # don't start container before drive is mounted
                After = [ "srv-media-tank.mount" ];
                # stop container on unmount
                BindsTo = [ "srv-media-tank.mount" ];
                # skip container start if not mounted
                ConditionPathIsMountPoint = "/srv/media/tank";
              };
              # start container when mount shows up
              Install.WantedBy = [ "srv-media-tank.mount" ];
            };
          };
        };
      };
    };
}
