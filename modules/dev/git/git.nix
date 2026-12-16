{ lib, config, ... }:

let
  readonly-hosts = config.git-readonly-hosts;

  # A host's token: committed encrypted, decrypted by sops-nix for `owner`.
  sops-secret = host: owner: {
    sopsFile = ./ro-tokens + "/${host}.sops";
    format = "binary";
    inherit owner;
    mode = "0400";
  };

  secret-name = host: "git-ro-token/${host}";

  # Which hosts this machine fetches with a token, and where its token file
  # is: coco has every one from sops, a dev VM only its own forge's.
  token-files-option = {
    options.git-ro-tokens = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        Read-only token file per host of `git-readonly-hosts`. The home git
        feature fetches over HTTPS only from the hosts listed here.
      '';
    };
  };
in
{
  options.git-readonly-hosts = lib.mkOption {
    type = lib.types.attrsOf lib.types.raw;
    description = ''
      Hosts whose fetches go over HTTPS with a read-only token, while pushes
      stay on SSH and keep KeePassXC's confirmation: `username` is what the
      host expects beside a token, `sopsSecret owner` the sops-nix secret of
      the token, readable by `owner`. Features read it as
      `config.git-readonly-hosts` from the flake scope.
    '';
  };

  # Why, and how to add a host, in [file:docs/manual/src/ssh-keys.md]
  # [ref:1.6-github-readonly-fetch]
  config.git-readonly-hosts = lib.mapAttrs (host: cfg: cfg // { sopsSecret = sops-secret host; }) {
    "github.com".username = "x-access-token";
    "gitlab.helmsauer-it-solutions.org".username = "oauth2";
  };

  config.flake.modules.nixos.git-ro-tokens = token-files-option;

  config.flake.modules.nixos.git =
    { config, lib, ... }:
    {
      imports = [ token-files-option ];

      sops.secrets = lib.mapAttrs' (
        host: cfg: lib.nameValuePair (secret-name host) (cfg.sopsSecret "cgeorgii")
      ) readonly-hosts;

      git-ro-tokens = lib.mapAttrs (host: _: config.sops.secrets.${secret-name host}.path) readonly-hosts;
    };

  config.flake.modules.homeManager.git =
    {
      pkgs,
      lib,
      osConfig,
      link-dotfile,
      ...
    }:

    let
      # `git-ro-credential TOKEN_FILE USERNAME ACTION`: answers `get` with the
      # token file's contents and does nothing on `store` or `erase`, so git
      # can never overwrite or delete the token. `quit=1` stops git from
      # falling back to SSH_ASKPASS, which would pop a password dialog during
      # background fetches whenever the token is missing or not enough.
      git-ro-credential = pkgs.writeShellApplication {
        name = "git-ro-credential";
        text = ''
          token_file=''${1:?token file} username=''${2:?username} action=''${3:-}
          cat >/dev/null
          [[ $action == get ]] || exit 0
          if [[ -r $token_file ]]; then
            printf 'username=%s\npassword=%s\n' "$username" "$(<"$token_file")"
          fi
          echo quit=1
        '';
      };

      ssh-forms = host: [
        "git@${host}:"
        "ssh://git@${host}/"
      ];

      fetch-over-https = host: {
        url."https://${host}/".insteadOf = ssh-forms host;
      };

      # git applies pushInsteadOf to the remote's configured URL, not the
      # insteadOf result, so the SSH forms map to themselves. A remote's
      # explicit pushurl skips pushInsteadOf and gets insteadOf, so a pushurl
      # on one of these hosts pushes over HTTPS and is refused.
      push-over-ssh = host: {
        url."git@${host}:".pushInsteadOf = ssh-forms host ++ [ "https://${host}/" ];
      };

      # The empty helper drops helpers configured before this one.
      authenticate-with = host: token-file: {
        credential."https://${host}".helper = [
          ""
          "${lib.getExe git-ro-credential} ${token-file} ${readonly-hosts.${host}.username}"
        ];
      };

      readonly-fetch = lib.concatLists (
        lib.mapAttrsToList (host: token-file: [
          (fetch-over-https host)
          (push-over-ssh host)
          (authenticate-with host token-file)
        ]) osConfig.git-ro-tokens
      );
    in
    {
      home.file.".gitignore".source = link-dotfile ./gitignore;
      home.file."./code/work/.gitconfig".source = link-dotfile ./gitconfig-work;

      programs.git = {
        enable = true;
        lfs.enable = true;
        includes = [
          { path = "~/.gitconfig"; } # unmanaged; must not add credential helpers for readonly-hosts
          # delta light/dark theme, swapped by darkman. Included after [delta], so
          # it overrides. git re-reads config per invocation -> follows live.
          { path = "~/.config/delta/theme-active.gitconfig"; }
          {
            path = "~/code/work/.gitconfig";
            condition = "gitdir:~/code/work/";
          }
        ];
        settings = lib.mkMerge (
          readonly-fetch
          ++ [
            {
              user.name = "Christian Georgii";
              user.email = "cgeorgii@gmail.com";
              github.user = "cgeorgii";
              push.default = "simple";
              rerere.enable = true;
              branch.autosetuprebase = "always";
              core.excludefile = "~/.gitignore";
              core.excludesfile = "~/.gitignore";
              hub.protocol = "ssh";
              push.autoSetupRemote = true;
              alias = {
                b = "branch";
                cb = "checkout -b";
                pp = "pull --prune";
                co = "checkout";
                cm = "commit";
                cmm = "commit --allow-empty -m";
                cma = "commit --amend --no-edit";
                st = "status";
                du = "diff @{upstream}";
                di = "diff";
                dc = "diff --cached";
                dw = "diff --word-diff";
                dwc = "diff --word-diff --cached";
                lg = "log --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit --date=relative";
                review = "log master.. -p --reverse";
                e = "!nvim .git/COMMIT_EDITMSG";
              };
            }
          ]
        );
      };

      # lazygit's theme is rendered at runtime by tinty (see modules/desktop/theme.nix
      # and dotfiles/bin/tinty-render.sh). Keeping `settings` empty means
      # home-manager installs the package but leaves config.yml to the theme
      # renderer, which owns that file.
      programs.lazygit.enable = true;

      programs.delta = {
        enable = true;
        enableGitIntegration = true;
        options = {
          navigate = true;
          # light/dark + syntax-theme come from ~/.config/delta/theme-active.gitconfig
          # (darkman-swapped include), so they are not hardcoded here.
          pager = "less --mouse --wheel-lines=3 -R -F";
        };
      };
    };
}
