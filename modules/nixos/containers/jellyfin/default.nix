{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "jellyfin";
  uid = 2002;

  # https://hub.docker.com/r/jellyfin/jellyfin
  image = {
    name = "docker.io/jellyfin/jellyfin";
    tag = "12.4";
    digest = "sha256:fea863d0cd9ec445985d9c75fc6ed64e38a1d2766cf0c250a33d553f4fc1b771";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "jellyfin.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 8096;
  };

  directories = {
    movies = "/srv/media/tank/Movies";
    shows = "/srv/media/tank/Shows";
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
          extraGroups = [
            "media"
            "render"
            "video"
          ];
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
              proxyWebsockets = true;
            };
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      hardware.graphics.enable = true;

      networking.firewall.interfaces = lib.genAttrs (interfaces.lan ++ interfaces.wg) (_: {
        allowedTCPPorts = [
          ports.web
        ];
        allowedUDPPorts = [ ];
      });
    };

  flake.modules.homeManager."containers-${serviceName}" =
    {
      config,
      lib,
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
              "${toString ports.web}:8096/tcp"
            ];
            volumes = [
              "${config.xdg.dataHome}/${serviceName}:/config:rw"
              "jellyfin-cache:/cache:rw"

              "${directories.movies}:/media/movies:ro"
              "${directories.shows}:/media/shows:ro"
            ];
            devices = [ "/dev/dri/renderD128:/dev/dri/renderD128" ];
            extraPodmanArgs = [ "--group-add=keep-groups" ];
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
