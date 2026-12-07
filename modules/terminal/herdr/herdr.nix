{ config, inputs, ... }:

let
  inherit (config) style;
in

{
  flake.modules.homeManager.herdr =
    {
      pkgs,
      lib,
      config,
      link-dotfile,
      dotfile-path,
      ...
    }:
    let
      # nixos-unstable lags behind: 0.1.16 added the font_weight setting.
      herdr-pkgs = import inputs.nixpkgs-for-herdr { inherit (pkgs.stdenv.hostPlatform) system; };
      settings = dotfile-path ./settings.json;
      font = style.font.mono;
      # One mod per direction, built from nav.js: see the comment at its top.
      navMods = lib.listToAttrs (
        lib.concatMap
          (direction: [
            {
              name = "herdr-app/mods/nav-${direction}/main.js";
              value.text = builtins.readFile ./nav.js + ''

                export default nav("${direction}");
              '';
            }
            {
              name = "herdr-app/mods/nav-${direction}/mod.json";
              value.text = builtins.toJSON {
                place = "none";
                overlay = {
                  kind = "popup";
                  frame = "none";
                  at = "top";
                  width = 1;
                  height = 1;
                };
              };
            }
          ])
          [
            "left"
            "down"
            "up"
            "right"
          ]
      );

      # Hand-written mods, hot-reloaded from the checkout.
      ownMods = lib.mapAttrs' (
        name: _: lib.nameValuePair "herdr-app/mods/${name}" { source = link-dotfile ./mods/${name}; }
      ) (lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./mods));
    in
    {
      home.packages = [ herdr-pkgs.herdr-desktop ];

      # Colours 16-23, which herdr's theme can't hold, from the palette
      # tinty-render writes [file:modules/desktop/theme/tinty-render.sh]:
      # printed when the shell starts and again whenever a theme switch
      # rewrites the file, so open terminals follow too.
      programs.zsh.initContent = ''
        if [[ -n $HC_TERMINAL_ID ]]; then
          zmodload -F zsh/stat b:zstat
          autoload -Uz add-zsh-hook
          typeset -g _herdr_palette=${config.xdg.configHome}/tinted-theming/herdr-palette
          typeset -g _herdr_palette_mtime=
          _herdr_palette_sync() {
            local -a mtime
            zstat -A mtime +mtime -- $_herdr_palette 2>/dev/null || return 0
            [[ $mtime[1] == $_herdr_palette_mtime ]] && return 0
            _herdr_palette_mtime=$mtime[1]
            print -rn -- "$(<$_herdr_palette)"
          }
          add-zsh-hook precmd _herdr_palette_sync
        fi
      '';

      # Single files and our own mods only: the app keeps its guide, shipped
      # mods, layouts and update caches in ~/.config/herdr-app, and writes
      # settings.json back from its Settings UI. The theme it names is written
      # by tinty-render [file:modules/desktop/theme/tinty-render.sh].
      xdg.configFile = {
        "herdr-app/settings.json".source = link-dotfile ./settings.json;
        # A copy of the shipped main layout using the dots-* mods, which are
        # copies of shipped mods: herdr restores its own on every start.
        "herdr-app/layouts/dots.json".source = link-dotfile ./layouts/dots.json;
        # Replaces the copy the app wrote on first start.
        "herdr-app/keys.json" = {
          source = link-dotfile ./keys.json;
          force = true;
        };
      }
      // ownMods
      // navMods;

      # herdr ignores fontconfig, so its fonts are named in settings.json. Keep
      # them on the shared style [ref:shared-style]: the file stays writable
      # for the app, and this only rewrites it when the style changes. The
      # symlink is touched as herdr only notices changes inside its own folder.
      home.activation.herdrFonts = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        if [ -f ${lib.escapeShellArg settings} ] &&
          ! ${lib.getExe pkgs.jq} -e --arg font ${lib.escapeShellArg font} \
            '.font == $font and .ui_font == $font' ${lib.escapeShellArg settings} >/dev/null; then
          tmp="$(mktemp)"
          ${lib.getExe pkgs.jq} --arg font ${lib.escapeShellArg font} \
            '.font = $font | .ui_font = $font' ${lib.escapeShellArg settings} >"$tmp"
          run mv "$tmp" ${lib.escapeShellArg settings}
          run touch -h "$HOME/.config/herdr-app/settings.json"
        fi
      '';
    };
}
