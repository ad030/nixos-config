{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "llama-cpp";
  uid = 2060;

  # https://github.com/ggml-org/llama.cpp/pkgs/container/llama.cpp
  image = {
    name = "ghcr.io/ggml-org/llama.cpp"; # e.g. docker.io/slskd/slskd
    tag = "server"; # e.g. 0.26.1
    digest = "sha256:7751a6c0dc3d019c231d42678abbb0fac1a13a24c17c956109ed27533139f280"; # sha256 hash
  };

  webui = {
    domain = "home.4384381.xyz"; # base domain
    subdomain = "llama.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 9931;
  };

  directories = {
    models = "/srv/ai-models";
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
          };

          forceSSL = true;
          useACMEHost = webui.domain;
        };
      };

      systemd.tmpfiles.settings."${serviceName}-config" = {
        "${directories.models}".d = {
          user = serviceName;
          group = serviceName;
          mode = "2775";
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
            ports = [
              "127.0.0.1:${toString ports.web}:8080"
            ];
            volumes = [
              "${directories.models}:/models:ro"
            ];
            environment = {
              LLAMA_ARG_PORT = "8080";
              LLAMA_ARG_HOST = "0.0.0.0";
              LLAMA_ARG_MODELS_DIR = "/models";
            };
            exec = "-c 4096 -t 2";
            environmentFile = [ ];
            autoStart = true;
          };
        };
      };
    };

}
