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
          lua-language-server
          luajitPackages.lua-lsp
          clang-tools
          nixfmt
          stylua
          black
          isort
          sleek
          deno
          texlivePackages.latexindent
          texlab
          prettierd
          pyright
          typescript-language-server
          jdt-language-server
        ];
      };
    };
}
