{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "tinyauth";
  uid = 2050;

  # https://github.com/tinyauthapp/tinyauth/pkgs/container/tinyauth
  image = {
    name = "ghcr.io/tinyauthapp/tinyauth";
    tag = "v5.2.0";
    digest = "sha256:220aa235c76393a73fece831d7ba967b8698d3907fd8e3c4c952f699c7b142a5";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "tinyauth.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 3000;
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
            };
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      sops.secrets."tinyauth/env" = {
        sopsFile = "${self}/secrets/containers.yaml";
        owner = serviceName;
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
              "127.0.0.1:${toString ports.web}:3000"
            ];
            volumes = [
            ];
            environment = {
              TINYAUTH_APPURL = "https://${webui.subdomain}";
              TINYAUTH_AUTH_SECURECOOKIE = "true";
            };
            environmentFile = [
              "${osConfig.sops.secrets."tinyauth/env".path}"
            ];
            autoStart = true;
          };
        };
      };
    };

}
