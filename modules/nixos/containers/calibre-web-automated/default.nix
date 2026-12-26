{
  self,
  inputs,
  config,
  ...
}@top:
let
  serviceName = "calibre-web-automated";
  uid = 2003;

  # https://hub.docker.com/r/crocodilestick/calibre-web-automated
  image = {
    name = "docker.io/crocodilestick/calibre-web-automated";
    tag = "v4.0.8";
    digest = "sha256:5e00373854247750cc3e4479b492ae09293ff5e06ed10177f226634d97888679";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "calibre.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 8083;
  };

  directories = {
    library = "/srv/media/tank/Books/calibre-library";
    ingest = "/srv/media/tank/Books/ingest";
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

      services.nginx.virtualHosts = {
        ${webui.subdomain} = {
          locations = {
            "/" = {
              proxyPass = webui.backend;
              recommendedProxySettings = true;
              extraConfig = auth.appendProtect ''
                client_max_body_size 500M;
              '';
            };

            # exempt from auth protection
            "/opds" = {
              proxyPass = webui.backend;
              recommendedProxySettings = true;
              extraConfig = ''
                client_max_body_size 500M;
              '';
            };

            "/tinyauth" = auth.locationConfig;
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      systemd.tmpfiles.settings."calibre-web-automated-config" = {
        ${directories.ingest}.d = {
          user = serviceName;
          group = "media";
          mode = "0777";
        };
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
            volumes = [
              "${config.xdg.dataHome}/${serviceName}:/config"

              "${directories.library}:/calibre-library"
              "${directories.ingest}:/cwa-book-ingest"
            ];
            ports = [
              "127.0.0.1:${toString ports.web}:8083/tcp"
            ];
            environment = {
              PUID = "0";
              PGID = "0";
              TZ = "America/Toronto";
              CWA_PORT_OVERRIDE = "8083";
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
