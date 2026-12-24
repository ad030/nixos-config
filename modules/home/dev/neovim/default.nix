{
  inputs,
  ...
}:
{
  flake.modules.homeManager.neovim =
    {
      pkgs,
      ...
    }:
    {
      xdg.configFile."nvim" = {
        source = inputs.nvim-config;
        recursive = true;
      };

      programs.neovim = {
        enable = true;
        withRuby = false;
        withPython3 = false;

        defaultEditor = true;

        extraPackages = with pkgs; [
          ## UTILITIES FOR PLUGINS
          xclip
          wl-clipboard
          tree-sitter
          fd
          ripgrep
          gcc

          ## FORMATTERS AND LSPS
          # Nix
          nil
          nixfmt

          # C
          clang-tools

          # Lua
          lua-language-server
          luajitPackages.lua-lsp
          stylua

          # Python
          pyright
          black
          isort

          # JavaScript/TypeScript
          deno
          typescript-language-server
          prettierd

          # Java
          jdt-language-server

          # SQL
          sleek

          # LaTeX
          texlivePackages.latexindent
          texlab
        ];
      };
    };
}
