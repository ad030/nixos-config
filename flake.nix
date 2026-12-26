{
  description = "A very basic flake";

  inputs = {
    # Use nixos.org tarballs as url for nixpkgs
    # https://channels.nixos.org/
    # https://discourse.nixos.org/t/psa-use-nixos-org-tarballs-for-your-flake-inputs/79950
    nixpkgs.url = "https://channels.nixos.org/nixos-26.11/nixexprs.tar.zst";
    nixpkgs-unstable.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    import-tree.url = "github:vic/import-tree";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # declarative flatpak tools
    nix-flatpak = {
      url = "github:gmodena/nix-flatpak/latest";
    };

    # wayland scrolling window manager
    niri = {
      # url = "github:sodiboo/niri-flake";
      url = "github:epireyn/niri-flake";
    };

    # secrets management
    sops-nix = {
      url = "github:Mic92/sops-nix";
    };

    # declarative disk partitioning
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # declarative kde plasma configuration
    plasma-manager = {
      url = "github:nix-community/plasma-manager/trunk";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # TEMPORARY: zotero fails to build due to deprecated version of firefox ESR
    # add this until it is fixed
    # https://github.com/NixOS/nixpkgs/issues/568692
    # https://github.com/NixOS/nixpkgs/pull/572466
    nixpkgs-zotero.url = "github:NixOS/nixpkgs/7a0f122f5090cf4c2ade2a13a0e229d4e19ba71f";

    # anime games launcher
    aagl = {
      # url = "github:ezKEa/aagl-gtk-on-nix";
      url = "github:ezKEa/aagl-gtk-on-nix/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # my neovim config
    nvim-config = {
      url = "github:ad030/nvim-config";
      flake = false;
    };

    # my quickshell config
    quickshell-config = {
      url = "github:ad030/quickshell-config";
      flake = false;
    };

    # virtual machines
    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
