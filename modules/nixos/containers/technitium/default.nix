{
  self,
  inputs,
  ...
}@top:
let
  serviceName = "technitium";
  uid = 2030;

  # https://hub.docker.com/r/technitium/dns-server
  image = {
    name = "docker.io/technitium/dns-server";
    tag = "15.6.2";
    digest = "sha256:eb48ac5c135f4ab936b536f74f853d53e15ab39ef37fdbc9598a089b90d9f245";
  };

  webui = {
    domain = "home.4384381.xyz";
    subdomain = "technitium.${webui.domain}";
    backend = "http://127.0.0.1:${toString ports.web}";
  };

  ports = {
    web = 5380;
    dns = 5300;
  };

  directories = { };
in
{
  flake.modules.nixos."containers-${serviceName}" =
    { config, lib, ... }:
    let
      # requires networking.interfaces.<name> to be set
      # but setting a static ip requires you to set networking.interfaces.<name>.ipv4.addresses anyway
      # probably shouldn't be using this dns server without a static ip
      # so this is a reasonable assumption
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

      networking.firewall = {
        interfaces = lib.genAttrs (interfaces.lan ++ interfaces.wg) (_: {
          allowedTCPPorts = [ ports.dns ];
          allowedUDPPorts = [ ports.dns ];
        });
      };

      # redirect port 53 traffic to unprivileged 5300
      networking.nftables.tables = {
        "dns-redirect" = {
          family = "inet";
          content = ''
            chain prerouting {
              type nat hook prerouting priority -100; policy accept;
              fib daddr type local tcp dport 53 redirect to :${toString ports.dns}
              fib daddr type local udp dport 53 redirect to :${toString ports.dns}
            }

            chain output {
              type nat hook output priority -100; policy accept;
              fib daddr type local tcp dport 53 redirect to :${toString ports.dns}
              fib daddr type local udp dport 53 redirect to :${toString ports.dns}
            }
          '';
        };
      };

      sops.secrets."technitium/admin-password" = {
        sopsFile = "${self}/secrets/containers.yaml";
        owner = serviceName;
      };

      # services.resolved = {
      #   # needs to be set in order to access port 53
      #   settings.Resolve.DNSStubListener = "no";
      # };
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
              "${toString ports.dns}:53/tcp"
              "${toString ports.dns}:53/udp"
              "127.0.0.1:${toString ports.web}:5380/tcp"
              "127.0.0.1:53443:53443/tcp"
            ];
            volumes = [
              "${config.xdg.dataHome}/${serviceName}:/etc/dns"
              "${
                osConfig.sops.secrets."technitium/admin-password".path
              }:/run/secrets/technitium-admin-password:ro"
            ];
            environment = {
              DNS_SERVER_ADMIN_PASSWORD_FILE = "/run/secrets/technitium-admin-password";
            };
            autoStart = true;
          };
        };
      };
    };
}
