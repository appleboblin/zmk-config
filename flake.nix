{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # This pins requirements.txt provided by zephyr-nix.pythonEnv.
    zephyr.url = "github:zmkfirmware/zephyr/v4.1.0+zmk-fixes";
    zephyr.flake = false;

    # Zephyr sdk and toolchain.
    zephyr-nix.url = "github:nix-community/zephyr-nix";
    zephyr-nix.inputs.zephyr.follows = "zephyr";
    zephyr-nix.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    { nixpkgs, zephyr-nix, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          zephyr = zephyr-nix.packages.${system};

          # Art converter from the nice-view-custom module (fetched by `just update`).
          # Usage: png2lvgl art.png -o config/art.c --preview preview.png
          png2lvgl = pkgs.writeShellScriptBin "png2lvgl" ''
            root=$(git rev-parse --show-toplevel)
            exec ${pkgs.python3.withPackages (ps: [ ps.pillow ])}/bin/python3 \
              "$root/nice-view-custom/tools/png2lvgl.py" "$@"
          '';
        in
        {
          default = pkgs.mkShellNoCC {
            packages = [
              zephyr.pythonEnv
              (zephyr.sdk-0_16.override { targets = [ "arm-zephyr-eabi" ]; })

              pkgs.cmake
              pkgs.dtc
              pkgs.gcc
              pkgs.ninja

              pkgs.just
              pkgs.yq # Make sure yq resolves to python-yq.

              png2lvgl

              pkgs.keymap-drawer

              # Screen simulator (`just sim`, term PLAN 0.5)
              pkgs.SDL2
              pkgs.pkg-config

              # Screen fonts (zmk-term-screen scripts/gen_fonts.sh, term PLAN 2.2)
              pkgs.lv_font_conv

              # -- Used by just_recipes and west_commands. Most systems already have them. --
              # pkgs.gawk
              # pkgs.unixtools.column
              # pkgs.coreutils # cp, cut, echo, mkdir, sort, tail, tee, uniq, wc
              # pkgs.diffutils
              # pkgs.findutils # find, xargs
              # pkgs.gnugrep
              # pkgs.gnused
            ];

            shellHook = ''
              export ZMK_BUILD_DIR=$(pwd)/.build;
              export ZMK_SRC_DIR=$(pwd)/zmk/app;
              # MesloLGS NF for the XIAO screen fonts, pinned by flake.lock
              export TERM_SCREEN_MESLO_DIR=${pkgs.nerd-fonts.meslo-lg}/share/fonts/truetype/NerdFonts/MesloLG;
            '';
          };
        }
      );
    };
}
