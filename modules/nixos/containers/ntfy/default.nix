{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "ntfy";
  uid = 2004;

  # https://hub.docker.com/r/binwiederhier/ntfy
  image = {
    name = "docker.io/binwiederhier/ntfy";
    tag = "v2.41.0";
    digest = "sha256:08ef0c00ff7d0d6b2bbd706944fdd3e0da30f317905426ffbc76c3d73d33cb90";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "ntfy.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 8082;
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
              proxyWebsockets = true;
            };
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      sops.secrets."${serviceName}/env" = {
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
            user = "${toString osConfig.users.users.${serviceName}.uid}:${
              toString osConfig.users.groups.${serviceName}.gid
            }";
            userNS = "keep-id";
            exec = "serve";
            ports = [
              "127.0.0.1:${toString ports.web}:8082/tcp"
            ];
            volumes = [
              "${config.xdg.dataHome}/${serviceName}:/var/lib/ntfy"
            ];
            environment = {
              # https://docs.ntfy.sh/config/
              NTFY_BASE_URL = "http://${webui.subdomain}";
              NTFY_LISTEN_HTTP = ":8082";
              NTFY_BEHIND_PROXY = "true";
              NTFY_CACHE_FILE = "/var/lib/ntfy/cache.db";

              NTFY_ENABLE_LOGIN = "true";

              # access control
              NTFY_AUTH_FILE = "/var/lib/ntfy/user.db";
              NTFY_AUTH_DEFAULT_ACCESS = "deny-all";
              NTFY_AUTH_ACCESS = "slskd:slskd-message:wo";
            };
            environmentFile = [
              "${osConfig.sops.secrets."${serviceName}/env".path}"
            ];
            autoStart = true;
          };
        };
      };
    };

}
