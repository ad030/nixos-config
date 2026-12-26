{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "kiwix-serve";
  uid = 2015;

  # https://github.com/kiwix/kiwix-tools/pkgs/container/kiwix-serve
  image = {
    name = "ghcr.io/kiwix/kiwix-serve";
    tag = "3.8.2";
    digest = "sha256:e478554a9920412eeb5ce1d73f24e4b28445ebed233187cdd03c623c32be46a5";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "kiwix.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 8084;
  };

  directories = {
    zimFiles = "/srv/media/tank/zim_files";
  };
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
              "127.0.0.1:${toString ports.web}:8084/tcp"
            ];
            volumes = [
              "${directories.zimFiles}:/data:ro"
            ];
            exec = lib.concatStringsSep " " [
              "*.zim"
              "devdocs/*.zim"
              "stackexchange/*.zim"
              "wikipedia/*.zim"
              "wikibooks/*.zim"
              "wiktionary/*.zim"
              "libretexts/*.zim"
            ];
            environment = {
              PORT = "8084";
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
