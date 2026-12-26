{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "";
  uid = -1;

  # ADD LINK TO IMAGES PAGE HERE #
  image = {
    name = ""; # e.g. docker.io/slskd/slskd
    tag = ""; # e.g. 0.26.1
    digest = ""; # sha256 hash
  };

  webui = {
    domain = ""; # base domain
    subdomain = ".${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = -1;
  };

  # absolute paths to directories on host device as strings
  directories = {
    dir = "/tmp/dir";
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
              # proxyWebsockets = true;
              # extraConfig = auth.appendProtect "";
            };
            # "/tinyauth" = auth.locationConfig;
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      # sops.secrets."${serviceName}/env" = {
      #   sopsFile = "${self}/secrets/containers.yaml";
      #   owner = serviceName;
      # };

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
      };

      services.podman = {
        enable = true;
        containers = {
          ${serviceName} =
            let
              dataDir = "${config.xdg.dataHome}/${serviceName}";
            in
            {
              image = "${image.name}:${image.tag}@${image.digest}";
              ports = [ ];
              volumes = [
                "${dataDir}:" # service configuration
              ];
              environment = { };
              environmentFile = [
                # "${osConfig.sops.secrets."${serviceName}/env".path}"
              ];
              autoStart = true;
            };
        };
      };
    };

}
