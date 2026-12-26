{
  self,
  inputs,
  config,
  ...
}:
{
  flake.modules.nixos.core =
    {
      lib,
      pkgs,
      ...
    }:
    {
      imports = with config.flake.modules.nixos; [
        bootloader
        certificates
        network
        package-caches
        nix-settings
        users-settings
        ssh
        security
        secret-service
        sops
        filesystem
        power-management
        printing
        home-manager

        # tailscale
      ];

      programs = {
        neovim = {
          enable = true;
          defaultEditor = true;
        };
        tmux.enable = true;
        git.enable = true;
        bash.enable = true;
      };

      environment.systemPackages = with pkgs; [
        # unix utilities
        busybox
        outils
        gdu
        bat
        btop
        htop
        openssl
        mkpasswd

        lshw

        wget
        curl
        ripgrep
        python314
        jq

        # notifications
        libnotify
        mako
      ];

    };
}
