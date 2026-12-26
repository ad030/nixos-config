{
  self,
  config,
  inputs,
  ...
}@top:
let
  serviceName = "aria2";
  uid = 2020;

  # https://hub.docker.com/r/wahyd4/aria2-ui
  image = {
    name = "docker.io/wahyd4/aria2-ui";
    tag = "6.6.0";
    digest = "sha256:a0045f84030fa54720a7be3be76d1a05581bfa72c6475ca629eb72c4720b392d";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "aria2.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 8098;
  };

  directories = {
    downloads = "/srv/media/tank/Downloads/aria2";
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
              proxyWebsockets = true;
              extraConfig = auth.appendProtect "";
            };
            "/jsonrpc" = {
              proxyPass = "${webui.backend}/jsonrpc";
              recommendedProxySettings = true;
              proxyWebsockets = true;
              extraConfig = ''
                allow 192.168.8.0/24;  # LAN subnet
                allow 10.100.0.0/24;   # wireguard subnet
                deny all;
              '';
            };
            "/tinyauth" = auth.locationConfig;
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      sops.secrets."ariang/env" = {
        sopsFile = "${self}/secrets/containers.yaml";
        owner = serviceName;
      };

      systemd.tmpfiles.settings."${serviceName}-config" = {
        "${directories.downloads}".d = {
          user = serviceName;
          group = "media";
          mode = "2775";
        };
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
      xdg.dataFile."${serviceName}/.empty" = {
        text = "";
        force = true;
      };

      services.podman = {
        enable = true;
        containers = {
          ${serviceName} = {
            image = "${image.name}:${image.tag}@${image.digest}";
            # user = "0:0";
            # userNS = "keep-id";
            ports = [
              "127.0.0.1:${toString ports.web}:80"
              # "127.0.0.1:6800:6800"
            ];
            volumes = [
              "${directories.downloads}:/data"
              "ariang-cache:/app/.cache"
            ];
            environment = {
              PUID = toString osConfig.users.users.${serviceName}.uid;
              PGID = toString osConfig.users.groups.${serviceName}.gid;
              DOMAIN = "http://${webui.subdomain}";
              ARIA2_EXTERNAL_PORT = "443";
              ENABLE_FILEBROWSER = "false";
              ENABLE_RCLONE = "false";
            };
            environmentFile = [
              # contains RPC_SECRET, ARIA2_USER, ARIA2_PASSWORD
              "${osConfig.sops.secrets."ariang/env".path}"
            ];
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
