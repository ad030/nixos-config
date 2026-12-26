{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "qbittorrent";
  uid = 2007;

  # https://hub.docker.com/r/linuxserver/qbittorrent
  image = {
    name = "lscr.io/linuxserver/qbittorrent";
    tag = "5.3.0";
    digest = "sha256:75ecbb1c89ab7b0a21c4bde40b4820e4f1649d2d56d83b91913422155e8d2a5f";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "qbittorrent.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 8090;
    torrent = 6881;
  };

  directories = {
    downloadsIncomplete = "/srv/downloads/qbittorrent";
    downloadsComplete = "/srv/media/tank/Downloads/qbittorrent/media";
    backupsTorrent = "/srv/backup/qbittorrent/torrent-files";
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
          ];
        };
        groups.${serviceName}.gid = uid;
      };
      nix.settings.allowed-users = [ serviceName ];
      home-manager.users.${serviceName}.imports = [
        self.modules.homeManager."containers-${serviceName}"
      ];

      systemd.tmpfiles.settings."qbittorrent-config" = {
        ${directories.downloadsIncomplete}.d = {
          user = serviceName;
          group = "media";
          mode = "2775";
        };
        ${directories.downloadsComplete}.d = {
          user = serviceName;
          group = "media";
          mode = "2775";
        };
        ${directories.backupsTorrent}.d = {
          user = serviceName;
          group = "media";
          mode = "2775";
        };
      };

      services.nginx.virtualHosts = {
        ${webui.subdomain} = {
          locations = {
            "/" = {
              proxyPass = webui.backend;
              recommendedProxySettings = true;
              extraConfig = auth.appendProtect "";
            };
            "/tinyauth" = auth.locationConfig;
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      networking.firewall = {
        allowedTCPPorts = [
          ports.torrent
        ];
        allowedUDPPorts = [
          ports.torrent
        ];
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
            userNS = "keep-id";
            volumes = [
              "${config.xdg.dataHome}/${serviceName}:/config"

              "${directories.downloadsComplete}:/downloads/complete"
              "${directories.downloadsIncomplete}:/downloads/incomplete"
              "${directories.backupsTorrent}:/torrent-files"
            ];
            ports = [
              "127.0.0.1:${toString ports.web}:8080/tcp"
              # "${toString ports.web}:8080/tcp"

              "${toString ports.torrent}:6881/tcp"
              "${toString ports.torrent}:6881/udp"
            ];
            environment = {
              PUID = "${toString osConfig.users.users.${serviceName}.uid}";
              PGID = "${toString osConfig.users.groups.media.gid}";
              # LEGAL_NOTICE = "confirm";
              TORRENTING_PORT = "6881";
              WEBUI_PORT = "8080";
              TZ = "America/Toronto";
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
